import Foundation
import SQLite

actor PolarisChordImporter {

    typealias DB = PolarisChordPlayDataDatabase

    static func validRecords(from jsonRows: [[String: Any]]) -> [PolarisChordSongRecord] {
        ImportValidation.validPolarisChordRecords(from: jsonRows)
    }

    func importJSON(
        json jsonString: String,
        to importToDate: Date,
        version: PolarisChordVersion,
        onProgress: (@Sendable (ImportProgress) -> Void)? = nil
    ) throws -> Int {
        guard let data = jsonString.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data),
              let rows = parsed as? [[String: Any]] else {
            debugPrint("[PolarisChordImport] payload is not a JSON array; aborting import")
            return 0
        }
        let records = Self.validRecords(from: rows)
        guard !records.isEmpty else {
            debugPrint("[PolarisChordImport] payload has no valid records; aborting import")
            return 0
        }
        ImportFileArchive.save(jsonString, suffix: "-PolarisChord", type: .json)
        debugPrint("[PolarisChordImport] parsed rows:", records.count)
        return try importRecords(records, to: importToDate, version: version, onProgress: onProgress)
    }

    func importRecords(
        _ records: [PolarisChordSongRecord],
        to importToDate: Date,
        version: PolarisChordVersion,
        onProgress: (@Sendable (ImportProgress) -> Void)? = nil
    ) throws -> Int {
        guard !records.isEmpty else { return 0 }
        let database = try DB.shared.getWriteConnection()
        let committed = try Self.commitRecords(records, to: importToDate, version: version, in: database)
        onProgress?(.init(nil, nil, committed, committed))
        debugPrint("[PolarisChordImport] inserted:", committed)
        return committed
    }

    static func commitRecords(
        _ records: [PolarisChordSongRecord],
        to importToDate: Date,
        version: PolarisChordVersion,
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
        version: PolarisChordVersion
    ) throws -> String {
        let startOfDay = Calendar.current.startOfDay(for: importToDate)
        let startOfNextDay = Calendar.current.date(byAdding: .day, value: 1, to: startOfDay)!

        let query = DB.importGroupTable
            .filter(DB.igImportDate >= startOfDay.timeIntervalSince1970
                    && DB.igImportDate < startOfNextDay.timeIntervalSince1970
                    && DB.igVersion == version.rawValue)
            .limit(1)

        if let row = try database.pluck(query) {
            let existingID = row[DB.igID]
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

    static func insertSongRecord(
        database: Connection,
        record: PolarisChordSongRecord,
        importGroupID: String
    ) throws {
        try database.run(DB.songRecordTable.insert(
            DB.srImportGroupID <- importGroupID,
            DB.srTitle <- record.title,
            DB.srMusicID <- record.musicID,
            DB.srCategory <- record.category,
            DB.srDifficulty <- record.difficulty,
            DB.srLevel <- record.level,
            DB.srAchievementRate <- record.achievementRate,
            DB.srScore <- record.score,
            DB.srClearType <- record.clearType,
            DB.srGrade <- record.grade
        ))
    }

    func deleteAllScoreData() {
        guard let database = try? DB.shared.getWriteConnection() else { return }
        _ = try? database.run(DB.songRecordTable.delete())
        _ = try? database.run(DB.importGroupTable.delete())
    }

    func deleteImportGroup(id: String) {
        guard let database = try? DB.shared.getWriteConnection() else { return }
        _ = try? database.run(DB.songRecordTable.filter(DB.srImportGroupID == id).delete())
        _ = try? database.run(DB.importGroupTable.filter(DB.igID == id).delete())
    }
}
