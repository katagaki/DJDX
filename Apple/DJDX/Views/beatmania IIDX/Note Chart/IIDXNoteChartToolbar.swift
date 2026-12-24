import SwiftUI

struct IIDXNoteChartStepper: View {

    let title: LocalizedStringKey
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        HStack(spacing: 0.0) {
            button(systemImage: "minus", delta: -step)
            VStack(spacing: 2.0) {
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(verbatim: value.formatted(.number.precision(.fractionLength(2))))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .contentTransition(.numericText(value: value))
            }
            .fixedSize()
            .frame(minWidth: 56.0)
            .padding(.horizontal, 8.0)
            button(systemImage: "plus", delta: step)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4.0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(Text(verbatim: value.formatted()))
        .accessibilityAdjustableAction { direction in
            adjust(by: direction == .increment ? step : -step)
        }
    }

    private func button(systemImage: String, delta: Double) -> some View {
        Button {
            adjust(by: delta)
        } label: {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .frame(width: 36.0, height: 36.0)
                .contentShape(.rect)
        }
        .buttonRepeatBehavior(.enabled)
        .disabled(!range.contains(value + delta))
    }

    private func adjust(by delta: Double) {
        withAnimation(.snappy(duration: 0.15)) {
            value = min(max(value + delta, range.lowerBound), range.upperBound)
        }
    }
}

struct IIDXNoteChartSettings: View {

    let mode: IIDXNoteChartView.Mode
    let playType: IIDXPlayType
    let playback: IIDXNoteChartPlayback
    @Binding var playSide: IIDXPlaySide
    @Binding var arrangement: IIDXNoteChartArrangement
    @Binding var noteThickness: IIDXNoteChartNoteThickness
    @Binding var laneCover: Double
    @Binding var isClickEnabled: Bool
    @Binding var isScratchClickSeparate: Bool
    let onShuffle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16.0) {
            if playType == .single {
                section("NoteChart.PlaySide") {
                    Picker("NoteChart.PlaySide", selection: $playSide) {
                        Text(verbatim: "1P").tag(IIDXPlaySide.side1P)
                        Text(verbatim: "2P").tag(IIDXPlaySide.side2P)
                    }
                    .pickerStyle(.segmented)
                }
            }
            section("NoteChart.Arrangement") {
                Picker("NoteChart.Arrangement", selection: $arrangement) {
                    ForEach(IIDXNoteChartArrangement.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
                .pickerStyle(.segmented)
            } accessory: {
                if arrangement.isRandomized {
                    Button(action: onShuffle) {
                        HStack(spacing: 4.0) {
                            Image(systemName: "shuffle")
                            Text("NoteChart.Arrangement.Shuffle")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                        .contentShape(.rect.inset(by: -10.0))
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity)
                }
            }
            .animation(.smooth(duration: 0.2), value: arrangement)
            section("NoteChart.NoteThickness") {
                Picker("NoteChart.NoteThickness", selection: $noteThickness) {
                    ForEach(IIDXNoteChartNoteThickness.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
                .pickerStyle(.segmented)
            }
            if mode == .player { playerSettings }
        }
        .padding(20.0)
        .frame(width: 330.0)
    }

    @ViewBuilder
    private var playerSettings: some View {
        section("NoteChart.Speed") {
            Picker("NoteChart.Speed", selection: Binding { playback.rate } set: { playback.setRate($0) }) {
                ForEach([0.25, 0.5, 0.75, 1.0, 1.25, 1.5], id: \.self) { rate in
                    Text(verbatim: rate.formatted()).tag(rate)
                }
            }
            .pickerStyle(.segmented)
        }
        section("NoteChart.LaneCover") {
            HStack(spacing: 10.0) {
                Slider(value: $laneCover, in: 0.0...0.8) {
                    Text("NoteChart.LaneCover")
                }
                Text(verbatim: String(Int((laneCover * 1000.0).rounded())))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 30.0, alignment: .trailing)
            }
        }
        VStack(spacing: 12.0) {
            Toggle("NoteChart.Click", isOn: $isClickEnabled)
            if isClickEnabled {
                Toggle("NoteChart.ClickScratch", isOn: $isScratchClickSeparate)
            }
        }
        .font(.subheadline)
    }

    private func section(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View,
                         @ViewBuilder accessory: () -> some View = { EmptyView() }) -> some View {
        VStack(alignment: .leading, spacing: 6.0) {
            HStack(spacing: 8.0) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0.0)
                accessory()
            }
            content()
        }
    }
}
