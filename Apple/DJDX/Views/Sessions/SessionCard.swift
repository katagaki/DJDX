import SwiftUI

struct SessionCard<Title: View, Detail: View>: View {
    let game: Game
    let summary: IIDXSessionSummary
    @ViewBuilder let title: Title
    @ViewBuilder let detail: Detail

    private var clearTypes: [String] {
        let sorted = game == .soundVoltex
            ? SDVXClearType.sortedStringsWithoutNoPlay
            : IIDXClearType.sortedWithoutNoPlay.map(\.rawValue)
        return sorted.filter { summary.clearTypes[$0, default: 0] > 0 }
    }

    @ViewBuilder
    private func clearFill(_ clearType: String) -> some View {
        if game == .soundVoltex {
            SDVXClearType(rawValue: clearType)?.color ?? .gray
        } else if clearType == IIDXClearType.fullComboClear.rawValue {
            FullComboRainbowFill()
        } else {
            IIDXClearType.color(for: clearType)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6.0) {
            HStack(spacing: 4.0) {
                title
                    .cardLabel()
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0.0)
                if summary.reviewCount > 0 {
                    Label("\(summary.reviewCount)", systemImage: "exclamationmark.circle.fill")
                        .labelStyle(SessionCardLabelStyle())
                        .cardLabel()
                        .foregroundStyle(.orange)
                        .accessibilityLabel(Text("Sessions.State.NeedsReview"))
                        .accessibilityValue(Text(verbatim: "\(summary.reviewCount)"))
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 4.0) {
                Text(verbatim: "\(summary.playCount)")
                    .scaledFont(size: 22.0) { .playline(size: $0) }
                Text("Sessions.History.Plays")
                    .cardLabel()
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0.0)
                detail
                    .cardLabel()
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            clearBar
        }
        .padding(DesignMetrics.cardPadding)
        .frame(width: DesignMetrics.sessionCardWidth, alignment: .leading)
        .cardBackground()
        .accessibilityElement(children: .combine)
    }

    private var clearBar: some View {
        GeometryReader { geometry in
            let total = clearTypes.reduce(0) { $0 + summary.clearTypes[$1, default: 0] }
            let gaps = DesignMetrics.barSegmentGap * CGFloat(max(clearTypes.count - 1, 0))
            HStack(spacing: DesignMetrics.barSegmentGap) {
                ForEach(clearTypes, id: \.self) { clearType in
                    clearFill(clearType)
                        .frame(width: (geometry.size.width - gaps)
                               * CGFloat(summary.clearTypes[clearType, default: 0]) / CGFloat(max(total, 1)))
                }
            }
        }
        .frame(height: DesignMetrics.barHeight)
        .background { if clearTypes.isEmpty { Color.hairline } }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: clearTypes.map {
            "\($0) \(summary.clearTypes[$0, default: 0])"
        }.joined(separator: ", ")))
    }
}

struct SessionCardLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2.0) {
            configuration.icon
            configuration.title
        }
    }
}
