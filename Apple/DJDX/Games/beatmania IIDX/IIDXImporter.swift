import Foundation
import SQLite

actor IIDXImporter {

    let dateFormat = "yyyy-MM-dd-HH-mm-ss"

    // MARK: CSV Import

    func importSampleCSV(
        to importToDate: Date,
        for playType: IIDXPlayType,
        from version: IIDXVersion
    ) async -> AsyncStream<ImportProgress> {
        let (stream, continuation) = AsyncStream.makeStream(of: ImportProgress.self)
        continuation.yield(.init(0, 1, 1, 1))
        await importCSV(
            url: Bundle.main.url(forResource: IIDXPlayDataDatabase.current.sampleDataResourceName, withExtension: "csv"),
            to: importToDate,
            for: playType,
            from: version,
            continuation: continuation
        )
        continuation.finish()
        return stream
    }

    func importCSVs(
        urls: [URL],
        to importToDate: Date,
        for playType: IIDXPlayType,
        from version: IIDXVersion
    ) async -> AsyncStream<ImportProgress> {
        let (stream, continuation) = AsyncStream.makeStream(of: ImportProgress.self)
        var processedCount = 0
        let totalCount = urls.count
        continuation.yield(.init(0, totalCount))

        for url in urls {
            processedCount += 1
            continuation.yield(.init(processedCount, totalCount))

            let isAccessSuccessful = url.startAccessingSecurityScopedResource()
            if isAccessSuccessful {
                await importCSV(
                    url: url,
                    to: importToDate,
                    for: playType,
                    from: version,
                    continuation: continuation
                )
            }
            url.stopAccessingSecurityScopedResource()
        }
        continuation.finish()
        return stream
    }

    func importCSV(
        url: URL?,
        to importToDate: Date,
        for playType: IIDXPlayType,
        from version: IIDXVersion,
        continuation: AsyncStream<ImportProgress>.Continuation
    ) async {
        if let urlOfData: URL = url,
            let stringFromData: String = try? String(contentsOf: urlOfData, encoding: .utf8) {
            let parsedCSV = CSwiftV(with: stringFromData)
            if let keyedRows = parsedCSV.keyedRows {

                let fileNameWithoutExtension = urlOfData.deletingPathExtension().lastPathComponent
                let dateFormatter = DateFormatter()
                dateFormatter.dateFormat = dateFormat

                if let date = dateFormatter.date(from: fileNameWithoutExtension) {
                    await importCSV(
                        keyedRows,
                        to: date,
                        for: playType,
                        from: version,
                        continuation: continuation
                    )
                } else {
                    saveCSVStringToFile(stringFromData)
                    await importCSV(
                        keyedRows,
                        to: importToDate,
                        for: playType,
                        from: version,
                        continuation: continuation
                    )
                }
            }
        }
    }

    func importCSV(
        csv csvString: String,
        to importToDate: Date,
        for importMode: IIDXImportMode,
        from version: IIDXVersion,
        isLampEligible: Bool = false
    ) async -> AsyncStream<ImportProgress> {
        let (stream, continuation) = AsyncStream.makeStream(of: ImportProgress.self)

        if let playType = importMode.playType {
            saveCSVStringToFile(csvString)
            let parsedCSV = CSwiftV(with: csvString)
            if let keyedRows = parsedCSV.keyedRows {
                await importCSV(
                    keyedRows,
                    to: importToDate,
                    for: playType,
                    from: version,
                    isLampEligible: isLampEligible,
                    continuation: continuation
                )
            }
        } else {
            saveCSVStringToFile(csvString, appending: "-Tower")
            let parsedCSV = CSwiftV(with: csvString)
            if let keyedRows = parsedCSV.keyedRows {
                importTowerCSV(keyedRows)
            }
        }

        continuation.finish()
        return stream
    }

    func importCSV(
        _ keyedRows: [[String: String]],
        to importToDate: Date,
        for playType: IIDXPlayType,
        from version: IIDXVersion,
        isLampEligible: Bool = false,
        continuation: AsyncStream<ImportProgress>.Continuation
    ) async {
        let songRecords = keyedRows
            .map { IIDXSongRecord(csvRowData: $0) }
            .filter { !$0.title.isEmpty }
        guard !songRecords.isEmpty,
              let database = try? IIDXPlayDataDatabase.current.getWriteConnection() else { return }
        let chartLookup = IIDXChartLookup.forCurrentDatabase()

        let totalNumberOfKeyedRows = songRecords.count
        var numberOfKeyedRowsProcessed = 0
        let col = IIDXPlayDataDatabase.self

        try? database.transaction {
            let importGroupID = try Self.prepareImportGroupForPartialImport(
                database: database,
                importToDate: importToDate,
                playType: playType,
                version: version
            )
            for songRecord in songRecords {
                songRecord.playType = playType
                chartLookup?.enrich(songRecord)
                try Self.insertSongRecord(database: database, record: songRecord, importGroupID: importGroupID)
                numberOfKeyedRowsProcessed += 1
                continuation.yield(.init(nil, nil, numberOfKeyedRowsProcessed, totalNumberOfKeyedRows))
            }
            if isLampEligible {
                try database.run(col.lampEligibleImportTable.insert(or: .replace,
                    col.leImportGroupID <- importGroupID,
                    col.lePlayType <- playType.rawValue
                ))
            } else {
                try database.run(col.lampEligibleImportTable
                    .filter(col.leImportGroupID == importGroupID && col.lePlayType == playType.rawValue)
                    .delete())
            }
        }
        await IIDXSessionCaptureProcessor.shared.invalidateSongCandidates()
    }

    // MARK: Other Import Stuff

    func saveCSVStringToFile(_ csvString: String, appending suffix: String? = nil) {
        if let documentsDirectoryURL: URL = FileManager
        .default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = dateFormat
            let dateString = dateFormatter.string(from: .now)
            let csvFileName = "\(dateString)\(suffix ?? "").csv"
            let csvFile = documentsDirectoryURL.appendingPathComponent(
                csvFileName, conformingTo: .commaSeparatedText
            )
            try? csvString.write(to: csvFile, atomically: true, encoding: .utf8)
        }
    }

    static func prepareImportGroupForPartialImport(
        database: Connection,
        importToDate: Date,
        playType: IIDXPlayType,
        version: IIDXVersion
    ) throws -> String {
        let col = IIDXPlayDataDatabase.self

        if let existingID = try existingImportGroupID(
            database: database, importToDate: importToDate, version: version
        ) {
            let deleteQuery = col.songRecordTable
                .filter(col.srImportGroupID == existingID && col.srPlayType == playType.rawValue)
            try database.run(deleteQuery.delete())
            return existingID
        }

        let newID = UUID().uuidString
        try database.run(col.importGroupTable.insert(
            col.igID <- newID,
            col.igImportDate <- importToDate.timeIntervalSince1970,
            col.igIIDXVersion <- IIDXPlayDataDatabase.current.isVersionless ? nil : version.rawValue
        ))
        return newID
    }

    func hasScores(on date: Date, for playType: IIDXPlayType, version: IIDXVersion) -> Bool {
        let col = IIDXPlayDataDatabase.self
        guard let database = try? IIDXPlayDataDatabase.current.getReadConnection(),
              let groupID = try? Self.existingImportGroupID(
                database: database, importToDate: date, version: version
              ) else { return false }
        let query = col.songRecordTable
            .filter(col.srImportGroupID == groupID && col.srPlayType == playType.rawValue)
        return ((try? database.scalar(query.count)) ?? 0) > 0
    }

    private static func existingImportGroupID(
        database: Connection,
        importToDate: Date,
        version: IIDXVersion
    ) throws -> String? {
        let col = IIDXPlayDataDatabase.self
        let startOfDay = Calendar.current.startOfDay(for: importToDate)
        let startOfNextDay = Calendar.current.date(byAdding: .day, value: 1, to: startOfDay)!

        var query = col.importGroupTable
            .filter(col.igImportDate >= startOfDay.timeIntervalSince1970
                    && col.igImportDate < startOfNextDay.timeIntervalSince1970)
        if !IIDXPlayDataDatabase.current.isVersionless {
            query = query.filter(col.igIIDXVersion == version.rawValue)
        }

        return try database.pluck(query.limit(1))?[col.igID]
    }

    // MARK: Insert Helpers

    static func insertSongRecord(database: Connection, record: IIDXSongRecord, importGroupID: String) throws {
        let col = IIDXPlayDataDatabase.self
        try database.run(col.songRecordTable.insert(
            col.srImportGroupID <- importGroupID,
            col.srVersion <- record.version,
            col.srTitle <- record.title,
            col.srGenre <- record.genre,
            col.srArtist <- record.artist,
            col.srPlayCount <- record.playCount,
            col.srPlayType <- record.playType.rawValue,
            col.srLastPlayDate <- record.lastPlayDate.timeIntervalSince1970,
            // Beginner
            col.srBeginnerLevel <- record.beginnerScore.level.code(),
            col.srBeginnerDifficulty <- record.beginnerScore.difficulty,
            col.srBeginnerScore <- record.beginnerScore.score,
            col.srBeginnerPerfectGreatCount <- record.beginnerScore.perfectGreatCount,
            col.srBeginnerGreatCount <- record.beginnerScore.greatCount,
            col.srBeginnerMissCount <- record.beginnerScore.missCount,
            col.srBeginnerClearType <- record.beginnerScore.clearType,
            col.srBeginnerDJLevel <- record.beginnerScore.djLevel,
            // Normal
            col.srNormalLevel <- record.normalScore.level.code(),
            col.srNormalDifficulty <- record.normalScore.difficulty,
            col.srNormalScore <- record.normalScore.score,
            col.srNormalPerfectGreatCount <- record.normalScore.perfectGreatCount,
            col.srNormalGreatCount <- record.normalScore.greatCount,
            col.srNormalMissCount <- record.normalScore.missCount,
            col.srNormalClearType <- record.normalScore.clearType,
            col.srNormalDJLevel <- record.normalScore.djLevel,
            // Hyper
            col.srHyperLevel <- record.hyperScore.level.code(),
            col.srHyperDifficulty <- record.hyperScore.difficulty,
            col.srHyperScore <- record.hyperScore.score,
            col.srHyperPerfectGreatCount <- record.hyperScore.perfectGreatCount,
            col.srHyperGreatCount <- record.hyperScore.greatCount,
            col.srHyperMissCount <- record.hyperScore.missCount,
            col.srHyperClearType <- record.hyperScore.clearType,
            col.srHyperDJLevel <- record.hyperScore.djLevel,
            // Another
            col.srAnotherLevel <- record.anotherScore.level.code(),
            col.srAnotherDifficulty <- record.anotherScore.difficulty,
            col.srAnotherScore <- record.anotherScore.score,
            col.srAnotherPerfectGreatCount <- record.anotherScore.perfectGreatCount,
            col.srAnotherGreatCount <- record.anotherScore.greatCount,
            col.srAnotherMissCount <- record.anotherScore.missCount,
            col.srAnotherClearType <- record.anotherScore.clearType,
            col.srAnotherDJLevel <- record.anotherScore.djLevel,
            // Leggendaria
            col.srLeggendariaLevel <- record.leggendariaScore.level.code(),
            col.srLeggendariaDifficulty <- record.leggendariaScore.difficulty,
            col.srLeggendariaScore <- record.leggendariaScore.score,
            col.srLeggendariaPerfectGreatCount <- record.leggendariaScore.perfectGreatCount,
            col.srLeggendariaGreatCount <- record.leggendariaScore.greatCount,
            col.srLeggendariaMissCount <- record.leggendariaScore.missCount,
            col.srLeggendariaClearType <- record.leggendariaScore.clearType,
            col.srLeggendariaDJLevel <- record.leggendariaScore.djLevel
        ))
    }

    static func insertSongToBEMANIWiki(database: Connection, song: IIDXSong) {
        let col = BEMANIWikiDatabase.self
        _ = try? database.run(col.songTable.insert(
            col.songTitle <- song.title,
            col.songSPBeginnerNoteCount <- song.spNoteCount?.beginnerNoteCount,
            col.songSPNormalNoteCount <- song.spNoteCount?.normalNoteCount,
            col.songSPHyperNoteCount <- song.spNoteCount?.hyperNoteCount,
            col.songSPAnotherNoteCount <- song.spNoteCount?.anotherNoteCount,
            col.songSPLeggendariaNoteCount <- song.spNoteCount?.leggendariaNoteCount,
            col.songDPBeginnerNoteCount <- song.dpNoteCount?.beginnerNoteCount,
            col.songDPNormalNoteCount <- song.dpNoteCount?.normalNoteCount,
            col.songDPHyperNoteCount <- song.dpNoteCount?.hyperNoteCount,
            col.songDPAnotherNoteCount <- song.dpNoteCount?.anotherNoteCount,
            col.songDPLeggendariaNoteCount <- song.dpNoteCount?.leggendariaNoteCount,
            col.songTime <- song.time,
            col.songMovie <- song.movie,
            col.songLayer <- song.layer,
            col.songSPBeginnerLevel <- song.spLevels[.beginner],
            col.songSPNormalLevel <- song.spLevels[.normal],
            col.songSPHyperLevel <- song.spLevels[.hyper],
            col.songSPAnotherLevel <- song.spLevels[.another],
            col.songSPLeggendariaLevel <- song.spLevels[.leggendaria],
            col.songDPNormalLevel <- song.dpLevels[.normal],
            col.songDPHyperLevel <- song.dpLevels[.hyper],
            col.songDPAnotherLevel <- song.dpLevels[.another],
            col.songDPLeggendariaLevel <- song.dpLevels[.leggendaria]
        ))
    }

    static func insertTowerEntry(database: Connection, entry: IIDXTowerEntry) {
        let col = IIDXPlayDataDatabase.self
        _ = try? database.run(col.towerEntryTable.insert(
            col.tePlayDate <- entry.playDate.timeIntervalSince1970,
            col.teKeyCount <- entry.keyCount,
            col.teScratchCount <- entry.scratchCount
        ))
    }

    // MARK: Tower Import

    func importTowerCSV(_ keyedRows: [[String: String]]) {
        guard let database = try? IIDXPlayDataDatabase.current.getWriteConnection() else { return }

        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy/MM/dd"

        var entriesByDate: [Double: IIDXTowerEntry] = [:]
        for keyedRow in keyedRows {
            guard let playDateString = keyedRow["プレー日"],
                  let playDate = dateFormatter.date(from: playDateString),
                  let keyCountString = keyedRow["鍵盤"],
                  let keyCount = Int(keyCountString),
                  let scratchCountString = keyedRow["スクラッチ"],
                  let scratchCount = Int(scratchCountString) else {
                continue
            }
            entriesByDate[playDate.timeIntervalSince1970] = IIDXTowerEntry(
                playDate: playDate, keyCount: keyCount, scratchCount: scratchCount
            )
        }
        guard !entriesByDate.isEmpty else { return }

        try? database.transaction {
            try database.run(IIDXPlayDataDatabase.towerEntryTable
                .filter(entriesByDate.keys.contains(IIDXPlayDataDatabase.tePlayDate))
                .delete())
            for entry in entriesByDate.values {
                Self.insertTowerEntry(database: database, entry: entry)
            }
        }
    }

    // MARK: Delete Helpers

    func deleteAllSongs() async {
        guard let database = try? BEMANIWikiDatabase.shared.getWriteConnection() else { return }
        _ = try? database.run(BEMANIWikiDatabase.songTable.delete())
        await IIDXSessionCaptureProcessor.shared.invalidateSongCandidates()
    }

    func replaceAllSongs(_ songs: [IIDXSong]) {
        guard let database = try? BEMANIWikiDatabase.shared.getWriteConnection() else { return }
        try? database.transaction {
            try database.run(BEMANIWikiDatabase.songTable.delete())
            for song in songs {
                Self.insertSongToBEMANIWiki(database: database, song: song)
            }
        }
    }

    // MARK: BM2DX Notes Radar

    func deleteAllNotesRadarEntries() {
        guard let database = try? BM2DXDatabase.shared.getWriteConnection() else { return }
        _ = try? database.run(BM2DXDatabase.notesRadarTable.delete())
    }

    func replaceAllNotesRadarEntries(_ entries: [ChartRadarData]) -> Bool {
        guard !entries.isEmpty,
              let database = try? BM2DXDatabase.shared.getWriteConnection() else { return false }
        let col = BM2DXDatabase.self
        do {
            try database.transaction {
                try database.run(col.notesRadarTable.delete())
                for entry in entries {
                    try database.run(col.notesRadarTable.insert(or: .replace,
                        col.nrTitle <- entry.title,
                        col.nrPlayType <- entry.playType,
                        col.nrDifficulty <- entry.difficulty,
                        col.nrNoteCount <- entry.noteCount,
                        col.nrNotes <- entry.radarData.notes,
                        col.nrChord <- entry.radarData.chord,
                        col.nrPeak <- entry.radarData.peak,
                        col.nrCharge <- entry.radarData.charge,
                        col.nrScratch <- entry.radarData.scratch,
                        col.nrSoflan <- entry.radarData.soflan
                    ))
                }
            }
            return true
        } catch {
            debugPrint("Failed to replace BM2DX notes radar: \(error)")
            return false
        }
    }
}
