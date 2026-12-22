import Foundation

struct IIDXUnifiedScores: Sendable {
    var records: [IIDXSongRecord]
    var provisional: [String: [IIDXLevel: Int]] = [:]

    static func merge(
        imports: [IIDXSongRecord], plays: [IIDXCapturedPlay], metadata: [String: IIDXSongMetadata]
    ) -> Self {
        var result = Self(records: imports)
        guard !plays.isEmpty else { return result }
        let lamps = IIDXClearType.ascending.map(\.rawValue)
        var indices = Dictionary(grouping: imports.indices) { imports[$0].titleCompact() }
        var copied = Set<Int>()
        for play in plays {
            guard play.isReviewed, let key = play.songTitle?.compact, !key.isEmpty,
                  play.difficulty > 0, play.exScore > 0,
                  let path = scorePath(play.level) else { continue }
            let matches = indices[key, default: []].filter { result.records[$0].playType == play.playType }
            guard matches.count <= 1 else { continue }
            let index: Int
            if let existing = matches.first {
                index = existing
                if copied.insert(index).inserted {
                    result.records[index] = copy(result.records[index])
                }
            } else {
                index = result.records.count
                indices[key, default: []].append(index)
                let record = play.asSongRecord(metadata: metadata)
                record[keyPath: path] = IIDXLevelScore()
                result.records.append(record)
                copied.insert(index)
            }
            let record = result.records[index]
            let old = record[keyPath: path]
            guard old.difficulty == 0 || old.difficulty == play.difficulty else { continue }
            var best = old.score < play.exScore ? play.levelScore() : old
            let oldRank = lamps.firstIndex(of: old.clearType) ?? -1
            let newRank = lamps.firstIndex(of: play.clearType) ?? -1
            best.clearType = newRank > oldRank ? play.clearType : old.clearType
            best.missCount = [knownMissCount(old), knownMissCount(play.levelScore())].compactMap { $0 }.min() ?? 0
            if best != old || best.missCount != old.missCount {
                if result.provisional[key]?[play.level] == nil {
                    result.provisional[key, default: [:]][play.level] = old.score
                }
                record[keyPath: path] = best
            }
            record.lastPlayDate = max(record.lastPlayDate, play.captureDate)
        }
        return result
    }

    static func improvedChartCount(baseline: [IIDXSongRecord], plays: [IIDXCapturedPlay]) -> Int {
        let lamps = IIDXClearType.ascending.map(\.rawValue)
        let paths = [IIDXLevel.beginner, .normal, .hyper, .another, .leggendaria].compactMap(scorePath)
        let records = merge(imports: baseline, plays: plays, metadata: [:]).records
        return records.indices.reduce(0) { count, index in
            count + paths.count { path in
                let new = records[index][keyPath: path]
                let old = index < baseline.count ? baseline[index][keyPath: path] : IIDXLevelScore()
                return new.score > old.score
                    || (lamps.firstIndex(of: new.clearType) ?? -1) > (lamps.firstIndex(of: old.clearType) ?? -1)
            }
        }
    }

    private static func knownMissCount(_ score: IIDXLevelScore) -> Int? {
        score.missCount > 0 || score.clearType == IIDXClearType.fullComboClear.rawValue ? score.missCount : nil
    }

    private static func scorePath(_ level: IIDXLevel) -> ReferenceWritableKeyPath<IIDXSongRecord, IIDXLevelScore>? {
        switch level {
        case .beginner: \.beginnerScore
        case .normal: \.normalScore
        case .hyper: \.hyperScore
        case .another: \.anotherScore
        case .leggendaria: \.leggendariaScore
        default: nil
        }
    }

    private static func copy(_ source: IIDXSongRecord) -> IIDXSongRecord {
        let record = IIDXSongRecord()
        record.title = source.title
        record.artist = source.artist
        record.version = source.version
        record.genre = source.genre
        record.playType = source.playType
        record.playCount = source.playCount
        record.lastPlayDate = source.lastPlayDate
        record.beginnerScore = source.beginnerScore
        record.normalScore = source.normalScore
        record.hyperScore = source.hyperScore
        record.anotherScore = source.anotherScore
        record.leggendariaScore = source.leggendariaScore
        return record
    }
}
