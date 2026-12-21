import SwiftUI

struct IIDXAttemptRow: View {
    var play: IIDXCapturedPlay

    var body: some View {
        HStack(alignment: .center, spacing: 8.0) {
            IIDXClearLamp(clearType: play.clearType)
                .conditionalShadow(.black.opacity(0.2), radius: 1.0, x: 2.0)
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0.0 }
            VStack(alignment: .leading, spacing: 4.0) {
                Text(play.captureDate, format: .dateTime.year().month().day().hour().minute())
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                HStack(alignment: .center, spacing: 6.0) {
                    IIDXMetallicText.djLevel(play.djLevel)
                        .playline(.caption)
                    Divider()
                        .frame(maxHeight: 14.0)
                    IIDXScoreText(play.exScore)
                    if let low = play.minHeartRate, let high = play.maxHeartRate {
                        Divider()
                            .frame(maxHeight: 14.0)
                        IIDXHeartRateText(low: low, high: high)
                    }
                }
                .font(.caption)
            }
            .padding(.vertical, 10.0)
            Spacer(minLength: 0.0)
        }
    }
}

struct IIDXHeartRateText: View {
    @Environment(\.colorScheme) private var colorScheme

    var low: Int
    var high: Int

    private var lowColor: Color {
        colorScheme == .dark ? .red.mix(with: .white, by: 0.45) : .red.mix(with: .orange, by: 0.35)
    }

    var body: some View {
        HStack(spacing: 4.0) {
            Image(systemName: "heart.fill")
                .font(.caption2)
                .foregroundStyle(LinearGradient(colors: [lowColor, .red], startPoint: .top, endPoint: .bottom))
            HStack(spacing: 3.0) {
                if low != high {
                    Text(verbatim: "\(low)")
                        .foregroundStyle(lowColor)
                    Capsule()
                        .fill(LinearGradient(colors: [lowColor, .red], startPoint: .leading, endPoint: .trailing))
                        .frame(width: 8.0, height: 2.0)
                        .opacity(0.6)
                }
                Text(verbatim: "\(high)")
                    .foregroundStyle(.red)
            }
            .font(.scoreline(.caption))
        }
        .shadow(color: .red.opacity(colorScheme == .dark ? 0.6 : 0.0), radius: 3.0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Sessions.Detail.HeartRate"))
        .accessibilityValue(Text(verbatim: low == high ? "\(low)" : "\(low)–\(high)"))
    }
}
