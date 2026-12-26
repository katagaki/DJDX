import Foundation
import SQLite

actor SDVXImporter {

    typealias DB = SDVXPlayDataDatabase

    static func validRecords(from csvString: String) -> [SDVXSongRecord] {
        ImportValidation.validSDVXRecords(from: csvString)
    }

    func importSampleCSV(
        to importToDate: Date,
        version: SDVXVersion,
        onProgress: (@Sendable (ImportProgress) -> Void)? = nil
    ) async throws -> Int {
        guard let url = Bundle.main.url(forResource: "SampleDataSDVX", withExtension: "csv"),
              let csvString = try? String(contentsOf: url, encoding: .utf8) else {
            debugPrint("[SDVXImport] sample data CSV not found in bundle")
            return 0
        }
        let records = Self.validRecords(from: csvString)
        return try await importRecords(records, to: importToDate, version: version, onProgress: onProgress)
    }

    func importCSV(
        csv csvString: String,
        to importToDate: Date,
        version: SDVXVersion,
        onProgress: (@Sendable (ImportProgress) -> Void)? = nil
    ) async throws -> Int {
        let sanitized = csvString.hasPrefix("\u{FEFF}") ? String(csvString.dropFirst()) : csvString
        let records = Self.validRecords(from: sanitized)
        guard !records.isEmpty else {
            debugPrint("[SDVXImport] payload is not valid SDVX CSV; aborting import")
            return 0
        }
        ImportFileArchive.save(sanitized, suffix: "-SDVX")
        return try await importRecords(records, to: importToDate, version: version, onProgress: onProgress)
    }

    func importRecords(
        _ records: [SDVXSongRecord],
        to importToDate: Date,
        version: SDVXVersion,
        onProgress: (@Sendable (ImportProgress) -> Void)? = nil
    ) async throws -> Int {
        guard !records.isEmpty else { return 0 }
        let database = try DB.shared.getWriteConnection()
        let committed = try Self.commitRecords(records, to: importToDate, version: version, in: database)
        onProgress?(.init(nil, nil, committed, committed))
        await SDVXSessionCaptureProcessor.shared.invalidateSongCandidates()
        debugPrint("[SDVXImport] inserted:", committed)
        return committed
    }

    static func commitRecords(
        _ records: [SDVXSongRecord],
        to importToDate: Date,
        version: SDVXVersion,
        in database: Connection
    ) throws -> Int {
        guard !records.isEmpty else { return 0 }
        try database.transaction {
            let importGroupID = try Self.prepareImportGroup(
                database: database,
                importToDate: importToDate,
                version: version
            )
            for record in records {
                try Self.insertSongRecord(database: database, record: record, importGroupID: importGroupID)
            }
        }
        return records.count
    }

    static func prepareImportGroup(
        database: Connection,
        importToDate: Date,
        version: SDVXVersion
    ) throws -> String {
        if let existingID = try existingImportGroupID(
            database: database, importToDate: importToDate, version: version
        ) {
            let deleteQuery = DB.songRecordTable.filter(DB.srImportGroupID == existingID)
            try database.run(deleteQuery.delete())
            return existingID
        }

        let newID = UUID().uuidString
        try database.run(DB.importGroupTable.insert(
            DB.igID <- newID,
            DB.igImportDate <- importToDate.timeIntervalSince1970,
            DB.igVersion <- version.rawValue
        ))
        return newID
    }

    func hasScores(on date: Date, version: SDVXVersion) -> Bool {
        guard let database = try? DB.shared.getReadConnection(),
              let groupID = try? Self.existingImportGroupID(
                database: database, importToDate: date, version: version
              ) else { return false }
        let query = DB.songRecordTable.filter(DB.srImportGroupID == groupID)
        return ((try? database.scalar(query.count)) ?? 0) > 0
    }

    private static func existingImportGroupID(
        database: Connection,
        importToDate: Date,
        version: SDVXVersion
    ) throws -> String? {
        let startOfDay = Calendar.current.startOfDay(for: importToDate)
        let startOfNextDay = Calendar.current.date(byAdding: .day, value: 1, to: startOfDay)!

        let query = DB.importGroupTable
            .filter(DB.igImportDate >= startOfDay.timeIntervalSince1970
                    && DB.igImportDate < startOfNextDay.timeIntervalSince1970
                    && DB.igVersion == version.rawValue)
            .limit(1)

        return try database.pluck(query)?[DB.igID]
    }

    static func insertSongRecord(database: Connection, record: SDVXSongRecord, importGroupID: String) throws {
        try database.run(DB.songRecordTable.insert(
            DB.srImportGroupID <- importGroupID,
            DB.srTitle <- record.title,
            DB.srDifficulty <- record.difficulty,
            DB.srLevel <- record.level,
            DB.srClearType <- record.clearType,
            DB.srGrade <- record.grade,
            DB.srHighScore <- record.highScore,
            DB.srEXScore <- record.exScore,
            DB.srPlayCount <- record.playCount,
            DB.srClearCount <- record.clearCount,
            DB.srUltimateChainCount <- record.ultimateChainCount,
            DB.srPerfectCount <- record.perfectCount
        ))
    }

    func deleteAllScoreData() async {
        guard let database = try? DB.shared.getWriteConnection() else { return }
        _ = try? database.run(DB.songRecordTable.delete())
        _ = try? database.run(DB.importGroupTable.delete())
        await SDVXSessionCaptureProcessor.shared.invalidateSongCandidates()
    }

    func deleteImportGroup(id: String) async {
        guard let database = try? DB.shared.getWriteConnection() else { return }
        _ = try? database.run(DB.songRecordTable.filter(DB.srImportGroupID == id).delete())
        _ = try? database.run(DB.importGroupTable.filter(DB.igID == id).delete())
        await SDVXSessionCaptureProcessor.shared.invalidateSongCandidates()
    }
}
