import SwiftUI

struct IIDXScoreViewer: View {

    @Environment(\.colorScheme) var colorScheme: ColorScheme
    @AppStorage(wrappedValue: true, "ScoresView.BeginnerLevelHidden") var isBeginnerLevelHidden: Bool

    @Environment(IIDXSessionStore.self) private var sessionStore: IIDXSessionStore?
    @State private var attempts: [IIDXCapturedPlay] = []
    @AppStorage("Global.IIDX.Version") private var version = IIDXVersion.zinrai

    var songRecord: IIDXSongRecord
    var noteCount: (IIDXSongRecord, IIDXLevel) -> Int?
    var initialLevel: IIDXLevel

    @State private var selectedLevel: IIDXLevel = .all
    @State private var radarDataByLevel: [String: ChartRadarData] = [:]

    private let radarFetcher = IIDXReader()

    var availableLevels: [IIDXLevel] {
        var levels: [IIDXLevel] = []
        if !isBeginnerLevelHidden, songRecord.beginnerScore.difficulty != 0 {
            levels.append(.beginner)
        }
        if songRecord.normalScore.difficulty != 0 { levels.append(.normal) }
        if songRecord.hyperScore.difficulty != 0 { levels.append(.hyper) }
        if songRecord.anotherScore.difficulty != 0 { levels.append(.another) }
        if songRecord.leggendariaScore.difficulty != 0 { levels.append(.leggendaria) }
        return levels
    }

    private var notesGame: Game {
        Game.stored == .iidxInfinitas ? .iidxInfinitas : .iidxArcade
    }

