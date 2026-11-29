import Foundation
import SQLite

enum LampScoreCollector {

    static func currentBatches() -> [LampScoreBatch] {
        var batches: [LampScoreBatch] = []
        let arcadeGroups = importGroups(in: .shared)
        if let version = arcadeGroups.compactMap(\.iidxVersion).max(by: { $0.rawValue < $1.rawValue }) {
            let records = latestEligibleRecords(in: .shared, groups: arcadeGroups.filter { $0.iidxVersion == version })
            if !records.isEmpty {
                batches.append(LampScoreBatch(source: "arcade-\(version.rawValue)", records: records))
            }
        }
        let infinitasRecords = latestEligibleRecords(in: .infinitas, groups: importGroups(in: .infinitas))
        if !infinitasRecords.isEmpty {
            batches.append(LampScoreBatch(source: "infinitas", records: infinitasRecords))
        }
        return batches
    }

    static func pendingBatches(for contributorID: String) -> [LampScoreBatch] {
        LampUploadState.delta(from: currentBatches(), contributorID: contributorID)
    }

    private static func importGroups(in database: IIDXPlayDataDatabase) -> [ImportGroup] {
        guard let connection = try? database.getReadConnection() else { return [] }
        let query = IIDXPlayDataDatabase.importGroupTable.order(IIDXPlayDataDatabase.igImportDate.desc)
        return (try? connection.prepare(query).map { IIDXReader.importGroup(from: $0) }) ?? []
    }

    private static func eligibleKeys(in connection: Connection) -> Set<String> {
        let col = IIDXPlayDataDatabase.self
        guard let rows = try? connection.prepare(col.lampEligibleImportTable) else { return [] }
        return Set(rows.map { "\($0[col.leImportGroupID])\u{0}\($0[col.lePlayType])" })
    }

    private static func latestEligibleRecords(in database: IIDXPlayDataDatabase,
                                              groups: [ImportGroup]) -> [LampScoreRecord] {
        guard let connection = try? database.getReadConnection() else { return [] }
        let eligible = eligibleKeys(in: connection)
        guard !eligible.isEmpty else { return [] }
        var records: [LampScoreRecord] = []
        for playType in [IIDXPlayType.single, .double] {
            for group in groups where eligible.contains("\(group.id)\u{0}\(playType.rawValue)") {
                let query = IIDXPlayDataDatabase.songRecordTable
                    .filter(IIDXPlayDataDatabase.srImportGroupID == group.id
                            && IIDXPlayDataDatabase.srPlayType == playType.rawValue)
                    .order(IIDXPlayDataDatabase.srTitle.asc)
                let songRecords = (try? connection.prepare(query).map { IIDXReader.songRecord(from: $0) }) ?? []
                if !songRecords.isEmpty {
                    records += songRecords.flatMap { scoreRecords(from: $0) }
                    break
                }
            }
        }
        return records
    }

    private static func scoreRecords(from songRecord: IIDXSongRecord) -> [LampScoreRecord] {
        zip(IIDXLevel.sorted, songLevelCSVHeaders).compactMap { level, difficulty in
            guard let score = songRecord.score(for: level), score.difficulty != 0, score.score >= 0,
                  IIDXClearType.sortedStringsWithoutNoPlay.contains(score.clearType) else { return nil }
            return LampScoreRecord(
                title: songRecord.title,
                playType: songRecord.playType.displayName(),
                difficulty: difficulty,
                clearType: score.clearType,
                exScore: score.score,
                pgreat: score.perfectGreatCount >= 0 ? score.perfectGreatCount : nil,
                great: score.greatCount >= 0 ? score.greatCount : nil,
                missCount: score.missCount >= 0 ? score.missCount : nil
            )
        }
    }
}

enum LampUploadState {
    private struct Snapshot: Codable {
        var contributorID: String
        var sources: [String: [String: LampScoreRecord]]
    }

    private static let lock = NSLock()

    private static var fileURL: URL {
        URL.applicationSupportDirectory
            .appending(path: "Lamp", directoryHint: .isDirectory)
            .appending(path: "uploaded-state.json")
    }

    static func delta(from batches: [LampScoreBatch], contributorID: String) -> [LampScoreBatch] {
        lock.withLock {
            let state = loadLocked()
            let sources = state?.contributorID == contributorID ? (state?.sources ?? [:]) : [:]
            return batches.compactMap { batch in
                let uploaded = sources[batch.source] ?? [:]
                let changed = batch.records.filter { uploaded[$0.chartKey] != $0 }
                return changed.isEmpty ? nil : LampScoreBatch(source: batch.source, records: changed)
            }
        }
    }

    static func recordUploaded(source: String, records: [LampScoreRecord], contributorID: String) {
        lock.withLock {
            var state = loadLocked()
            if state?.contributorID != contributorID {
                state = Snapshot(contributorID: contributorID, sources: [:])
            }
            var sourceMap = state?.sources[source] ?? [:]
            for record in records {
                sourceMap[record.chartKey] = record
            }
            state?.sources[source] = sourceMap
            if let state {
                saveLocked(state)
            }
        }
    }

    static func clear() {
        lock.withLock {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    private static func loadLocked() -> Snapshot? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    private static func saveLocked(_ state: Snapshot) {
        let url = fileURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
