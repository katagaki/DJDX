import SwiftUI
import UniformTypeIdentifiers

struct ScoreFilterButton: View {

    @Binding var isShowingFilterSheet: Bool
    var filterNamespace: Namespace.ID

    var body: some View {
        Button("Shared.Filter", systemImage: "line.3.horizontal.decrease") {
            isShowingFilterSheet = true
        }
        .matchedTransitionSource(id: "ScoreFilterSheet", in: filterNamespace)
    }
}

struct ScoreFilterSheet: View {

    @Binding var sortMode: SortMode
    @Binding var sortOrder: SortOrder
    @Binding var isShowingOnlyPlayDataWithScores: Bool
    @Binding var difficultiesToShow: Set<IIDXDifficulty>
    @Binding var levelsToShow: Set<IIDXLevel>
    @Binding var clearTypesToShow: Set<IIDXClearType>
    @Binding var djLevelsToShow: Set<IIDXDJLevel>
    @Binding var versionsToShow: Set<String>
    @Binding var isSystemChangingFilterAndSort: Bool
    @Binding var isGenreVisible: Bool
    @Binding var isArtistVisible: Bool
    @Binding var isLevelVisible: Bool
    @Binding var isDJLevelVisible: Bool
    @Binding var isScoreRateVisible: Bool
    @Binding var isScoreVisible: Bool
    @Binding var isLastPlayDateVisible: Bool
    @AppStorage(IIDXPlayDataSection.orderKey) private var sectionOrder = ""
    @State private var draggedSection: IIDXPlayDataSection?
    @State private var dropSection: IIDXPlayDataSection?
    @AppStorage("Sessions.Visible") private var sessionsVisible = true
    @AppStorage("ScoresView.Source") private var source = IIDXScoreScope.all
    @AppStorage("Global.IIDX.Version") private var version = IIDXVersion.zinrai
    var onReset: () -> Void

    @AppStorage(wrappedValue: true, "ScoresView.BeginnerLevelHidden") var isBeginnerLevelHidden: Bool
    @AppStorage(wrappedValue: true, AnalyticsSectionVisibility.overviewKey) var isOverviewVisible: Bool
    @AppStorage(wrappedValue: true, AnalyticsSectionVisibility.lastPlayKey) var isLastPlayVisible: Bool
    @AppStorage(wrappedValue: true, AnalyticsSectionVisibility.perLevelKey) var isPerLevelVisible: Bool
    @AppStorage(wrappedValue: true, AnalyticsSectionVisibility.goalsKey) var isGoalsVisible: Bool
    @AppStorage(wrappedValue: true, AnalyticsSectionVisibility.scoreDataKey) var isScoreDataVisible: Bool
    @AppStorage(wrappedValue: Data(), AnalyticsSuggestionCardID.hiddenCardsKey) var hiddenSuggestionCardsData: Data

    @Environment(\.dismiss) var dismiss

    func isSuggestionVisible(_ cardID: AnalyticsSuggestionCardID) -> Bool {
        !AnalyticsSuggestionCardID.decodedHidden(from: hiddenSuggestionCardsData).contains(cardID)
    }

    func toggleSuggestion(_ cardID: AnalyticsSuggestionCardID) {
        var hidden = AnalyticsSuggestionCardID.decodedHidden(from: hiddenSuggestionCardsData)
        if hidden.contains(cardID) {
            hidden.remove(cardID)
        } else {
            hidden.insert(cardID)
        }
        hiddenSuggestionCardsData = AnalyticsSuggestionCardID.encodedHidden(hidden)
    }

}

extension ScoreFilterSheet {
    func toggle<Value: Hashable>(_ value: Value, in set: Binding<Set<Value>>) {
        if set.wrappedValue.contains(value) {
            set.wrappedValue.remove(value)
        } else {
            set.wrappedValue.insert(value)
        }
    }

