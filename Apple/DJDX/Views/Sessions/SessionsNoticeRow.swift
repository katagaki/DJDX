import SwiftUI

struct SessionsNoticeRow: View {
    var systemImage: String
    var color: Color
    var title: LocalizedStringKey
    var message: LocalizedStringKey
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10.0) {
                Image(systemName: systemImage)
                    .font(.subheadline.bold())
                    .foregroundStyle(color)
                VStack(alignment: .leading, spacing: 2.0) {
                    Text(title)
                        .font(.caption.bold())
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0.0)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10.0)
            .padding(.vertical, 8.0)
            .cardBackground()
            .environment(\.cardRailColor, color)
        }
        .buttonStyle(AnalyticsCardButtonStyle())
    }
}
