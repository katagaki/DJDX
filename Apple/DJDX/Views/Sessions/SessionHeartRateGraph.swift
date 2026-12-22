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

struct SessionHeartRateStats {
    let average: Int
    let minimum: Int
    let maximum: Int

    init?(samples: [SessionHeartRateSample], points: [SessionHeartRatePoint]) {
        let values = samples.isEmpty ? points.map(\.mid) : samples.map { Double($0.bpm) }
        let lows = samples.isEmpty ? points.map(\.min) : samples.map(\.bpm)
        let highs = samples.isEmpty ? points.map(\.max) : samples.map(\.bpm)
        guard let minimum = lows.min(), let maximum = highs.max() else { return nil }
        self.average = Int((values.reduce(0.0, +) / Double(values.count)).rounded())
        self.minimum = minimum
        self.maximum = maximum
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
    let session: IIDXPlaySession
    let points: [SessionHeartRatePoint]

    @State private var samples: [SessionHeartRateSample] = []

    var body: some View {
        IIDXChartCard(title: Text("Sessions.Detail.HeartRate")) {
            SessionHeartRateGraph(samples: samples, points: points, height: 130.0)
        }
        .task {
            let loaded = await session.heartRateSamples()
            withAnimation(.smooth) { samples = loaded }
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
        let stats = SessionHeartRateStats(samples: samples, points: points)
        let low = Double(stats?.minimum ?? 60)
        let high = Double(stats?.maximum ?? 120)
        let padding = max((high - low) * (dynamicTypeSize.isAccessibilitySize ? 0.4 : 0.25), 5.0)
        let yDomain = (low - padding)...(high + padding)
        let dates = values.map(\.date)
        let first = dates.min() ?? .now
        let last = dates.max() ?? .now
        let xDomain = first < last ? first...last : first.addingTimeInterval(-300.0)...last.addingTimeInterval(300.0)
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
                .lineStyle(StrokeStyle(lineWidth: 1.5))
                if values.count == 1 {
                    PointMark(
                        x: .value("Shared.Date", value.date),
                        y: .value("Sessions.Detail.HeartRate", value.bpm)
                    )
                    .foregroundStyle(.red)
                    .symbolSize(18.0)
                }
            }
            if let stats {
                referenceRules(stats)
            }
            selectionRule
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: yDomain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: dynamicTypeSize.isAccessibilitySize ? 2 : 3)) { value in
                AxisGridLine().foregroundStyle(Color.hairline)
                if let date = value.as(Date.self) {
                    AxisValueLabel {
                        Text(date, format: .dateTime.hour().minute())
                            .font(.scoreline(size: axisFontSize, weight: .bold))
                    }
                }
            }
        }
        .chartYAxis(.hidden)
        .chartPlotStyle { $0.clipped() }
        .chartOverlay { proxy in scrubOverlay(proxy) }
        .frame(height: height)
    }

    @ChartContentBuilder
    private func referenceRules(_ stats: SessionHeartRateStats) -> some ChartContent {
        let isAverageLow = stats.maximum - stats.average >= stats.average - stats.minimum
        referenceRule("Sessions.HeartRate.Average", value: stats.average,
                      position: isAverageLow ? .topLeading : .bottomLeading)
        if stats.minimum < stats.maximum {
            referenceRule("Sessions.HeartRate.Maximum", value: stats.maximum, position: .topLeading)
            referenceRule("Sessions.HeartRate.Minimum", value: stats.minimum, position: .bottomLeading)
        }
    }

    private func referenceRule(_ title: LocalizedStringKey, value: Int,
                               position: AnnotationPosition) -> some ChartContent {
        RuleMark(y: .value("Sessions.Detail.HeartRate", Double(value)))
            .foregroundStyle(.red.opacity(0.6))
            .lineStyle(StrokeStyle(lineWidth: 1.0, dash: [2.0, 2.0]))
            .annotation(position: position, spacing: 2.0,
                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .plot))) {
                HStack(alignment: .firstTextBaseline, spacing: 4.0) {
                    Text(title)
                        .font(.system(size: axisFontSize, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(verbatim: "\(value)")
                        .font(.playline(size: axisFontSize + 2.0))
                        .foregroundStyle(LinearGradient.heartRate(colorScheme))
                }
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
