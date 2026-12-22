import SwiftUI
import UIKit

struct SessionDetailView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var store: IIDXSessionStore
    var session: IIDXPlaySession

    @State private var plays: [IIDXCapturedPlay] = []
    @State private var isSummaryExpanded: Bool = true
    @State private var isHeartRateExpanded: Bool = true
    @State private var isPlaysExpanded: Bool = true
    @State private var isConfirmingExport: Bool = false
    @State private var fileExport: SessionFileExportRequest?
    @State private var photoAlert: PhotoExportAlert?
    @State private var hasSongNames: Bool = true
    @State private var personalBestCount: Int = 0
    @State private var isPresentingExternalDataSources: Bool = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 20.0) {
                summarySection
                heartRateSection
                playsSection
            }
            .padding(.vertical, 8.0)
        }
        .scrollContentBackground(.hidden)
        .background {
            AppBackgroundGradient()
        }
        .navigationTitle(Text(session.startDate, format: .dateTime.year().month().day()))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !plays.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sessions.Export.All", systemImage: "square.and.arrow.up.on.square") {
                        isConfirmingExport = true
                    }
                    .confirmationDialog(
                        "Sessions.Export.All.Confirm",
                        isPresented: $isConfirmingExport,
                        titleVisibility: .visible
                    ) {
                        Button("Sessions.Photos.Save") {
                            exportAllToPhotos()
                        }
                        Button("Sessions.Files.Save") {
                            exportAllToFiles()
                        }
                        Button("Shared.Cancel", role: .cancel) {}
                    }
                }
            }
        }
        .onAppear { plays = store.plays(for: session) }
        .onReceive(NotificationCenter.default.publisher(for: .capturedPlayDidChange)
            .receive(on: RunLoop.main)) { _ in
            plays = store.plays(for: session)
        }
        .task { hasSongNames = await IIDXReader().hasSessionSongNames() }
        .task(id: plays.map(\.personalBestKey)) { await loadPersonalBestCount() }
        .onReceive(NotificationCenter.default.publisher(for: .externalDataChanged)
            .merge(with: NotificationCenter.default.publisher(for: .dataImported))) { _ in
            Task {
                hasSongNames = await IIDXReader().hasSessionSongNames()
                await loadPersonalBestCount()
            }
        }
        .sheet(isPresented: $isPresentingExternalDataSources) {
            NavigationStack { MoreExternalDataSources() }
        }
        .sheet(item: $fileExport) { request in
            SessionDocumentExporter(urls: request.urls) {
                fileExport = nil
            }
            .ignoresSafeArea()
        }
        .alert(item: $photoAlert) { alert in
            switch alert {
            case .saved:
                return Alert(title: Text("Sessions.Photos.Saved"), dismissButton: .default(Text("Shared.OK")))
            case .failed:
                return Alert(title: Text("Sessions.Photos.Failed"), dismissButton: .default(Text("Shared.OK")))
            case .denied:
                return Alert(
                    title: Text("Sessions.Photos.Denied.Title"),
                    message: Text("Sessions.Photos.Denied.Message"),
                    dismissButton: .default(Text("Shared.OK"))
                )
            }
        }
    }

    private func loadPersonalBestCount() async {
        let session = session
        let plays = plays
        let count = await Task.detached {
            let reader = IIDXReader()
            let startOfDay = Calendar.current.startOfDay(for: session.startDate)
            guard let group = await reader.importGroups(for: .zinrai).last(where: { $0.importDate < startOfDay })
            else { return 0 }
            let earlier = [IIDXPlayType.single, .double]
                .flatMap { IIDXPlaySessionsDatabase.shared.reviewedPlays(playType: $0) }
                .filter { $0.sessionID != session.id && $0.captureDate < session.startDate }
            let baseline = IIDXUnifiedScores.merge(
                imports: await reader.songRecords(for: group.id), plays: earlier, metadata: [:]
            )
            return IIDXUnifiedScores.improvedChartCount(baseline: baseline.records, plays: plays)
        }.value
        guard !Task.isCancelled else { return }
        personalBestCount = count
    }

    private func exportAllToPhotos() {
        let filenames = plays.map(\.rawImageFilename)
        Task {
            let images: [UIImage] = await Task.detached {
                filenames.compactMap { IIDXSessionImageStore.shared.image(for: $0) }
            }.value
            switch await SessionPhotoExporter.save(images) {
            case .saved: photoAlert = .saved
            case .denied: photoAlert = .denied
            case .failed: photoAlert = .failed
            }
        }
    }

    private func exportAllToFiles() {
        let filenames = plays.map(\.rawImageFilename)
        let urls = SessionFileExporter.exportURLs(for: filenames, date: session.startDate)
        guard !urls.isEmpty else {
            photoAlert = .failed
            return
        }
        fileExport = SessionFileExportRequest(urls: urls)
    }

    private enum PhotoExportAlert: Int, Identifiable {
        case saved, denied, failed
        var id: Int { rawValue }
    }

    private var summarySection: some View {
        VStack(spacing: 12.0) {
            AnalyticsSectionHeader(
                title: "Sessions.Detail.Summary",
                isCollapsible: true,
                isExpanded: isSummaryExpanded
            ) {
                withAnimation(.smooth.speed(2.0)) { isSummaryExpanded.toggle() }
            }
            if isSummaryExpanded {
                summaryCards
            }
        }
    }

    @ViewBuilder
    private var heartRateSection: some View {
        let points = heartRatePoints
        if !points.isEmpty {
            VStack(spacing: 12.0) {
                AnalyticsSectionHeader(
                    title: "Sessions.Detail.HeartRate",
                    isCollapsible: true,
                    isExpanded: isHeartRateExpanded
                ) {
                    withAnimation(.smooth.speed(2.0)) { isHeartRateExpanded.toggle() }
                }
                if isHeartRateExpanded {
                    NavigationLink {
                        SessionHeartRateDetailView(session: session, plays: plays)
                    } label: {
                        SessionHeartRateGraph(session: session, points: points)
                            .padding(.horizontal)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var heartRatePoints: [SessionHeartRatePoint] {
        plays.compactMap { play in
            guard let min = play.minHeartRate, let max = play.maxHeartRate else { return nil }
            return SessionHeartRatePoint(id: play.id, date: play.captureDate, min: min, max: max)
        }
        .sorted { $0.date < $1.date }
    }

    private var playsSection: some View {
        VStack(spacing: 12.0) {
            AnalyticsSectionHeader(
                title: "Sessions.History.Plays",
                isCollapsible: true,
                isExpanded: isPlaysExpanded
            ) {
                withAnimation(.smooth.speed(2.0)) { isPlaysExpanded.toggle() }
            }
            if isPlaysExpanded {
                if plays.isEmpty {
                    Text("Sessions.Empty.Title")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 24.0)
                } else {
                    if !hasSongNames {
                        SessionsNoticeRow(
                            systemImage: "exclamationmark.triangle.fill",
                            color: .orange,
                            title: "Sessions.DataSource.Warning.Title",
                            message: "Sessions.DataSource.Warning.Message"
                        ) {
                            isPresentingExternalDataSources = true
                        }
                        .padding(.horizontal)
                    }
                    VStack(spacing: 0.0) {
                        Divider()
                        ForEach(plays.reversed()) { play in
                            NavigationLink {
                                playDestination(for: play)
                            } label: {
                                CapturedPlayRow(play: play)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Shared.Delete", systemImage: "trash", role: .destructive) {
                                    deletePlay(play)
                                }
                            }
                            Divider()
                        }
                    }
                }
            }
        }
    }

    private func playDestination(for play: IIDXCapturedPlay) -> some View {
        CapturedPlayDestination(store: store, play: play)
    }

    private func deletePlay(_ play: IIDXCapturedPlay) {
        store.deletePlay(play)
        plays = store.plays(for: session)
    }

    private var fillsCardHeight: Bool { !dynamicTypeSize.isAccessibilitySize }

    private var summaryCards: some View {
        VStack(spacing: DesignMetrics.gap) {
            cardRow {
                SessionDateCard(session: session, fillsHeight: fillsCardHeight)
                SessionElapsedCard(session: session, playCount: plays.count,
                                   personalBestCount: personalBestCount, fillsHeight: fillsCardHeight)
            }
            if !plays.isEmpty {
                cardRow {
                    breakdownCard("Sessions.Detail.DJLevelBreakdown", items: djLevelItems)
                    breakdownCard("Sessions.Detail.ClearTypeBreakdown", items: clearTypeItems)
                }
            }
        }
        .padding(.horizontal)
    }

    private func cardRow(@ViewBuilder content: () -> some View) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DesignMetrics.gap))
            : AnyLayout(HStackLayout(alignment: .top, spacing: DesignMetrics.gap))
        return layout { content() }
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func breakdownCard(_ title: LocalizedStringKey, items: [BreakdownBarItem]) -> some View {
        if !items.isEmpty {
            IIDXChartCard(title: Text(title), fillsHeight: fillsCardHeight) {
                BreakdownBarView(items: items, isCompact: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(title))
            .accessibilityValue(Text(verbatim: items.map { "\($0.label) \($0.count)" }.joined(separator: ", ")))
        }
    }

    private var djLevelItems: [BreakdownBarItem] {
        IIDXDJLevel.sorted.reversed().compactMap { level in
            let count = plays.filter { $0.djLevel == level.rawValue }.count
            guard count > 0 else { return nil }
            return BreakdownBarItem(
                label: level.rawValue,
                count: count,
                color: IIDXDJLevel.color(for: level.rawValue),
                metallicLabel: .djLevel(level.rawValue)
            )
        }
    }

    private var clearTypeItems: [BreakdownBarItem] {
        IIDXClearType.sortedWithoutNoPlay.compactMap { clearType in
            let count = plays.filter { $0.clearType == clearType.rawValue }.count
            guard count > 0 else { return nil }
            return BreakdownBarItem(
                label: IIDXClearType.abbreviation(for: clearType.rawValue),
                count: count,
                color: IIDXClearType.color(for: clearType.rawValue),
                metallicLabel: .clearType(clearType.rawValue,
                                          label: IIDXClearType.abbreviation(for: clearType.rawValue)),
                isFullCombo: clearType == .fullComboClear
            )
        }
    }
}

private extension IIDXCapturedPlay {
    var personalBestKey: [String] {
        [id, state.rawValue, songTitle ?? "", level.rawValue, playType.rawValue,
         String(difficulty), String(exScore), clearType]
    }
}

private struct CapturedPlayDestination: View {
    var store: IIDXSessionStore
    var play: IIDXCapturedPlay

    @State private var showsScore: Bool?

    var body: some View {
        Group {
            if showsScore ?? play.hasConfidentResult {
                CapturedPlayScoreView(store: store, play: play)
            } else {
                CapturedPlayDetailView(store: store, play: play)
            }
        }
        .onAppear {
            if showsScore == nil { showsScore = play.hasConfidentResult }
        }
    }
}
