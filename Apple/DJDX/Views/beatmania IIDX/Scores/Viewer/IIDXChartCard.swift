import SwiftUI

struct IIDXChartCard<Content: View>: View {
    var title: Text
    var fillsHeight: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8.0) {
            title
                .cardLabel()
                .foregroundStyle(.secondary)
            content()
        }
        .padding(DesignMetrics.cardPadding)
        .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: .topLeading)
        .cardBackground()
        .environment(\.cardRailColor, .gray)
    }
}

struct IIDXScoreHistoryData {
    var history: [Date: Int]
    var yDomain: ClosedRange<Double>
    var thresholds: [ScoreHistoryThreshold]
}
