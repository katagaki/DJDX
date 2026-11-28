import Komponents
import SwiftUI

struct IIDXChartInfoSections: View {

    @Environment(\.openURL) var openURL

    var songTitle: String
    var level: IIDXLevel
    var playType: IIDXPlayType
    var chartRadarData: ChartRadarData?
    var scoreHistory: IIDXScoreHistoryData?
    var onOpenTextage: (URL?, URL?) -> Void

    @State private var textageChart: TextageChart?
    @State private var textageChartViewerChart: TextageChartViewerChart?
    @State private var chartTraits: [IIDXChartTrait]?

    private let fetcher = IIDXReader()

    var body: some View {
        Section {
            VStack(spacing: DesignMetrics.gap) {
                if isChartTraitsAvailable || chartRadarData != nil {
                    HStack(alignment: .top, spacing: DesignMetrics.gap) {
                        if let chartRadarData {
                            IIDXChartCard(title: Text(verbatim: "NOTES RADAR"), fillsHeight: true) {
                                RadarChartView(chartRadarData.radarData, labelFontSize: 8.0, lineWidth: 1.5,
                                               labelPadding: 80.0, verticalLabelPadding: 24.0)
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
                    .fixedSize(horizontal: false, vertical: true)
                }
                if let scoreHistory, scoreHistory.history.count >= 2 {
                    IIDXChartCard(title: Text("Scores.Viewer.ShowHistory")) {
                        ScoreHistoryChart(history: scoreHistory.history, yDomain: scoreHistory.yDomain,
                                          thresholds: scoreHistory.thresholds, height: 120.0)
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
        guard level != .beginner else { return }
        textageChart = await fetcher.textageChart(title: songTitle)
        textageChartViewerChart = await fetcher.textageChartViewerChart(title: songTitle)
        await reloadChartTraits()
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
