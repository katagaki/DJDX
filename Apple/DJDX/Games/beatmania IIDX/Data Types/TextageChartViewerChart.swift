import Foundation

struct TextageChartViewerChart: Sendable, Hashable {

    var songId: String
    var version: Int
    var title: String

    var spBeginner: Int
    var spNormal: Int
    var spHyper: Int
    var spAnother: Int
    var spLeggendaria: Int
    var dpBeginner: Int
    var dpNormal: Int
    var dpHyper: Int
    var dpAnother: Int
    var dpLeggendaria: Int

    func level(for difficulty: IIDXLevel, playType: IIDXPlayType) -> Int {
        switch (playType, difficulty) {
        case (.single, .beginner): return spBeginner
        case (.single, .normal): return spNormal
        case (.single, .hyper): return spHyper
        case (.single, .another): return spAnother
        case (.single, .leggendaria): return spLeggendaria
        case (.double, .beginner): return dpBeginner
        case (.double, .normal): return dpNormal
        case (.double, .hyper): return dpHyper
        case (.double, .another): return dpAnother
        case (.double, .leggendaria): return dpLeggendaria
        default: return 0
        }
    }

    func hasChart(for difficulty: IIDXLevel, playType: IIDXPlayType) -> Bool {
        level(for: difficulty, playType: playType) > 0
    }

    func textageScoreURL(for difficulty: IIDXLevel, playType: IIDXPlayType) -> URL? {
        let levelValue = level(for: difficulty, playType: playType)
        guard levelValue > 0, levelValue < TextageChart.base36.count,
              let difficultyChar = TextageChart.difficultyChar(for: difficulty) else { return nil }
        let folder = version == 35 ? "s" : String(version)
        let sideChar = playType == .double ? "D" : "1"
        let query = "\(sideChar)\(difficultyChar)\(TextageChart.base36[levelValue])00"
        return URL(string: "https://textage.cc/score/\(folder)/\(songId).html?\(query)")
    }
}
