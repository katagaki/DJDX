import SwiftUI

struct IIDXNoteChartPlayerView: View {

    let chart: IIDXNoteChart
    let playback: IIDXNoteChartPlayback
    let keyOrder: [Int]?
    let playSide: IIDXPlaySide
    let noteThickness: IIDXNoteChartNoteThickness
    let hiSpeed: Double
    let laneCover: Double

    @State private var scrubOrigin: Double?

    private static let visibleTicksAtUnitSpeed = 464.0
    private static let greenNumberAtUnitSpeed = 174_000.0
    private static let keyHeight: CGFloat = 34.0

    var body: some View {
        VStack(spacing: 0.0) {
            playfield
            IIDXNoteChartSeekBar(chart: chart, playback: playback)
        }
    }

    private var visibleTicks: Double { Self.visibleTicksAtUnitSpeed / hiSpeed }

    // MARK: Playfield

    private var playfield: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width, chart.playType == .double ? 720.0 : 420.0)
            let renderer = IIDXNoteChartRenderer(chart: chart, playSide: playSide,
                                             noteThickness: noteThickness,
                                             x: (geometry.size.width - width) / 2.0, width: width)
            TimelineView(.animation(paused: !playback.isPlaying)) { timeline in
                let time = playback.time(at: timeline.date)
                Canvas { context, size in
                    draw(renderer, in: context, size: size, time: time)
                }
            }
            .environment(\.colorScheme, .dark)
            .contentShape(.rect)
            .onTapGesture { playback.togglePlayback() }
            .gesture(scrubGesture(height: geometry.size.height - Self.keyHeight))
        }
        .clipped()
        .accessibilityElement()
        .accessibilityLabel("NoteChart.Playfield")
        .accessibilityAddTraits(.startsMediaSession)
        .accessibilityAction { playback.togglePlayback() }
    }

    private func draw(_ renderer: IIDXNoteChartRenderer, in context: GraphicsContext, size: CGSize, time: Double) {
        let judgeLine = size.height - Self.keyHeight
        let now = chart.tick(atTime: time)
        let ticks = now...(now + visibleTicks)
        func y(_ tick: Double) -> CGFloat {
            judgeLine - (tick - now) / visibleTicks * judgeLine
        }
        context.fill(Path(CGRect(x: renderer.bounds.lowerBound, y: 0.0,
                                 width: renderer.bounds.upperBound - renderer.bounds.lowerBound, height: size.height)),
                     with: .color(.black))
        renderer.drawLanes(in: context, top: 0.0, bottom: judgeLine)
        renderer.drawGrid(in: context, ticks: ticks, y: y)
        renderer.drawNotes(in: context, ticks: ticks, y: y)

        let x = renderer.bounds.lowerBound
        let width = renderer.bounds.upperBound - x
        for measure in chart.measures where ticks.contains(measure.tick) {
            context.draw(Text(verbatim: String(measure.number)).font(.caption2.monospacedDigit())
                .foregroundStyle(.white.opacity(0.6)),
                         at: CGPoint(x: x + width - 4.0, y: y(measure.tick) - 2.0), anchor: .bottomTrailing)
        }
        for tempo in chart.tempos.dropFirst() where ticks.contains(tempo.tick) {
            context.draw(Text(verbatim: tempo.bpm.formatted(.number.grouping(.never)))
                .font(.caption2.weight(.bold).monospacedDigit()).foregroundStyle(.green),
                         at: CGPoint(x: x + 4.0, y: y(tempo.tick) - 2.0), anchor: .bottomLeading)
        }

        let coverHeight = judgeLine * laneCover
        if laneCover > 0.0 {
            context.fill(Path(CGRect(x: x, y: 0.0, width: width, height: coverHeight)),
                         with: .linearGradient(Gradient(colors: [Color.accent.mix(with: .black, by: 0.85),
                                                                 Color.accent.mix(with: .black, by: 0.5)]),
                                               startPoint: .zero, endPoint: CGPoint(x: 0.0, y: coverHeight)))
            context.fill(Path(CGRect(x: x, y: coverHeight - 2.0, width: width, height: 2.0)), with: .color(.accent))
        }
        context.fill(Path(CGRect(x: x, y: judgeLine - 1.0, width: width, height: 3.0)), with: .color(.red))
        drawKeys(renderer, in: context, top: judgeLine + 4.0, time: time)

        drawGreenNumber(in: context, bpm: chart.tempo(atTick: now).bpm, centerX: x + width / 2.0, coverHeight: coverHeight)
    }

    private func drawGreenNumber(in context: GraphicsContext, bpm: Double, centerX: CGFloat, coverHeight: CGFloat) {
        let greenNumber = Int(Self.greenNumberAtUnitSpeed / (bpm * playback.rate * hiSpeed) * (1.0 - laneCover))
        let text = context.resolve(Text(verbatim: String(greenNumber)).font(.title3.weight(.bold).monospacedDigit())
            .foregroundStyle(.green))
        let size = text.measure(in: CGSize(width: CGFloat.infinity, height: CGFloat.infinity))
        let padding: CGFloat = 6.0
        if coverHeight >= size.height + padding * 2.0 {
            context.draw(text, at: CGPoint(x: centerX, y: coverHeight - padding), anchor: .bottom)
        } else {
            let backing = CGRect(x: centerX - size.width / 2.0 - padding, y: coverHeight + padding,
                                 width: size.width + padding * 2.0, height: size.height)
            context.fill(Path(roundedRect: backing, cornerRadius: padding), with: .color(.black.opacity(0.75)))
            context.draw(text, at: CGPoint(x: backing.midX, y: backing.midY))
        }
    }

    private func drawKeys(_ renderer: IIDXNoteChartRenderer, in context: GraphicsContext, top: CGFloat, time: Double) {
        let activeLanes = playback.isPlaying ? renderer.activeLanes(atTime: time) : []
        for column in renderer.columns {
            let rect = CGRect(x: column.x + 1.5, y: top, width: column.width - 3.0, height: Self.keyHeight - 6.0)
            let color = IIDXNoteChartRenderer.color(lane: column.lane)
            let isActive = activeLanes.contains(column.lane)
            context.fill(Path(roundedRect: rect, cornerRadius: 3.0),
                         with: .color(color.opacity(isActive ? 1.0 : 0.25)))
            if let keyOrder, !IIDXNoteChart.isScratch(lane: column.lane) {
                context.draw(Text(verbatim: String(keyOrder[column.lane])).font(.callout.weight(.bold).monospacedDigit())
                    .foregroundStyle(isActive ? .black : .white),
                             at: CGPoint(x: rect.midX, y: rect.midY))
            }
        }
    }

    private func scrubGesture(height: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6.0)
            .onChanged { value in
                if scrubOrigin == nil {
                    playback.pause()
                    scrubOrigin = chart.tick(atTime: playback.time(at: .now))
                }
                guard let scrubOrigin, height > 0.0 else { return }
                let tick = scrubOrigin + value.translation.height / height * visibleTicks
                playback.seek(to: chart.time(atTick: max(tick, 0.0)))
            }
            .onEnded { _ in scrubOrigin = nil }
    }
}
