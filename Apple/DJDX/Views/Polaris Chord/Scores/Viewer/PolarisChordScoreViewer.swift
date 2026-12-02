import SwiftUI

struct PolarisChordScoreViewer: View {

    @Environment(\.openURL) var openURL
    @Environment(\.colorScheme) var colorScheme

    var songRecords: [PolarisChordSongRecord]
    var initialDifficulty: PolarisChordDifficulty

    @State private var selectedDifficulty: PolarisChordDifficulty = .unknown
    @State private var rateHistory: [Date: Int] = [:]

    private let fetcher = PolarisChordReader()

    private static let rateGradient = LinearGradient(colors: [.cyan, .blue], startPoint: .top, endPoint: .bottom)

    private var songRecord: PolarisChordSongRecord {
        songRecords.first { $0.difficultyEnum == selectedDifficulty } ?? songRecords.first ?? PolarisChordSongRecord()
    }

    private var title: String {
        songRecords.first?.title ?? songRecord.title
    }

    private var hasGrade: Bool {
        songRecord.gradeEnum != .none && songRecord.gradeEnum != .unknown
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
            Section {
                headline()
                VStack(alignment: .leading, spacing: 8.0) {
                    SDVXDetailRow("CLEAR TYPE",
                                  value: songRecord.clearTypeEnum.rawValue.isEmpty
                                      ? "-" : songRecord.clearTypeEnum.rawValue,
                                  style: songRecord.clearTypeEnum.color)
                    SDVXDetailRow("SCORE", value: songRecord.score, style: Color.primary)
                }
            }
            .clearSection()
            Section {
                VStack(spacing: DesignMetrics.gap) {
                    if rateHistory.count >= 2 {
                        IIDXChartCard(title: Text("Sessions.Score.History")) {
                            ScoreHistoryChart(
                                history: rateHistory,
                                yDomain: ScoreHistoryChart.zoomedDomain(for: rateHistory, step: 100,
                                                                        upperBound: 10_000),
                                thresholds: Self.historyThresholds,
                                height: 140.0,
                                tint: .blue,
                                valueLabel: { String(format: "%.0f%%", Double($0) / 100.0) }
                            )
                        }
                    }
                    IIDXChartCard(title: Text("Scores.Viewer.Section.Reference")) {
                        chartActions()
                            .padding(.vertical, 6.0)
                    }
                }
            } header: {
                SectionListHeader(text: "Scores.Viewer.Section.Chart")
            }
            .clearSection()
            .listRowInsets(.vertical, 2.0)
            if selectedDifficulty != .unknown {
                ChartNotesSection(game: .polarisChord, title: title, chart: songRecord.difficulty)
            }
        }
        .listStyle(.plain)
        .listSectionSpacing(0.0)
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
        }
        .safeAreaInset(edge: .bottom, spacing: 0.0) {
            difficultySwitcher()
                .padding(.horizontal, 20.0)
                .padding(.bottom, 8.0)
                .hiddenWhileKeyboardVisible()
        }
        .onAppear {
            if selectedDifficulty == .unknown {
                selectedDifficulty = songRecords.contains(where: { $0.difficultyEnum == initialDifficulty })
                    ? initialDifficulty
                    : (songRecords.first?.difficultyEnum ?? .unknown)
            }
        }
        .task(id: selectedDifficulty) {
            rateHistory = await fetcher.achievementRateHistory(title: songRecord.title,
                                                               difficulty: songRecord.difficultyEnum)
        }
    }

    static let historyThresholds: [ScoreHistoryThreshold] = [
        (PolarisChordGrade.sssPlusPlus, 10_000.0, 0.7, Color.pink),
        (PolarisChordGrade.sssPlus, 9_951.0, 0.6, Color.pink),
        (PolarisChordGrade.sss, 9_901.0, 0.55, Color.cyan),
        (PolarisChordGrade.ss, 9_851.0, 0.45, Color.orange),
        (PolarisChordGrade.s, 9_801.0, 0.4, Color.orange),
        (PolarisChordGrade.aaa, 9_501.0, 0.35, Color.blue)
    ].map { grade, value, opacity, color in
        ScoreHistoryThreshold(label: grade.rawValue, value: value, color: color, opacity: opacity)
    }

    @ViewBuilder
    private func header() -> some View {
        Text(verbatim: title)
            .font(.title)
            .fontWeight(.heavy)
            .fontWidth(.compressed)
            .multilineTextAlignment(.center)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8.0)
            .padding(.horizontal, 20.0)
    }

    @ViewBuilder
    private func difficultySwitcher() -> some View {
        let segments: [DifficultySegmentedPicker<PolarisChordDifficulty>.Segment] = songRecords.map { record in
            DifficultySegmentedPicker<PolarisChordDifficulty>.Segment(
                tag: record.difficultyEnum,
                number: record.level.isEmpty ? "-" : record.level,
                name: Text(verbatim: record.difficultyEnum.rawValue),
                color: record.difficultyEnum.color
            )
        }
        DifficultySegmentedPicker(segments: segments, selection: $selectedDifficulty)
            .padding(.top, 4.0)
    }

    @ViewBuilder
    func headline() -> some View {
        HStack(spacing: 16.0) {
            if hasGrade {
                Text(verbatim: songRecord.grade)
                    .font(.playline(.title))
                    .foregroundStyle(AnyShapeStyle(songRecord.gradeEnum.style(colorScheme: colorScheme)))
            }
            Spacer()
            if !songRecord.achievementRate.isEmpty {
                Text(verbatim: "\(songRecord.achievementRate)%")
                    .font(.scoreline(.title))
                    .fontWidth(.standard)
                    .foregroundStyle(Self.rateGradient)
            }
        }
        .font(.title)
        .fontWidth(.expanded)
        .fontWeight(.black)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }

    @ViewBuilder
    func chartActions() -> some View {
        Button {
            openYouTube()
        } label: {
            VStack(spacing: 8.0) {
                Image(.listIconYouTube)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 26.0, height: 26.0)
                Text(verbatim: "YouTube")
                    .font(.caption)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    func openYouTube() {
        let searchQuery = "ポラリスコード \(songRecord.title) \(songRecord.difficulty)"
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let url = URL(string: "https://youtube.com/results?search_query=\(searchQuery)") {
            openURL(url)
        }
    }
}
