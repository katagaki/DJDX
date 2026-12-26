import SwiftUI
import UIKit

struct SessionDetailView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var store: IIDXSessionStore
    var session: IIDXPlaySession

    @State private var plays: [CapturedPlay] = []
    @State private var isSummaryExpanded: Bool = true
    @State private var isPlaysExpanded: Bool = true
    @State private var isConfirmingExport: Bool = false
    @State private var fileExport: SessionFileExportRequest?
    @State private var photoAlert: PhotoExportAlert?
    @State private var heartRateSamples: [SessionHeartRateSample] = []
    @State private var hasSongNames: Bool = true
    @State private var isPresentingExternalDataSources: Bool = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 20.0) {
                summarySection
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
        .task {
            let loaded = await session.heartRateSamples()
            withAnimation(.smooth) { heartRateSamples = loaded }
        }
        .task { await loadSongNameStatus() }
        .onReceive(NotificationCenter.default.publisher(for: .externalDataChanged)
            .merge(with: NotificationCenter.default.publisher(for: .dataImported))) { _ in
            Task { await loadSongNameStatus() }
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

    private func loadSongNameStatus() async {
        hasSongNames = switch session.game {
        case .soundVoltex: await SDVXReader().hasSessionSongNames()
        default: await IIDXReader().hasSessionSongNames()
        }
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
    private var heartRateCard: some View {
        let points = heartRatePoints
        if !heartRateSamples.isEmpty || !points.isEmpty {
            NavigationLink {
                SessionHeartRateDetailView(session: session, plays: plays, points: points)
            } label: {
                SessionHeartRateCard(samples: heartRateSamples, points: points)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    private var heartRatePoints: [SessionHeartRatePoint] {
        plays.compactMap { play in
            guard let heartRate = play.heartRate else { return nil }
            return SessionHeartRatePoint(id: play.id, date: play.captureDate, min: heartRate.min, max: heartRate.max)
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
                            message: session.game == .soundVoltex
                                ? "Sessions.DataSource.Warning.Message.SDVX"
                                : "Sessions.DataSource.Warning.Message"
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

    @ViewBuilder
    private func playDestination(for play: CapturedPlay) -> some View {
        switch play {
        case .iidx(let play):
            CapturedPlayDestination(isConfident: play.hasConfidentResult) {
                CapturedPlayScoreView(store: store, play: play)
            } editor: {
                CapturedPlayDetailView(store: store, play: play)
            }
        case .sdvx(let play):
            CapturedPlayDestination(isConfident: play.hasConfidentResult) {
                SDVXCapturedPlayScoreView(store: store, play: play)
            } editor: {
                SDVXCapturedPlayDetailView(store: store, play: play)
            }
        }
    }

    private func deletePlay(_ play: CapturedPlay) {
        store.deletePlay(play)
        plays = store.plays(for: session)
    }

    private var fillsCardHeight: Bool { !dynamicTypeSize.isAccessibilitySize }

    private var averageDuration: TimeInterval? {
        let others = store.sessions.filter {
            !$0.isActive && $0.id != session.id && $0.game == session.game
        }
        guard !others.isEmpty else { return nil }
        return others.map(\.duration).reduce(0.0, +) / Double(others.count)
    }

    private var summaryCards: some View {
        VStack(spacing: DesignMetrics.gap) {
            cardRow {
                SessionDateCard(session: session, fillsHeight: fillsCardHeight)
                SessionElapsedCard(session: session, playCount: plays.count,
                                   averageDuration: averageDuration, fillsHeight: fillsCardHeight)
            }
            if !plays.isEmpty {
                cardRow {
                    if session.game == .soundVoltex {
                        breakdownCard("Analytics.SDVX.GradeBreakdown", items: sdvxGradeItems)
                        breakdownCard("Analytics.SDVX.ClearBreakdown", items: sdvxClearTypeItems)
                    } else {
                        breakdownCard("Sessions.Detail.DJLevelBreakdown", items: djLevelItems)
                        breakdownCard("Sessions.Detail.ClearTypeBreakdown", items: clearTypeItems)
                    }
                }
            }
            heartRateCard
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

    private var iidxPlays: [IIDXCapturedPlay] {
        plays.compactMap { if case .iidx(let play) = $0 { play } else { nil } }
    }

    private var sdvxPlays: [SDVXCapturedPlay] {
        plays.compactMap { if case .sdvx(let play) = $0 { play } else { nil } }
    }

    private var sdvxGradeItems: [BreakdownBarItem] {
        SDVXGrade.sorted.compactMap { grade in
            let count = sdvxPlays.filter { $0.grade == grade }.count
            guard count > 0 else { return nil }
            return BreakdownBarItem(label: grade.rawValue, count: count,
                                    color: SDVXGrade.color(for: grade.rawValue)) { style in
                AnyView(Text(verbatim: grade.rawValue).font(.playline(style)).sdvxGradeText())
            }
        }
    }

    private var sdvxClearTypeItems: [BreakdownBarItem] {
        SDVXClearType.sortedWithoutNoPlay.compactMap { clearType in
            let count = sdvxPlays.filter { $0.clearType == clearType }.count
            guard count > 0 else { return nil }
            return BreakdownBarItem(label: clearType.abbreviation, count: count, color: clearType.color) { style in
                AnyView(Text(verbatim: clearType.abbreviation)
                    .font(.playline(style, weight: .regular))
                    .foregroundStyle(clearType.color))
            }
        }
    }

    private var djLevelItems: [BreakdownBarItem] {
        IIDXDJLevel.sorted.reversed().compactMap { level in
            let count = iidxPlays.filter { $0.djLevel == level.rawValue }.count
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

private struct CapturedPlayDestination<Score: View, Editor: View>: View {
    let isConfident: Bool
    @ViewBuilder let score: Score
    @ViewBuilder let editor: Editor

    @State private var showsScore: Bool?

    var body: some View {
        Group {
            if showsScore ?? isConfident {
                score
            } else {
                editor
            }
        }
        .onAppear {
            if showsScore == nil { showsScore = isConfident }
        }
    }
}
