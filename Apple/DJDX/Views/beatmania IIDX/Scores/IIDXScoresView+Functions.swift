import Foundation
import SwiftUI

extension IIDXScoresView {

    func reloadDisplay() {
        if dataState == .initializing {
            dataState = .loading
            loadDisplayData()
        } else {
            withAnimation(.smooth.speed(2.0)) {
                dataState = .loading
            } completion: {
                loadDisplayData()
            }
        }
    }

    private func loadDisplayData() {
        let actor = actor
        let filters = FilterOptions(playType: playTypeToShow,
                                    onlyPlayDataWithScores: isShowingOnlyPlayDataWithScores,
                                    levels: levelsToShow,
                                    difficulties: difficultiesToShow,
                                    clearTypes: clearTypesToShow,
                                    djLevels: djLevelsToShow,
                                    versions: versionsToShow)
        let sortOptions = SortOptions(mode: sortMode, order: sortOrder)
        let version = iidxVersion
        let id = UUID()
        requestID = id
        Task {
            let (unified, songCompactTitles, noteCounts, clearRates) = await Self.fetchDisplayData(
                actor: actor, version: version, filters: filters, sortOptions: sortOptions
            )
            guard requestID == id else { return }
            withAnimation(.smooth.speed(2.0)) {
                provisional = unified.provisional
                self.songRecordClearRates = clearRates
                self.songRecords = unified.records
                self.songCompactTitles = songCompactTitles
                self.songNoteCounts = noteCounts
                filterSongRecords()
                dataState = .presenting
            }
        }
    }

    nonisolated private static func fetchDisplayData(
        actor: IIDXReader, version: IIDXVersion, filters: FilterOptions, sortOptions: SortOptions
    ) async -> (
        IIDXUnifiedScores, [String: IIDXSong], [String: IIDXNoteCount], [IIDXSongRecord: [IIDXLevel: Float]]
    ) {
        let includesSessions = version.includesSessions
        var query = filters
        if includesSessions {
            query.onlyPlayDataWithScores = false
            query.clearTypes = []
            query.djLevels = []
            query.versions = []
            query.difficulties = []
            query.levels = []
        }
        let importFilters = query
        async let songCompactTitlesTask = actor.songCompactTitles()
        let imports = await actor.songRecords(
            on: .now,
            version: version,
            filters: importFilters,
            sortOptions: sortOptions,
            includeUnplayedCatalog: !filters.onlyPlayDataWithScores
        ) ?? []
        let plays = includesSessions
            ? IIDXPlaySessionsDatabase.shared.reviewedPlays(playType: filters.playType) : []
        let metadata = plays.isEmpty ? [:] : await actor.songMetadata()
        var unified = IIDXUnifiedScores.merge(imports: imports, plays: plays, metadata: metadata)
        if filters.onlyPlayDataWithScores {
            unified.records.removeAll { $0.scores().allSatisfy { $0.score == 0 } }
        }
        if !filters.versions.isEmpty {
            unified.records.removeAll { !filters.versions.contains($0.version) }
        }
        var songCompactTitles = await songCompactTitlesTask
        let noteCounts = songCompactTitles.compactMapValues { filters.playType == .single ? $0.spNoteCount : $0.dpNoteCount }
        var songsByMatchKey: [String: IIDXSong] = [:]
        for song in songCompactTitles.values
        where (filters.playType == .single ? song.spNoteCount : song.dpNoteCount) != nil {
            songsByMatchKey[SongTitleMatcher.key(for: song.title)] = song
        }
        var clearRates: [IIDXSongRecord: [IIDXLevel: Float]] = [:]
        for songRecord in unified.records {
            let compactTitle = songRecord.titleCompact()
            if noteCounts[compactTitle] == nil,
               let matchedSong = songsByMatchKey[SongTitleMatcher.key(for: songRecord.title)] {
                songCompactTitles[compactTitle] = matchedSong
            }
            guard let matchedSong = songCompactTitles[compactTitle],
                  let song = filters.playType == .single
                    ? matchedSong.spNoteCount : matchedSong.dpNoteCount else { continue }
            var scoreRates: [IIDXLevel: Float] = [:]
            for score in songRecord.scores() {
                if let noteCount = song.noteCount(for: score.level), noteCount > 0 {
                    scoreRates[score.level] = Float(score.score) / Float(noteCount * 2)
                }
            }
            clearRates[songRecord] = scoreRates
        }
        return (unified, songCompactTitles, noteCounts, clearRates)
    }

    func refreshDisplayedEntries() {
        displayedEntries = levelEntries(from: searchResults ?? songRecords ?? [])
    }

    private var noteCounts: [String: IIDXNoteCount] {
        songCompactTitles.compactMapValues { $0.spNoteCount }
    }

    func filterSongRecords() {
        guard let songRecords else {
            searchResults = nil
            refreshDisplayedEntries()
            return
        }
        let searchTermTrimmed = searchTerm.lowercased().trimmingCharacters(in: .whitespaces)
        if !searchTermTrimmed.isEmpty && searchTermTrimmed.count >= 1 {
            searchResults = songRecords.filter({ songRecord in
                songRecord.title.lowercased().contains(searchTermTrimmed) ||
                songRecord.artist.lowercased().contains(searchTermTrimmed)
            })
        } else {
            searchResults = nil
        }
        refreshDisplayedEntries()
    }

