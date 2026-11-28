import CryptoKit
import Foundation
import SQLite

enum LampScoreCollector {

    static func currentBatches() -> [LampScoreBatch] {
        var batches: [LampScoreBatch] = []
        let arcadeGroups = importGroups(in: .shared)
        if let version = arcadeGroups.compactMap(\.iidxVersion).max(by: { $0.rawValue < $1.rawValue }) {
            let records = latestRecords(in: .shared, groups: arcadeGroups.filter { $0.iidxVersion == version })
            if !records.isEmpty {
                batches.append(LampScoreBatch(source: "arcade-\(version.rawValue)", records: records))
            }
        }
        let infinitasRecords = latestRecords(in: .infinitas, groups: importGroups(in: .infinitas))
        if !infinitasRecords.isEmpty {
            batches.append(LampScoreBatch(source: "infinitas", records: infinitasRecords))
        }
        return batches
    }

    static func fingerprint(of batches: [LampScoreBatch], contributorID: String) -> String {
        var hasher = SHA256()
        hasher.update(data: Data(contributorID.utf8))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        for batch in batches {
            hasher.update(data: Data(batch.source.utf8))
            if let data = try? encoder.encode(batch.records) { hasher.update(data: data) }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func importGroups(in database: IIDXPlayDataDatabase) -> [ImportGroup] {
        guard let connection = try? database.getReadConnection() else { return [] }
        let query = IIDXPlayDataDatabase.importGroupTable.order(IIDXPlayDataDatabase.igImportDate.desc)
        return (try? connection.prepare(query).map { IIDXReader.importGroup(from: $0) }) ?? []
    }

    private static func latestRecords(in database: IIDXPlayDataDatabase, groups: [ImportGroup]) -> [LampScoreRecord] {
        guard let connection = try? database.getReadConnection() else { return [] }
        var records: [LampScoreRecord] = []
        for playType in [IIDXPlayType.single, .double] {
            for group in groups {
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
