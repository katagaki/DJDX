import SwiftUI

struct SDVXScoresView<Header: View>: View {

    @EnvironmentObject var navigationManager: NavigationManager

    @ViewBuilder var header: Header
    @Binding var isEditingAnalytics: Bool

    @AppStorage(wrappedValue: SDVXVersion.nabla, "Global.SDVX.Version") var sdvxVersion: SDVXVersion
    @AppStorage(wrappedValue: true, "SDVXScoresView.ScoreAvailableOnlyFilter") var isShowingOnlyPlayedCharts: Bool
    @AppStorage(wrappedValue: SDVXSortMode.title, "SDVXScoresView.SortMode") var sortMode: SDVXSortMode
    @AppStorage(wrappedValue: SortOrder.ascending, "SDVXScoresView.SortOrder") var sortOrder: SortOrder
    @AppStorage(wrappedValue: [], "SDVXScoresView.DifficultyFilters") var difficultiesToShow: Set<SDVXDifficulty>
    @AppStorage(wrappedValue: [], "SDVXScoresView.LevelFilters") var levelBucketsToShow: Set<Double>
    @AppStorage(wrappedValue: [], "SDVXScoresView.ClearTypeFilters") var clearTypesToShow: Set<SDVXClearType>
    @AppStorage(wrappedValue: [], "SDVXScoresView.GradeFilters") var gradesToShow: Set<SDVXGrade>
    @AppStorage(wrappedValue: 0, "SDVXScoresView.ScoreBelowFilter") var scoreBelow: Int

    var isScoreDataExpandedKey: String = "SDVXScoresView.ScoreDataExpanded"
    @State var isScoreDataExpanded: Bool
    @AppStorage(wrappedValue: true, AnalyticsSectionVisibility.scoreDataKey) var isScoreDataVisible: Bool

    @State var dataState: DataState = .initializing
    @State var records: [SDVXSongRecord] = []
    @State var provisional: [String: Int] = [:]
    @State var searchTerm: String = ""
    @State var isShowingFilterSheet: Bool = false
    @State var isShowingShareCard: Bool = false

    @Namespace var sdvxNamespace

    let fetcher = SDVXReader()

    init(isEditingAnalytics: Binding<Bool> = .constant(false), @ViewBuilder header: () -> Header) {
        self.header = header()
        self._isEditingAnalytics = isEditingAnalytics
        self.isScoreDataExpanded = (UserDefaults.standard.object(
            forKey: isScoreDataExpandedKey
        ) as? Bool) ?? true
    }

    var filteredRecords: [SDVXSongRecord] {
        var result = records
        if !searchTerm.isEmpty {
            let term = searchTerm.lowercased()
            result = result.filter { $0.title.lowercased().contains(term) }
        }
        let filters = filters
        return result.filter { filters.matches($0) }
    }

    var filters: SDVXFilterOptions {
        SDVXFilterOptions(onlyPlayedCharts: isShowingOnlyPlayedCharts,
                          difficulties: difficultiesToShow,
                          levelBuckets: levelBucketsToShow,
                          clearTypes: clearTypesToShow,
                          grades: gradesToShow,
                          scoreBelow: scoreBelow)
    }

    func siblingCharts(of record: SDVXSongRecord) -> [SDVXSongRecord] {
        records
            .filter { $0.titleCompact() == record.titleCompact() }
            .sorted { lhs, rhs in
                let lhsRank = SDVXDifficulty.sorted.firstIndex(of: lhs.difficultyEnum) ?? Int.max
                let rhsRank = SDVXDifficulty.sorted.firstIndex(of: rhs.difficultyEnum) ?? Int.max
                return lhsRank < rhsRank
            }
    }

    var availableLevelBuckets: [Double] {
        Set(records.map { SDVXFilterOptions.levelBucket($0.level) }).sorted()
    }

