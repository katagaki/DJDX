import SwiftUI

struct IIDXNoteChartPlayerView: View {

    let chart: IIDXNoteChart
    let playback: IIDXNoteChartPlayback
    let laneMap: [Int]
    let playSide: IIDXPlaySide
    let noteThickness: IIDXNoteChartNoteThickness
    let hiSpeed: Double
    let laneCover: Double

    @State private var scrubOrigin: Double?
    @State private var wasPlayingBeforeSeek: Bool = false

    private static let visibleTicksAtUnitSpeed = 464.0
    private static let greenNumberAtUnitSpeed = 174_000.0
    private static let keyHeight: CGFloat = 34.0

    var body: some View {
        VStack(spacing: 0.0) {
            playfield
            seekBar
        }
    }

    private var visibleTicks: Double { Self.visibleTicksAtUnitSpeed / hiSpeed }

    // MARK: Playfield

    private var playfield: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width, chart.playType == .double ? 720.0 : 420.0)
            let renderer = IIDXNoteChartRenderer(chart: chart, laneMap: laneMap, playSide: playSide,
                                             noteThickness: noteThickness,
                                             x: (geometry.size.width - width) / 2.0, width: width)
            TimelineView(.animation(paused: !playback.isPlaying)) { timeline in
                let time = playback.time(at: timeline.date)
                Canvas { context, size in
                    draw(renderer, in: context, size: size, time: time)
                }
            }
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

        if laneCover > 0.0 {
            context.fill(Path(CGRect(x: x, y: 0.0, width: width, height: judgeLine * laneCover)),
                         with: .linearGradient(Gradient(colors: [Color(white: 0.12), Color(white: 0.2)]),
                                               startPoint: .zero, endPoint: CGPoint(x: 0.0, y: judgeLine * laneCover)))
        }
        context.fill(Path(CGRect(x: x, y: judgeLine - 1.0, width: width, height: 3.0)), with: .color(.red))
        drawKeys(renderer, in: context, top: judgeLine + 4.0, time: time)

        let greenNumber = Int(Self.greenNumberAtUnitSpeed / (chart.tempo(atTick: now).bpm * playback.rate * hiSpeed)
                              * (1.0 - laneCover))
        context.draw(Text(verbatim: String(greenNumber)).font(.title3.weight(.bold).monospacedDigit())
            .foregroundStyle(.green),
                     at: CGPoint(x: x + width / 2.0, y: judgeLine * laneCover + 6.0), anchor: .top)
    }

    private func drawKeys(_ renderer: IIDXNoteChartRenderer, in context: GraphicsContext, top: CGFloat, time: Double) {
        let activeLanes = playback.isPlaying ? renderer.activeLanes(atTime: time) : []
        for column in renderer.columns {
            let rect = CGRect(x: column.x + 1.5, y: top, width: column.width - 3.0, height: Self.keyHeight - 6.0)
            let color = IIDXNoteChartRenderer.color(lane: column.lane)
            context.fill(Path(roundedRect: rect, cornerRadius: 3.0),
                         with: .color(color.opacity(activeLanes.contains(column.lane) ? 1.0 : 0.25)))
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

    // MARK: Seek Bar

    private var seekBar: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let time = playback.time(at: timeline.date)
            HStack(spacing: 10.0) {
                measureButton("NoteChart.PreviousMeasure", systemImage: "backward.end.fill", offset: -1)
                Text(verbatim: timeText(time))
                Slider(value: Binding { time } set: { playback.seek(to: $0) }, in: 0.0...max(chart.duration, 1.0)) {
                    Text("NoteChart.Position")
                } onEditingChanged: { isEditing in
                    if isEditing {
                        wasPlayingBeforeSeek = playback.isPlaying
                        playback.pause()
                    } else if wasPlayingBeforeSeek {
                        playback.play()
                    }
                }
                Text(verbatim: timeText(chart.duration))
                measureButton("NoteChart.NextMeasure", systemImage: "forward.end.fill", offset: 1)
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: 560.0)
        .padding(.horizontal, 8.0)
        .padding(.vertical, 4.0)
    }

    private func measureButton(_ label: LocalizedStringKey, systemImage: String, offset: Int) -> some View {
        Button {
            seek(byMeasures: offset)
        } label: {
            Image(systemName: systemImage)
                .font(.subheadline)
                .foregroundStyle(.white)
                .frame(width: 36.0, height: 40.0)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    private func seek(byMeasures offset: Int) {
        let tick = chart.tick(atTime: playback.time(at: .now)) + 0.5
        guard let index = chart.measures.lastIndex(where: { $0.tick <= tick }) else { return }
        let isPastStart = tick - chart.measures[index].tick > IIDXNoteChart.ticksPerBeat
        let target = offset < 0 && isPastStart ? index : index + offset
        guard chart.measures.indices.contains(target) else {
            playback.seek(to: offset < 0 ? 0.0 : chart.duration)
            return
        }
        playback.seek(to: chart.time(atTick: chart.measures[target].tick))
    }

    private func timeText(_ time: Double) -> String {
        Duration.seconds(time).formatted(.time(pattern: .minuteSecond))
    }
}
