import SwiftUI

struct IIDXScoreSection: View {

    @EnvironmentObject var navigationManager: NavigationManager

    var songTitle: String
    var score: IIDXLevelScore
    var noteCount: Int?
    var playType: IIDXPlayType
    var attempts: [IIDXCapturedPlay] = []
    var chartRadarData: ChartRadarData?

    @State private var imported: [Date: IIDXLevelScore] = [:]

    private var scoreHistory: [Date: Int] {
        var history: [Date: Int] = [:]
        var previous = Date.distantPast
        for date in imported.keys.sorted() {
            guard let value = imported[date] else { continue }
            let captured = attempts.contains {
                $0.level == score.level && $0.difficulty == value.difficulty &&
                $0.captureDate > previous && $0.captureDate <= date && $0.exScore == value.score &&
                $0.perfectGreat == value.perfectGreatCount && $0.great == value.greatCount
            }
            if !captured { history[date] = value.score }
            previous = date
        }
        for play in attempts where play.level == score.level {
            history[play.captureDate] = play.exScore
        }
        return history
    }

    @State private var communitySnapshot: LampChartSnapshot?
    @State private var communitySource: String = LampServer.currentSource

    private let fetcher = IIDXReader()

    var body: some View {
        scoreSection()
            .task {
                if score.djLevelEnum() != .none {
                    imported = await fetcher.chartHistory(title: songTitle, playType: playType, level: score.level)
                }
            }
            .loadLampSnapshot(
                songTitle: songTitle, level: score.level, difficulty: score.difficulty,
                playType: playType, noteCount: noteCount,
                snapshot: $communitySnapshot, source: $communitySource
            )
        if let communitySnapshot {
            LampCommunitySections(songTitle: songTitle, level: score.level, difficulty: score.difficulty,
                                  playType: playType, clearType: score.clearType, score: score.score,
                                  snapshot: communitySnapshot, source: communitySource)
        }
        IIDXChartInfoSections(
            songTitle: songTitle,
            level: score.level,
            playType: playType,
            chartRadarData: chartRadarData,
            scoreHistory: score.djLevelEnum() != .none
                ? IIDXScoreHistoryData(history: scoreHistory, yDomain: historyYDomain,
                                       thresholds: historyThresholds)
                : nil
        ) { legacyURL, chartViewerURL in
            navigationManager.push(ScoresPath.textageViewer(legacyURL: legacyURL,
                                                            chartViewerURL: chartViewerURL))
        }
    }

    @ViewBuilder
    func scoreSection() -> some View {
        Section {
            if score.djLevelEnum() != .none {
                IIDXCompactResultSummary(
                    djLevel: score.djLevel, clearType: score.clearType, score: score.score,
                    scoreRate: noteCount.map { Float(score.score) / Float($0 * 2) }
                )
                IIDXCompactJudgments(entries: score.perfectGreatCount + score.greatCount > 0 ? [
                    (.perfectGreat, score.perfectGreatCount),
                    (.great, score.greatCount),
                    (.miss, score.missCount)
                ] : [
                    (.miss, score.missCount)
                ])
            } else {
                Text("Scores.Viewer.NoDataForCurrentVersion")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if score.clearType != "NO PLAY" {
                    IIDXClearTypeDetailRow("CLEAR TYPE", value: score.clearType)
                }
            }
        }
        .clearSection()
    }

    private var historyYDomain: ClosedRange<Double> {
        if let noteCount, noteCount > 0 {
            let maxScore = Double(noteCount * 2)
            let minimum = Double(scoreHistory.values.min() ?? 0)
            let lowerBand = min(max(floor(minimum * 9.0 / maxScore) - 1.0, 0.0), 7.0)
            let upperBound = max(maxScore, Double(scoreHistory.values.max() ?? 0))
            return (maxScore * lowerBand / 9.0)...upperBound
        }
        let maxScore = max(scoreHistory.values.max() ?? 1, 1)
        return ScoreHistoryChart.zoomedDomain(for: scoreHistory, step: max(maxScore / 9, 1), upperBound: maxScore)
    }

    private var historyThresholds: [ScoreHistoryThreshold] {
        guard let noteCount, noteCount > 0 else { return [] }
        let maxScore = Double(noteCount * 2)
        return [
            ScoreHistoryThreshold(label: "AAA", value: maxScore * 8.0 / 9.0, color: .orange, opacity: 0.7),
            ScoreHistoryThreshold(label: "AA", value: maxScore * 7.0 / 9.0, color: .gray, opacity: 0.55),
            ScoreHistoryThreshold(label: "A", value: maxScore * 6.0 / 9.0, color: .teal, opacity: 0.4)
        ]
    }
}
