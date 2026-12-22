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
                        .scaledFont(size: 21.0) { .playline(size: $0) }
                    Text(session.startDate, format: .dateTime.weekday(.wide))
                        .cardLabel()
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .squashedHorizontally()
                Text(verbatim: timeRange)
                    .scaledFont(size: 14.0) { .playline(size: $0) }
                    .lineLimit(1)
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
    let playCount: Int
    var averageDuration: TimeInterval?
    var fillsHeight: Bool = false

    private var detailText: String {
        guard !session.isActive, let averageDuration else {
            return "\(playCount) " + String(localized: "Sessions.History.Plays")
        }
        let difference = Int(session.duration / 60.0) - Int((averageDuration / 60.0).rounded())
        guard difference != 0 else { return String(localized: "Sessions.Elapsed.SameAsAverage") }
        let text = IIDXPlaySession.durationText(minutes: abs(difference))
        return difference > 0
            ? String(localized: "Sessions.Elapsed.LongerThanAverage.\(text)")
            : String(localized: "Sessions.Elapsed.ShorterThanAverage.\(text)")
    }

    var body: some View {
        IIDXChartCard(title: Text("Sessions.Elapsed"), fillsHeight: fillsHeight) {
            VStack(alignment: .leading, spacing: 6.0) {
                SessionNumericText(text: session.durationText, size: 21.0)
                SessionNumericText(text: detailText, size: 14.0)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Sessions.Elapsed"))
        .accessibilityValue(Text(verbatim: session.durationText + ", " + detailText))
    }
}

private struct SessionNumericText: View {
    let text: String
    let size: CGFloat

    private var segments: [(text: String, isNumber: Bool)] {
        text.reduce(into: []) { result, character in
            if let last = result.last, last.isNumber == character.isNumber {
                result[result.count - 1].text.append(character)
            } else {
                result.append((String(character), character.isNumber))
            }
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3.0) {
            ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                if segment.isNumber {
                    Text(verbatim: segment.text)
                        .scaledFont(size: size) { .playline(size: $0) }
                } else {
                    Text(verbatim: segment.text.trimmingCharacters(in: .whitespaces))
                        .cardLabel()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .lineLimit(1)
        .squashedHorizontally()
    }
}

extension IIDXPlaySession {
    var durationText: String { Self.durationText(minutes: Int(duration / 60.0)) }

    static func durationText(minutes totalMinutes: Int) -> String {
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return String(localized: "Sessions.Duration.Hours.\(hours)") + " " +
                String(localized: "Sessions.Duration.\(minutes)")
        }
        return String(localized: "Sessions.Duration.\(minutes)")
    }
}
