import SwiftUI

struct SessionsView: View {
    var store: IIDXSessionStore

    @AppStorage("Sessions.Visible") private var visible = true
    @AppStorage("Sessions.Expanded") private var expanded = true
    @State private var isPresentingExternalDataSources = false
    @State private var hasSongNames = true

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
                            store.startSession()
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
                    if !hasSongNames && !store.sessions.isEmpty {
                        songNamesWarning.padding(.horizontal)
                    }
                    if store.sessions.isEmpty && store.activeSession == nil {
                        Text("Sessions.History.Empty.Message")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal)
                    } else {
                        SessionCardsRow(store: store, sessions: store.sessions.filter { !$0.isActive }
                            .sorted { $0.startDate > $1.startDate }) {
                            store.isActiveSessionMinimized = false
                        }
                    }
                }
            }
            .padding(.top, DesignMetrics.sectionGap)
            .task {
                store.loadSessions()
                hasSongNames = await IIDXReader().hasSessionSongNames()
            }
            .onReceive(NotificationCenter.default.publisher(for: .externalDataChanged)
                .merge(with: NotificationCenter.default.publisher(for: .dataImported))) { _ in
                Task {
                    hasSongNames = await IIDXReader().hasSessionSongNames()
                    await IIDXSessionSongInfo.shared.reload()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .playSessionDidChange)
                .merge(with: NotificationCenter.default.publisher(for: .capturedPlayDidChange))
                .receive(on: RunLoop.main)) { _ in store.loadSessions() }
            .sheet(isPresented: $isPresentingExternalDataSources) {
                NavigationStack { MoreExternalDataSources() }
            }
        }
    }

    var songNamesWarning: some View {
        SessionsNoticeRow(
            systemImage: "exclamationmark.triangle.fill",
            color: .orange,
            title: "Sessions.DataSource.Warning.Title",
            message: "Sessions.DataSource.Warning.Message"
        ) {
            isPresentingExternalDataSources = true
        }
    }
}
