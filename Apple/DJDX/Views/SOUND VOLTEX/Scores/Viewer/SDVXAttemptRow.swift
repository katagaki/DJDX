import SwiftUI

struct SDVXAttemptRow: View {
    var play: SDVXCapturedPlay

    var body: some View {
        HStack(alignment: .center, spacing: 8.0) {
            play.clearType.color
                .frame(width: 10.0)
                .frame(maxHeight: .infinity)
                .conditionalShadow(.black.opacity(0.2), radius: 1.0, x: 2.0)
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0.0 }
            VStack(alignment: .leading, spacing: 4.0) {
                Text(play.captureDate, format: .dateTime.year().month().day().hour().minute())
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                HStack(alignment: .center, spacing: 6.0) {
                    Text(verbatim: play.grade.rawValue)
                        .font(.playline(.caption))
                        .sdvxGradeText()
                    Divider()
                        .frame(maxHeight: 14.0)
                    Text(verbatim: String(play.score))
                        .font(.scoreline(.caption))
                        .fontWidth(.standard)
                        .sdvxScoreText()
                    Divider()
                        .frame(maxHeight: 14.0)
                    Text(verbatim: play.clearType.abbreviation)
                        .font(.playline(.caption, weight: .regular))
                        .foregroundStyle(play.clearType.color)
                    if let low = play.minHeartRate, let high = play.maxHeartRate {
                        Divider()
                            .frame(maxHeight: 14.0)
                        IIDXHeartRateText(low: low, high: high)
                    }
                }
                .font(.caption)
                .lineLimit(1)
            }
            .padding(.vertical, 10.0)
            Spacer(minLength: 0.0)
        }
    }
}
