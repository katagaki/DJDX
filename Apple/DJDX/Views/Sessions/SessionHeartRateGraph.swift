import Charts
import SwiftUI

struct SessionHeartRatePoint: Identifiable {
    let id: String
    let date: Date
    let min: Int
    let max: Int
    var mid: Double { Double(min + max) / 2.0 }
}

struct SessionHeartRateSample: Identifiable {
    var id: Date { date }
    let date: Date
    let bpm: Int
}

struct SessionHeartRateSummary {
    typealias Value = (date: Date, bpm: Double)

    let maximum: Value
    let minimum: Value
    let average: Value

    init?(line: [Value], samples: [SessionHeartRateSample], points: [SessionHeartRatePoint]) {
        let highs = samples.isEmpty ? points.map { ($0.date, Double($0.max)) } : line
        let lows = samples.isEmpty ? points.map { ($0.date, Double($0.min)) } : line
        guard let maximum = highs.max(by: { $0.1 < $1.1 }),
              let minimum = lows.min(by: { $0.1 < $1.1 }) else { return nil }
        self.maximum = maximum
        self.minimum = minimum
        let average = line.map(\.bpm).reduce(0.0, +) / Double(line.count)
        self.average = Self.crossing(of: average, on: line, awayFrom: [maximum.0, minimum.0])
    }

    private static func crossing(of average: Double, on line: [Value], awayFrom dates: [Date]) -> Value {
        let crossings = zip(line, line.dropFirst()).compactMap { start, end -> Date? in
            guard min(start.bpm, end.bpm) <= average, average <= max(start.bpm, end.bpm) else { return nil }
            guard start.bpm != end.bpm else { return start.date }
            let fraction = (average - start.bpm) / (end.bpm - start.bpm)
            return start.date.addingTimeInterval(end.date.timeIntervalSince(start.date) * fraction)
        }
        let clearance = { (date: Date) in dates.map { abs($0.timeIntervalSince(date)) }.min() ?? 0.0 }
        return (crossings.max { clearance($0) < clearance($1) } ?? line[0].date, average)
    }
}

extension IIDXPlaySession {
    func heartRateSamples() async -> [SessionHeartRateSample] {
        await IIDXSessionWorkoutBridge.shared.heartRateSamples(from: startDate, to: endDate ?? .now)
            .map { SessionHeartRateSample(date: $0.date, bpm: $0.bpm) }
    }
}

struct SessionHeartRateStatsRow: View {
    @Environment(\.colorScheme) private var colorScheme

    let average: Int
    let minimum: Int
    let maximum: Int

    var body: some View {
        HStack(spacing: 0.0) {
            column("Sessions.HeartRate.Average", value: average)
            column("Sessions.HeartRate.Minimum", value: minimum)
            column("Sessions.HeartRate.Maximum", value: maximum)
        }
    }