    struct SongLevelEntry {
        let songRecord: IIDXSongRecord
        let level: IIDXLevel
        let score: IIDXLevelScore
        let scoreRate: Float?
        var id: String { "\(songRecord.title)_\(level.rawValue)" }
    }

    func levelEntries(from records: [IIDXSongRecord]) -> [SongLevelEntry] {
        let difficultyRawValues = Set(difficultiesToShow.map(\.rawValue))
        var entries = records.flatMap { record in
            let clearRates = songRecordClearRates[record]
            return Self.allLevels.compactMap { level, keyPath -> SongLevelEntry? in
                let score = record[keyPath: keyPath]
                guard score.difficulty > 0 else { return nil }
                if isShowingOnlyPlayDataWithScores && score.score == 0 { return nil }
                if level == .beginner && isBeginnerLevelHidden { return nil }
                if !levelsToShow.isEmpty && !levelsToShow.contains(level) { return nil }
                if !difficultiesToShow.isEmpty && !difficultyRawValues.contains(score.difficulty) { return nil }
                if !clearTypesToShow.isEmpty &&
                    !clearTypesToShow.contains(where: { $0.rawValue == score.clearType }) { return nil }
                if !djLevelsToShow.isEmpty &&
                    !djLevelsToShow.contains(where: { $0.rawValue == score.djLevel }) { return nil }
                return SongLevelEntry(songRecord: record, level: level, score: score,
                                      scoreRate: clearRates?[level])
            }
        }

        let isAscending = sortOrder == .ascending
        switch sortMode {
        case .title:
            entries.sort { isAscending ? $0.songRecord.title < $1.songRecord.title
                : $0.songRecord.title > $1.songRecord.title }
        case .clearType:
            let order = IIDXClearType.ascending.filter { $0 != .noPlay }.map(\.rawValue)
            entries.sort { lhs, rhs in
                let lhsIndex = order.firstIndex(of: lhs.score.clearType)
                let rhsIndex = order.firstIndex(of: rhs.score.clearType)
                if lhsIndex == rhsIndex { return lhs.songRecord.title < rhs.songRecord.title }
                guard let lhsIndex, let rhsIndex else { return lhsIndex != nil }
                return isAscending ? lhsIndex < rhsIndex : lhsIndex > rhsIndex
            }
        case .djLevel:
            let order = IIDXDJLevel.sorted
            entries.sort { lhs, rhs in
                let leftIndex = order.firstIndex(of: IIDXDJLevel(rawValue: lhs.score.djLevel) ?? .none)
                let rightIndex = order.firstIndex(of: IIDXDJLevel(rawValue: rhs.score.djLevel) ?? .none)
                if leftIndex == rightIndex { return lhs.songRecord.title < rhs.songRecord.title }
                guard let leftIndex, let rightIndex else { return leftIndex != nil }
                return isAscending ? leftIndex < rightIndex : leftIndex > rightIndex
            }
        case .scoreRate:
            entries.sort { lhs, rhs in
                let leftRate = lhs.scoreRate ?? 0
                let rightRate = rhs.scoreRate ?? 0
                if leftRate == rightRate { return lhs.songRecord.title < rhs.songRecord.title }
                return isAscending ? leftRate < rightRate : leftRate > rightRate
            }
        case .score:
            entries.sort { lhs, rhs in
                if lhs.score.score == rhs.score.score { return lhs.songRecord.title < rhs.songRecord.title }
                return isAscending ? lhs.score.score < rhs.score.score
                    : lhs.score.score > rhs.score.score
            }
        case .missCount:
            entries.sort { lhs, rhs in
                if lhs.score.missCount == rhs.score.missCount { return lhs.songRecord.title < rhs.songRecord.title }
                return isAscending ? lhs.score.missCount < rhs.score.missCount
                    : lhs.score.missCount > rhs.score.missCount
            }
        case .difficulty:
            entries.sort { lhs, rhs in
                if lhs.score.difficulty == rhs.score.difficulty { return lhs.songRecord.title < rhs.songRecord.title }
                return isAscending ? lhs.score.difficulty < rhs.score.difficulty
                    : lhs.score.difficulty > rhs.score.difficulty
            }
        case .lastPlayDate:
            entries.sort { isAscending ? $0.songRecord.lastPlayDate < $1.songRecord.lastPlayDate
                : $0.songRecord.lastPlayDate > $1.songRecord.lastPlayDate }
        }

        return entries
    }

    func noteCount(for songRecord: IIDXSongRecord, of level: IIDXLevel) -> Int? {
        let compactTitle = songRecord.titleCompact()
        let keyPath: KeyPath<IIDXNoteCount, Int?>?
        switch level {
        case .beginner: keyPath = \.beginnerNoteCount
        case .normal: keyPath = \.normalNoteCount
        case .hyper: keyPath = \.hyperNoteCount
        case .another: keyPath = \.anotherNoteCount
        case .leggendaria: keyPath = \.leggendariaNoteCount
        default: keyPath = nil
        }
        if let keyPath,
           let song = songCompactTitles[compactTitle] {
            return (songRecord.playType == .single ? song.spNoteCount : song.dpNoteCount)?[keyPath: keyPath]
        } else {
            return nil
        }
    }
}
