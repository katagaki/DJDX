import Charts
import SwiftUI

struct LampScoreDistributionSection: View {
    var snapshot: LampChartSnapshot
    var yourScore: Int
    var reportSheet: (() -> LampReportSheet)?

    @State private var isPresentingReport: Bool = false

    private struct Bucket: Identifiable {
        let start: Int
        let end: Int
        let count: Int
        var id: Int { start }
    }

    private var buckets: [Bucket] {
        snapshot.scores.enumerated().map { index, bucket in
            let end = index + 1 < snapshot.scores.count ? snapshot.scores[index + 1].start : snapshot.maxScore
            return Bucket(start: bucket.start, end: min(end, snapshot.maxScore), count: bucket.count)
        }
    }

    private var thresholds: [(label: String, value: Double, color: Color)] {
        let maxScore = Double(snapshot.maxScore)
        return [("A", maxScore * 6.0 / 9.0, .teal), ("AA", maxScore * 7.0 / 9.0, .gray),
                ("AAA", maxScore * 8.0 / 9.0, .orange)]
    }

    private var visibleThresholds: [(label: String, value: Double, color: Color)] {
        let width = xDomain.upperBound - xDomain.lowerBound
        return thresholds.filter {
            xDomain.contains($0.value) && (yourScore <= 0 || abs($0.value - Double(yourScore)) > width * 0.12)
        }
    }

    private var xDomain: ClosedRange<Double> {
        let lower = Double(min(snapshot.quantileScore(0.02), yourScore > 0 ? yourScore : Int.max))
        return max(lower - Double(snapshot.maxScore) * 0.02, 0)...Double(snapshot.maxScore)
    }

    private var axisValues: [Int] {
        let width = xDomain.upperBound - xDomain.lowerBound
        let step = [10, 20, 50, 100, 200, 250, 500, 1000].first { width / Double($0) <= 4.0 } ?? 1000
        let first = Int((xDomain.lowerBound / Double(step)).rounded(.up)) * step
        let last = Int(xDomain.upperBound - width * 0.08)
        return first <= last ? Array(stride(from: first, through: last, by: step)) : []
    }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: DesignMetrics.gap) {
                histogram
                    .padding(DesignMetrics.cardPadding)
                    .padding(.top, yourScore > 0 ? 28.0 : 12.0)
                    .cardBackground()
                    .environment(\.cardRailColor, .iidxScore)
                if let reportSheet {
                    HStack {
                        Spacer()
                        Button {
                            isPresentingReport = true
                        } label: {
                            HStack(spacing: 4.0) {
                                Image(systemName: "flag")
                                Text("Lamp.Report.Action")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .sheet(isPresented: $isPresentingReport) {
                            reportSheet()
                        }
                    }
                    .padding(.top, 2.0)
                }
            }
            .listRowInsets(.init(top: 0.0, leading: 16.0, bottom: 0.0, trailing: 16.0))
        } header: {
            Text("Scores.Viewer.Community.EXScore")
                .sectionListHeader()
        }
        .clearSection()
    }

    private var histogram: some View {
        Chart {
            ForEach(buckets) { bucket in
                RectangleMark(
                    xStart: .value("Shared.Score", max(Double(bucket.start), xDomain.lowerBound) + 0.5),
                    xEnd: .value("Shared.Score", Double(bucket.end) - 0.5),
                    yStart: .value("Players", 0),
                    yEnd: .value("Players", bucket.count)
                )
                .foregroundStyle(isYours(bucket) ? AnyShapeStyle(Color.iidxScore.opacity(0.45))
                                 : AnyShapeStyle(Color.primary.opacity(0.22)))
            }
            ForEach(visibleThresholds, id: \.label) { threshold in
                RuleMark(x: .value(threshold.label, threshold.value))
                    .foregroundStyle(threshold.color.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1.0, dash: [2.0, 2.0]))
                    .annotation(position: .top, alignment: .center, spacing: 2.0) {
                        Text(verbatim: threshold.label)
                            .font(.playline(size: 9.0))
                            .foregroundStyle(threshold.color)
                    }
            }
            if yourScore > 0 {
                RuleMark(x: .value("Scores.Viewer.Community.You", Double(yourScore)))
                    .foregroundStyle(Color.iidxScore)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                    .annotation(position: .top, alignment: .center, spacing: 2.0,
                                overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(spacing: 0.0) {
                            Text("Scores.Viewer.Community.You")
                                .cardLabel()
                                .foregroundStyle(.secondary)
                            IIDXScoreText(yourScore, style: .caption)
                        }
                    }
            }
        }
        .chartXScale(domain: xDomain)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: axisValues) { value in
                AxisGridLine().foregroundStyle(Color.hairline)
                AxisValueLabel {
                    if let score = value.as(Int.self) {
                        Text(verbatim: String(score))
                            .font(.scoreline(size: 9.0, weight: .bold))
                    }
                }
            }
        }
        .frame(height: 110.0)
    }

    private func isYours(_ bucket: Bucket) -> Bool {
        yourScore >= bucket.start && (yourScore < bucket.end || bucket.end == snapshot.maxScore)
    }
}
