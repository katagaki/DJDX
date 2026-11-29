import Charts
import SwiftUI

struct ScoreHistoryThreshold: Identifiable {
    let label: String
    let value: Double
    let color: Color
    let opacity: Double

    var id: String { label }
}

struct ScoreHistoryRows: View {

    var history: [Date: Int]
    var yDomain: ClosedRange<Double>
    var thresholds: [ScoreHistoryThreshold] = []

    @State private var isShowingHistory: Bool = false

    var body: some View {
        if history.count >= 2 {
            Button {
                withAnimation(.smooth.speed(2.0)) {
                    isShowingHistory.toggle()
                }
            } label: {
                HStack {
                    Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                    Text("Scores.Viewer.ShowHistory")
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(isShowingHistory ? 90.0 : 0.0))
                        .foregroundStyle(.secondary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if isShowingHistory {
                ScoreHistoryChart(history: history, yDomain: yDomain, thresholds: thresholds)
                    .listRowInsets(.init(top: 18.0, leading: 20.0, bottom: 18.0, trailing: 20.0))
            }
        }
    }
}

struct ScoreHistoryChart: View {

    var history: [Date: Int]
    var yDomain: ClosedRange<Double>
    var thresholds: [ScoreHistoryThreshold] = []
    var height: CGFloat = 200.0
    var tint: Color = .accentColor

    @ScaledMetric(relativeTo: .caption2) private var thresholdLabelHeight: CGFloat = 16.0

    private struct PlacedThreshold: Identifiable {
        let threshold: ScoreHistoryThreshold
        let labelPosition: AnnotationPosition?

        var id: String { threshold.id }
    }

    var sortedHistory: [(key: Date, value: Int)] {
        history.sorted { $0.key < $1.key }
    }

    var dateDomain: ClosedRange<Date> {
        let dates = history.keys
        let earliest = dates.min() ?? .now
        let latest = dates.max() ?? .now
        return Calendar.current.date(byAdding: .day, value: -1, to: earliest)!
            ... Calendar.current.date(byAdding: .day, value: 1, to: latest)!
    }

    private var spansShortRange: Bool {
        dateDomain.upperBound.timeIntervalSince(dateDomain.lowerBound) < 60.0 * 60.0 * 24.0 * 90.0
    }

    private var visibleThresholds: [ScoreHistoryThreshold] {
        thresholds
            .filter { yDomain.contains($0.value) }
            .sorted { $0.value > $1.value }
    }

    private var estimatedPlotHeight: Double {
        max(Double(height) - 28.0, 1.0)
    }

    private var plotYDomain: ClosedRange<Double> {
        let span = yDomain.upperBound - yDomain.lowerBound
        let best = Double(history.values.max() ?? 0)
        let upper = max(yDomain.upperBound, min(best + span * 0.1, yDomain.upperBound + span * 0.1))
        let domain = yDomain.lowerBound...upper
        guard span > 0, let highest = visibleThresholds.first?.value else {
            return domain
        }
        let headroomFraction = min(Double(thresholdLabelHeight + 2.0) / estimatedPlotHeight, 0.25)
        let currentFraction = (yDomain.upperBound - highest) / span
        guard currentFraction < headroomFraction else {
            return domain
        }
        let paddedUpper = highest + (highest - yDomain.lowerBound) * (headroomFraction / (1.0 - headroomFraction))
        return yDomain.lowerBound...max(upper, paddedUpper)
    }

    private var placedThresholds: [PlacedThreshold] {
        let domain = plotYDomain
        let span = domain.upperBound - domain.lowerBound
        guard span > 0 else {
            return visibleThresholds.map { PlacedThreshold(threshold: $0, labelPosition: .topLeading) }
        }
        let minimumSpacing = Double(thresholdLabelHeight)
        var lastLeadingY: Double?
        var lastTrailingY: Double?
        return visibleThresholds.map { threshold in
            let y = estimatedPlotHeight * (domain.upperBound - threshold.value) / span
            if lastLeadingY.map({ y - $0 >= minimumSpacing }) ?? true {
                lastLeadingY = y
                return PlacedThreshold(threshold: threshold, labelPosition: .topLeading)
            } else if lastTrailingY.map({ y - $0 >= minimumSpacing }) ?? true {
                lastTrailingY = y
                return PlacedThreshold(threshold: threshold, labelPosition: .topTrailing)
            } else {
                return PlacedThreshold(threshold: threshold, labelPosition: nil)
            }
        }
    }

    var body: some View {
        Chart {
            ForEach(sortedHistory, id: \.key) { date, score in
                AreaMark(x: .value("Shared.Date", date),
                         yStart: .value("Shared.Score", plotYDomain.lowerBound),
                         yEnd: .value("Shared.Score", Double(score)))
                    .interpolationMethod(.stepEnd)
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.05)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Shared.Date", date), y: .value("Shared.Score", Double(score)))
                    .interpolationMethod(.stepEnd)
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                if sortedHistory.count == 1 {
                    PointMark(x: .value("Shared.Date", date), y: .value("Shared.Score", Double(score)))
                        .foregroundStyle(tint)
                        .symbolSize(18.0)
                }
            }
            ForEach(placedThresholds) { item in
                RuleMark(y: .value(item.threshold.label, item.threshold.value))
                    .foregroundStyle(item.threshold.color.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1.0, dash: [2.0, 2.0]))
                    .annotation(position: item.labelPosition ?? .topLeading,
                                spacing: 1.0,
                                overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .plot))) {
                        if item.labelPosition != nil {
                            Text(verbatim: item.threshold.label)
                                .font(.playline(size: 9.0))
                                .foregroundStyle(item.threshold.color)
                        }
                    }
            }
        }
        .chartXScale(domain: dateDomain)
        .chartYScale(domain: plotYDomain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(Color.hairline)
                if let date = value.as(Date.self) {
                    AxisValueLabel {
                        Group {
                            if spansShortRange {
                                Text(date, format: .dateTime.month(.defaultDigits).day())
                            } else {
                                Text(date, format: .dateTime.year(.twoDigits).month(.defaultDigits))
                            }
                        }
                        .font(.scoreline(size: 9.0, weight: .bold))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(Color.hairline)
                AxisValueLabel {
                    if let score = value.as(Int.self) {
                        Text(verbatim: String(score))
                            .font(.scoreline(size: 9.0, weight: .bold))
                    }
                }
            }
        }
        .chartPlotStyle { $0.clipped() }
        .frame(height: height)
    }

    static func zoomedDomain(for history: [Date: Int], step: Int, upperBound: Int) -> ClosedRange<Double> {
        let minimum = history.values.min() ?? 0
        let lowerBound = max((minimum / step - 1) * step, 0)
        return Double(min(lowerBound, upperBound - step))...Double(upperBound)
    }
}
