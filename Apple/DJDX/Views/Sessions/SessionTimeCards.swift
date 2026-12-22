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
    let playCount: Int
    var personalBestCount: Int = 0
    var fillsHeight: Bool = false

    private var accessibilitySummary: String {
        var parts = [session.durationText, "\(playCount) " + String(localized: "Sessions.History.Plays")]
        if personalBestCount > 0 {
            parts.append("\(personalBestCount) " + String(localized: "ImportSummary.PersonalBests"))
        }
        return parts.joined(separator: ", ")
    }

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
                HStack(alignment: .firstTextBaseline, spacing: 3.0) {
                    Text(verbatim: "\(playCount)")
                        .scaledFont(size: 11.0) { .scoreline(size: $0, weight: .bold, width: .standard) }
                    Text("Sessions.History.Plays")
                        .cardLabel()
                    if personalBestCount > 0 {
                        Group {
                            Text(verbatim: "\(personalBestCount)")
                                .scaledFont(size: 11.0) { .scoreline(size: $0, weight: .bold, width: .standard) }
                                .padding(.leading, 5.0)
                            Text("ImportSummary.PersonalBests")
                                .cardLabel()
                        }
                        .foregroundStyle(.orange)
                    }
                }
                .foregroundStyle(.secondary)
                .squashedHorizontally()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Sessions.Elapsed"))
        .accessibilityValue(Text(verbatim: accessibilitySummary))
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