    func resetFilters() {
        isSystemChangingFilterAndSort = true
        difficultiesToShow = []
        levelsToShow = []
        clearTypesToShow = []
        djLevelsToShow = []
        versionsToShow = []
        isSystemChangingFilterAndSort = false
        if Game.stored.supportsSessions { source = .all }
        onReset()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14.0) {
                    Text("Shared.Sort")
                        .sectionListHeader()
                    sortGroups
                    Text("Shared.Filter")
                        .sectionListHeader()
                        .padding(.top, 6.0)
                    if Game.stored.supportsSessions && version == .zinrai {
                        Picker("Scores.Source", selection: $source) {
                            Text("Shared.All").tag(IIDXScoreScope.all)
                            Text("Scores.Source.Imported").tag(IIDXScoreScope.imported)
                            Text("ViewTitle.Sessions").tag(IIDXScoreScope.sessions)
                        }
                        .pickerStyle(.segmented)
                    }
                    filterGroups
                    Text("More.PlayDataDisplay.Header")
                        .sectionListHeader()
                        .padding(.top, 6.0)
                    displayGroups
                }
                .padding(.horizontal)
                .padding(.bottom, 24.0)
            }
            .navigationTitle("Scores.CustomizeDisplay")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(.sharedFilterResetAll, systemImage: "arrow.clockwise") {
                        resetFilters()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .confirm) {
                        dismiss()
                    }
                }
            }
        }
    }

    @ViewBuilder
    var sortGroups: some View {
        FlowLayout(horizontalSpacing: 6.0, verticalSpacing: 6.0) {
            ForEach(SortMode.whenLevelFiltered, id: \.self) { mode in
                FilterTextChip(title: Text(LocalizedStringKey(mode.rawValue)), isOn: sortMode == mode) {
                    sortMode = mode
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        FilterChipGroup(title: Text("Shared.Sort.Order")) {
            FilterTextChip(title: Text("Shared.Sort.Ascending"), isOn: sortOrder == .ascending) {
                sortOrder = .ascending
            }
            FilterTextChip(title: Text("Shared.Sort.Descending"), isOn: sortOrder == .descending) {
                sortOrder = .descending
            }
        }
    }

    @ViewBuilder
    var filterGroups: some View {
        FilterChipGroup(title: Text(.sharedLevel)) {
            ForEach(IIDXLevel.sorted.filter({ !isBeginnerLevelHidden || $0 != .beginner }), id: \.self) { level in
                let tint = IIDXLevelLabel(levelType: level, score: IIDXLevelScore()).foregroundColor()
                FilterChip(isOn: levelsToShow.contains(level),
                              isDimmed: !levelsToShow.isEmpty && !levelsToShow.contains(level), fill: tint) {
                    toggle(level, in: $levelsToShow)
                } label: {
                    Text(LocalizedStringKey(level.rawValue))
                        .chipFont(size: 11.0, weight: .black)
                        .foregroundStyle(.white)
                        .strokeText(color: tint.mix(with: .black, by: 0.55), width: 0.55)
                }
            }
        }
        FilterChipGroup(title: Text(.sharedDifficulty)) {
            ForEach(IIDXDifficulty.sorted, id: \.self) { difficulty in
                FilterChip(isOn: difficultiesToShow.contains(difficulty),
                              isDimmed: !difficultiesToShow.isEmpty && !difficultiesToShow.contains(difficulty)) {
                    toggle(difficulty, in: $difficultiesToShow)
                } label: {
                    ScaledSize(16.0) { LevelNumber(level: String(difficulty.rawValue), size: $0) }
                }
            }
        }
        FilterChipGroup(title: Text("Shared.IIDX.ClearType")) {
            ForEach(IIDXClearType.ascending.reversed(), id: \.self) { clearType in
                FilterChip(isOn: clearTypesToShow.contains(clearType),
                              isDimmed: !clearTypesToShow.isEmpty && !clearTypesToShow.contains(clearType)) {
                    toggle(clearType, in: $clearTypesToShow)
                } label: {
                    IIDXMetallicText.clearType(clearType.rawValue)
                        .playlineChipFont(size: 12.0)
                }
            }
        }
        FilterChipGroup(title: Text("Shared.IIDX.DJLevel")) {
            ForEach(IIDXDJLevel.sorted.reversed(), id: \.self) { djLevel in
                FilterChip(isOn: djLevelsToShow.contains(djLevel),
                              isDimmed: !djLevelsToShow.isEmpty && !djLevelsToShow.contains(djLevel)) {
                    toggle(djLevel, in: $djLevelsToShow)
                } label: {
                    IIDXMetallicText.djLevel(djLevel.rawValue)
                        .playlineChipFont(size: 14.0)
                }
            }
        }
        FilterChipGroup(title: Text(.sharedVersion)) {
            ForEach(IIDXVersion.allCases.reversed(), id: \.self) { version in
                FilterChip(isOn: versionsToShow.contains(version.marketingName),
                              isDimmed: !versionsToShow.isEmpty && !versionsToShow.contains(version.marketingName)) {
                    toggle(version.marketingName, in: $versionsToShow)
                } label: {
                    Text(verbatim: version.marketingName)
                        .chipFont(size: 11.0) { .playline(size: $0) }
                        .foregroundStyle(Color(uiColor: version.darkModeColor))
                }
            }
        }
    }

    @ViewBuilder
    var displayGroups: some View {
        FilterChipGroup(title: Text("Shared.Filter")) {
            FilterTextChip(title: Text(.scoresFilterShowWithScoreOnly), isOn: isShowingOnlyPlayDataWithScores) {
                isShowingOnlyPlayDataWithScores.toggle()
            }
            FilterTextChip(title: Text("More.PlayDataDisplay.HideBeginnerLevel"), isOn: isBeginnerLevelHidden) {
                isBeginnerLevelHidden.toggle()
            }
        }
        FilterChipGroup(title: Text("More.PlayDataDisplay.Fields")) {
            FilterTextChip(title: Text("More.PlayDataDisplay.ShowGenre"), isOn: isGenreVisible) {
                isGenreVisible.toggle()
            }
            FilterTextChip(title: Text("More.PlayDataDisplay.ShowArtist"), isOn: isArtistVisible) {
                isArtistVisible.toggle()
            }
            FilterTextChip(title: Text("More.PlayDataDisplay.ShowLevel"), isOn: isLevelVisible) {
                isLevelVisible.toggle()
            }
            FilterTextChip(title: Text("Shared.IIDX.DJLevel"), isOn: isDJLevelVisible) {
                isDJLevelVisible.toggle()
            }
            FilterTextChip(title: Text("Shared.Sort.ScoreRate"), isOn: isScoreRateVisible) {
                isScoreRateVisible.toggle()
            }
            FilterTextChip(title: Text("Shared.Sort.Score"), isOn: isScoreVisible) {
                isScoreVisible.toggle()
            }
            FilterTextChip(title: Text("Shared.Sort.LastPlayDate"), isOn: isLastPlayDateVisible) {
                isLastPlayDateVisible.toggle()
            }
        }
        FilterChipGroup(title: Text("More.PlayDataDisplay.Sections")) {
            let sections = IIDXPlayDataSection.order(from: sectionOrder)
            ForEach(sections.filter { $0 != .sessions || Game.stored.supportsSessions }) { section in
                sectionChip(for: section)
                    .overlay(alignment: isDropTrailing(section, in: sections) ? .trailing : .leading) {
                        if dropSection == section, draggedSection != section {
                            Capsule()
                                .fill(Color.accentColor)
                                .frame(width: 3.0)
                                .offset(x: isDropTrailing(section, in: sections) ? 4.5 : -4.5)
                        }
                    }
                    .onDrag {
                        draggedSection = section
                        return NSItemProvider(object: section.id as NSString)
                    }
                    .onDrop(of: [.text], delegate: SectionReorderDropDelegate(
                        target: section,
                        dragged: $draggedSection,
                        dropTarget: $dropSection,
                        order: $sectionOrder
                    ))
            }
            FilterTextChip(title: Text("Analytics.Section.ScoreData"), isOn: isScoreDataVisible) {
                isScoreDataVisible.toggle()
            }
        }
        Text("More.PlayDataDisplay.Sections.ReorderHint")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    func isDropTrailing(_ section: IIDXPlayDataSection, in sections: [IIDXPlayDataSection]) -> Bool {
        guard let draggedSection,
              let from = sections.firstIndex(of: draggedSection),
              let destination = sections.firstIndex(of: section) else { return false }
        return destination > from
    }

    @ViewBuilder
    func sectionChip(for section: IIDXPlayDataSection) -> some View {
        switch section {
        case .overview:
            FilterTextChip(title: Text("Analytics.Section.Overview"), isOn: isOverviewVisible) {
                isOverviewVisible.toggle()
            }
        case .lastPlay:
            FilterTextChip(title: Text("Analytics.Section.LastPlay"), isOn: isLastPlayVisible) {
                isLastPlayVisible.toggle()
            }
        case .perLevel:
            FilterTextChip(title: Text("Analytics.Section.PerLevel"), isOn: isPerLevelVisible) {
                isPerLevelVisible.toggle()
            }
        case .goals:
            FilterTextChip(title: Text("Goals.Title"), isOn: isGoalsVisible) {
                isGoalsVisible.toggle()
            }
        case .sessions:
            FilterTextChip(title: Text("ViewTitle.Sessions"), isOn: sessionsVisible) {
                sessionsVisible.toggle()
            }
        case .suggestion(let cardID):
            FilterTextChip(title: suggestionTitle(for: cardID), isOn: isSuggestionVisible(cardID)) {
                toggleSuggestion(cardID)
            }
        }
    }

    func suggestionTitle(for cardID: AnalyticsSuggestionCardID) -> Text {
        if let target = cardID.targetClearType {
            return Text("Analytics.Suggestions.NextClearLamp.\(target.rawValue)")
        }
        return cardID == .iidxDJLevel
            ? Text("Analytics.Suggestions.NextDJLevel")
            : Text("Analytics.Suggestions.NotPlayedRecently")
    }
}

struct SectionReorderDropDelegate: DropDelegate {
    let target: IIDXPlayDataSection
    @Binding var dragged: IIDXPlayDataSection?
    @Binding var dropTarget: IIDXPlayDataSection?
    @Binding var order: String

    func dropEntered(info: DropInfo) {
        dropTarget = target
    }

    func dropExited(info: DropInfo) {
        if dropTarget == target { dropTarget = nil }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        defer {
            dragged = nil
            dropTarget = nil
        }
        var sections = IIDXPlayDataSection.order(from: order)
        guard let dragged, dragged != target,
              let from = sections.firstIndex(of: dragged),
              let destination = sections.firstIndex(of: target) else { return false }
        sections.move(fromOffsets: IndexSet(integer: from),
                      toOffset: destination > from ? destination + 1 : destination)
        withAnimation(.smooth.speed(2.0)) {
            order = IIDXPlayDataSection.stored(sections)
        }
        return true
    }
}
