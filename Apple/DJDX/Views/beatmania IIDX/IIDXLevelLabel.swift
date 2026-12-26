import SwiftUI

struct IIDXLevelLabel: View {
    var layout: LevelBadgeLayout
    var levelType: IIDXLevel
    var score: IIDXLevelScore

    init(levelType: IIDXLevel, score: IIDXLevelScore) {
        self.layout = .vertical
        self.levelType = levelType
        self.score = score
    }

    init(layout: LevelBadgeLayout, levelType: IIDXLevel, score: IIDXLevelScore) {
        self.layout = layout
        self.levelType = levelType
        self.score = score
    }

    var body: some View {
        let name = String(localized: String.LocalizationValue(levelType.rawValue))
        LevelBadge(name: layout == .compact ? String(name.prefix(1)) : name,
                   level: String(score.difficulty), tint: levelType.chartColor, layout: layout)
    }
}
