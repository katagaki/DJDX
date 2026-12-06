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
        var width: Int { max(end - start, 1) }
        var density: Double { Double(count) / Double(width) }
    }

    private static let minimumHistogramBuckets = 5

    private var buckets: [Bucket] {
        snapshot.scores.enumerated().map { index, bucket in
            let end = index + 1 < snapshot.scores.count ? snapshot.scores[index + 1].start : snapshot.maxScore
            return Bucket(start: bucket.start, end: min(end, snapshot.maxScore), count: bucket.count)
        }
    }

    private var showsHistogram: Bool {
        buckets.count >= Self.minimumHistogramBuckets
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
                chartView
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

    @ViewBuilder
    private var chartView: some View {
        if showsHistogram {
            histogram
        } else {
            rangeStrip
        }
    }

    private var histogram: some View {
        let span = max(xDomain.upperBound - xDomain.lowerBound, 1.0)
        return Chart {
            ForEach(buckets) { bucket in
                let start = max(Double(bucket.start), xDomain.lowerBound)
                let inset = min(0.5, Double(bucket.width) * 0.1)
                let highlight = isYours(bucket) && Double(bucket.width) <= span * 0.2
                RectangleMark(
                    xStart: .value("Shared.Score", start + inset),
                    xEnd: .value("Shared.Score", max(start + inset, Double(bucket.end) - inset)),
                    yStart: .value("Density", 0.0),
                    yEnd: .value("Density", bucket.density)
                )
                .foregroundStyle(barFill(highlighted: highlight))
            }
            referenceMarks
        }
        .chartXScale(domain: xDomain)
        .chartYAxis(.hidden)
        .chartXAxis { xAxisContent }
        .frame(height: 110.0)
    }

    private var rangeStrip: some View {
        let rangeStart = max(Double(buckets.first?.start ?? 0), xDomain.lowerBound)
        let rangeEnd = Double(buckets.last?.end ?? snapshot.maxScore)
        let q25 = max(interpolatedQuantile(0.25), xDomain.lowerBound)
        let q75 = max(interpolatedQuantile(0.75), q25)
        let capWidth = max((xDomain.upperBound - xDomain.lowerBound) * 0.006, 1.0)
        return Chart {
            RectangleMark(
                xStart: .value("Shared.Score", rangeStart),
                xEnd: .value("Shared.Score", rangeEnd),
                yStart: .value("Band", 0.46),
                yEnd: .value("Band", 0.54)
            )
            .foregroundStyle(Color.primary.opacity(0.22))
            RectangleMark(
                xStart: .value("Shared.Score", rangeStart),
                xEnd: .value("Shared.Score", min(rangeStart + capWidth, rangeEnd)),
                yStart: .value("Band", 0.34),
                yEnd: .value("Band", 0.66)
            )
            .foregroundStyle(Color.primary.opacity(0.35))
            RectangleMark(
                xStart: .value("Shared.Score", max(rangeEnd - capWidth, rangeStart)),
                xEnd: .value("Shared.Score", rangeEnd),
                yStart: .value("Band", 0.34),
                yEnd: .value("Band", 0.66)
            )
            .foregroundStyle(Color.primary.opacity(0.35))
            RectangleMark(
                xStart: .value("Shared.Score", q25),
                xEnd: .value("Shared.Score", q75),
                yStart: .value("Band", 0.30),
                yEnd: .value("Band", 0.70)
            )
            .foregroundStyle(Color.primary.opacity(0.30))
            referenceMarks
            if yourScore > 0 {
                PointMark(
                    x: .value("Scores.Viewer.Community.You", Double(yourScore)),
                    y: .value("Band", 0.5)
                )
                .symbolSize(44.0)
                .foregroundStyle(Color.iidxScore)
            }
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: 0.0...1.0)
        .chartYAxis(.hidden)
        .chartXAxis { xAxisContent }
        .frame(height: 68.0)
    }

    @ChartContentBuilder
    private var referenceMarks: some ChartContent {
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

    @AxisContentBuilder
    private var xAxisContent: some AxisContent {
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

    private func barFill(highlighted: Bool) -> LinearGradient {
        let color = highlighted ? Color.iidxScore : Color.primary
        let top = highlighted ? 0.60 : 0.32
        let bottom = highlighted ? 0.16 : 0.08
        return LinearGradient(
            colors: [color.opacity(top), color.opacity(bottom)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private func interpolatedQuantile(_ quantile: Double) -> Double {
        let total = Double(buckets.reduce(0) { $0 + $1.count })
        guard total > 0, let last = buckets.last else { return 0.0 }
        let target = total * quantile
        var seen = 0.0
        for bucket in buckets {
            let count = Double(bucket.count)
            if seen + count >= target {
                let fraction = count > 0 ? (target - seen) / count : 0.0
                return Double(bucket.start) + Double(bucket.end - bucket.start) * fraction
            }
            seen += count
        }
        return Double(last.end)
    }

    private func isYours(_ bucket: Bucket) -> Bool {
        yourScore >= bucket.start && (yourScore < bucket.end || bucket.end == snapshot.maxScore)
    }
}
