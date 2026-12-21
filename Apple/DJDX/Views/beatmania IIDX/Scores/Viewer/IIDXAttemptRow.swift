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
                }
                .font(.caption)
            }
            .padding(.vertical, 10.0)
            Spacer(minLength: 8.0)
            if let low = play.minHeartRate, let high = play.maxHeartRate {
                Label {
                    Text(verbatim: "\(low)–\(high)")
                } icon: {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.pink)
                }
                .font(.caption.bold().monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
    }
}
