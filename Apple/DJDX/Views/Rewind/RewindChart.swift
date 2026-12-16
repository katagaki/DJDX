import SwiftUI

enum RewindChartSource: @unchecked Sendable {
    case iidx(IIDXSongRecord, IIDXLevel, IIDXVersion)
    case sdvx(SDVXSongRecord)
    case ddr(DDRSongRecord)
    case polarisChord(PolarisChordSongRecord)
    case gitadora(GITADORASongRecord)
}

struct RewindChart: @unchecked Sendable {
    let key: String
    let songKey: String
    let levelValue: Double
    let lamp: String
    let lampRank: Int
    let isCleared: Bool
    let grade: String
    let gradeRank: Int
    let score: Int
    let songPlayCount: Int
    let source: RewindChartSource

    var title: String {
        switch source {
        case .iidx(let record, _, _): record.title
        case .sdvx(let record): record.title
        case .ddr(let record): record.title
        case .polarisChord(let record): record.title
        case .gitadora(let record): record.title
        }
    }

    func entry(scoreDelta: Int? = nil) -> ShareCardEntry {
        var entry: ShareCardEntry
        switch source {
        case .iidx(let record, let level, let version):
            entry = ShareCardEntry(iidxSongRecord: record, level: level,
                                   score: record.score(for: level) ?? IIDXLevelScore(),
                                   scoreRate: nil, iidxVersion: version)
        case .sdvx(let record):
            entry = ShareCardEntry(sdvxSongRecord: record)
        case .ddr(let record):
            entry = ShareCardEntry(ddrSongRecord: record)
        case .polarisChord(let record):
            entry = ShareCardEntry(polarisChordSongRecord: record)
        case .gitadora(let record):
            entry = ShareCardEntry(gitadoraSongRecord: record)
        }
        if let scoreDelta, scoreDelta > 0 {
            entry.metrics.append(ShareCardMetric("+\(scoreDelta)", style: Color.orange, typeface: .score))
        }
        return entry
    }
}

extension RewindChart {

    static func charts(from records: [IIDXSongRecord], version: IIDXVersion) -> [RewindChart] {
        let levels: [IIDXLevel] = [.beginner, .normal, .hyper, .another, .leggendaria]
        let djLevels = IIDXDJLevel.sortedStrings
        let lamps = IIDXClearType.ascending.map(\.rawValue)
        let clearedFrom = lamps.firstIndex(of: IIDXClearType.assistClear.rawValue) ?? 2
        var charts: [RewindChart] = []
        charts.reserveCapacity(records.count * 4)
        for record in records {
            let songKey = AnalyticsModel.matchKey(for: record) + "\u{1}" + record.playType.rawValue
            for level in levels {
                guard let score = record.score(for: level), score.difficulty > 0 else { continue }
                let lampRank = lamps.firstIndex(of: score.clearType) ?? 0
                charts.append(RewindChart(
                    key: songKey + "\u{1}" + level.rawValue,
                    songKey: songKey,
                    levelValue: Double(score.difficulty),
                    lamp: score.clearType,
                    lampRank: lampRank,
                    isCleared: lampRank >= clearedFrom,
                    grade: score.djLevel,
                    gradeRank: djLevels.firstIndex(of: score.djLevel).map { $0 + 1 } ?? 0,
                    score: score.score,
                    songPlayCount: record.playCount,
                    source: .iidx(record, level, version)
                ))
            }
        }
        return charts
    }

    static func charts(from records: [SDVXSongRecord]) -> [RewindChart] {
        let lamps = SDVXClearType.sorted.map(\.rawValue)
        let grades = SDVXGrade.sortedStrings
        return records.map { record in
            let key = record.titleCompact() + "\u{1}" + record.difficulty
            let lampRank = lamps.firstIndex(of: record.clearType).map { lamps.count - 1 - $0 } ?? 0
            return RewindChart(
                key: key,
                songKey: key,
                levelValue: Double(record.level) ?? 0.0,
                lamp: record.clearType,
                lampRank: lampRank,
                isCleared: lampRank >= 2,
                grade: record.grade,
                gradeRank: grades.firstIndex(of: record.grade).map { grades.count - $0 } ?? 0,
                score: record.highScore,
                songPlayCount: record.playCount,
                source: .sdvx(record)
            )
        }
    }

    static func charts(from records: [DDRSongRecord], style: DDRPlayStyle) -> [RewindChart] {
        let lamps = DDRSongRecord.clearLampOrder
        let ranks = DDRSongRecord.rankOrder
        return records.filter { $0.styleEnum == style }.map { record in
            let key = record.songIndex + "\u{1}" + record.titleCompact() + "\u{1}"
                + record.style + "\u{1}" + record.difficulty
            let lampRank = lamps.firstIndex(of: record.clearKind).map { lamps.count - $0 } ?? 0
            return RewindChart(
                key: key,
                songKey: key,
                levelValue: Double(record.level),
                lamp: record.clearKind,
                lampRank: lampRank,
                isCleared: lampRank >= 2,
                grade: record.rank,
                gradeRank: ranks.firstIndex(of: record.rank).map { ranks.count - $0 } ?? 0,
                score: record.score,
                songPlayCount: 0,
                source: .ddr(record)
            )
        }
    }

    static func charts(from records: [PolarisChordSongRecord]) -> [RewindChart] {
        let lamps = PolarisChordClearType.sorted.map(\.rawValue)
        let grades = PolarisChordGrade.sortedStrings
        return records.map { record in
            let key = record.titleCompact() + "\u{1}" + record.difficulty
            let lampRank = lamps.firstIndex(of: record.clearType).map { lamps.count - 1 - $0 } ?? 0
            let baseLevel = Double(record.level.replacingOccurrences(of: "+", with: "")) ?? 0.0
            return RewindChart(
                key: key,
                songKey: key,
                levelValue: record.level.contains("+") ? baseLevel + 0.5 : baseLevel,
                lamp: record.clearType,
                lampRank: lampRank,
                isCleared: lampRank >= 2,
                grade: record.grade,
                gradeRank: grades.firstIndex(of: record.grade).map { grades.count - $0 } ?? 0,
                score: record.score,
                songPlayCount: 0,
                source: .polarisChord(record)
            )
        }
    }

    static func charts(from records: [GITADORASongRecord]) -> [RewindChart] {
        let lamps = GITADORAClearType.sorted.map(\.rawValue)
        let ranks = GITADORARank.sortedStrings
        return records.map { record in
            let key = record.titleCompact() + "\u{1}" + record.instrument + "\u{1}" + record.difficulty
            let lampRank = lamps.firstIndex(of: record.clearType).map { lamps.count - 1 - $0 } ?? 0
            return RewindChart(
                key: key,
                songKey: key,
                levelValue: record.levelValue,
                lamp: record.clearType,
                lampRank: lampRank,
                isCleared: lampRank >= 2,
                grade: record.rank,
                gradeRank: ranks.firstIndex(of: record.rank).map { ranks.count - $0 } ?? 0,
                score: record.score,
                songPlayCount: 0,
                source: .gitadora(record)
            )
        }
    }
}
