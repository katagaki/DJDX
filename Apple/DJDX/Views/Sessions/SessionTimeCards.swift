import SwiftUI

struct SessionDateCard: View {
    let session: IIDXPlaySession
    var fillsHeight: Bool = false

    private var timeRange: String {
        let format = Date.FormatStyle.dateTime.hour().minute()
        let start = session.startDate.formatted(format)
        guard let endDate = session.endDate else { return start }
        return "\(start) – \(endDate.formatted(format))"
    }

    var body: some View {
        IIDXChartCard(title: Text("Shared.Date"), fillsHeight: fillsHeight) {
            VStack(alignment: .leading, spacing: 6.0) {
                HStack(alignment: .firstTextBaseline, spacing: 5.0) {
                    Text(session.startDate, format: .dateTime.month(.defaultDigits).day())
                        .scaledFont(size: 24.0) { .playline(size: $0) }
                    Text(session.startDate, format: .dateTime.weekday(.wide))
                        .cardLabel()
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .squashedHorizontally()
                Text(verbatim: timeRange)
                    .scaledFont(size: 11.0) { .scoreline(size: $0, weight: .bold, width: .standard) }
                    .foregroundStyle(.secondary)
                    .squashedHorizontally()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Shared.Date"))
        .accessibilityValue(Text(verbatim: session.startDate.formatted(date: .complete, time: .omitted)
                                 + ", " + timeRange))
    }
}

struct SessionElapsedCard: View {
    let session: IIDXPlaySession
    let plays: [IIDXCapturedPlay]
    var fillsHeight: Bool = false

    private var segments: [(text: String, isNumber: Bool)] {
        session.durationText.reduce(into: []) { result, character in
            if let last = result.last, last.isNumber == character.isNumber {
                result[result.count - 1].text.append(character)
            } else {
                result.append((String(character), character.isNumber))
            }
        }
    }

    var body: some View {
        IIDXChartCard(title: Text("Sessions.Elapsed"), fillsHeight: fillsHeight) {
            VStack(alignment: .leading, spacing: 6.0) {
                HStack(alignment: .firstTextBaseline, spacing: 3.0) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                        if segment.isNumber {
                            Text(verbatim: segment.text)
                                .scaledFont(size: 24.0) { .playline(size: $0) }
                        } else {
                            Text(verbatim: segment.text.trimmingCharacters(in: .whitespaces))
                                .cardLabel()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .lineLimit(1)
                .squashedHorizontally()
                timeline
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Sessions.Elapsed"))
        .accessibilityValue(Text(verbatim: session.durationText))
    }

    private var timeline: some View {
        GeometryReader { proxy in
            let tickWidth: CGFloat = 3.0
            ZStack(alignment: .leading) {
                Color.hairline
                    .frame(height: 2.0)
                ForEach(plays) { play in
                    let elapsed = play.captureDate.timeIntervalSince(session.startDate)
                    let progress = min(max(elapsed / max(session.duration, 1.0), 0.0), 1.0)
                    Group {
                        if play.clearType == IIDXClearType.fullComboClear.rawValue {
                            FullComboRainbowFill()
                        } else {
                            IIDXClearType.color(for: play.clearType)
                        }
                    }
                    .frame(width: tickWidth)
                    .offset(x: (proxy.size.width - tickWidth) * progress)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: DesignMetrics.barHeight)
    }
}

extension IIDXPlaySession {
    var durationText: String {
        let totalMinutes = Int(duration / 60.0)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return String(localized: "Sessions.Duration.Hours.\(hours)") + " " +
                String(localized: "Sessions.Duration.\(minutes)")
        }
        return String(localized: "Sessions.Duration.\(minutes)")
    }
}
