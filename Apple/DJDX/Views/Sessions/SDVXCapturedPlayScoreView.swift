import SwiftUI

struct SDVXCapturedPlayScoreView: View {
    var store: IIDXSessionStore
    var play: SDVXCapturedPlay
    var history: [SDVXCapturedPlay] = []

    private var record: SDVXSongRecord { play.asSongRecord() }

    private var scoreHistory: [Date: Int] {
        Dictionary((history + [play]).map { ($0.captureDate, $0.score) }) { first, _ in first }
    }

    var body: some View {
        List {
            Section {
                header
            }
            .sectionStyle()
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            Section {
                scoreContent
            }
            .clearSection()

            if !history.isEmpty {
                TitledSection("Sessions.Score.History", isClear: true) {
                    ScoreHistoryChart(
                        history: scoreHistory,
                        yDomain: ScoreHistoryChart.zoomedDomain(for: scoreHistory, step: 100_000,
                                                                upperBound: 10_000_000),
                        thresholds: SDVXScoreViewer.historyThresholds
                    )
                    .listRowInsets(.init(top: 18.0, leading: 20.0, bottom: 18.0, trailing: 20.0))
                    ForEach(history) { pastPlay in
                        NavigationLink {
                            SDVXCapturedPlayScoreView(store: store, play: pastPlay)
                        } label: {
                            SDVXAttemptRow(play: pastPlay)
                        }
                        .listRowInsets(EdgeInsets(top: 0.0, leading: 0.0, bottom: 0.0, trailing: 16.0))
                    }
                }
            }
        }
        .listStyle(.plain)
        .listSectionSpacing(0.0)
        .environment(\.defaultMinListRowHeight, 0.0)
        .scrollContentBackground(.hidden)
        .background {
            AppBackgroundGradient()
        }
        .navigationTitle("Sessions.Detail.Title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SDVXCapturedPlayDetailView(store: store, play: play)
                } label: {
                    Text("Shared.Edit")
                }
            }
        }
        .toolbar(.hidden, for: .bottomBar)
    }

    private var header: some View {
        VStack(alignment: .center, spacing: 8.0) {
            Text(verbatim: record.title)
                .font(.title)
                .fontWeight(.heavy)
                .fontWidth(.compressed)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity)
            if play.difficulty != .unknown {
                LevelBadge(name: play.difficulty.rawValue, level: play.level,
                           tint: play.difficulty.color, layout: .horizontal)
            }
            Divider()
            Text(play.captureDate, format: .dateTime.year().month().day().hour().minute())
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 8.0)
        .padding(.horizontal, 20.0)
    }

    @ViewBuilder
    private var scoreContent: some View {
        HStack(spacing: 16.0) {
            if play.grade != .none {
                Text(verbatim: play.grade.rawValue)
                    .font(.playline(.title))
                    .sdvxGradeText(outlineWidth: 0.6)
            }
            Spacer()
            Text(play.score, format: .number)
                .font(.scoreline(.title))
                .fontWidth(.standard)
                .sdvxScoreText(outlineWidth: 0.6)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        SDVXDetailRow("CLEAR TYPE", value: play.clearType.abbreviation, style: play.clearType.color)
        HStack(spacing: 0.0) {
            SDVXNoteTypeDetailRow("S-CRITICAL", value: play.sCritical, style: SDVXJudgment.sCritical.color)
            SDVXNoteTypeDetailRow("CRITICAL", value: play.critical, style: SDVXJudgment.critical.color)
            SDVXNoteTypeDetailRow("NEAR", value: play.near, style: SDVXJudgment.near.color)
            SDVXNoteTypeDetailRow("ERROR", value: play.error, style: SDVXJudgment.error.color)
        }
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0.0 }
        SDVXDetailRow("MAX CHAIN", value: play.maxChain, style: Color.primary)
        if play.exScore > 0 {
            SDVXDetailRow("EX SCORE", value: play.exScore, style: Color.primary)
        }
        if let low = play.minHeartRate, let high = play.maxHeartRate {
            HStack {
                Text(verbatim: "HEARTRATE")
                    .font(.playline(.caption))
                Spacer()
                IIDXHeartRateText(low: low, high: high)
            }
        }
    }
}
