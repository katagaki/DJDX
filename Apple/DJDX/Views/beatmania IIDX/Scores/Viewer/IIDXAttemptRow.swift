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
                        HStack(spacing: 3.0) {
                            Image(systemName: "heart.fill")
                                .font(.caption2)
                                .foregroundStyle(.red)
                            Text(verbatim: low == high ? "\(low)" : "\(low)–\(high)")
                                .font(.scoreline(.caption))
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("Sessions.Detail.HeartRate"))
                        .accessibilityValue(Text(verbatim: "\(low)–\(high)"))
                    }
                }
                .font(.caption)
            }
            .padding(.vertical, 10.0)
            Spacer(minLength: 0.0)
        }
    }
}
