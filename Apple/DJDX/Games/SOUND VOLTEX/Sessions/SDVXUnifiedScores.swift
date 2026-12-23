import Foundation

struct SDVXUnifiedScores: Sendable {
    var records: [SDVXSongRecord]
    var provisional: [String: Int] = [:]

    static func key(for record: SDVXSongRecord) -> String {
        "\(SongTitleMatcher.key(for: record.title))|\(record.difficulty)"
    }

    private static func slotKey(for record: SDVXSongRecord) -> String {
        "\(SongTitleMatcher.key(for: record.title))|\(record.difficultyEnum.sdvxInSlot)"
    }

    static func merge(imports: [SDVXSongRecord], plays: [SDVXCapturedPlay]) -> Self {
        var result = Self(records: imports)
        guard !plays.isEmpty else { return result }
        var indices = Dictionary(imports.indices.map { (key(for: imports[$0]), $0) }) { first, _ in first }
        let unplayed = imports.indices.filter { imports[$0].highScore == 0 && imports[$0].clearTypeEnum == .noPlay }
        var unplayedIndices = Dictionary(unplayed.map { (slotKey(for: imports[$0]), $0) }) { first, _ in first }
        for play in plays where play.isReviewed && play.score > 0 && play.difficulty != .unknown {
            guard let title = play.songTitle, !SongTitleMatcher.key(for: title).isEmpty else { continue }
            let captured = play.asSongRecord()
            let key = key(for: captured)
            guard let index = indices[key] else {
                result.provisional[key] = 0
                if let index = unplayedIndices.removeValue(forKey: slotKey(for: captured)) {
                    indices[key] = index
                    result.records[index] = captured
                } else {
                    indices[key] = result.records.count
                    result.records.append(captured)
                }
                continue
            }
            let old = result.records[index]
            let best = copy(old)
            if captured.highScore > old.highScore {
                best.highScore = captured.highScore
                best.grade = captured.grade
            }
            best.exScore = max(old.exScore, captured.exScore)
            if rank(captured.clearTypeEnum) > rank(old.clearTypeEnum) {
                best.clearType = captured.clearType
            }
            guard best != old || best.exScore != old.exScore else { continue }
            if result.provisional[key] == nil { result.provisional[key] = old.highScore }
            result.records[index] = best
        }
        return result
    }

    private static func rank(_ clearType: SDVXClearType) -> Int {
        SDVXClearType.sorted.firstIndex(of: clearType).map { SDVXClearType.sorted.count - $0 } ?? 0
    }

    private static func copy(_ source: SDVXSongRecord) -> SDVXSongRecord {
        let record = SDVXSongRecord()
        record.title = source.title
        record.difficulty = source.difficulty
        record.level = source.level
        record.clearType = source.clearType
        record.grade = source.grade
        record.highScore = source.highScore
        record.exScore = source.exScore
        record.playCount = source.playCount
        record.clearCount = source.clearCount
        record.ultimateChainCount = source.ultimateChainCount
        record.perfectCount = source.perfectCount
        return record
    }
}
