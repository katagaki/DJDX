import Foundation
import SQLite

actor IIDXReader {

    var previousFilters: FilterOptions?
    var previousSortOptions: SortOptions?
    var previousIncludeUnplayedCatalog: Bool = false

    var importGroupID: String?
    var allSongRecords: [IIDXSongRecord] = []
    var filteredSongRecords: [IIDXSongRecord] = []
    var sortedSongRecords: [IIDXSongRecord] = []

    var songs: [IIDXSong] = []
    var songNoteCounts: [String: IIDXNoteCount] = [:]
    var versionByMatchKey: [String: String]?

    // MARK: Import Groups

    func importGroup(for selectedDate: Date) -> ImportGroup? {
        guard let database = try? IIDXPlayDataDatabase.current.getReadConnection() else { return nil }
        let table = IIDXPlayDataDatabase.importGroupTable
        let col = IIDXPlayDataDatabase.self

        let startOfDay = Calendar.current.startOfDay(for: selectedDate)
        let startOfNextDay = Calendar.current.date(byAdding: .day, value: 1, to: startOfDay)!

        let query = table
            .filter(col.igImportDate >= startOfDay.timeIntervalSince1970
                    && col.igImportDate < startOfNextDay.timeIntervalSince1970)
            .order(col.igImportDate.asc)
            .limit(1)

        if let row = try? database.pluck(query) {
            return Self.importGroup(from: row)
        }

        // Fallback: closest earlier import group
        let allQuery = table.order(col.igImportDate.asc)
        guard let rows = try? database.prepare(allQuery) else { return nil }

        var closestGroup: ImportGroup?
        for row in rows {
            let group = Self.importGroup(from: row)
            if group.importDate <= selectedDate {
                closestGroup = group
            } else {
                break
            }
        }
        return closestGroup
    }

    func importGroup(for selectedDate: Date, version: IIDXVersion?) -> ImportGroup? {
        guard let version else { return importGroup(for: selectedDate) }
        let groups = importGroups(for: version)
        guard !groups.isEmpty else { return nil }

        let startOfDay = Calendar.current.startOfDay(for: selectedDate)
        let startOfNextDay = Calendar.current.date(byAdding: .day, value: 1, to: startOfDay)!

        if let sameDay = groups.last(where: {
            $0.importDate >= startOfDay && $0.importDate < startOfNextDay
        }) {
            return sameDay
        }
        // Fallback: closest earlier import group within the version.
        return groups.last(where: { $0.importDate <= selectedDate })
    }

    func importGroupID(for selectedDate: Date) -> String? {
        importGroup(for: selectedDate)?.id
    }

    func allImportGroups() -> [ImportGroup] {
        guard let database = try? IIDXPlayDataDatabase.current.getReadConnection() else { return [] }
        let query = IIDXPlayDataDatabase.importGroupTable.order(IIDXPlayDataDatabase.igImportDate.asc)
        return (try? database.prepare(query).map { Self.importGroup(from: $0) }) ?? []
    }

    func allImportGroupsSortedByDateDescending() -> [ImportGroup] {
        guard let database = try? IIDXPlayDataDatabase.current.getReadConnection() else { return [] }
        let query = IIDXPlayDataDatabase.importGroupTable.order(IIDXPlayDataDatabase.igImportDate.desc)
        return (try? database.prepare(query).map { Self.importGroup(from: $0) }) ?? []
    }

    func hasAnyImportGroup() -> Bool {
        [IIDXPlayDataDatabase.shared, .infinitas].contains { playDataDatabase in
            guard let database = try? playDataDatabase.getReadConnection() else { return false }
            return ((try? database.scalar(IIDXPlayDataDatabase.importGroupTable.count)) ?? 0) > 0
        }
    }

    func importGroupIDs(containing playType: IIDXPlayType) -> Set<String> {
        let col = IIDXPlayDataDatabase.self
        let query = col.songRecordTable
            .select(distinct: col.srImportGroupID)
            .filter(col.srPlayType == playType.rawValue)
        guard let database = try? col.current.getReadConnection(),
              let rows = try? database.prepare(query) else { return [] }
        return Set(rows.map { $0[col.srImportGroupID] })
    }

    // MARK: Notes Radar

    func notesRadar(for importGroupID: String, playType: IIDXPlayType) -> RadarData? {
        guard let database = try? IIDXPlayDataDatabase.current.getReadConnection() else { return nil }
        let col = IIDXPlayDataDatabase.self
        guard let row = try? database.pluck(col.notesRadarTable
            .filter(col.nrImportGroupID == importGroupID && col.nrPlayType == playType.rawValue)) else {
            return nil
        }
        return RadarData(
            notes: row[col.nrNotes],
            chord: row[col.nrChord],
            peak: row[col.nrPeak],
            charge: row[col.nrCharge],
            scratch: row[col.nrScratch],
            soflan: row[col.nrSoflan]
        )
    }

    // MARK: Song Records

    func invalidateCachedRecords() {
        importGroupID = nil
        songs = []
        songNoteCounts = [:]
        versionByMatchKey = nil
    }

    func songRecords(for importGroupID: String) -> [IIDXSongRecord] {
        guard let database = try? IIDXPlayDataDatabase.current.getReadConnection() else { return [] }
        let query = IIDXPlayDataDatabase.songRecordTable
            .filter(IIDXPlayDataDatabase.srImportGroupID == importGroupID)
            .order(IIDXPlayDataDatabase.srTitle.asc)
        return (try? database.prepare(query).map { Self.songRecord(from: $0) }) ?? []
    }

    func songRecords(for importGroupID: String, playType: IIDXPlayType) -> [IIDXSongRecord] {
        guard let database = try? IIDXPlayDataDatabase.current.getReadConnection() else { return [] }
        let query = IIDXPlayDataDatabase.songRecordTable
            .filter(IIDXPlayDataDatabase.srImportGroupID == importGroupID
                    && IIDXPlayDataDatabase.srPlayType == playType.rawValue)
            .order(IIDXPlayDataDatabase.srTitle.asc)
        return (try? database.prepare(query).map { Self.songRecord(from: $0) }) ?? []
    }

    func songRecordsForSong(title: String) -> [IIDXSongRecord] {
        guard let database = try? IIDXPlayDataDatabase.current.getReadConnection() else { return [] }
        let query = IIDXPlayDataDatabase.songRecordTable
            .filter(IIDXPlayDataDatabase.srTitle == title)
        return (try? database.prepare(query).map { Self.songRecord(from: $0) }) ?? []
    }

    func songMetadata() -> [String: IIDXSongMetadata] {
        let db = IIDXPlayDataDatabase.self
        let query = db.songRecordTable.select(distinct: db.srTitle, db.srVersion, db.srGenre, db.srArtist)
        guard let database = try? db.current.getReadConnection(),
              let rows = try? database.prepare(query) else { return [:] }
        var result: [String: IIDXSongMetadata] = [:]
        for row in rows {
            let title = row[db.srTitle]
            result[title.compact] = IIDXSongMetadata(
                title: title, version: row[db.srVersion], genre: row[db.srGenre], artist: row[db.srArtist]
            )
        }
        return result
    }

    func chartHistory(title: String, playType: IIDXPlayType, level: IIDXLevel) -> [Date: Int] {
        let db = IIDXPlayDataDatabase.self
        guard let database = try? db.current.getReadConnection() else { return [:] }
        let query = db.songRecordTable.filter(db.srTitle == title && db.srPlayType == playType.rawValue)
        guard let rows = try? database.prepare(query) else { return [:] }
        let dates = Dictionary(uniqueKeysWithValues: allImportGroups().map { ($0.id, $0.importDate) })
        var history: [Date: Int] = [:]
        for row in rows {
            guard let date = dates[row[db.srImportGroupID]],
                  let value = Self.songRecord(from: row).score(for: level), value.score > 0 else { continue }
            history[date] = value.score
        }
        return history
    }

    func songRecords(
        on playDataDate: Date,
        version: IIDXVersion? = nil,
        filters: FilterOptions?,
        sortOptions: SortOptions?,
        includeUnplayedCatalog: Bool = false
    ) -> [IIDXSongRecord]? {

        guard let importGroup = importGroup(for: playDataDate, version: version) else {
            return nil
        }

        if importGroupID != importGroup.id {
            importGroupID = importGroup.id
            previousFilters = nil
            previousSortOptions = nil
            previousIncludeUnplayedCatalog = false

            allSongRecords = songRecords(for: importGroup.id)

            if songs.isEmpty {
                songs = fetchAllSongs()
            }
            if songNoteCounts.isEmpty {
                songNoteCounts = songs
                    .reduce(into: [:]) { partialResult, song in
                        partialResult[song.titleCompact()] = song.spNoteCount
                    }
            }
        }
        var songRecords: [IIDXSongRecord] = []
        let catalogModeChanged = includeUnplayedCatalog != previousIncludeUnplayedCatalog

        if (filters != previousFilters || catalogModeChanged), let filters {
            debugPrint("Filters were changed, filtering")

            filteredSongRecords = allSongRecords.filter({
                $0.playType == filters.playType
            })

            if includeUnplayedCatalog && !filters.onlyPlayDataWithScores {
                let unplayedRecords = unplayedCatalogRecords(
                    for: filters.playType,
                    excluding: filteredSongRecords
                )
                filteredSongRecords.append(contentsOf: unplayedRecords)
            }

            if !filters.versions.isEmpty {
                filteredSongRecords.removeAll { !filters.versions.contains($0.version) }
            }

            if filters.onlyPlayDataWithScores {
                filteredSongRecords.removeAll { songRecord in
                    songRecord.beginnerScore.score == 0 &&
                    songRecord.normalScore.score == 0 &&
                    songRecord.hyperScore.score == 0 &&
                    songRecord.anotherScore.score == 0 &&
                    songRecord.leggendariaScore.score == 0
                }
            }

            let hasLevelFilter = !filters.levels.isEmpty
            let hasDifficultyFilter = !filters.difficulties.isEmpty
            let hasClearTypeFilter = !filters.clearTypes.isEmpty
            let hasDJLevelFilter = !filters.djLevels.isEmpty
            let difficultyRawValues = Set(filters.difficulties.map(\.rawValue))
            let clearTypeRawValues = Set(filters.clearTypes.map(\.rawValue))
            let djLevelRawValues = Set(filters.djLevels.map(\.rawValue))

            if hasLevelFilter || hasDifficultyFilter || hasClearTypeFilter || hasDJLevelFilter {
                filteredSongRecords.removeAll { songRecord in
                    let scores = songRecord.scores()
                    let hasMatchingScore = scores.contains { score in
                        if hasLevelFilter, !filters.levels.contains(score.level) {
                            return false
                        }
                        if hasDifficultyFilter, !difficultyRawValues.contains(score.difficulty) {
                            return false
                        }
                        if hasClearTypeFilter, !clearTypeRawValues.contains(score.clearType) {
                            return false
                        }
                        if hasDJLevelFilter, !djLevelRawValues.contains(score.djLevel) {
                            return false
                        }
                        if filters.onlyPlayDataWithScores, score.score == 0 {
                            return false
                        }
                        return true
                    }
                    return !hasMatchingScore
                }
            }

            songRecords = filteredSongRecords
        } else {
            debugPrint("Filters were not changed, using previously filtered song records")
            songRecords = filteredSongRecords
        }

        if filters != previousFilters || sortOptions != previousSortOptions || catalogModeChanged, let sortOptions {
            debugPrint("Filters or sort options were changed, sorting")

            sortedSongRecords = songRecords
            var songLevelScores: [IIDXSongRecord: IIDXLevelScore] = [:]

            if sortOptions.mode != .title && sortOptions.mode != .lastPlayDate {
                if let levels = filters?.levels,
                   levels.count == 1,
                   let level = levels.first,
                   let keyPath = scoreKeyPath(for: level) {
                    songLevelScores = sortedSongRecords.reduce(into: [:], { partialResult, songRecord in
                        partialResult[songRecord] = songRecord[keyPath: keyPath]
                    })
                } else if let difficulties = filters?.difficulties,
                          difficulties.count == 1,
                          let difficulty = difficulties.first {
                    songLevelScores = sortedSongRecords.reduce(into: [:], { partialResult, songRecord in
                        partialResult[songRecord] = songRecord.score(for: difficulty)
                    })
                }
            }

            let isAscending = sortOptions.order == .ascending

            if songLevelScores.isEmpty {
                sortedSongRecords.sort { lhs, rhs in
                    isAscending ? lhs.title < rhs.title : lhs.title > rhs.title
                }
            } else {
            switch sortOptions.mode {
            case .title:
                sortedSongRecords.sort { lhs, rhs in
                    isAscending ? lhs.title < rhs.title : lhs.title > rhs.title
                }
            case .clearType:
                let clearTypes = IIDXClearType.ascending.filter { $0 != .noPlay }.map(\.rawValue)
                sortedSongRecords = songLevelScores
                    .sorted(by: { lhs, rhs in
                        let lhsIndex = clearTypes.firstIndex(of: lhs.value.clearType)
                        let rhsIndex = clearTypes.firstIndex(of: rhs.value.clearType)
                        if lhsIndex == rhsIndex {
                            return lhs.key.title < rhs.key.title
                        } else {
                            if let lhsIndex, let rhsIndex {
                                return isAscending ? lhsIndex < rhsIndex : lhsIndex > rhsIndex
                            } else {
                                return lhsIndex != nil
                            }
                        }
                    })
                    .map({ $0.key })
            case .djLevel:
                let djLevels = IIDXDJLevel.sorted
                sortedSongRecords = songLevelScores
                    .sorted(by: { lhs, rhs in
                        let lhsIndex = djLevels.firstIndex(of: lhs.value.djLevelEnum())
                        let rhsIndex = djLevels.firstIndex(of: rhs.value.djLevelEnum())
                        if lhsIndex == rhsIndex {
                            return lhs.key.title < rhs.key.title
                        } else {
                            if let lhsIndex, let rhsIndex {
                                return isAscending ? lhsIndex < rhsIndex : lhsIndex > rhsIndex
                            } else {
                                if lhsIndex == nil && rhsIndex != nil {
                                    return false
                                } else {
                                    return true
                                }
                            }
                        }
                    })
                    .map({ $0.key })
            case .scoreRate:
                if songNoteCounts.count > 0 {
                    sortedSongRecords = songLevelScores
                        .sorted(by: { lhs, rhs in
                            let lhsSong = songNoteCounts[lhs.key.titleCompact()]
                            let rhsSong = songNoteCounts[rhs.key.titleCompact()]
                            if lhsSong == nil && rhsSong != nil {
                                return false
                            } else if lhsSong != nil && rhsSong == nil {
                                return true
                            } else if let lhsSong, let rhsSong {
                                if let lhsNoteCount = lhsSong.noteCount(for: lhs.value.level),
                                   let rhsNoteCount = rhsSong.noteCount(for: rhs.value.level) {
                                    let lhsScoreRate = Float(lhs.value.score) / Float(lhsNoteCount * 2)
                                    let rhsScoreRate = Float(rhs.value.score) / Float(rhsNoteCount * 2)
                                    if lhsScoreRate.isZero && rhsScoreRate > .zero {
                                        return false
                                    } else if rhsScoreRate.isZero && rhsScoreRate > .zero {
                                        return true
                                    } else if lhsScoreRate.isZero && rhsScoreRate.isZero {
                                        return lhs.key.title < rhs.key.title
                                    } else {
                                        return isAscending ? lhsScoreRate < rhsScoreRate
                                            : lhsScoreRate > rhsScoreRate
                                    }
                                } else {
                                    return false
                                }
                            } else {
                                return lhs.key.title < rhs.key.title
                            }
                        })
                        .map({ $0.key })
                }
            case .score:
                sortedSongRecords = songLevelScores
                    .sorted(by: { lhs, rhs in
                        if lhs.value.score == rhs.value.score {
                            return lhs.key.title < rhs.key.title
                        } else {
                            return isAscending ? lhs.value.score < rhs.value.score
                                : lhs.value.score > rhs.value.score
                        }
                    })
                    .map({ $0.key })
            case .missCount:
                sortedSongRecords = songLevelScores
                    .sorted(by: { lhs, rhs in
                        if lhs.value.missCount == rhs.value.missCount {
                            return lhs.key.title < rhs.key.title
                        } else {
                            return isAscending ? lhs.value.missCount < rhs.value.missCount
                                : lhs.value.missCount > rhs.value.missCount
                        }
                    })
                    .map({ $0.key })
            case .difficulty:
                sortedSongRecords = songLevelScores
                    .sorted(by: { lhs, rhs in
                        if lhs.value.difficulty == rhs.value.difficulty {
                            return lhs.key.title < rhs.key.title
                        } else {
                            return isAscending ? lhs.value.difficulty < rhs.value.difficulty
                                : lhs.value.difficulty > rhs.value.difficulty
                        }
                    })
                    .map({ $0.key })
            case .lastPlayDate:
                sortedSongRecords.sort { lhs, rhs in
                    isAscending ? lhs.lastPlayDate < rhs.lastPlayDate
                        : lhs.lastPlayDate > rhs.lastPlayDate
                }
            }
            } // else songLevelScores.isEmpty

            songRecords = sortedSongRecords
        } else {
            debugPrint("Filters or sort options were not changed, using previously sorted song records")
            songRecords = sortedSongRecords
        }

        previousFilters = filters
        previousSortOptions = sortOptions
        previousIncludeUnplayedCatalog = includeUnplayedCatalog
        return songRecords
    }

    // MARK: Unplayed Catalog

    private func unplayedCatalogRecords(
        for playType: IIDXPlayType,
        excluding playedRecords: [IIDXSongRecord]
    ) -> [IIDXSongRecord] {
        var playedIndex = SongTitleIndex()
        for record in playedRecords {
            let fp = SongTitleMatcher.LevelFingerprint(
                normal: record.normalScore.difficulty,
                hyper: record.hyperScore.difficulty,
                another: record.anotherScore.difficulty,
                leggendaria: record.leggendariaScore.difficulty
            )
            playedIndex.insert(title: record.title, fingerprint: fp)
        }

        let versions = loadVersionByMatchKey()
        var seenKeys: Set<String> = []
        var result: [IIDXSongRecord] = []

        if !songs.isEmpty {
            for song in songs {
                let levels = playType == .single ? song.spLevels : song.dpLevels
                guard !levels.isEmpty else { continue }
                let fp = SongTitleMatcher.LevelFingerprint(
                    normal: levels[.normal] ?? 0,
                    hyper: levels[.hyper] ?? 0,
                    another: levels[.another] ?? 0,
                    leggendaria: levels[.leggendaria] ?? 0
                )
                let key = SongTitleMatcher.key(for: song.title)
                guard !key.isEmpty,
                      !seenKeys.contains(key),
                      !playedIndex.contains(title: song.title, fingerprint: fp) else { continue }
                seenKeys.insert(key)
                result.append(Self.makeUnplayedRecord(
                    title: song.title,
                    version: versions[key] ?? "",
                    playType: playType,
                    levels: levels
                ))
            }
            return result
        }

        for entry in loadTextageFallbackEntries() {
            let levels = playType == .single ? entry.single : entry.double
            guard !levels.isEmpty else { continue }
            let fp = SongTitleMatcher.LevelFingerprint(
                normal: levels[.normal] ?? 0,
                hyper: levels[.hyper] ?? 0,
                another: levels[.another] ?? 0,
                leggendaria: levels[.leggendaria] ?? 0
            )
            let key = SongTitleMatcher.key(for: entry.title)
            guard !key.isEmpty,
                  !seenKeys.contains(key),
                  !playedIndex.contains(title: entry.title, fingerprint: fp) else { continue }
            seenKeys.insert(key)
            result.append(Self.makeUnplayedRecord(
                title: entry.title,
                version: Self.versionName(for: entry.version),
                playType: playType,
                levels: levels
            ))
        }
        return result
    }

    private func loadVersionByMatchKey() -> [String: String] {
        if let cached = versionByMatchKey { return cached }
        var map: [String: String] = [:]
        if let database = try? TextageDatabase.shared.getReadConnection(),
           let rows = try? database.prepare(TextageDatabase.chartTable) {
            let col = TextageDatabase.self
            for row in rows {
                let name = Self.versionName(for: row[col.chartVersion])
                guard !name.isEmpty else { continue }
                let key = SongTitleMatcher.key(for: row[col.chartTitle])
                if !key.isEmpty { map[key] = name }
            }
        }
        if let database = try? TextageChartViewerDatabase.shared.getReadConnection(),
           let rows = try? database.prepare(TextageChartViewerDatabase.chartTable) {
            let col = TextageChartViewerDatabase.self
            for row in rows {
                let name = Self.versionName(for: row[col.chartVersion])
                guard !name.isEmpty else { continue }
                let key = SongTitleMatcher.key(for: row[col.chartTitle])
                if !key.isEmpty { map[key] = name }
            }
        }
        versionByMatchKey = map
        return map
    }

    private func loadTextageFallbackEntries() -> [(title: String, version: Int, single: [IIDXLevel: Int], double: [IIDXLevel: Int])] {
        if let database = try? TextageChartViewerDatabase.shared.getReadConnection(),
           let rows = try? database.prepare(TextageChartViewerDatabase.chartTable) {
            let col = TextageChartViewerDatabase.self
            let entries: [(title: String, version: Int, single: [IIDXLevel: Int], double: [IIDXLevel: Int])] = rows.map { row in
                var single: [IIDXLevel: Int] = [:]
                if row[col.chartSPBeginner] > 0 { single[.beginner] = row[col.chartSPBeginner] }
                if row[col.chartSPNormal] > 0 { single[.normal] = row[col.chartSPNormal] }
                if row[col.chartSPHyper] > 0 { single[.hyper] = row[col.chartSPHyper] }
                if row[col.chartSPAnother] > 0 { single[.another] = row[col.chartSPAnother] }
                if row[col.chartSPLeggendaria] > 0 { single[.leggendaria] = row[col.chartSPLeggendaria] }
                var double: [IIDXLevel: Int] = [:]
                if row[col.chartDPBeginner] > 0 { double[.beginner] = row[col.chartDPBeginner] }
                if row[col.chartDPNormal] > 0 { double[.normal] = row[col.chartDPNormal] }
                if row[col.chartDPHyper] > 0 { double[.hyper] = row[col.chartDPHyper] }
                if row[col.chartDPAnother] > 0 { double[.another] = row[col.chartDPAnother] }
                if row[col.chartDPLeggendaria] > 0 { double[.leggendaria] = row[col.chartDPLeggendaria] }
                return (row[col.chartTitle], row[col.chartVersion], single, double)
            }
            if !entries.isEmpty { return entries }
        }
        if let database = try? TextageDatabase.shared.getReadConnection(),
           let rows = try? database.prepare(TextageDatabase.chartTable) {
            let col = TextageDatabase.self
            return rows.map { row in
                var single: [IIDXLevel: Int] = [:]
                if row[col.chartSPNormal] > 0 { single[.normal] = row[col.chartSPNormal] }
                if row[col.chartSPHyper] > 0 { single[.hyper] = row[col.chartSPHyper] }
                if row[col.chartSPAnother] > 0 { single[.another] = row[col.chartSPAnother] }
                if row[col.chartSPLeggendaria] > 0 { single[.leggendaria] = row[col.chartSPLeggendaria] }
                var double: [IIDXLevel: Int] = [:]
                if row[col.chartDPNormal] > 0 { double[.normal] = row[col.chartDPNormal] }
                if row[col.chartDPHyper] > 0 { double[.hyper] = row[col.chartDPHyper] }
                if row[col.chartDPAnother] > 0 { double[.another] = row[col.chartDPAnother] }
                if row[col.chartDPLeggendaria] > 0 { double[.leggendaria] = row[col.chartDPLeggendaria] }
                return (row[col.chartTitle], row[col.chartVersion], single, double)
            }
        }
        return []
    }

    private static func versionName(for rawVersion: Int) -> String {
        if rawVersion == 35 { return IIDXVersion.iidx1stStyle.marketingName }
        return IIDXVersion(rawValue: rawVersion)?.marketingName ?? ""
    }

    private static func makeUnplayedRecord(
        title: String,
        version: String,
        playType: IIDXPlayType,
        levels: [IIDXLevel: Int]
    ) -> IIDXSongRecord {
        let record = IIDXSongRecord()
        record.title = title
        record.version = version
        record.playType = playType
        record.lastPlayDate = .distantPast
        if let difficulty = levels[.beginner], difficulty > 0 {
            record.beginnerScore = IIDXLevelScore(level: .beginner, difficulty: difficulty)
        }
        if let difficulty = levels[.normal], difficulty > 0 {
            record.normalScore = IIDXLevelScore(level: .normal, difficulty: difficulty)
        }
        if let difficulty = levels[.hyper], difficulty > 0 {
            record.hyperScore = IIDXLevelScore(level: .hyper, difficulty: difficulty)
        }
        if let difficulty = levels[.another], difficulty > 0 {
            record.anotherScore = IIDXLevelScore(level: .another, difficulty: difficulty)
        }
        if let difficulty = levels[.leggendaria], difficulty > 0 {
            record.leggendariaScore = IIDXLevelScore(level: .leggendaria, difficulty: difficulty)
        }
        return record
    }

    // MARK: Song Metadata

    func songCompactTitles() -> [String: IIDXSong] {
        if songs.isEmpty {
            songs = fetchAllSongs()
        }
        var result: [String: IIDXSong] = [:]
        songs.forEach { song in
            result[song.titleCompact()] = song
        }
        return result
    }

    func fetchAllSongs() -> [IIDXSong] {
        guard let database = try? BEMANIWikiDatabase.shared.getReadConnection() else { return [] }
        let query = BEMANIWikiDatabase.songTable.order(BEMANIWikiDatabase.songTitle.asc)
        return (try? database.prepare(query).map { Self.song(from: $0) }) ?? []
    }

    func matchBEMANIWikiSong(title: String, playType: IIDXPlayType) -> IIDXSong? {
        let needle = title.compact
        guard needle.count >= 2 else { return nil }
        let songs = fetchAllSongs()
        guard !songs.isEmpty else { return nil }

        func hasNotes(_ song: IIDXSong) -> Bool {
            (playType == .single ? song.spNoteCount : song.dpNoteCount) != nil
        }

        if let exact = songs.first(where: { $0.titleCompact() == needle && hasNotes($0) })
            ?? songs.first(where: { $0.titleCompact() == needle }) {
            return exact
        }

        var best: (song: IIDXSong, ratio: Double)?
        for song in songs {
            let candidate = song.titleCompact()
            guard candidate.count >= 2 else { continue }
            let ratio = needle.editRatio(to: candidate)
            guard ratio <= 0.2 else { continue }
            if best == nil || ratio < best!.ratio
                || (ratio == best!.ratio && hasNotes(song) && !hasNotes(best!.song)) {
                best = (song, ratio)
            }
        }
        return best?.song
    }

    // MARK: BM2DX Notes Radar

    private static var hasRadarValues: SQLite.Expression<Bool> {
        let col = BM2DXDatabase.self
        return col.nrNotes > 0.0 || col.nrChord > 0.0 || col.nrPeak > 0.0 ||
            col.nrCharge > 0.0 || col.nrScratch > 0.0 || col.nrSoflan > 0.0
    }

    func fetchChartRadarData(title: String, playType: IIDXPlayType, difficulty: Int) -> ChartRadarData? {
        guard let database = try? BM2DXDatabase.shared.getReadConnection() else { return nil }
        let col = BM2DXDatabase.self
        let playTypeString = playType == .single ? "SP" : "DP"
        let query = col.notesRadarTable
            .filter(col.nrTitle == title && col.nrPlayType == playTypeString && col.nrDifficulty == difficulty)
            .filter(Self.hasRadarValues)
            .limit(1)
        guard let row = try? database.pluck(query) else { return nil }
        return ChartRadarData(
            title: row[col.nrTitle],
            playType: row[col.nrPlayType],
            difficulty: row[col.nrDifficulty],
            noteCount: row[col.nrNoteCount],
            radarData: RadarData(
                notes: row[col.nrNotes],
                chord: row[col.nrChord],
                peak: row[col.nrPeak],
                charge: row[col.nrCharge],
                scratch: row[col.nrScratch],
                soflan: row[col.nrSoflan]
            )
        )
    }

    func fetchAllChartRadarData() -> [ChartRadarData] {
        guard let database = try? BM2DXDatabase.shared.getReadConnection() else { return [] }
        let col = BM2DXDatabase.self
        let query = col.notesRadarTable.filter(Self.hasRadarValues).order(col.nrTitle.asc)
        return (try? database.prepare(query).map { row in
            ChartRadarData(
                title: row[col.nrTitle],
                playType: row[col.nrPlayType],
                difficulty: row[col.nrDifficulty],
                noteCount: row[col.nrNoteCount],
                radarData: RadarData(
                    notes: row[col.nrNotes],
                    chord: row[col.nrChord],
                    peak: row[col.nrPeak],
                    charge: row[col.nrCharge],
                    scratch: row[col.nrScratch],
                    soflan: row[col.nrSoflan]
                )
            )
        }) ?? []
    }

    func hasSessionSongNames() -> Bool {
        if bemaniWikiSongCount() > 0 { return true }
        guard let database = try? IIDXPlayDataDatabase.shared.getReadConnection() else { return false }
        return ((try? database.pluck(IIDXPlayDataDatabase.songRecordTable)) ?? nil) != nil
    }

    func bemaniWikiSongCount() -> Int {
        guard let database = try? BEMANIWikiDatabase.shared.getReadConnection() else { return 0 }
        return (try? database.scalar(BEMANIWikiDatabase.songTable.count)) ?? 0
    }

    func chartRadarDataCount() -> Int {
        guard let database = try? BM2DXDatabase.shared.getReadConnection() else { return 0 }
        return (try? database.scalar(BM2DXDatabase.notesRadarTable.filter(Self.hasRadarValues).count)) ?? 0
    }

    func textageChartCount() -> Int {
        guard let database = try? TextageDatabase.shared.getReadConnection() else { return 0 }
        return (try? database.scalar(TextageDatabase.chartTable.count)) ?? 0
    }

    func textageScoreReferences() -> [TextageScoreReference] {
        guard let database = try? TextageDatabase.shared.getReadConnection(),
              let rows = try? database.prepare(TextageDatabase.chartTable) else { return [] }
        return rows.map {
            TextageScoreReference(version: $0[TextageDatabase.chartVersion], tag: $0[TextageDatabase.chartTag])
        }
    }

    func textageChart(title: String) -> TextageChart? {
        guard let database = try? TextageDatabase.shared.getReadConnection() else { return nil }
        let col = TextageDatabase.self
        let query = col.chartTable.filter(col.chartTitleCompact == title.compact).limit(1)
        guard let row = try? database.pluck(query) else { return nil }
        return TextageChart(
            tag: row[col.chartTag],
            version: row[col.chartVersion],
            title: row[col.chartTitle],
            spNormal: row[col.chartSPNormal],
            spHyper: row[col.chartSPHyper],
            spAnother: row[col.chartSPAnother],
            spLeggendaria: row[col.chartSPLeggendaria],
            dpNormal: row[col.chartDPNormal],
            dpHyper: row[col.chartDPHyper],
            dpAnother: row[col.chartDPAnother],
            dpLeggendaria: row[col.chartDPLeggendaria]
        )
    }

    func textageChartViewerChartCount() -> Int {
        guard let database = try? TextageChartViewerDatabase.shared.getReadConnection() else { return 0 }
        return (try? database.scalar(TextageChartViewerDatabase.chartTable.count)) ?? 0
    }

    func textageChartViewerChart(title: String) -> TextageChartViewerChart? {
        guard let database = try? TextageChartViewerDatabase.shared.getReadConnection() else { return nil }
        let col = TextageChartViewerDatabase.self
        let query = col.chartTable.filter(col.chartTitleCompact == title.compact).limit(1)
        guard let row = try? database.pluck(query) else { return nil }
        return TextageChartViewerChart(
            songId: row[col.chartSongId],
            version: row[col.chartVersion],
            title: row[col.chartTitle],
            spBeginner: row[col.chartSPBeginner],
            spNormal: row[col.chartSPNormal],
            spHyper: row[col.chartSPHyper],
            spAnother: row[col.chartSPAnother],
            spLeggendaria: row[col.chartSPLeggendaria],
            dpBeginner: row[col.chartDPBeginner],
            dpNormal: row[col.chartDPNormal],
            dpHyper: row[col.chartDPHyper],
            dpAnother: row[col.chartDPAnother],
            dpLeggendaria: row[col.chartDPLeggendaria]
        )
    }

    // MARK: Analytics - Aggregated Counts

    private struct LevelColumns {
        let level: IIDXLevel
        let difficulty: SQLite.Expression<Int>
        let clearType: SQLite.Expression<String>
        let djLevel: SQLite.Expression<String>
        let score: SQLite.Expression<Int>
    }

    private static let levelColumns: [LevelColumns] = {
        let cols = IIDXPlayDataDatabase.self
        return [
            LevelColumns(level: .beginner, difficulty: cols.srBeginnerDifficulty,
                         clearType: cols.srBeginnerClearType,
                         djLevel: cols.srBeginnerDJLevel, score: cols.srBeginnerScore),
            LevelColumns(level: .normal, difficulty: cols.srNormalDifficulty,
                         clearType: cols.srNormalClearType,
                         djLevel: cols.srNormalDJLevel, score: cols.srNormalScore),
            LevelColumns(level: .hyper, difficulty: cols.srHyperDifficulty,
                         clearType: cols.srHyperClearType,
                         djLevel: cols.srHyperDJLevel, score: cols.srHyperScore),
            LevelColumns(level: .another, difficulty: cols.srAnotherDifficulty,
                         clearType: cols.srAnotherClearType,
                         djLevel: cols.srAnotherDJLevel, score: cols.srAnotherScore),
            LevelColumns(level: .leggendaria, difficulty: cols.srLeggendariaDifficulty,
                         clearType: cols.srLeggendariaClearType,
                         djLevel: cols.srLeggendariaDJLevel, score: cols.srLeggendariaScore)
        ]
    }()

    func aggregatedCounts(
        for importGroupIDs: [String],
        playType: IIDXPlayType,
        filters: FilterOptions? = nil
    ) -> (clearType: [String: [Int: [String: Int]]], djLevel: [String: [Int: [String: Int]]]) {
        guard let database = try? IIDXPlayDataDatabase.current.getReadConnection() else {
            return ([:], [:])
        }
        let cols = IIDXPlayDataDatabase.self

        var clearTypeResult: [String: [Int: [String: Int]]] = [:]
        var djLevelResult: [String: [Int: [String: Int]]] = [:]

        let idSet = importGroupIDs
        var table = IIDXPlayDataDatabase.songRecordTable
            .filter(idSet.contains(cols.srImportGroupID) && cols.srPlayType == playType.rawValue)
        if let versions = filters?.versions, !versions.isEmpty {
            table = table.filter(Array(versions).contains(cols.srVersion))
        }

        for level in Self.levelColumns {
            guard let levelTable = Self.filteredTable(table, for: level, filters: filters) else { continue }

            let clearQuery = levelTable
                .select(cols.srImportGroupID, level.difficulty, level.clearType, level.score.count)
                .filter(level.difficulty > 0 && level.clearType != "NO PLAY" && level.score > 0)
                .group(cols.srImportGroupID, level.difficulty, level.clearType)

            if let rows = try? database.prepare(clearQuery) {
                for row in rows {
                    let igID = row[cols.srImportGroupID]
                    let diff = row[level.difficulty]
                    let clearType = row[level.clearType]
                    let count = row[level.score.count]
                    clearTypeResult[igID, default: [:]][diff, default: [:]][clearType, default: 0] += count
                }
            }

            let djQuery = levelTable
                .select(cols.srImportGroupID, level.difficulty, level.djLevel, level.djLevel.count)
                .filter(level.difficulty > 0 && level.djLevel != "---")
                .group(cols.srImportGroupID, level.difficulty, level.djLevel)

            if let rows = try? database.prepare(djQuery) {
                for row in rows {
                    let igID = row[cols.srImportGroupID]
                    let diff = row[level.difficulty]
                    let djLevel = row[level.djLevel]
                    let count = row[level.djLevel.count]
                    djLevelResult[igID, default: [:]][diff, default: [:]][djLevel, default: 0] += count
                }
            }
        }

        return (clearTypeResult, djLevelResult)
    }

    private static func filteredTable(_ table: Table, for level: LevelColumns, filters: FilterOptions?) -> Table? {
        guard let filters else { return table }
        if !filters.levels.isEmpty, !filters.levels.contains(level.level) { return nil }
        var table = table
        if !filters.difficulties.isEmpty {
            table = table.filter(filters.difficulties.map(\.rawValue).contains(level.difficulty))
        }
        if !filters.clearTypes.isEmpty {
            table = table.filter(filters.clearTypes.map(\.rawValue).contains(level.clearType))
        }
        if !filters.djLevels.isEmpty {
            table = table.filter(filters.djLevels.map(\.rawValue).contains(level.djLevel))
        }
        if filters.onlyPlayDataWithScores {
            table = table.filter(level.score > 0)
        }
        return table
    }

    func importGroups(for version: IIDXVersion) -> [ImportGroup] {
        let playData = IIDXPlayDataDatabase.current
        guard let database = try? playData.getReadConnection() else { return [] }
        var query = IIDXPlayDataDatabase.importGroupTable
            .order(IIDXPlayDataDatabase.igImportDate.asc)
        if !playData.isVersionless {
            query = query.filter(IIDXPlayDataDatabase.igIIDXVersion == version.rawValue)
        }
        return (try? database.prepare(query).map { Self.importGroup(from: $0) }) ?? []
    }

    // MARK: Tower Entries

    func allTowerEntries() -> [IIDXTowerEntry] {
        guard let database = try? IIDXPlayDataDatabase.current.getReadConnection() else { return [] }
        let query = IIDXPlayDataDatabase.towerEntryTable.order(IIDXPlayDataDatabase.tePlayDate.desc)
        return (try? database.prepare(query).map { Self.towerEntry(from: $0) }) ?? []
    }

    // MARK: Key Paths

    func scoreKeyPath(for level: IIDXLevel) -> KeyPath<IIDXSongRecord, IIDXLevelScore>? {
        switch level {
        case .beginner: return \.beginnerScore
        case .normal: return \.normalScore
        case .hyper: return \.hyperScore
        case .another: return \.anotherScore
        case .leggendaria: return \.leggendariaScore
        default: return nil
        }
    }

    // MARK: Row Mapping

    static func importGroup(from row: Row) -> ImportGroup {
        let group = ImportGroup(
            importDate: Date(timeIntervalSince1970: row[IIDXPlayDataDatabase.igImportDate]),
            iidxVersion: row[IIDXPlayDataDatabase.igIIDXVersion].flatMap { IIDXVersion(rawValue: $0) } ?? .epolis
        )
        group.id = row[IIDXPlayDataDatabase.igID]
        if row[IIDXPlayDataDatabase.igIIDXVersion] == nil {
            group.iidxVersion = nil
        }
        return group
    }

    static func songRecord(from row: Row) -> IIDXSongRecord {
        let record = IIDXSongRecord()
        record.version = row[IIDXPlayDataDatabase.srVersion]
        record.title = row[IIDXPlayDataDatabase.srTitle]
        record.genre = row[IIDXPlayDataDatabase.srGenre]
        record.artist = row[IIDXPlayDataDatabase.srArtist]
        record.playCount = row[IIDXPlayDataDatabase.srPlayCount]
        record.playType = IIDXPlayType(rawValue: row[IIDXPlayDataDatabase.srPlayType]) ?? .single
        record.lastPlayDate = Date(timeIntervalSince1970: row[IIDXPlayDataDatabase.srLastPlayDate])

        record.beginnerScore = levelScore(from: row, prefix: "beginner")
        record.normalScore = levelScore(from: row, prefix: "normal")
        record.hyperScore = levelScore(from: row, prefix: "hyper")
        record.anotherScore = levelScore(from: row, prefix: "another")
        record.leggendariaScore = levelScore(from: row, prefix: "leggendaria")

        return record
    }

    private static func levelScore(from row: Row, prefix: String) -> IIDXLevelScore {
        let database = IIDXPlayDataDatabase.self
        let levelCol: SQLite.Expression<String>
        let diffCol: SQLite.Expression<Int>
        let scoreCol: SQLite.Expression<Int>
        let pgCol: SQLite.Expression<Int>
        let gCol: SQLite.Expression<Int>
        let mCol: SQLite.Expression<Int>
        let ctCol: SQLite.Expression<String>
        let djCol: SQLite.Expression<String>

        switch prefix {
        case "beginner":
            levelCol = database.srBeginnerLevel; diffCol = database.srBeginnerDifficulty
            scoreCol = database.srBeginnerScore; pgCol = database.srBeginnerPerfectGreatCount
            gCol = database.srBeginnerGreatCount; mCol = database.srBeginnerMissCount
            ctCol = database.srBeginnerClearType; djCol = database.srBeginnerDJLevel
        case "normal":
            levelCol = database.srNormalLevel; diffCol = database.srNormalDifficulty
            scoreCol = database.srNormalScore; pgCol = database.srNormalPerfectGreatCount
            gCol = database.srNormalGreatCount; mCol = database.srNormalMissCount
            ctCol = database.srNormalClearType; djCol = database.srNormalDJLevel
        case "hyper":
            levelCol = database.srHyperLevel; diffCol = database.srHyperDifficulty
            scoreCol = database.srHyperScore; pgCol = database.srHyperPerfectGreatCount
            gCol = database.srHyperGreatCount; mCol = database.srHyperMissCount
            ctCol = database.srHyperClearType; djCol = database.srHyperDJLevel
        case "another":
            levelCol = database.srAnotherLevel; diffCol = database.srAnotherDifficulty
            scoreCol = database.srAnotherScore; pgCol = database.srAnotherPerfectGreatCount
            gCol = database.srAnotherGreatCount; mCol = database.srAnotherMissCount
            ctCol = database.srAnotherClearType; djCol = database.srAnotherDJLevel
        default: // leggendaria
            levelCol = database.srLeggendariaLevel; diffCol = database.srLeggendariaDifficulty
            scoreCol = database.srLeggendariaScore; pgCol = database.srLeggendariaPerfectGreatCount
            gCol = database.srLeggendariaGreatCount; mCol = database.srLeggendariaMissCount
            ctCol = database.srLeggendariaClearType; djCol = database.srLeggendariaDJLevel
        }

        return IIDXLevelScore(
            level: IIDXLevel(csvValue: row[levelCol]),
            difficulty: row[diffCol],
            score: row[scoreCol],
            perfectGreatCount: row[pgCol],
            greatCount: row[gCol],
            missCount: row[mCol],
            clearType: row[ctCol],
            djLevel: row[djCol]
        )
    }

    static func song(from row: Row) -> IIDXSong {
        let song = IIDXSong()
        song.title = row[BEMANIWikiDatabase.songTitle]
        song.time = row[BEMANIWikiDatabase.songTime]
        song.movie = row[BEMANIWikiDatabase.songMovie]
        song.layer = row[BEMANIWikiDatabase.songLayer]
        let database = BEMANIWikiDatabase.self
        let spB = row[database.songSPBeginnerNoteCount]
        let spN = row[database.songSPNormalNoteCount]
        let spH = row[database.songSPHyperNoteCount]
        let spA = row[database.songSPAnotherNoteCount]
        let spL = row[database.songSPLeggendariaNoteCount]
        if spB != nil || spN != nil || spH != nil || spA != nil || spL != nil {
            song.spNoteCount = IIDXNoteCount(
                beginnerNoteCount: spB.map(String.init) ?? "-",
                normalNoteCount: spN.map(String.init) ?? "-",
                hyperNoteCount: spH.map(String.init) ?? "-",
                anotherNoteCount: spA.map(String.init) ?? "-",
                leggendariaNoteCount: spL.map(String.init) ?? "-",
                playType: .single
            )
        }
        let dpB = row[database.songDPBeginnerNoteCount]
        let dpN = row[database.songDPNormalNoteCount]
        let dpH = row[database.songDPHyperNoteCount]
        let dpA = row[database.songDPAnotherNoteCount]
        let dpL = row[database.songDPLeggendariaNoteCount]
        if dpB != nil || dpN != nil || dpH != nil || dpA != nil || dpL != nil {
            song.dpNoteCount = IIDXNoteCount(
                beginnerNoteCount: dpB.map(String.init) ?? "-",
                normalNoteCount: dpN.map(String.init) ?? "-",
                hyperNoteCount: dpH.map(String.init) ?? "-",
                anotherNoteCount: dpA.map(String.init) ?? "-",
                leggendariaNoteCount: dpL.map(String.init) ?? "-",
                playType: .double
            )
        }
        return song
    }

    static func towerEntry(from row: Row) -> IIDXTowerEntry {
        IIDXTowerEntry(
            playDate: Date(timeIntervalSince1970: row[IIDXPlayDataDatabase.tePlayDate]),
            keyCount: row[IIDXPlayDataDatabase.teKeyCount],
            scratchCount: row[IIDXPlayDataDatabase.teScratchCount]
        )
    }
}
