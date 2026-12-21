import Komponents
import SwiftUI

struct OnboardingBeforePreview: View {

    @Namespace private var namespace

    var body: some View {
        VStack(alignment: .leading, spacing: DesignMetrics.sectionGap) {
            OnboardingPreviewHeader(title: "Goals.Title")
            AnalyticsGoalCard(progress: OnboardingSample.goal)
            OnboardingPreviewHeader(title: "Analytics.Suggestions.NextDJLevel")
            OnboardingPreviewRows(items: OnboardingSample.suggestions) { sample in
                var row = IIDXScoreRow(namespace: namespace, songRecord: sample.record, level: sample.level,
                                       score: sample.score, scoreRate: sample.scoreRate) {
                    AnalyticsSuggestionTarget(isInline: true) {
                        IIDXMetallicText.djLevel(sample.target)
                        AnalyticsSuggestionGain(text: "-\(sample.delta)")
                    }
                }
                row.showsGenre = false
                row.showsScore = false
                row.showsLastPlayDate = false
                row.isAccessoryInline = true
                return row
            }
        }
    }
}

struct OnboardingAfterPreview: View {
    var body: some View {
        VStack(alignment: .leading, spacing: DesignMetrics.sectionGap) {
            OnboardingPreviewHeader(title: "ImportSummary.PersonalBests")
            OnboardingPreviewRows(items: OnboardingSample.personalBests) { entry in
                ImportSummaryEntryRow(entry: entry, game: .iidx)
            }
        }
    }
}

struct OnboardingSharePreview: View {

    @AppStorage(wrappedValue: IIDXVersion.zinrai, "Global.IIDX.Version") var iidxVersion: IIDXVersion

    @State private var cardSize: CGSize = .zero
    @State private var availableWidth: CGFloat = 0.0

    private var scale: CGFloat {
        guard cardSize.width > 0.0, availableWidth > 0.0 else { return 1.0 }
        return min(availableWidth / cardSize.width, 1.0)
    }

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: cardSize.height * scale)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { availableWidth = $0 }
            .overlay(alignment: .top) {
                ShareCardView(
                    game: .iidxArcade,
                    profile: nil,
                    entries: OnboardingSample.shareEntries(iidxVersion: iidxVersion),
                    playStyle: IIDXPlayType.single.displayName(),
                    background: .gradient(.accent),
                    photo: nil,
                    accentColor: .accent
                )
                .clipShape(.rect(cornerRadius: 16.0))
                .fixedSize()
                .onGeometryChange(for: CGSize.self, of: \.size) { cardSize = $0 }
                .scaleEffect(scale, anchor: .top)
            }
    }
}

struct OnboardingDataPreview: View {

    @AppStorage(wrappedValue: IIDXVersion.zinrai, "Global.IIDX.Version") private var iidxVersion: IIDXVersion
    private let prefetcher = ExternalDataPrefetcher.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10.0) {
            OnboardingPreviewHeader(title: "More.ExternalData.Header")
            OnboardingPreviewRows(items: ExternalDataPrefetcher.orderedSources) { source in
                row(for: source)
            }
        }
    }

    private func row(for source: ExternalDataSourceID) -> some View {
        let status = prefetcher.status(for: source)
        return HStack(spacing: 12.0) {
            VStack(alignment: .leading, spacing: 2.0) {
                Text(siteTitle(for: source))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                siteDetail(for: source)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8.0)
            switch status {
            case .idle:
                ProgressView()
                    .controlSize(.small)
            case .downloading(let progress):
                if progress > 0.0 && progress < 1.0 {
                    ProgressDonut(progress: progress, lineWidth: 2.5, tint: .accent, size: 20.0)
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
            case .completed(let count):
                HStack(spacing: 6.0) {
                    Text(verbatim: count.formatted())
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18.0))
                        .foregroundStyle(.green)
                }
            case .failed:
                Button {
                    prefetcher.retry(source, iidxVersion: iidxVersion)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12.0, weight: .semibold))
                        .frame(width: 20.0, height: 20.0)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .controlSize(.small)
                .tint(.primary)
            }
        }
        .padding(.vertical, 10.0)
    }

    private func siteTitle(for source: ExternalDataSourceID) -> LocalizedStringKey {
        switch source {
        case .textageChartViewer: "More.ExternalData.TextageChartViewer"
        case .textage: "More.ExternalData.Textage"
        case .sdvxIn: "More.ExternalData.SDVXIn"
        case .wikiIidx, .wikiDdr: "More.ExternalData.BemaniWiki2nd"
        case .bm2dx: "More.ExternalData.BM2DX"
        }
    }

    private func siteDetail(for source: ExternalDataSourceID) -> Text {
        switch source {
        case .textageChartViewer: Text("More.ExternalData.TextageChartViewer.Description")
        case .textage: Text("More.ExternalData.Textage.Description")
        case .sdvxIn: Text("More.ExternalData.SDVXIn.Description")
        case .wikiIidx: Text(verbatim: "beatmania IIDX")
        case .wikiDdr: Text(verbatim: "DanceDanceRevolution")
        case .bm2dx: Text("More.ExternalData.BM2DX.Description")
        }
    }
}

