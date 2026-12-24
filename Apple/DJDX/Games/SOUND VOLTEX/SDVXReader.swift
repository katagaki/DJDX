import Foundation
import SQLite

actor SDVXReader {

    typealias DB = SDVXPlayDataDatabase

    // MARK: Import Groups

    func latestImportGroupID() -> String? {
        guard let database = try? DB.shared.getReadConnection() else { return nil }
        let query = DB.importGroupTable.order(DB.igImportDate.desc).limit(1)
        return (try? database.pluck(query))?[DB.igID]
    }

    func latestImportGroupID(for version: SDVXVersion) -> String? {
        guard let database = try? DB.shared.getReadConnection() else { return nil }
        let query = DB.importGroupTable
            .filter(DB.igVersion == version.rawValue)
            .order(DB.igImportDate.desc)
            .limit(1)
        return (try? database.pluck(query))?[DB.igID]
    }

    func importGroupID(for selectedDate: Date) -> String? {
        guard let database = try? DB.shared.getReadConnection() else { return nil }
        let startOfDay = Calendar.current.startOfDay(for: selectedDate)
        let startOfNextDay = Calendar.current.date(byAdding: .day, value: 1, to: startOfDay)!
        let query = DB.importGroupTable
            .filter(DB.igImportDate >= startOfDay.timeIntervalSince1970
                    && DB.igImportDate < startOfNextDay.timeIntervalSince1970)
            .order(DB.igImportDate.asc)
            .limit(1)
        if let row = try? database.pluck(query) {
            return row[DB.igID]
        }
        // Fallback: closest earlier import group
        let allQuery = DB.importGroupTable.order(DB.igImportDate.asc)
        guard let rows = try? database.prepare(allQuery) else { return nil }
        var closestID: String?
        for row in rows {
            if row[DB.igImportDate] <= selectedDate.timeIntervalSince1970 {
                closestID = row[DB.igID]
            } else {
                break
            }
        }
        return closestID
    }

    func allImportDates() -> [Date] {
        guard let database = try? DB.shared.getReadConnection() else { return [] }
        let query = DB.importGroupTable.order(DB.igImportDate.desc)
        return (try? database.prepare(query).map {
            Date(timeIntervalSince1970: $0[DB.igImportDate])
        }) ?? []
    }

    func allImportGroups() -> [SDVXImportGroupInfo] {
        guard let database = try? DB.shared.getReadConnection() else { return [] }
        let query = DB.importGroupTable.order(DB.igImportDate.desc)
        return (try? database.prepare(query).map { row in
            SDVXImportGroupInfo(
                id: row[DB.igID],
                date: Date(timeIntervalSince1970: row[DB.igImportDate]),
                version: row[DB.igVersion].flatMap { SDVXVersion(rawValue: $0) }
            )
        }) ?? []
    }

    // Import groups for a single version, newest-first (inherits allImportGroups' date-desc order).
    func importGroups(for version: SDVXVersion) -> [SDVXImportGroupInfo] {
        allImportGroups().filter { $0.version == version }
    }

    // MARK: Song Records

    func songRecords(for importGroupID: String) -> [SDVXSongRecord] {
        guard let database = try? DB.shared.getReadConnection() else { return [] }
        let query = DB.songRecordTable
            .filter(DB.srImportGroupID == importGroupID)
            .order(DB.srTitle.asc)
        return (try? database.prepare(query).map { Self.songRecord(from: $0) }) ?? []
    }

    func latestSongRecords() -> [SDVXSongRecord] {
        guard let importGroupID = latestImportGroupID() else { return [] }
        return songRecords(for: importGroupID)
    }

    func latestSongRecords(for version: SDVXVersion, includeUnplayedCatalog: Bool = false) -> [SDVXSongRecord] {
        guard let importGroupID = latestImportGroupID(for: version) else { return [] }
        let played = songRecords(for: importGroupID)
        guard includeUnplayedCatalog else { return played }
        return played + unplayedCatalogRecords(excluding: played)
    }

    private func unplayedCatalogRecords(excluding playedRecords: [SDVXSongRecord]) -> [SDVXSongRecord] {
        guard let database = try? SDVXInDatabase.shared.getReadConnection(),
              let rows = try? database.prepare(SDVXInDatabase.chartTable) else { return [] }

        struct ChartKey: Hashable {
            let titleKey: String
            let slot: String
        }

        var existingKeys: Set<ChartKey> = []
        existingKeys.reserveCapacity(playedRecords.count)
        for record in playedRecords {
            let key = SongTitleMatcher.key(for: record.title)
            guard !key.isEmpty else { continue }
            existingKeys.insert(ChartKey(titleKey: key, slot: record.difficultyEnum.sdvxInSlot))
        }

        let col = SDVXInDatabase.self
        var unplayed: [SDVXSongRecord] = []
        for row in rows {
            let title = row[col.chartTitle]
            let slot = row[col.chartSlot]
            let level = row[col.chartLevel]
            guard level > 0, let difficulty = Self.difficulty(forSDVXInSlot: slot) else { continue }
            let titleKey = SongTitleMatcher.key(for: title)
            guard !titleKey.isEmpty else { continue }
            let chartKey = ChartKey(titleKey: titleKey, slot: slot)
            guard !existingKeys.contains(chartKey) else { continue }
            existingKeys.insert(chartKey)
            let record = SDVXSongRecord()
            record.title = title
            record.difficulty = difficulty.rawValue
            record.level = String(level)
            record.clearType = SDVXClearType.noPlay.rawValue
            unplayed.append(record)
        }
        return unplayed
    }

    private static func difficulty(forSDVXInSlot slot: String) -> SDVXDifficulty? {
        switch slot {
        case "n": return .novice
        case "a": return .advanced
        case "e": return .exhaust
        case "m": return .maximum
        case "u": return .ultimate
        default: return nil
        }
    }

    func songRecords(on date: Date) -> [SDVXSongRecord] {
        guard let importGroupID = importGroupID(for: date) else { return [] }
        return songRecords(for: importGroupID)
    }

    static func songRecord(from row: Row) -> SDVXSongRecord {
        let record = SDVXSongRecord()
        record.title = row[DB.srTitle]
        record.difficulty = row[DB.srDifficulty]
        record.level = row[DB.srLevel]
        record.clearType = SDVXClearType.normalized(row[DB.srClearType])
        record.grade = row[DB.srGrade]
        record.highScore = row[DB.srHighScore]
        record.exScore = row[DB.srEXScore]
        record.playCount = row[DB.srPlayCount]
        record.clearCount = row[DB.srClearCount]
        record.ultimateChainCount = row[DB.srUltimateChainCount]
        record.perfectCount = row[DB.srPerfectCount]
        return record
    }

    // MARK: History

    func scoreHistory(title: String, difficulty: SDVXDifficulty) -> [Date: Int] {
        guard let database = try? DB.shared.getReadConnection() else { return [:] }
        let importDates = Dictionary(uniqueKeysWithValues: allImportGroups().map { ($0.id, $0.date) })
        let query = DB.songRecordTable
            .select(DB.srImportGroupID, DB.srHighScore)
            .filter(DB.srTitle == title && DB.srDifficulty == difficulty.rawValue && DB.srHighScore > 0)
        guard let rows = try? database.prepare(query) else { return [:] }
        var history: [Date: Int] = [:]
        for row in rows {
            if let date = importDates[row[DB.srImportGroupID]] {
                history[date] = row[DB.srHighScore]
            }
        }
        return history
    }

    func volforceHistory(for version: SDVXVersion) -> [TrendPoint] {
        guard let database = try? DB.shared.getReadConnection() else { return [] }
        let groups = importGroups(for: version)
        guard !groups.isEmpty else { return [] }
        let query = DB.songRecordTable
            .select(DB.srImportGroupID, DB.srLevel, DB.srHighScore, DB.srClearType, DB.srGrade)
            .filter(groups.map(\.id).contains(DB.srImportGroupID) && DB.srHighScore > 0)
        guard let rows = try? database.prepare(query) else { return [] }
        var recordsByGroup: [String: [SDVXSongRecord]] = [:]
        for row in rows {
            let record = SDVXSongRecord()
            record.level = row[DB.srLevel]
            record.highScore = row[DB.srHighScore]
            record.clearType = SDVXClearType.normalized(row[DB.srClearType])
            record.grade = row[DB.srGrade]
            recordsByGroup[row[DB.srImportGroupID], default: []].append(record)
        }
        return groups.reversed().compactMap { group in
            guard let records = recordsByGroup[group.id] else { return nil }
            return TrendPoint(date: group.date, value: SDVXVolforce.total(records))
        }
    }

    // MARK: sdvx.in Chart Index (external data source)

    func sdvxInChartCount() -> Int {
        guard let database = try? SDVXInDatabase.shared.getReadConnection() else { return 0 }
        return (try? database.scalar(SDVXInDatabase.chartTable.count)) ?? 0
    }

    func sdvxInChart(title: String, difficulty: SDVXDifficulty) -> SDVXInChart? {
        guard let database = try? SDVXInDatabase.shared.getReadConnection() else { return nil }
        let query = SDVXInDatabase.chartTable
            .filter(SDVXInDatabase.chartTitleCompact == title.compact
                    && SDVXInDatabase.chartSlot == difficulty.sdvxInSlot)
            .limit(1)
        guard let row = try? database.pluck(query) else { return nil }
        return SDVXInChart(
            code: row[SDVXInDatabase.chartCode],
            slot: row[SDVXInDatabase.chartSlot],
            title: row[SDVXInDatabase.chartTitle],
            level: row[SDVXInDatabase.chartLevel]
        )
    }
}

extension SDVXReader {

    // MARK: Sessions

    func unifiedSongRecords(for version: SDVXVersion, includeUnplayedCatalog: Bool = false) -> SDVXUnifiedScores {
        let imports = latestSongRecords(for: version, includeUnplayedCatalog: includeUnplayedCatalog)
        guard version == .nabla else { return SDVXUnifiedScores(records: imports) }
        return SDVXUnifiedScores.merge(imports: imports, plays: SDVXPlaySessionsDatabase.shared.reviewedPlays())
    }

    func reviewedPlays(title: String, difficulty: SDVXDifficulty) -> [SDVXCapturedPlay] {
        let key = SongTitleMatcher.key(for: title)
        return SDVXPlaySessionsDatabase.shared.reviewedPlays().filter {
            $0.difficulty == difficulty && SongTitleMatcher.key(for: $0.songTitle ?? "") == key
        }
    }

    func hasSessionSongNames() -> Bool {
        sdvxInChartCount() > 0 || latestImportGroupID() != nil
    }
}
