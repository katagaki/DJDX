import Foundation

struct TextageScoreReference: Hashable, Sendable {

    let path: String

    init(version: Int, tag: String) {
        path = "\(version == 35 ? "s" : String(version))/\(tag)"
    }

    var url: URL? { URL(string: "https://textage.cc/score/\(path).html") }
}

struct IIDXNoteChartRequest: Hashable, Sendable {
    let reference: TextageScoreReference
    let level: IIDXLevel
    let difficulty: Int
    let playType: IIDXPlayType
    var songTitle: String = ""
    var songVersion: String = ""
    var genre: String = ""
    var artist: String = ""
}

extension IIDXNoteChartRequest {

    init?(textageChart: TextageChart?, chartViewerChart: TextageChartViewerChart?,
          level: IIDXLevel, playType: IIDXPlayType) {
        if let chartViewerChart, chartViewerChart.hasChart(for: level, playType: playType) {
            self.init(reference: TextageScoreReference(version: chartViewerChart.version, tag: chartViewerChart.songId),
                      level: level, difficulty: chartViewerChart.level(for: level, playType: playType),
                      playType: playType)
        } else if let textageChart, textageChart.hasChart(for: level, playType: playType),
                  chartViewerChart == nil || chartViewerChart?.songId == textageChart.tag {
            self.init(reference: TextageScoreReference(version: textageChart.version, tag: textageChart.tag),
                      level: level, difficulty: textageChart.level(for: level, playType: playType),
                      playType: playType)
        } else {
            return nil
        }
    }
}
