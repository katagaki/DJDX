import Foundation
import SQLite

actor DDRImporter {

    typealias DB = DDRPlayDataDatabase

    func importJSON(
        json jsonString: String,
        to importToDate: Date,
        version: DDRVersion,
        onProgress: (@Sendable (ImportProgress) -> Void)? = nil
    ) throws -> Int {
        guard let data = jsonString.data(using: .utf8),
              let rows = try? JSONDecoder().decode([DDRScrapedRow].self, from: data) else {
            debugPrint("[DDRImport] payload is not DDR JSON; aborting import")
            return 0
        }
        return try importRows(rows, to: importToDate, version: version, onProgress: onProgress)
    }

    static func validRecords(from rows: [DDRScrapedRow]) -> [DDRSongRecord] {
        ImportValidation.validDDRRecords(from: rows)
    }

    func importRows(
        _ rows: [DDRScrapedRow],
        to importToDate: Date,
        version: DDRVersion,
        onProgress: (@Sendable (ImportProgress) -> Void)? = nil
    ) throws -> Int {
        let records = Self.validRecords(from: rows)
        guard !records.isEmpty else { return 0 }
        let database = try DB.shared.getWriteConnection()
        let committed = try Self.commitRecords(records, to: importToDate, version: version, in: database)
        onProgress?(.init(nil, nil, committed, committed))
        debugPrint("[DDRImport] inserted:", committed, "skipped:", rows.count - committed)
        return committed
    }

    static func commitRecords(
        _ records: [DDRSongRecord],
        to importToDate: Date,
        version: DDRVersion,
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

    static func songRecord(from row: DDRScrapedRow) -> DDRSongRecord {
        let record = DDRSongRecord()
        record.songIndex = row.songIndex
        record.title = row.title
        record.jacketPath = row.jacket
        record.style = (DDRPlayStyle(rawValue: row.style) ?? .single).rawValue
        record.difficulty = (DDRDifficulty(rawValue: row.difficulty) ?? .unknown).rawValue
        record.score = parseScore(row.score)
        record.rank = strippedStem(row.rank, prefix: "rank_s_")
        record.clearKind = strippedStem(row.clearKind, prefix: "cl_")
        record.flareSkill = parseScore(row.flareSkill)
        record.flareRank = strippedStem(row.flareRank, prefix: "flare_")
        return record
    }

    static func strippedStem(_ stem: String, prefix: String) -> String {
        var token = stem
        if token.hasPrefix(prefix) {
            token.removeFirst(prefix.count)
        }
        if token == "none" || token == "nodisp" || token.isEmpty {
            return ""
        }
        return token
    }

    static func parseScore(_ text: String) -> Int {
        Int(text.filter(\.isNumber)) ?? 0
    }

    static func prepareImportGroup(
        database: Connection,
        importToDate: Date,
        version: DDRVersion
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

    static func insertSongRecord(database: Connection, record: DDRSongRecord, importGroupID: String) throws {
        try database.run(DB.songRecordTable.insert(
            DB.srImportGroupID <- importGroupID,
            DB.srSongIndex <- record.songIndex,
            DB.srTitle <- record.title,
            DB.srStyle <- record.style,
            DB.srDifficulty <- record.difficulty,
            DB.srLevel <- record.level,
            DB.srScore <- record.score,
            DB.srRank <- record.rank,
            DB.srClearKind <- record.clearKind,
            DB.srFlareSkill <- record.flareSkill,
            DB.srFlareRank <- record.flareRank,
            DB.srJacketPath <- record.jacketPath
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
