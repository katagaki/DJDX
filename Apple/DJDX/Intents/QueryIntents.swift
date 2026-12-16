import AppIntents
import OrderedCollections
import SwiftUI

struct GetVolforceIntent: AppIntent {

    static let title: LocalizedStringResource = "Intents.Volforce.Title"
    static let description = IntentDescription("Intents.Volforce.Description")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog & ShowsSnippetView {
        let version = ChartCatalog.sdvxVersion
        let reader = SDVXReader()
        let records = await reader.latestSongRecords(for: version)
        guard !records.isEmpty else { throw IntentError.noData }
        let volforce = SDVXVolforce.total(records)
        let history = await reader.volforceHistory(for: version)
        let formatted = SDVXAnalyticsModel.formatVolforce(volforce)
        return .result(
            value: volforce,
            dialog: "Intents.Volforce.Dialog.\(formatted)",
            view: RatingSnippet(title: "VOLFORCE", points: history, color: .purple,
                                format: SDVXAnalyticsModel.formatVolforce)
        )
    }
}

struct GetFlareSkillIntent: AppIntent {

    static let title: LocalizedStringResource = "Intents.FlareSkill.Title"
    static let description = IntentDescription("Intents.FlareSkill.Description")

    @Parameter(title: "Shared.PlayType", default: .single)
    var playStyle: IntentDDRPlayStyle

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog & ShowsSnippetView {
        let version = ChartCatalog.ddrVersion
        let style = playStyle.style
        let reader = DDRReader()
        let records = await reader.latestSongRecords(for: version).filter { $0.styleEnum == style }
        guard !records.isEmpty else { throw IntentError.noData }
        let flareSkill = DDRFlareSkill.total(records)
        let history = await reader.flareSkillHistory(for: version, style: style)
        let formatted = DDRAnalyticsModel.formatFlareSkill(Double(flareSkill))
        return .result(
            value: flareSkill,
            dialog: "Intents.FlareSkill.Dialog.\(style.rawValue).\(formatted)",
            view: RatingSnippet(title: "FLARE SKILL · \(style.rawValue)", points: history, color: .orange,
                                format: DDRAnalyticsModel.formatFlareSkill)
        )
    }
}

struct GetIIDXLevelLampsIntent: AppIntent {

    static let title: LocalizedStringResource = "Intents.IIDXLamps.Title"
    static let description = IntentDescription("Intents.IIDXLamps.Description")

    @Parameter(title: "Intents.Chart.Level", default: 12, inclusiveRange: (1, 12))
    var level: Int

    @Parameter(title: "Shared.PlayType", default: .single)
    var playType: IntentIIDXPlayType

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog & ShowsSnippetView {
        let game: Game = Game.stored == .iidxInfinitas ? .iidxInfinitas : .iidxArcade
        let scores = await ChartCatalog.entries(for: game).compactMap { entry -> IIDXLevelScore? in
            guard case .iidx(let record, let chartLevel) = entry.record,
                  record.playType == playType.playType,
                  let score = record.score(for: chartLevel), score.difficulty == level else { return nil }
            return score
        }
        guard !scores.isEmpty else { throw IntentError.noData }

        let clearTypes = IIDXClearType.sortedStringsWithoutNoPlay
        var clearTypeCounts = OrderedDictionary(uniqueKeys: clearTypes, values: clearTypes.map { _ in 0 })
        let djLevels = Array(IIDXDJLevel.sortedStrings.reversed())
        var djLevelCounts = OrderedDictionary(uniqueKeys: djLevels, values: djLevels.map { _ in 0 })
        for score in scores where score.score > 0 {
            if clearTypeCounts[score.clearType] != nil {
                clearTypeCounts[score.clearType]? += 1
            }
            if djLevelCounts[score.djLevel] != nil {
                djLevelCounts[score.djLevel]? += 1
            }
        }
        let cleared = clearTypeCounts.filter { $0.key != IIDXClearType.failed.rawValue }.values.reduce(0, +)

        return .result(
            value: cleared,
            dialog: "Intents.IIDXLamps.Dialog.\(level).\(cleared).\(scores.count)",
            view: IIDXLevelLampsSnippet(difficulty: level, playType: playType.playType,
                                        clearTypeCounts: clearTypeCounts, djLevelCounts: djLevelCounts)
        )
    }
}

struct GetChartScoreIntent: AppIntent {

    static let title: LocalizedStringResource = "Intents.ChartScore.Title"
    static let description = IntentDescription("Intents.ChartScore.Description")

    @Parameter(title: "Intents.Chart.Type")
    var chart: ChartEntity

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog & ShowsSnippetView {
        guard let reference = ChartReference(identifier: chart.id),
              let entry = await ChartCatalog.entry(for: reference) else {
            throw IntentError.chartNotFound
        }
        let score = Self.scoreText(for: entry.record)
        let chartName = "\(reference.title) [\(entry.levelLabel)]"
        let dialog: IntentDialog = entry.hasScore
            ? "Intents.ChartScore.Dialog.\(chartName).\(score)"
            : "Intents.ChartScore.NotPlayed.\(chartName)"
        return .result(value: score, dialog: dialog, view: ChartScoreSnippet(entry: entry))
    }

    static func scoreText(for record: ChartRecord) -> String {
        switch record {
        case .iidx(let record, let level):
            guard let score = record.score(for: level) else { return "0" }
            return "\(score.score) (\(score.djLevel), \(score.clearType))"
        case .sdvx(let record):
            return "\(record.highScore) (\(record.grade), \(record.clearTypeEnum.abbreviation))"
        case .ddr(let record):
            let details = [record.rankDisplay, record.clearDisplay].filter { !$0.isEmpty }.joined(separator: ", ")
            return details.isEmpty ? "\(record.score)" : "\(record.score) (\(details))"
        case .polarisChord(let record):
            return "\(record.achievementRate)% (\(record.grade), \(record.clearTypeEnum.abbreviation))"
        case .gitadora(let record):
            return "\(record.achievementRate)% (\(record.rank), \(record.clearTypeEnum.abbreviation))"
        }
    }
}
