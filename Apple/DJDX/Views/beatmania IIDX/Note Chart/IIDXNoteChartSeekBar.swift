import SwiftUI

struct IIDXNoteChartSeekBar: View {

    let chart: IIDXNoteChart
    let playback: IIDXNoteChartPlayback

    @GestureState private var isScrubbing: Bool = false
    @State private var scrubOrigin: Double?
    @State private var wasPlayingBeforeScrub: Bool = false

    private static let trackAreaHeight: CGFloat = 28.0

    var body: some View {
        HStack(alignment: .top, spacing: 8.0) {
            measureButton("NoteChart.PreviousMeasure", systemImage: "backward.end.fill", offset: -1)
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !playback.isPlaying)) { timeline in
                let time = playback.time(at: timeline.date)
                VStack(spacing: 0.0) {
                    track(time: time)
                    times(time: time)
                }
            }
            measureButton("NoteChart.NextMeasure", systemImage: "forward.end.fill", offset: 1)
        }
        .frame(maxWidth: 560.0)
        .padding(.horizontal, 12.0)
        .padding(.vertical, 6.0)
        .animation(.smooth(duration: 0.25), value: isScrubbing)
        .onChange(of: isScrubbing) { _, isScrubbing in
            guard !isScrubbing else { return }
            scrubOrigin = nil
            if wasPlayingBeforeScrub { playback.play() }
            wasPlayingBeforeScrub = false
        }
    }

    // MARK: Track

    private func track(time: Double) -> some View {
        GeometryReader { geometry in
            let progress = chart.duration > 0.0 ? min(max(time / chart.duration, 0.0), 1.0) : 0.0
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(.primary.opacity(0.2))
                Rectangle()
                    .fill(.primary.opacity(isScrubbing ? 1.0 : 0.7))
                    .frame(width: geometry.size.width * progress)
            }
            .frame(height: isScrubbing ? 14.0 : 7.0)
            .clipShape(.capsule)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(scrubGesture(width: geometry.size.width))
        }
        .frame(height: Self.trackAreaHeight)
        .accessibilityElement()
        .accessibilityLabel("NoteChart.Position")
        .accessibilityValue(Text(verbatim: timeText(time)))
        .accessibilityAdjustableAction { direction in
            seek(byMeasures: direction == .increment ? 1 : -1)
        }
    }

    private func times(time: Double) -> some View {
        HStack {
            Text(verbatim: timeText(time))
            Spacer()
            Text(verbatim: "-\(timeText(max(chart.duration.rounded(.down) - time.rounded(.down), 0.0)))")
        }
        .font(.caption2.weight(.semibold).monospacedDigit())
        .foregroundStyle(.primary.opacity(isScrubbing ? 1.0 : 0.5))
        .accessibilityHidden(true)
    }

    private func scrubGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0.0)
            .updating($isScrubbing) { _, state, _ in state = true }
            .onChanged { value in
                if scrubOrigin == nil {
                    wasPlayingBeforeScrub = playback.isPlaying
                    playback.pause()
                    scrubOrigin = playback.time(at: .now)
                }
                guard let scrubOrigin, width > 0.0, value.translation.width != 0.0 else { return }
                playback.seek(to: scrubOrigin + value.translation.width / width * chart.duration)
            }
    }

    // MARK: Measures

    private func measureButton(_ label: LocalizedStringKey, systemImage: String, offset: Int) -> some View {
        Button {
            seek(byMeasures: offset)
        } label: {
            Image(systemName: systemImage)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .frame(width: 36.0, height: Self.trackAreaHeight)
                .contentShape(.rect.inset(by: -8.0))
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
        Duration.seconds(time.rounded(.down)).formatted(.time(pattern: .minuteSecond))
    }
}
