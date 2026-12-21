import SwiftUI

struct SessionCardsRow: View {
    @ObservedObject private var bridge = IIDXSessionWorkoutBridge.shared
    var store: IIDXSessionStore
    var sessions: [IIDXPlaySession]
    var onResume: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DesignMetrics.gap) {
                if let active = store.activeSession {
                    Button(action: onResume) {
                        activeSessionCard(active)
                    }
                    .buttonStyle(AnalyticsCardButtonStyle())
                }
                ForEach(sessions) { session in
                    NavigationLink {
                        SessionDetailView(store: store, session: session)
                    } label: {
                        sessionCard(session)
                    }
                    .buttonStyle(AnalyticsCardButtonStyle())
                    .contextMenu {
                        Button("Shared.Delete", systemImage: "trash", role: .destructive) {
                            store.deleteSession(session)
                        }
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    private func activeSessionCard(_ session: IIDXPlaySession) -> some View {
        SessionCard(summary: IIDXSessionSummary(plays: store.plays)) {
            Text("Sessions.InProgress")
        } detail: {
            HStack(spacing: 6.0) {
                if bridge.heartRate > 0 {
                    Label("\(bridge.heartRate)", systemImage: "heart.fill")
                        .labelStyle(SessionCardLabelStyle())
                }
                Group {
                    if bridge.isPaused {
                        Text(Duration.seconds(bridge.pausedElapsed ?? 0).formatted(.time(pattern: .minuteSecond)))
                    } else {
                        Text(bridge.runningStart ?? session.startDate, style: .timer)
                    }
                }
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
            }
        }
        .environment(\.cardRailColor, .accentColor)
    }

    private func sessionCard(_ session: IIDXPlaySession) -> some View {
        SessionCard(summary: store.summaries[session.id] ?? IIDXSessionSummary()) {
            Text(session.startDate, format: dateFormat(for: session.startDate))
        } detail: {
            Text(verbatim: durationText(for: session))
        }
    }

    private func dateFormat(for date: Date) -> Date.FormatStyle {
        let format = Date.FormatStyle.dateTime.month().day().weekday()
        return Calendar.current.isDate(date, equalTo: .now, toGranularity: .year) ? format : format.year()
    }

    private func durationText(for session: IIDXPlaySession) -> String {
        let totalMinutes = Int(session.duration / 60.0)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return String(localized: "Sessions.Duration.Hours.\(hours)") + " " +
                String(localized: "Sessions.Duration.\(minutes)")
        }
        return String(localized: "Sessions.Duration.\(minutes)")
    }
}
