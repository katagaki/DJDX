import SwiftUI

struct IIDXSuggestionsSection: View {
    @EnvironmentObject var navigationManager: NavigationManager

    @Bindable var model: AnalyticsModel
    let cardID: AnalyticsSuggestionCardID

    @AppStorage(wrappedValue: .single, "ScoresView.PlayTypeFilter") var playTypeToShow: IIDXPlayType
    @AppStorage(wrappedValue: IIDXVersion.zinrai, "Global.IIDX.Version") var iidxVersion: IIDXVersion
    @State var shareCardID: AnalyticsSuggestionCardID?

    var body: some View {
        AnalyticsSuggestionsSection(
            cards: [cardID],
            title: sectionTitle,
            canShare: canShare,
            onShare: { shareCardID = $0 },
            content: suggestionRows
        )
        .sheet(item: $shareCardID) { cardID in
            ShareCardComposer(
                game: Game.stored,
                profile: Game.stored == .iidxArcade ? .iidx(playType: playTypeToShow) : ShareCardProfile(),
                entries: shareEntries(for: cardID),
                playStyle: playTypeToShow.displayName()
            )
        }
    }

    func canShare(_ cardID: AnalyticsSuggestionCardID) -> Bool {
        if let target = cardID.targetClearType {
            return !model.clearLampSuggestions(for: target).isEmpty
        }
        switch cardID {
        case .iidxDJLevel: return !model.djLevelSuggestions.isEmpty
        case .iidxNotPlayedRecently: return !model.longUnplayedSuggestions.isEmpty
        default: return false
        }
    }

    func shareEntries(for cardID: AnalyticsSuggestionCardID) -> [ShareCardEntry] {
        let limit = AnalyticsSuggestionCardID.sectionLimit
        if let target = cardID.targetClearType {
            return model.clearLampSuggestions(for: target).prefix(limit).map {
                ShareCardEntry(iidxSongRecord: $0.songRecord, level: $0.level,
                               score: $0.score, scoreRate: $0.scoreRate, iidxVersion: iidxVersion)
            }
        }
        switch cardID {
        case .iidxDJLevel:
            return model.djLevelSuggestions.prefix(limit).map {
                ShareCardEntry(iidxSongRecord: $0.songRecord, level: $0.level,
                               score: $0.score, scoreRate: $0.scoreRate, iidxVersion: iidxVersion)
            }
        case .iidxNotPlayedRecently:
            return model.longUnplayedSuggestions.prefix(limit).map {
                ShareCardEntry(iidxSongRecord: $0.songRecord, level: $0.level,
                               score: $0.score, scoreRate: $0.scoreRate, iidxVersion: iidxVersion)
            }
        default:
            return []
        }
    }

    func sectionTitle(for cardID: AnalyticsSuggestionCardID) -> LocalizedStringKey {
        if let target = cardID.targetClearType {
            return "Analytics.Suggestions.NextClearLamp.\(target.rawValue)"
        }
        switch cardID {
        case .iidxDJLevel: return "Analytics.Suggestions.NextDJLevel"
        case .iidxNotPlayedRecently: return "Analytics.Suggestions.NotPlayedRecently"
        default: return ""
        }
    }

    @ViewBuilder
    func suggestionRows(_ cardID: AnalyticsSuggestionCardID) -> some View {
        if let target = cardID.targetClearType {
            AnalyticsSuggestionPreviewRows(items: model.clearLampSuggestions(for: target)) { suggestion in
                navigationManager.push(
                    ScoresPath.scoreViewer(songRecord: suggestion.songRecord, initialLevel: suggestion.level)
                )
            } row: { suggestion in
                IIDXClearLampSuggestionRow(suggestion: suggestion)
            }
        } else {
            switch cardID {
            case .iidxDJLevel:
                AnalyticsSuggestionPreviewRows(items: model.djLevelSuggestions) { suggestion in
                    navigationManager.push(
                        ScoresPath.scoreViewer(songRecord: suggestion.songRecord, initialLevel: suggestion.level)
                    )
                } row: { suggestion in
                    IIDXDJLevelSuggestionRow(suggestion: suggestion)
                }
            case .iidxNotPlayedRecently:
                AnalyticsSuggestionPreviewRows(items: model.longUnplayedSuggestions) { suggestion in
                    navigationManager.push(
                        ScoresPath.scoreViewer(songRecord: suggestion.songRecord, initialLevel: suggestion.level)
                    )
                } row: { suggestion in
                    IIDXUnplayedSuggestionRow(suggestion: suggestion)
                }
            default:
                EmptyView()
            }
        }
    }
}

// MARK: - Rows

struct IIDXDJLevelSuggestionRow: View {
    let suggestion: IIDXDJLevelSuggestion

    var body: some View {
        var row = IIDXScoreRow(songRecord: suggestion.songRecord, level: suggestion.level,
                               score: suggestion.score, scoreRate: suggestion.scoreRate) {
            AnalyticsSuggestionTarget(isInline: true) {
                IIDXMetallicText.djLevel(suggestion.targetDJLevel)
                    .playline(.caption)
                AnalyticsSuggestionGain(text: "-\(suggestion.pointsNeeded)")
            }
        }
        row.showsGenre = false
        row.showsScore = false
        row.showsLastPlayDate = false
        row.isAccessoryInline = true
        row.verticalPadding = 5.0
        return row
    }
}

struct IIDXClearLampSuggestionRow: View {
    let suggestion: IIDXChartSuggestion

    var body: some View {
        var row = IIDXScoreRow(songRecord: suggestion.songRecord, level: suggestion.level,
                               score: suggestion.score, scoreRate: suggestion.scoreRate)
        row.showsGenre = false
        row.showsMetadata = false
        row.verticalPadding = 5.0
        return row
    }
}

struct IIDXUnplayedSuggestionRow: View {
    let suggestion: IIDXChartSuggestion

    var body: some View {
        var row = IIDXScoreRow(songRecord: suggestion.songRecord, level: suggestion.level,
                               score: suggestion.score, scoreRate: suggestion.scoreRate)
        row.showsGenre = false
        row.showsScore = false
        row.showsLastPlayDate = false
        row.verticalPadding = 5.0
        return row
    }
}
