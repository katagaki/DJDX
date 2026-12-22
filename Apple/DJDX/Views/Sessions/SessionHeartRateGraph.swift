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
    var size: CGFloat = 17.0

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
                .scaledFont(size: size) { .playline(size: $0) }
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
            VStack(alignment: .leading, spacing: 12.0) {
                if let stats = SessionHeartRateStats(samples: samples, points: points) {
                    SessionHeartRateStatsRow(average: stats.average, minimum: stats.minimum, maximum: stats.maximum)
                }
                SessionHeartRateGraph(samples: samples, points: points, height: 130.0)
            }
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
        let bpms = values.map(\.bpm)
        let yDomain = max(0.0, (bpms.min() ?? 60.0) - 10.0)...((bpms.max() ?? 120.0) + 10.0)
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
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(Color.hairline)
                AxisValueLabel {
                    if let bpm = value.as(Int.self) {
                        Text(verbatim: "\(bpm)")
                            .font(.scoreline(size: axisFontSize, weight: .bold))
                    }
                }
            }
        }
        .chartPlotStyle { $0.clipped() }
        .chartOverlay { proxy in scrubOverlay(proxy) }
        .frame(height: height)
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
