import SwiftUI

struct IIDXNoteChartSheetView: View {

    let chart: IIDXNoteChart
    let playback: IIDXNoteChartPlayback
    let laneMap: [Int]
    let playSide: IIDXPlaySide
    let noteThickness: IIDXNoteChartNoteThickness
    let spacing: Double
    let onOpenPlayer: () -> Void

    @State private var anchorTick: Double = 0.0

    private static let gutter: CGFloat = 26.0
    private static let columnSpacing: CGFloat = 10.0
    private static let sidePadding: CGFloat = 12.0
    private static let ticksPerColumnAtUnitSpeed = IIDXNoteChart.ticksPerMeasure * 4.0

    private struct Page: Identifiable {
        let id: Int
        let measures: [IIDXNoteChart.Measure]
        let start: Double
        let end: Double
    }

    var body: some View {
        GeometryReader { geometry in
            let pages = pages()
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .bottom, spacing: Self.columnSpacing) {
                        ForEach(pages) { page in
                            column(page, height: geometry.size.height)
                        }
                    }
                    .padding(.horizontal, Self.sidePadding)
                }
                .onScrollPhaseChange { _, phase, context in
                    guard phase == .idle, !pages.isEmpty else { return }
                    let pitch = columnWidth + Self.gutter + Self.columnSpacing
                    let index = Int(((context.geometry.contentOffset.x - Self.sidePadding) / pitch).rounded())
                    anchorTick = pages[min(max(index, 0), pages.count - 1)].start
                }
                .onAppear {
                    anchorTick = chart.tick(atTime: playback.time(at: .now))
                    scrollToAnchor(pages, proxy: proxy)
                }
                .onChange(of: spacing) { scrollToAnchor(self.pages(), proxy: proxy) }
            }
        }
        .padding(.bottom, 8.0)
    }

    private var columnWidth: CGFloat { chart.playType == .double ? 250.0 : 130.0 }

    private func pages() -> [Page] {
        let limit = Self.ticksPerColumnAtUnitSpeed / spacing
        if limit.truncatingRemainder(dividingBy: IIDXNoteChart.ticksPerMeasure) != 0.0 { return slices(of: limit) }
        var pages: [Page] = []
        var pending: [IIDXNoteChart.Measure] = []
        func flush() {
            guard let first = pending.first, let last = pending.last else { return }
            pages.append(Page(id: pages.count, measures: pending, start: first.tick, end: last.tick + last.length))
            pending = []
        }
        for measure in chart.measures {
            if let first = pending.first, measure.tick + measure.length - first.tick > limit { flush() }
            pending.append(measure)
        }
        flush()
        return pages
    }

    private func slices(of length: Double) -> [Page] {
        guard let last = chart.measures.last else { return [] }
        let starts = stride(from: 0.0, to: last.tick + last.length, by: length)
        return starts.enumerated().map { index, start in
            let end = min(start + length, last.tick + last.length)
            return Page(id: index, measures: chart.measures.filter { $0.tick < end && $0.tick + $0.length > start },
                        start: start, end: end)
        }
    }

    private func column(_ page: Page, height: CGFloat) -> some View {
        let limit = Self.ticksPerColumnAtUnitSpeed / spacing
        let inset: CGFloat = 10.0
        let scale = max(height - inset, 1.0) / max(limit, page.end - page.start)
        let renderer = IIDXNoteChartRenderer(chart: chart, laneMap: laneMap, playSide: playSide,
                                             noteThickness: noteThickness, x: Self.gutter, width: columnWidth)
        return Canvas { context, size in
            func y(_ tick: Double) -> CGFloat { size.height - (tick - page.start) * scale }
            let ticks = page.start...page.end.nextDown
            context.fill(Path(CGRect(x: Self.gutter, y: y(page.end), width: columnWidth, height: size.height - y(page.end))),
                         with: .color(.black))
            renderer.drawLanes(in: context, top: y(page.end), bottom: size.height)
            renderer.drawGrid(in: context, ticks: ticks, y: y)
            renderer.drawNotes(in: clipped(context, top: y(page.end), size: size), ticks: ticks,
                               maximumNoteHeight: max(24.0 * scale * 0.9, 2.5), y: y)
            for measure in page.measures where measure.tick >= page.start {
                context.draw(Text(verbatim: String(measure.number)).font(.caption2.monospacedDigit())
                    .foregroundStyle(Color.secondary),
                             at: CGPoint(x: Self.gutter - 4.0, y: y(measure.tick) - 1.0), anchor: .bottomTrailing)
            }
            for tempo in chart.tempos.dropFirst() where ticks.contains(tempo.tick) {
                context.draw(Text(verbatim: tempo.bpm.formatted(.number.grouping(.never)))
                    .font(.system(size: 9.0, weight: .bold).monospacedDigit()).foregroundStyle(.green),
                             at: CGPoint(x: Self.gutter - 4.0, y: y(tempo.tick) - 12.0), anchor: .bottomTrailing)
            }
        }
        .frame(width: columnWidth + Self.gutter, height: height)
        .contentShape(.rect)
        .onTapGesture { location in
            let tick = page.start + (height - location.y) / scale
            let measure = page.measures.last { $0.tick <= tick } ?? page.measures[0]
            playback.seek(to: chart.time(atTick: measure.tick))
            onOpenPlayer()
        }
        .accessibilityElement()
        .accessibilityLabel("NoteChart.Measures.\(page.measures.first?.number ?? 0).\(page.measures.last?.number ?? 0)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            playback.seek(to: chart.time(atTick: page.start))
            onOpenPlayer()
        }
    }

    private func clipped(_ context: GraphicsContext, top: CGFloat, size: CGSize) -> GraphicsContext {
        var context = context
        context.clip(to: Path(CGRect(x: 0.0, y: max(top - 10.0, 0.0), width: size.width, height: size.height)))
        return context
    }

    private func scrollToAnchor(_ pages: [Page], proxy: ScrollViewProxy) {
        guard let page = pages.last(where: { $0.start <= anchorTick + 0.5 }) else { return }
        proxy.scrollTo(page.id, anchor: .leading)
    }
}
