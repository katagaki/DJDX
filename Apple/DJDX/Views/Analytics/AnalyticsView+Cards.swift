import Charts
import OrderedCollections
import SwiftUI

// MARK: - Card Views

extension AnalyticsView {

    @ViewBuilder
    func cardView(for cardType: AnalyticsCardType) -> some View {
        switch cardType {
        case .clearTypeOverall, .gradeBreakdown, .progressTrend, .scoreProgressTrend, .towerRecent, .towerTotals:
            EmptyView()
        case .newClears:
            summaryCard(cardType, opens: .newClearsDetail, transitionID: "NewClears")
        case .newAssistClears:
            summaryCard(cardType, opens: .newAssistClearsDetail, transitionID: "NewAssistClears")
        case .newEasyClears:
            summaryCard(cardType, opens: .newEasyClearsDetail, transitionID: "NewEasyClears")
        case .newFullComboClear:
            summaryCard(cardType, opens: .newFullComboClearDetail, transitionID: "NewFullComboClear")
        case .newHardClear:
            summaryCard(cardType, opens: .newHardClearDetail, transitionID: "NewHardClear")
        case .newExHardClear:
            summaryCard(cardType, opens: .newExHardClearDetail, transitionID: "NewExHardClear")
        case .newFailed:
            summaryCard(cardType, opens: .newFailedDetail, transitionID: "NewFailed")
        case .newHighScores:
            summaryCard(cardType, opens: .newHighScoresDetail, transitionID: "NewHighScores")
        case .newClearLamps:
            summaryCard(cardType, opens: .newClearLampsDetail, transitionID: "NewClearLamps")
        case .newScoreUpdates:
            summaryCard(cardType, opens: .newScoreUpdatesDetail, transitionID: "NewScoreUpdates")
        case .newAAA:
            summaryCard(cardType, opens: .newAAADetail, transitionID: "NewAAA")
        case .newAA:
            summaryCard(cardType, opens: .newAADetail, transitionID: "NewAA")
        case .newA:
            summaryCard(cardType, opens: .newADetail, transitionID: "NewA")
        }
    }

    func summaryCount(for cardType: AnalyticsCardType) -> Int {
        switch cardType {
        case .newClears: model.newClears.count
        case .newAssistClears: model.newAssistClears.count
        case .newEasyClears: model.newEasyClears.count
        case .newFullComboClear: model.newFullComboClears.count
        case .newHardClear: model.newHardClears.count
        case .newExHardClear: model.newExHardClears.count
        case .newFailed: model.newFailed.count
        case .newHighScores: model.newHighScores.count
        case .newClearLamps: model.newClearLamps.count
        case .newScoreUpdates: model.newScoreUpdates.count
        case .newAAA: model.newAAA.count
        case .newAA: model.newAA.count
        case .newA: model.newA.count
        default: 0
        }
    }