    private func column(_ title: LocalizedStringKey, value: Int) -> some View {
        VStack(alignment: .leading, spacing: 3.0) {
            Text(title)
                .cardLabel()
                .foregroundStyle(.secondary)
            Text(verbatim: "\(value)")
                .scaledFont(size: 17.0) { .playline(size: $0) }
                .foregroundStyle(LinearGradient.heartRate(colorScheme))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct SessionHeartRateCard: View {
    let samples: [SessionHeartRateSample]
    let points: [SessionHeartRatePoint]

    var body: some View {
        IIDXChartCard(title: Text("Sessions.Detail.HeartRate")) {
            SessionHeartRateGraph(samples: samples, points: points, height: 130.0)
        }
    }
}

struct SessionHeartRateGraph: View {
    let samples: [SessionHeartRateSample]
    let points: [SessionHeartRatePoint]
    var height: CGFloat = 180.0
    var isInteractive: Bool = false
    @Binding var selectedDate: Date?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var axisFontSize: CGFloat = 9.0

    init(samples: [SessionHeartRateSample],
         points: [SessionHeartRatePoint],
         height: CGFloat = 180.0,
         isInteractive: Bool = false,
         selectedDate: Binding<Date?> = .constant(nil)) {
        self.samples = samples
        self.points = points
        self.height = height
        self.isInteractive = isInteractive
        self._selectedDate = selectedDate
    }

    private var values: [(date: Date, bpm: Double)] {
        samples.isEmpty
            ? points.map { ($0.date, $0.mid) }
            : samples.map { ($0.date, Double($0.bpm)) }
    }

    var body: some View {
        let values = values
        let summary = SessionHeartRateSummary(line: values, samples: samples, points: points)
        let low = summary?.minimum.bpm ?? 60.0
        let high = summary?.maximum.bpm ?? 120.0
        let padding = max((high - low) * (dynamicTypeSize.isAccessibilitySize ? 0.4 : 0.25), 5.0)
        let yDomain = (low - padding)...(high + padding)
        let dates = values.map(\.date)
        let first = dates.min() ?? .now
        let last = dates.max() ?? .now
        let xDomain = first < last ? first...last : first.addingTimeInterval(-300.0)...last.addingTimeInterval(300.0)
        let labelFraction = dynamicTypeSize.isAccessibilitySize ? 0.25 : 0.15
        let lastLabelDate = xDomain.upperBound.addingTimeInterval(
            -xDomain.upperBound.timeIntervalSince(xDomain.lowerBound) * labelFraction
        )
        Chart {
            ForEach(values, id: \.date) { value in
                AreaMark(
                    x: .value("Shared.Date", value.date),
                    yStart: .value("Sessions.Detail.HeartRate", yDomain.lowerBound),
                    yEnd: .value("Sessions.Detail.HeartRate", value.bpm)
                )
                .foregroundStyle(LinearGradient(colors: [.red.opacity(0.35), .red.opacity(0.05)],
                                                startPoint: .top, endPoint: .bottom))
                LineMark(
                    x: .value("Shared.Date", value.date),
                    y: .value("Sessions.Detail.HeartRate", value.bpm)
                )
                .foregroundStyle(.red)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            if let summary {
                summaryMarks(summary, line: values)
            }
            selectionRule
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: yDomain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: dynamicTypeSize.isAccessibilitySize ? 2 : 3)) { value in
                AxisGridLine().foregroundStyle(Color.hairline)
                if let date = value.as(Date.self), date <= lastLabelDate {
                    AxisValueLabel {
                        Text(date, format: .dateTime.hour().minute())
                            .font(.scoreline(size: axisFontSize, weight: .bold))
                    }
                }
            }
        }
        .chartYAxis(.hidden)
        .chartOverlay { proxy in scrubOverlay(proxy) }
        .frame(height: height)
    }

    @ChartContentBuilder
    private func summaryMarks(_ summary: SessionHeartRateSummary,
                              line: [SessionHeartRateSummary.Value]) -> some ChartContent {
        if summary.minimum.bpm < summary.maximum.bpm {
            stem(to: summary.maximum, line: line)
            stem(to: summary.minimum, line: line)
            summaryPoint("Sessions.HeartRate.Maximum", value: summary.maximum, position: .top)
            summaryPoint("Sessions.HeartRate.Minimum", value: summary.minimum, position: .bottom)
        }
        summaryPoint("Sessions.HeartRate.Average", value: summary.average, position: .top)
    }

    @ChartContentBuilder
    private func stem(to value: SessionHeartRateSummary.Value,
                      line: [SessionHeartRateSummary.Value]) -> some ChartContent {
        if let origin = line.first(where: { $0.date == value.date }), origin.bpm != value.bpm {
            RuleMark(
                x: .value("Shared.Date", value.date),
                yStart: .value("Sessions.Detail.HeartRate", origin.bpm),
                yEnd: .value("Sessions.Detail.HeartRate", value.bpm)
            )
            .foregroundStyle(.red.opacity(0.6))
            .lineStyle(StrokeStyle(lineWidth: 1.0, dash: [2.0, 2.0]))
        }
    }

    private func summaryPoint(_ title: LocalizedStringKey, value: SessionHeartRateSummary.Value,
                              position: AnnotationPosition) -> some ChartContent {
        PointMark(
            x: .value("Shared.Date", value.date),
            y: .value("Sessions.Detail.HeartRate", value.bpm)
        )
        .foregroundStyle(.red)
        .symbolSize(32.0)
        .annotation(position: position, spacing: 2.0,
                    overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .plot))) {
            HStack(alignment: .firstTextBaseline, spacing: 4.0) {
                Text(title)
                    .font(.system(size: axisFontSize, weight: .bold))
                    .foregroundStyle(.secondary)
                Text(verbatim: "\(Int(value.bpm.rounded()))")
                    .font(.playline(size: axisFontSize + 2.0))
                    .foregroundStyle(LinearGradient.heartRate(colorScheme))
            }
            .padding(.horizontal, 4.0)
            .padding(.vertical, 2.0)
            .background(Color(.systemBackground).opacity(0.75), in: .rect(cornerRadius: 3.0))
        }
    }

    @ChartContentBuilder
    private var selectionRule: some ChartContent {
        if let selectedDate {
            RuleMark(x: .value("Shared.Date", selectedDate))
                .foregroundStyle(.secondary)
                .lineStyle(StrokeStyle(lineWidth: 1.0, dash: [4.0, 3.0]))
        }
    }

    @ViewBuilder
    private func scrubOverlay(_ proxy: ChartProxy) -> some View {
        if isInteractive {
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        LongPressGesture(minimumDuration: 0.2)
                            .sequenced(before: DragGesture(minimumDistance: 0.0))
                            .onChanged { value in
                                guard case .second(true, let drag?) = value else { return }
                                select(at: drag.location, proxy: proxy, geometry: geometry)
                            }
                            .onEnded { _ in
                                withAnimation(.smooth) { selectedDate = nil }
                            }
                    )
            }
        }
    }

    private func select(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) {
        guard let plotFrame = proxy.plotFrame else { return }
        let xPosition = location.x - geometry[plotFrame].origin.x
        guard let date: Date = proxy.value(atX: xPosition) else { return }
        withAnimation(.smooth) { selectedDate = date }
    }
}
