import Foundation
import SQLite

actor IIDXImporter {

    // MARK: CSV Import

    func importSampleCSV(
        to importToDate: Date,
        for playType: IIDXPlayType,
        from version: IIDXVersion,
        onProgress: (@Sendable (ImportProgress) -> Void)? = nil
    ) async throws -> Int {
        guard let url = Bundle.main.url(
            forResource: IIDXPlayDataDatabase.current.sampleDataResourceName,
            withExtension: "csv"
        ) else { return 0 }
        return try await importCSV(
            url: url,
            to: importToDate,
            for: playType,
            from: version,
            onProgress: onProgress
        )
    }

    func importCSVs(
        urls: [URL],
        to importToDate: Date,
        for playType: IIDXPlayType,
        from version: IIDXVersion,
        onProgress: (@Sendable (ImportProgress) -> Void)? = nil
    ) async throws -> Int {
        var processedCount = 0
        var totalCommitted = 0
        let totalCount = urls.count
        onProgress?(.init(0, totalCount))

        for url in urls {
            processedCount += 1
            onProgress?(.init(processedCount, totalCount))

            let isAccessSuccessful = url.startAccessingSecurityScopedResource()
            defer { if isAccessSuccessful { url.stopAccessingSecurityScopedResource() } }
            if isAccessSuccessful {
                totalCommitted += try await importCSV(
                    url: url,
                    to: importToDate,
                    for: playType,
                    from: version,
                    onProgress: onProgress
                )
            }
        }
        return totalCommitted
    }

    static func validRecords(from csvString: String) -> [IIDXSongRecord] {
        ImportValidation.validIIDXRecords(from: csvString)
    }

    static func validTowerEntries(from csvString: String) -> [Double: IIDXTowerEntry] {
        ImportValidation.validIIDXTowerEntries(from: csvString)
    }

    func importCSV(
        url: URL?,
        to importToDate: Date,
        for playType: IIDXPlayType,
        from version: IIDXVersion,
        onProgress: (@Sendable (ImportProgress) -> Void)? = nil
    ) async throws -> Int {
        guard let urlOfData = url,
              let stringFromData = try? String(contentsOf: urlOfData, encoding: .utf8) else { return 0 }
        let records = Self.validRecords(from: stringFromData)
        guard !records.isEmpty else { return 0 }

        let fileNameWithoutExtension = urlOfData.deletingPathExtension().lastPathComponent
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = ImportFileArchive.dateFormat

        let dateInFileName = dateFormatter.date(from: fileNameWithoutExtension)
        if dateInFileName == nil {
            ImportFileArchive.save(stringFromData)
        }
        return try await importRecords(
            records,
            to: dateInFileName ?? importToDate,
            for: playType,
            from: version,
            onProgress: onProgress
        )
    }

    func importCSV(
        csv csvString: String,
        to importToDate: Date,
        for importMode: IIDXImportMode,
        from version: IIDXVersion,
        isLampEligible: Bool = false,
        onProgress: (@Sendable (ImportProgress) -> Void)? = nil
    ) async throws -> Int {
        if let playType = importMode.playType {
            let records = Self.validRecords(from: csvString)
            guard !records.isEmpty else { return 0 }
            ImportFileArchive.save(csvString)
            return try await importRecords(
                records,
                to: importToDate,
                for: playType,
                from: version,
                isLampEligible: isLampEligible,
                onProgress: onProgress
            )
        } else {
            let entries = Self.validTowerEntries(from: csvString)
            guard !entries.isEmpty else { return 0 }
            ImportFileArchive.save(csvString, suffix: "-Tower")
            return try importTowerEntries(entries)
        }
    }

    func importRecords(
        _ songRecords: [IIDXSongRecord],
        to importToDate: Date,
        for playType: IIDXPlayType,
        from version: IIDXVersion,
        isLampEligible: Bool = false,
        onProgress: (@Sendable (ImportProgress) -> Void)? = nil
    ) async throws -> Int {
        guard !songRecords.isEmpty else { return 0 }
        let database = try IIDXPlayDataDatabase.current.getWriteConnection()
        let chartLookup = IIDXChartLookup.forCurrentDatabase()
        let committed = try Self.commitRecords(
            songRecords,
            to: importToDate,
            for: playType,
            from: version,
            isLampEligible: isLampEligible,
            in: database,
            chartLookup: chartLookup
        )
        onProgress?(.init(nil, nil, committed, committed))
        await IIDXSessionCaptureProcessor.shared.invalidateSongCandidates()
        return committed
    }

    static func commitRecords(
        _ songRecords: [IIDXSongRecord],
        to importToDate: Date,
        for playType: IIDXPlayType,
        from version: IIDXVersion,
        isLampEligible: Bool = false,
        in database: Connection,
        chartLookup: IIDXChartLookup? = nil
    ) throws -> Int {
        guard !songRecords.isEmpty else { return 0 }
        let col = IIDXPlayDataDatabase.self

        try database.transaction {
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
        return songRecords.count
    }

    // MARK: Other Import Stuff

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
            col.srBeginnerLevel <- record.beginnerScore.level.code(),
            col.srBeginnerDifficulty <- record.beginnerScore.difficulty,
            col.srBeginnerScore <- record.beginnerScore.score,
            col.srBeginnerPerfectGreatCount <- record.beginnerScore.perfectGreatCount,
            col.srBeginnerGreatCount <- record.beginnerScore.greatCount,
            col.srBeginnerMissCount <- record.beginnerScore.missCount,
            col.srBeginnerClearType <- record.beginnerScore.clearType,
            col.srBeginnerDJLevel <- record.beginnerScore.djLevel,
            col.srNormalLevel <- record.normalScore.level.code(),
            col.srNormalDifficulty <- record.normalScore.difficulty,
            col.srNormalScore <- record.normalScore.score,
            col.srNormalPerfectGreatCount <- record.normalScore.perfectGreatCount,
            col.srNormalGreatCount <- record.normalScore.greatCount,
            col.srNormalMissCount <- record.normalScore.missCount,
            col.srNormalClearType <- record.normalScore.clearType,
            col.srNormalDJLevel <- record.normalScore.djLevel,
            col.srHyperLevel <- record.hyperScore.level.code(),
            col.srHyperDifficulty <- record.hyperScore.difficulty,
            col.srHyperScore <- record.hyperScore.score,
            col.srHyperPerfectGreatCount <- record.hyperScore.perfectGreatCount,
            col.srHyperGreatCount <- record.hyperScore.greatCount,
            col.srHyperMissCount <- record.hyperScore.missCount,
            col.srHyperClearType <- record.hyperScore.clearType,
            col.srHyperDJLevel <- record.hyperScore.djLevel,
            col.srAnotherLevel <- record.anotherScore.level.code(),
            col.srAnotherDifficulty <- record.anotherScore.difficulty,
            col.srAnotherScore <- record.anotherScore.score,
            col.srAnotherPerfectGreatCount <- record.anotherScore.perfectGreatCount,
            col.srAnotherGreatCount <- record.anotherScore.greatCount,
            col.srAnotherMissCount <- record.anotherScore.missCount,
            col.srAnotherClearType <- record.anotherScore.clearType,
            col.srAnotherDJLevel <- record.anotherScore.djLevel,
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

    static func insertSongToBEMANIWiki(database: Connection, song: IIDXSong) throws {
        let col = BEMANIWikiDatabase.self
        try database.run(col.songTable.insert(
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

    static func insertTowerEntry(database: Connection, entry: IIDXTowerEntry) throws {
        let col = IIDXPlayDataDatabase.self
        try database.run(col.towerEntryTable.insert(
            col.tePlayDate <- entry.playDate.timeIntervalSince1970,
            col.teKeyCount <- entry.keyCount,
            col.teScratchCount <- entry.scratchCount
        ))
    }

    // MARK: Tower Import

    func importTowerEntries(_ entriesByDate: [Double: IIDXTowerEntry]) throws -> Int {
        guard !entriesByDate.isEmpty else { return 0 }
        let database = try IIDXPlayDataDatabase.current.getWriteConnection()

        try database.transaction {
            try database.run(IIDXPlayDataDatabase.towerEntryTable
                .filter(entriesByDate.keys.contains(IIDXPlayDataDatabase.tePlayDate))
                .delete())
            for entry in entriesByDate.values {
                try Self.insertTowerEntry(database: database, entry: entry)
            }
        }
        return entriesByDate.count
    }

    // MARK: Delete Helpers

    func deleteAllSongs() async {
        guard let database = try? BEMANIWikiDatabase.shared.getWriteConnection() else { return }
        _ = try? database.run(BEMANIWikiDatabase.songTable.delete())
        await IIDXSessionCaptureProcessor.shared.invalidateSongCandidates()
    }

    @discardableResult
    func replaceAllSongs(_ songs: [IIDXSong]) -> Bool {
        guard !songs.isEmpty,
              let database = try? BEMANIWikiDatabase.shared.getWriteConnection() else { return false }
        do {
            try database.transaction {
                try database.run(BEMANIWikiDatabase.songTable.delete())
                for song in songs {
                    try Self.insertSongToBEMANIWiki(database: database, song: song)
                }
            }
            return true
        } catch {
            debugPrint("Failed to replace BEMANIWiki songs: \(error)")
            return false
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