    func progressCard(_ kind: IIDXProgressKind) -> some View {
        Button {
            if !isEditingCards && !model.progressPerImportGroup.isEmpty {
                navigationManager.push(AnalyticsPath.progressDetail(kind: kind))
            }
        } label: {
            AnalyticsCardView(cardType: kind.cardType, showsHeader: false) {
                IIDXProgressGraph(points: model.progressPerImportGroup, kind: kind)
                    .chartLegend(.hidden)
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .opacity(model.progressPerImportGroup.isEmpty ? 0.25 : 1.0)
                    .overlay {
                        if model.progressPerImportGroup.isEmpty {
                            Text("Shared.NoData")
                                .emptyLabel()
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                    }
            }
            .perLevelCaption(LocalizedStringKey(kind.cardType.titleKey))
        }
        .buttonStyle(AnalyticsCardButtonStyle())
        .matchedTransitionSource(id: kind.transitionID, in: analyticsNamespace)
    }

    func summaryCard(
        _ cardType: AnalyticsCardType, opens path: AnalyticsPath, transitionID: String
    ) -> some View {
        Button {
            if !isEditingCards {
                navigationManager.push(path)
            }
        } label: {
            AnalyticsCardView(cardType: cardType, headerPlacement: .bottom) {
                NewEntryCountView(count: summaryCount(for: cardType))
            }
        }
        .buttonStyle(AnalyticsCardButtonStyle())
        .matchedTransitionSource(id: transitionID, in: analyticsNamespace)
    }

    // MARK: - Per-Level Card Views

    var visiblePerLevelCards: [PerLevelCardID] {
        perLevelCardOrder.filter { visiblePerLevelCardSet.contains($0) }
    }

    @ViewBuilder
    func perLevelCard(difficulty: Int, category: AnalyticsPerLevelCategory) -> some View {
        switch category {
        case .clearRate:
            clearTypeForLevelCard(difficulty: difficulty)
        case .clearRateTrend:
            clearTypeTrendsForLevelCard(difficulty: difficulty)
        case .djLevel:
            djLevelForLevelCard(difficulty: difficulty)
        case .djLevelTrend:
            djLevelTrendsForLevelCard(difficulty: difficulty)
        }
    }

    func clearTypeSegments(difficulty: Int) -> [PerLevelSegment] {
        let counts = model.clearTypePerDifficulty[difficulty] ?? [:]
        return IIDXClearType.sortedStringsWithoutNoPlay.map { clearType in
            PerLevelSegment(
                label: IIDXClearType.abbreviation(for: clearType),
                color: IIDXClearType.color(for: clearType),
                count: counts[clearType] ?? 0,
                metallicLabel: .clearType(clearType, label: IIDXClearType.abbreviation(for: clearType)),
                isFullCombo: clearType == IIDXClearType.fullComboClear.rawValue
            )
        }
    }

    func djLevelSegments(difficulty: Int) -> [PerLevelSegment] {
        let counts = model.djLevelPerDifficulty[difficulty] ?? [:]
        return IIDXDJLevel.sorted.reversed().map { djLevel in
            PerLevelSegment(
                label: djLevel.rawValue,
                color: IIDXDJLevel.color(for: djLevel.rawValue),
                count: counts[djLevel] ?? 0,
                metallicLabel: .djLevel(djLevel.rawValue)
            )
        }
    }

    func clearTypeForLevelCard(difficulty: Int) -> some View {
        Button {
            if !isEditingCards && model.clearTypePerDifficulty[difficulty] != nil {
                navigationManager.push(AnalyticsPath.clearTypeForLevel(difficulty: difficulty))
            }
        } label: {
            PerLevelAnalyticsCard(
                difficulty: difficulty,
                subtitle: "Shared.IIDX.ClearType",
                showsBar: true,
                segments: clearTypeSegments(difficulty: difficulty)
            ) {
            }
        }
        .buttonStyle(AnalyticsCardButtonStyle())
        .matchedTransitionSource(id: "ClearType.Level.\(difficulty)", in: analyticsNamespace)
    }

    func clearTypeTrendsForLevelCard(difficulty: Int) -> some View {
        Button {
            if !isEditingCards && model.clearTypePerImportGroup.count > 0 {
                navigationManager.push(AnalyticsPath.clearTypeTrendsForLevel(difficulty: difficulty))
            }
        } label: {
            PerLevelAnalyticsCard(
                difficulty: difficulty,
                subtitle: "Shared.IIDX.ClearType",
                showsBar: false,
                segments: []
            ) {
                TrendsClearTypeGraph(graphData: $model.clearTypePerImportGroup,
                                     difficulty: .constant(difficulty))
                    .chartLegend(.hidden)
                    .chartYAxis(.hidden)
                    .chartXAxis(.hidden)
            }
        }
        .buttonStyle(AnalyticsCardButtonStyle())
        .matchedTransitionSource(
            id: "ClearTypeTrends.Level.\(difficulty)", in: analyticsNamespace
        )
    }

    func djLevelForLevelCard(difficulty: Int) -> some View {
        Button {
            if !isEditingCards && model.djLevelPerDifficulty[difficulty] != nil {
                navigationManager.push(AnalyticsPath.djLevelForLevel(difficulty: difficulty))
            }
        } label: {
            PerLevelAnalyticsCard(
                difficulty: difficulty,
                subtitle: "Shared.IIDX.DJLevel",
                showsBar: true,
                segments: djLevelSegments(difficulty: difficulty)
            ) {
            }
        }
        .buttonStyle(AnalyticsCardButtonStyle())
        .matchedTransitionSource(id: "DJLevel.Level.\(difficulty)", in: analyticsNamespace)
    }

    func djLevelTrendsForLevelCard(difficulty: Int) -> some View {
        Button {
            if !isEditingCards && model.djLevelPerImportGroup.count > 0 {

                navigationManager.push(AnalyticsPath.djLevelTrendsForLevel(difficulty: difficulty))
            }
        } label: {
            PerLevelAnalyticsCard(
                difficulty: difficulty,
                subtitle: "Shared.IIDX.DJLevel",
                showsBar: false,
                segments: []
            ) {
                TrendsDJLevelGraph(graphData: $model.djLevelPerImportGroup,
                                   difficulty: .constant(difficulty))
                    .chartLegend(.hidden)
                    .chartYAxis(.hidden)
                    .chartXAxis(.hidden)
            }
        }
        .buttonStyle(AnalyticsCardButtonStyle())
        .matchedTransitionSource(
            id: "DJLevelTrends.Level.\(difficulty)", in: analyticsNamespace
        )
    }
}