struct OnboardingPreviewHeader: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .sectionHeaderTitle(size: 12.0)
            .foregroundStyle(.secondary)
    }
}

struct OnboardingPreviewRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(spacing: 0.0) {
            Divider()
            ForEach(items) { item in
                row(item)
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
            }
        }
    }
}

struct OnboardingSampleChart: Identifiable {
    let id = UUID()
    let record: IIDXSongRecord
    let level: IIDXLevel
    let scoreRate: Float
    var target: String = ""
    var delta: Int = 0

    var score: IIDXLevelScore { record.score(for: level) ?? IIDXLevelScore() }

    init(title: String, artist: String, version: String, level: IIDXLevel, difficulty: Int,
         score: Int, scoreRate: Float, clearType: IIDXClearType, djLevel: String,
         target: String = "", delta: Int = 0) {
        let record = IIDXSongRecord()
        record.title = title
        record.artist = artist
        record.version = version
        record.lastPlayDate = .now
        let levelScore = IIDXLevelScore(level: level, difficulty: difficulty, score: score,
                                        clearType: clearType.rawValue, djLevel: djLevel)
        switch level {
        case .hyper: record.hyperScore = levelScore
        case .leggendaria: record.leggendariaScore = levelScore
        default: record.anotherScore = levelScore
        }
        self.record = record
        self.level = level
        self.scoreRate = scoreRate
        self.target = target
        self.delta = delta
    }
}

enum OnboardingSample {

    static let goal: AnalyticsGoalProgress = {
        let day: TimeInterval = 86400.0
        let start = Date.now.addingTimeInterval(-30.0 * day)
        let goal = AnalyticsGoal(game: .iidxArcade, kind: .clearCount,
                                 playStyle: IIDXPlayType.single.rawValue, level: 12,
                                 threshold: IIDXClearType.hardClear.rawValue, target: 120.0,
                                 startDate: start, startValue: 96.0,
                                 deadline: Date.now.addingTimeInterval(24.5 * day))
        return AnalyticsGoalProgress(goal: goal, history: [
            AnalyticsGoalPoint(date: start, value: 96.0),
            AnalyticsGoalPoint(date: Date.now.addingTimeInterval(-2.0 * day), value: 111.0)
        ])
    }()

    static let suggestions: [OnboardingSampleChart] = [
        OnboardingSampleChart(title: "禊", artist: "Nhato", version: "CastHour",
                              level: .another, difficulty: 12, score: 2893, scoreRate: 0.887,
                              clearType: .hardClear, djLevel: "AA", target: "AAA", delta: 7),
        OnboardingSampleChart(title: "灼熱Beach Side Bunny", artist: "DJ Mass MAD Izm*", version: "Resort Anthem",
                              level: .another, difficulty: 12, score: 2662, scoreRate: 0.774,
                              clearType: .clear, djLevel: "A", target: "AA", delta: 12)
    ]

    static let results: [OnboardingSampleChart] = [
        OnboardingSampleChart(title: "灼熱Beach Side Bunny", artist: "DJ Mass MAD Izm*", version: "Resort Anthem",
                              level: .another, difficulty: 12, score: 2718, scoreRate: 0.791,
                              clearType: .hardClear, djLevel: "AA"),
        OnboardingSampleChart(title: "禊", artist: "Nhato", version: "CastHour",
                              level: .another, difficulty: 12, score: 2924, scoreRate: 0.896,
                              clearType: .exHardClear, djLevel: "AAA"),
        OnboardingSampleChart(title: "BEAT PRISONER", artist: "AJURIKA", version: "HEROIC VERSE",
                              level: .another, difficulty: 12, score: 3194, scoreRate: 0.866,
                              clearType: .clear, djLevel: "AA")
    ]

    static let personalBests: [ImportSummaryEntry] = [
        entry(results[0], lamp: true),
        entry(results[1], previousScore: 2893, grade: true),
        entry(results[2], previousScore: 3148)
    ]

    static func entry(_ sample: OnboardingSampleChart, previousScore: Int? = nil,
                      lamp: Bool = false, grade: Bool = false) -> ImportSummaryEntry {
        let score = sample.score
        return ImportSummaryEntry(
            title: sample.record.title,
            difficulty: "SP \(IIDXImportSummaryBuilder.name(for: sample.level))",
            level: String(score.difficulty),
            difficultyColor: IIDXImportSummaryBuilder.color(for: sample.level),
            lampStyle: ShareCardEntry.iidxLampStyle(for: score.clearType),
            levelValue: Double(score.difficulty),
            previousScore: previousScore,
            score: previousScore == nil ? nil : score.score,
            lamp: lamp ? ImportSummaryChange(current: score.clearType, style: .iidxClearType) : nil,
            grade: grade ? ImportSummaryChange(current: score.djLevel, style: .iidxDJLevel) : nil,
            titleStyle: .iidx(version: sample.record.version, level: sample.level)
        )
    }

    static func shareEntries(iidxVersion: IIDXVersion) -> [ShareCardEntry] {
        results.map {
            ShareCardEntry(iidxSongRecord: $0.record, level: $0.level, score: $0.score,
                           scoreRate: $0.scoreRate, iidxVersion: iidxVersion)
        }
    }
}
