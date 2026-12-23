import SwiftUI

struct SessionsView: View {
    var store: IIDXSessionStore
    var game: Game

    @AppStorage("Sessions.Visible") private var visible = true
    @AppStorage("Sessions.Expanded") private var expanded = true

    var body: some View {
        if visible || store.activeSession != nil {
            VStack(spacing: DesignMetrics.gap) {
                AnalyticsSectionHeader(
                    title: "ViewTitle.Sessions",
                    isCollapsible: true,
                    isExpanded: expanded
                ) {
                    withAnimation(.smooth.speed(2.0)) { expanded.toggle() }
                } accessory: {
                    if store.activeSession == nil {
                        Button("Sessions.Start", systemImage: "play.fill") {
                            expanded = true
                            store.startSession(game: game)
                        }
                        .sectionHeaderButton()
                    } else {
                        Button("Sessions.InProgress", systemImage: "camera.fill") {
                            store.requestCapture()
                        }
                        .sectionHeaderButton()
                    }
                }
                if expanded {
                    let sessions = store.sessions.filter { $0.game == game && !$0.isActive }
                    if sessions.isEmpty && store.activeSession == nil {
                        Text("Sessions.History.Empty.Message")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal)
                    } else {
                        SessionCardsRow(store: store, sessions: sessions.sorted { $0.startDate > $1.startDate }) {
                            store.isActiveSessionMinimized = false
                        }
                    }
                }
            }
            .padding(.top, DesignMetrics.sectionGap)
            .task { store.loadSessions() }
            .onReceive(NotificationCenter.default.publisher(for: .externalDataChanged)
                .merge(with: NotificationCenter.default.publisher(for: .dataImported))) { _ in
                Task { await IIDXSessionSongInfo.shared.reload() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .playSessionDidChange)
                .merge(with: NotificationCenter.default.publisher(for: .capturedPlayDidChange))
                .receive(on: RunLoop.main)) { _ in store.loadSessions() }
        }
    }
}