    var body: some View {
        List {
            Section {
                header()
            }
            .sectionStyle()
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            if selectedLevel == .beginner,
               !isBeginnerLevelHidden, songRecord.beginnerScore.difficulty != 0 {
                IIDXScoreSection(songTitle: songRecord.title, songRecord: songRecord, score: songRecord.beginnerScore,
                             noteCount: noteCount(songRecord, .beginner),
                             playType: .single,
                             chartRadarData: radarDataByLevel["SP-0"])
            }
            if selectedLevel == .normal,
               songRecord.normalScore.difficulty != 0 {
                IIDXScoreSection(songTitle: songRecord.title, songRecord: songRecord, score: songRecord.normalScore,
                             noteCount: noteCount(songRecord, .normal),
                             playType: songRecord.playType,
                             chartRadarData: radarDataByLevel[radarKey(songRecord.playType, 1)])
            }
            if selectedLevel == .hyper,
               songRecord.hyperScore.difficulty != 0 {
                IIDXScoreSection(songTitle: songRecord.title, songRecord: songRecord, score: songRecord.hyperScore,
                             noteCount: noteCount(songRecord, .hyper),
                             playType: songRecord.playType,
                             chartRadarData: radarDataByLevel[radarKey(songRecord.playType, 2)])
            }
            if selectedLevel == .another,
               songRecord.anotherScore.difficulty != 0 {
                IIDXScoreSection(songTitle: songRecord.title, songRecord: songRecord, score: songRecord.anotherScore,
                             noteCount: noteCount(songRecord, .another),
                             playType: songRecord.playType,
                             chartRadarData: radarDataByLevel[radarKey(songRecord.playType, 3)])
            }
            if selectedLevel == .leggendaria,
               songRecord.leggendariaScore.difficulty != 0 {
                IIDXScoreSection(songTitle: songRecord.title, songRecord: songRecord, score: songRecord.leggendariaScore,
                             noteCount: noteCount(songRecord, .leggendaria),
                             playType: songRecord.playType,
                             chartRadarData: radarDataByLevel[radarKey(songRecord.playType, 4)])
            }
            if availableLevels.contains(selectedLevel) {
                ChartNotesSection(
                    game: notesGame,
                    title: songRecord.title,
                    chart: ChartNote.iidxChart(playType: songRecord.playType, level: selectedLevel),
                    showsPlaySettings: true
                )
            }
            if let sessionStore, !attempts.isEmpty {
                Section {
                    ForEach(attempts) { play in
                        NavigationLink {
                            CapturedPlayScoreView(store: sessionStore, play: play,
                                history: attempts.filter { $0.captureDate < play.captureDate })
                        } label: {
                            IIDXAttemptRow(play: play)
                        }
                        .listRowInsets(EdgeInsets(top: 0.0, leading: 0.0, bottom: 0.0, trailing: 16.0))
                    }
                } header: {
                    Text("ViewTitle.Sessions")
                        .sectionListHeader()
                }
                .clearSection()
            }
        }
        .task(id: selectedLevel) { await loadAttempts() }
        .onReceive(NotificationCenter.default.publisher(for: .capturedPlayDidChange)) { _ in
            Task { await loadAttempts() }
        }
        .listStyle(.plain)
        .listSectionSpacing(0.0)
        .environment(\.defaultMinListRowHeight, 0.0)
        .scrollDismissesKeyboard(.interactively)
        .navigator("ViewTitle.Scores.Song", group: true, inline: true)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 0.0, for: .scrollContent)
        .contentMargins(.bottom, 72.0, for: .scrollContent)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Spacer()
            }
            versionNumberToolbarItem()
        }
        .safeAreaInset(edge: .bottom, spacing: 0.0) {
            difficultySwitcher()
                .padding(.horizontal, 20.0)
                .padding(.bottom, 8.0)
                .hiddenWhileKeyboardVisible()
        }
        .task {
            await loadRadarData()
        }
        .onAppear {
            if selectedLevel == .all {
                if initialLevel != .all, availableLevels.contains(initialLevel) {
                    selectedLevel = initialLevel
                } else {
                    selectedLevel = availableLevels.last ?? .all
                }
            }
        }
    }

    private func loadAttempts() async {
        attempts = []
        guard Game.stored.supportsSessions, version == .zinrai, selectedLevel != .all else { return }
        let level = selectedLevel
        let title = songRecord.titleCompact()
        let style = songRecord.playType
        let difficulty = songRecord.score(for: level)?.difficulty
        let results = await Task.detached(priority: .userInitiated) {
            IIDXPlaySessionsDatabase.shared.reviewedPlays(playType: style).filter {
                $0.songTitle?.compact == title && $0.level == level && $0.difficulty == difficulty
            }
        }.value
        guard !Task.isCancelled, selectedLevel == level else { return }
        attempts = results
    }

    private func header() -> some View {
        VStack(alignment: .center, spacing: 8.0) {
            IIDXSongTitleBlock(
                genre: songRecord.genre,
                title: songRecord.title,
                artist: songRecord.artist,
                version: songRecord.version,
                isLeggendaria: selectedLevel == .leggendaria
            )
            Divider()
            HStack {
                Text("""
Scores.Viewer.LastPlayDate.\(songRecord.lastPlayDate.formatted(date: .long, time: .shortened))
""")
                .foregroundStyle(.tertiary)
            }
            .font(.caption2)
        }
        .padding(.top, 8.0)
        .padding(.bottom, 8.0)
        .padding([.leading, .trailing], 20.0)
    }

    @ViewBuilder
    private func difficultySwitcher() -> some View {
        let segments: [DifficultySegmentedPicker<IIDXLevel>.Segment] = availableLevels.map { level in
            DifficultySegmentedPicker<IIDXLevel>.Segment(
                tag: level,
                number: String(difficultyNumber(for: level)),
                name: Text(LocalizedStringKey(level.rawValue)),
                color: difficultyColor(for: level)
            )
        }
        DifficultySegmentedPicker(segments: segments, selection: $selectedLevel)
            .padding(.top, 4.0)
    }

    private func difficultyNumber(for level: IIDXLevel) -> Int {
        switch level {
        case .beginner: return songRecord.beginnerScore.difficulty
        case .normal: return songRecord.normalScore.difficulty
        case .hyper: return songRecord.hyperScore.difficulty
        case .another: return songRecord.anotherScore.difficulty
        case .leggendaria: return songRecord.leggendariaScore.difficulty
        default: return 0
        }
    }

    private func difficultyColor(for level: IIDXLevel) -> Color {
        switch level {
        case .beginner: return .green
        case .normal: return .blue
        case .hyper: return .orange
        case .another: return .red
        case .leggendaria: return .purple
        default: return .accent
        }
    }

    private func radarKey(_ playType: IIDXPlayType, _ difficulty: Int) -> String {
        let playTypePrefix = playType == .single ? "SP" : "DP"
        return "\(playTypePrefix)-\(difficulty)"
    }

    private func loadRadarData() async {
        let difficulties = [
            (IIDXPlayType.single, 0, songRecord.beginnerScore.difficulty),
            (songRecord.playType, 1, songRecord.normalScore.difficulty),
            (songRecord.playType, 2, songRecord.hyperScore.difficulty),
            (songRecord.playType, 3, songRecord.anotherScore.difficulty),
            (songRecord.playType, 4, songRecord.leggendariaScore.difficulty)
        ]

        var results: [String: ChartRadarData] = [:]
        for (playType, bm2dxDifficulty, chartDifficulty) in difficulties {
            guard chartDifficulty != 0 else { continue }
            if let data = await radarFetcher.fetchChartRadarData(
                title: songRecord.title,
                playType: playType,
                difficulty: bm2dxDifficulty
            ) {
                results[radarKey(playType, bm2dxDifficulty)] = data
            }
        }

        await MainActor.run {
            radarDataByLevel = results
        }
    }

    @ToolbarContentBuilder
    func versionNumberToolbarItem() -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            versionNumberToolbarItemContent()
        }
        .sharedBackgroundVisibility(.hidden)
    }

    @ViewBuilder
    func versionNumberToolbarItemContent() -> some View {
        Group {
            if let iidxVersion = IIDXVersion.marketingNames[songRecord.version] {
                IIDXVersionBadge(version: iidxVersion)
                    .italic(false)
            } else {
                Text(songRecord.version)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .fontWeight(.heavy)
        .italic()
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
