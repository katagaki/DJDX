import SwiftUI

struct IIDXChartInfoSections: View {

    @Environment(\.openURL) var openURL

    var songTitle: String
    var level: IIDXLevel
    var playType: IIDXPlayType
    var chartRadarData: ChartRadarData?
    var scoreHistory: IIDXScoreHistoryData?
    var songRecord: IIDXSongRecord?
    var onOpenNoteChart: (IIDXNoteChartRequest) -> Void
    var onOpenTextage: (URL?, URL?) -> Void

    @State private var textageChart: TextageChart?
    @State private var textageChartViewerChart: TextageChartViewerChart?
    @State private var chartTraits: [IIDXChartTrait]?

    private let fetcher = IIDXReader()

    var body: some View {
        Section {
            VStack(spacing: DesignMetrics.gap) {
                if isChartTraitsAvailable || chartRadarData != nil {
                    EqualWidthRow(spacing: DesignMetrics.gap) {
                        if let chartRadarData {
                            IIDXChartCard(title: Text("Shared.IIDX.NotesRadar"), fillsHeight: true) {
                                RadarChartView(chartRadarData.radarData, labelFontSize: 7.0, lineWidth: 1.5,
                                               labelPadding: 90.0, verticalLabelPadding: 22.0)
                                    .frame(height: 108.0)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        if isChartTraitsAvailable {
                            IIDXChartCard(title: Text("Scores.Viewer.Characteristics"), fillsHeight: true) {
                                IIDXChartTraitList(traits: chartTraits)
                            }
                        }
                    }
                }
                if let scoreHistory, scoreHistory.history.count >= 2 {
                    IIDXChartCard(title: Text("Sessions.Score.History")) {
                        ScoreHistoryChart(history: scoreHistory.history, yDomain: scoreHistory.yDomain,
                                          thresholds: scoreHistory.thresholds, height: 140.0,
                                          tint: .iidxScore)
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
        .task(id: songTitle) {
            await loadChartInfo()
        }
    }

    private func loadChartInfo() async {
        textageChart = await fetcher.textageChart(title: songTitle)
        textageChartViewerChart = await fetcher.textageChartViewerChart(title: songTitle)
        await reloadChartTraits()
    }

    private var noteChartRequest: IIDXNoteChartRequest? {
        var request = IIDXNoteChartRequest(textageChart: textageChart, chartViewerChart: textageChartViewerChart,
                                           level: level, playType: playType)
        request?.songTitle = songTitle
        request?.songVersion = songRecord?.version ?? ""
        request?.genre = songRecord?.genre ?? ""
        request?.artist = songRecord?.artist ?? ""
        return request
    }

    private var isChartTraitsAvailable: Bool {
        level != .beginner && textageChartViewerChart?.textageScoreURL(
            for: level, playType: playType
        ) != nil
    }

    func reloadChartTraits() async {
        guard isChartTraitsAvailable, let textageChartViewerChart else { return }
        let profile = await IIDXChartAnalyzer.shared.profile(for: textageChartViewerChart,
                                                             difficulty: level,
                                                             playType: playType)
        chartTraits = profile?.traits ?? []
    }

    @ViewBuilder
    func chartActions() -> some View {
        HStack(spacing: 0.0) {
            Button {
                openYouTube()
            } label: {
                chartActionLabel(image: Image(.listIconYouTube), label: "YouTube")
            }
            .buttonStyle(.plain)
            if let request = noteChartRequest {
                Divider()
                Button {
                    onOpenNoteChart(request)
                } label: {
                    chartActionLabel(image: Image(systemName: "play.square.stack"), label: "Scores.Viewer.OpenNoteChart")
                }
                .buttonStyle(.plain)
            }
            if level != .beginner, textageChart != nil || textageChartViewerChart != nil {
                switch playType {
                case .single:
                    textageButton(playSide: .side1P,
                                  image: Image(.listIconTextage),
                                  label: "Scores.Viewer.OpenTextage.1P")
                    textageButton(playSide: .side2P,
                                  image: Image(.listIconTextageFlipped),
                                  label: "Scores.Viewer.OpenTextage.2P")
                case .double:
                    textageButton(playSide: .notApplicable,
                                  image: Image(.listIconTextage),
                                  label: "Scores.Viewer.OpenTextage.DP")
                }
            }
        }
    }

    @ViewBuilder
    func textageButton(playSide: IIDXPlaySide,
                       image: Image,
                       label: LocalizedStringKey) -> some View {
        let legacyURL = textageChart?.pageURL(for: level, playType: playType, playSide: playSide)
        let chartViewerURL = textageChartViewerChart?.pageURL(for: level, playType: playType)
        if legacyURL != nil || chartViewerURL != nil {
            Divider()
            Button {
                onOpenTextage(legacyURL, chartViewerURL)
            } label: {
                chartActionLabel(image: image, label: label)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func chartActionLabel(image: Image, label: LocalizedStringKey) -> some View {
        VStack(spacing: 8.0) {
            image
                .resizable()
                .scaledToFit()
                .frame(width: 26.0, height: 26.0)
            Text(label)
                .font(.caption)
                .fontWeight(.semibold)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    func openYouTube() {
        switch playType {
        case .single:
            let searchQuery: String = "IIDX SP\(level.code()) \(songTitle)"
                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
            openURL(URL(string: "https://youtube.com/results?search_query=\(searchQuery)")!)
        case .double:
            let searchQuery: String = "IIDX DP\(level.code()) \(songTitle)"
                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
            openURL(URL(string: "https://youtube.com/results?search_query=\(searchQuery)")!)
        }
    }
}

private struct EqualWidthRow: Layout {
    var spacing: CGFloat = 0.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let totalSpacing = spacing * CGFloat(subviews.count - 1)
        if let proposedWidth = proposal.width, proposedWidth.isFinite {
            let itemWidth = max((proposedWidth - totalSpacing) / CGFloat(subviews.count), 0.0)
            let height = subviews
                .map { $0.sizeThatFits(ProposedViewSize(width: itemWidth, height: nil)).height }
                .max() ?? 0.0
            return CGSize(width: proposedWidth, height: height)
        }
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let idealWidth = sizes.reduce(0.0) { $0 + $1.width } + totalSpacing
        let height = sizes.map(\.height).max() ?? 0.0
        return CGSize(width: proposal.width ?? idealWidth, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let totalSpacing = spacing * CGFloat(subviews.count - 1)
        let itemWidth = max((bounds.width - totalSpacing) / CGFloat(subviews.count), 0.0)
        for (index, subview) in subviews.enumerated() {
            let originX = bounds.minX + CGFloat(index) * (itemWidth + spacing)
            subview.place(
                at: CGPoint(x: originX, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: itemWidth, height: bounds.height)
            )
        }
    }
}