    var sortedRecords: [SDVXSongRecord] {
        let base = filteredRecords
        let sorted: [SDVXSongRecord]
        switch sortMode {
        case .title:
            sorted = base.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .clearType:
            sorted = base.sorted { lhs, rhs in
                let lhsRank = clearRank(lhs)
                let rhsRank = clearRank(rhs)
                if lhsRank != rhsRank { return lhsRank > rhsRank }
                return lhs.highScore > rhs.highScore
            }
        case .score:
            sorted = base.sorted { lhs, rhs in
                if lhs.highScore != rhs.highScore { return lhs.highScore < rhs.highScore }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        case .level:
            sorted = base.sorted { lhs, rhs in
                let lhsLevel = Double(lhs.level) ?? 0.0
                let rhsLevel = Double(rhs.level) ?? 0.0
                if lhsLevel != rhsLevel { return lhsLevel < rhsLevel }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        }
        let ordered = sortOrder == .ascending ? sorted : sorted.reversed()
        guard sortMode == .clearType else { return ordered }
        let hasClear = { (record: SDVXSongRecord) in
            clearRank(record) < SDVXClearType.sortedWithoutNoPlay.count
        }
        return ordered.filter(hasClear) + ordered.filter { !hasClear($0) }
    }

    func clearRank(_ record: SDVXSongRecord) -> Int {
        SDVXClearType.sorted.firstIndex(of: record.clearTypeEnum) ?? SDVXClearType.sorted.count
    }

    @ViewBuilder var filterControl: some View {
        Button("Shared.Filter", systemImage: "line.3.horizontal.decrease") {
            isShowingFilterSheet = true
        }
        .matchedTransitionSource(id: "SDVXScoreFilterSheet", in: sdvxNamespace)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0.0) {
                if searchTerm.isEmpty {
                    header
                    if !isEditingAnalytics, isScoreDataVisible {
                        AnalyticsSectionHeader(
                            title: "Analytics.Section.ScoreData",
                            isCollapsible: true,
                            isExpanded: isScoreDataExpanded
                        ) {
                            withAnimation(.smooth.speed(2.0)) { isScoreDataExpanded.toggle() }
                            UserDefaults.standard.set(isScoreDataExpanded, forKey: isScoreDataExpandedKey)
                        } accessory: {
                            if !sortedRecords.isEmpty {
                                Button("ShareCard.Title", systemImage: "square.and.arrow.up") {
                                    isShowingShareCard = true
                                }
                                .sectionHeaderButton()
                            }
                        }
                        .padding(.top, DesignMetrics.sectionGap)
                        .padding(.bottom, isScoreDataExpanded ? 8.0 : 0.0)
                        if isScoreDataExpanded {
                            Divider()
                        }
                    }
                }
                if !isEditingAnalytics, (isScoreDataVisible && isScoreDataExpanded) || !searchTerm.isEmpty {
                    let sortedRecords = sortedRecords
                    LazyVStack(spacing: 0.0) {
                        ForEach(sortedRecords, id: \.self) { record in
                            Button {
                                navigationManager.push(SDVXScoresPath.scoreViewer(songRecord: record))
                            } label: {
                                scoreRow(record)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            Divider()
                                .padding(.leading, 16.0)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background {
            AppBackgroundGradient()
        }
        .searchable(text: $searchTerm, prompt: "Scores.Search.Prompt")
        .refreshable {
            NotificationCenter.default.post(name: .profileRefreshRequested, object: nil)
            await reload()
        }
        .toolbar {
            DefaultToolbarItem(kind: .search, placement: .bottomBar)
            ToolbarSpacer(UIDevice.current.userInterfaceIdiom == .pad ? .flexible : .fixed, placement: .bottomBar)
            ToolbarItemGroup(placement: .bottomBar) {
                filterControl
            }
        }
        .sheet(isPresented: $isShowingFilterSheet) {
            SDVXScoreFilterSheet(
                sortMode: $sortMode.animation(.smooth.speed(2.0)),
                sortOrder: $sortOrder.animation(.smooth.speed(2.0)),
                isShowingOnlyPlayedCharts: $isShowingOnlyPlayedCharts.animation(.smooth.speed(2.0)),
                difficultiesToShow: $difficultiesToShow.animation(.smooth.speed(2.0)),
                levelBucketsToShow: $levelBucketsToShow.animation(.smooth.speed(2.0)),
                clearTypesToShow: $clearTypesToShow.animation(.smooth.speed(2.0)),
                gradesToShow: $gradesToShow.animation(.smooth.speed(2.0)),
                scoreBelow: $scoreBelow.animation(.smooth.speed(2.0)),
                availableLevelBuckets: availableLevelBuckets,
                onReset: {}
            )
            .navigationTransition(.zoom(sourceID: "SDVXScoreFilterSheet", in: sdvxNamespace))
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.hidden)
            .interactiveDismissDisabled()
        }
        .background {
            if dataState == .presenting && records.isEmpty {
                ContentUnavailableView("Shared.NoData", systemImage: "questionmark.square.dashed")
            }
        }
        .sheet(isPresented: $isShowingShareCard) {
            ShareCardComposer(
                game: .soundVoltex,
                profile: .sdvx(),
                entries: sortedRecords.map { ShareCardEntry(sdvxSongRecord: $0) }
            )
        }
        .navigationDestination(for: SDVXScoresPath.self) { viewPath in
            switch viewPath {
            case .scoreViewer(let songRecord):
                SDVXScoreViewer(songRecords: siblingCharts(of: songRecord),
                                initialDifficulty: songRecord.difficultyEnum)
            case .chartViewer(let chart):
                SDVXInChartViewer(chart: chart)
            }
        }
        .task {
            if dataState == .initializing {
                await reload()
            }
        }
        .onChange(of: sdvxVersion) { _, _ in
            Task { await reload() }
        }
        .onChange(of: isShowingOnlyPlayedCharts) { _, _ in
            Task { await reload() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .capturedPlayDidChange)
            .merge(with: NotificationCenter.default.publisher(for: .playSessionDidChange))
            .debounce(for: .seconds(0.4), scheduler: RunLoop.main)) { _ in
            Task { await reload() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dataImported)) { _ in
            Task { await reload() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .externalDataChanged)) { _ in
            Task { await reload() }
        }
    }

    func scoreRow(_ record: SDVXSongRecord) -> some View {
        let baseline = provisional[SDVXUnifiedScores.key(for: record)]
        return SDVXScoreRow(namespace: sdvxNamespace, record: record) {
            if let baseline {
                HStack(spacing: 4.0) {
                    Image(systemName: "camera.fill")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Scores.SessionBest")
                    if baseline > 0, record.highScore > baseline {
                        Text("Analytics.NewHighScore.\(record.highScore - baseline)")
                            .foregroundStyle(.orange)
                    }
                }
            }
        }
    }

    func reload() async {
        dataState = .loading
        let latest = await fetcher.unifiedSongRecords(
            for: sdvxVersion,
            includeUnplayedCatalog: !isShowingOnlyPlayedCharts
        )
        await MainActor.run {
            withAnimation(.smooth.speed(2.0)) {
                records = latest.records
                provisional = latest.provisional
                dataState = .presenting
            }
        }
    }
}
