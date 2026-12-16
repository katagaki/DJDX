import Foundation
import SQLite

actor DDRReader {

    typealias DB = DDRPlayDataDatabase

    // MARK: Import Groups

    func latestImportGroupID() -> String? {
        guard let database = try? DB.shared.getReadConnection() else { return nil }
        let query = DB.importGroupTable.order(DB.igImportDate.desc).limit(1)
        return (try? database.pluck(query))?[DB.igID]
    }

    func latestImportGroupID(for version: DDRVersion) -> String? {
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

    func allImportGroups() -> [DDRImportGroupInfo] {
        guard let database = try? DB.shared.getReadConnection() else { return [] }
        let query = DB.importGroupTable.order(DB.igImportDate.desc)
        return (try? database.prepare(query).map { row in
            DDRImportGroupInfo(
                id: row[DB.igID],
                date: Date(timeIntervalSince1970: row[DB.igImportDate]),
                version: row[DB.igVersion].flatMap { DDRVersion(rawValue: $0) }
            )
        }) ?? []
    }

    func importGroups(for version: DDRVersion) -> [DDRImportGroupInfo] {
        allImportGroups().filter { $0.version == version }
    }

    // MARK: Song Records

    func songRecords(for importGroupID: String) -> [DDRSongRecord] {
        guard let database = try? DB.shared.getReadConnection() else { return [] }
        let query = DB.songRecordTable
            .filter(DB.srImportGroupID == importGroupID)
            .order(DB.srTitle.asc)
        let records = (try? database.prepare(query).map { Self.songRecord(from: $0) }) ?? []
        return applyMetadata(to: records)
    }

    private func applyMetadata(to records: [DDRSongRecord]) -> [DDRSongRecord] {
        let metas = loadAllMeta()
        guard !metas.isEmpty else { return records }
        var metaByCompact: [String: DDRSongMeta] = [:]
        var metaByMatchKey: [String: DDRSongMeta] = [:]
        for meta in metas {
            metaByCompact[meta.titleCompact()] = meta
            let matchKey = SongTitleMatcher.key(for: meta.title)
            if !matchKey.isEmpty {
                metaByMatchKey[matchKey] = meta
            }
        }
        for record in records {
            if let meta = metaByCompact[record.titleCompact()]
                ?? metaByMatchKey[SongTitleMatcher.key(for: record.title)] {
                record.level = meta.level(style: record.styleEnum, difficulty: record.difficultyEnum)
                record.version = meta.version
            }
        }
        return records
    }

    private func loadAllMeta() -> [DDRSongMeta] {
        guard let database = try? DDRMetadataDatabase.shared.getReadConnection(),
              let rows = try? database.prepare(DDRMetadataDatabase.songMetaTable) else { return [] }
        return rows.map { DDRMetadataImporter.meta(from: $0) }
    }

    func latestSongRecords() -> [DDRSongRecord] {
        guard let importGroupID = latestImportGroupID() else { return [] }
        return songRecords(for: importGroupID)
    }

    func latestSongRecords(for version: DDRVersion, includeUnplayedCatalog: Bool = false) -> [DDRSongRecord] {
        guard let importGroupID = latestImportGroupID(for: version) else { return [] }
        let played = songRecords(for: importGroupID)
        guard includeUnplayedCatalog else { return played }
        return played + unplayedCatalogRecords(excluding: played)
    }

    private func unplayedCatalogRecords(excluding playedRecords: [DDRSongRecord]) -> [DDRSongRecord] {
        let metas = loadAllMeta()
        guard !metas.isEmpty else { return [] }

        struct ChartKey: Hashable {
            let titleKey: String
            let style: DDRPlayStyle
            let difficulty: DDRDifficulty
        }

        var existingKeys: Set<ChartKey> = []
        existingKeys.reserveCapacity(playedRecords.count)
        for record in playedRecords {
            let key = SongTitleMatcher.key(for: record.title)
            guard !key.isEmpty else { continue }
            existingKeys.insert(ChartKey(
                titleKey: key,
                style: record.styleEnum,
                difficulty: record.difficultyEnum
            ))
        }

        var unplayed: [DDRSongRecord] = []
        let styleDifficulties: [(DDRPlayStyle, [DDRDifficulty])] = [
            (.single, [.beginner, .basic, .difficult, .expert, .challenge]),
            (.double, [.basic, .difficult, .expert, .challenge])
        ]
        for meta in metas {
            let titleKey = SongTitleMatcher.key(for: meta.title)
            guard !titleKey.isEmpty else { continue }
            for (style, difficulties) in styleDifficulties {
                for difficulty in difficulties {
                    let level = meta.level(style: style, difficulty: difficulty)
                    guard level > 0 else { continue }
                    let chartKey = ChartKey(titleKey: titleKey, style: style, difficulty: difficulty)
                    guard !existingKeys.contains(chartKey) else { continue }
                    existingKeys.insert(chartKey)
                    let record = DDRSongRecord()
                    record.title = meta.title
                    record.style = style.rawValue
                    record.difficulty = difficulty.rawValue
                    record.level = level
                    record.version = meta.version
                    unplayed.append(record)
                }
            }
        }
        return unplayed
    }

    func songRecords(on date: Date) -> [DDRSongRecord] {
        guard let importGroupID = importGroupID(for: date) else { return [] }
        return songRecords(for: importGroupID)
    }

    // MARK: History

    func scoreHistory(songIndex: String, title: String,
                      style: DDRPlayStyle, difficulty: DDRDifficulty) -> [Date: Int] {
        guard let database = try? DB.shared.getReadConnection() else { return [:] }
        let importDates = Dictionary(uniqueKeysWithValues: allImportGroups().map { ($0.id, $0.date) })
        let songFilter = songIndex.isEmpty ? DB.srTitle == title : DB.srSongIndex == songIndex
        let query = DB.songRecordTable
            .select(DB.srImportGroupID, DB.srScore)
            .filter(songFilter && DB.srStyle == style.rawValue
                    && DB.srDifficulty == difficulty.rawValue && DB.srScore > 0)
        guard let rows = try? database.prepare(query) else { return [:] }
        var history: [Date: Int] = [:]
        for row in rows {
            if let date = importDates[row[DB.srImportGroupID]] {
                history[date] = row[DB.srScore]
            }
        }
        return history
    }

    func flareSkillHistory(for version: DDRVersion, style: DDRPlayStyle) -> [TrendPoint] {
        guard let database = try? DB.shared.getReadConnection() else { return [] }
        let groups = importGroups(for: version)
        guard !groups.isEmpty else { return [] }
        let metas = loadAllMeta()
        var metaByCompact: [String: DDRSongMeta] = [:]
        var metaByMatchKey: [String: DDRSongMeta] = [:]
        for meta in metas {
            metaByCompact[meta.titleCompact()] = meta
            let matchKey = SongTitleMatcher.key(for: meta.title)
            if !matchKey.isEmpty { metaByMatchKey[matchKey] = meta }
        }
        let query = DB.songRecordTable
            .select(DB.srImportGroupID, DB.srTitle, DB.srFlareSkill)
            .filter(groups.map(\.id).contains(DB.srImportGroupID)
                    && DB.srStyle == style.rawValue && DB.srFlareSkill > 0)
        guard let rows = try? database.prepare(query) else { return [] }
        var recordsByGroup: [String: [DDRSongRecord]] = [:]
        for row in rows {
            let record = DDRSongRecord()
            record.title = row[DB.srTitle]
            record.flareSkill = row[DB.srFlareSkill]
            let meta = metaByCompact[record.titleCompact()]
                ?? metaByMatchKey[SongTitleMatcher.key(for: record.title)]
            record.version = meta?.version ?? 0
            recordsByGroup[row[DB.srImportGroupID], default: []].append(record)
        }
        return groups.reversed().compactMap { group in
            guard let records = recordsByGroup[group.id] else { return nil }
            return TrendPoint(date: group.date, value: Double(DDRFlareSkill.total(records)))
        }
    }

    static func songRecord(from row: Row) -> DDRSongRecord {
        let record = DDRSongRecord()
        record.songIndex = row[DB.srSongIndex]
        record.title = row[DB.srTitle]
        record.style = row[DB.srStyle]
        record.difficulty = row[DB.srDifficulty]
        record.level = row[DB.srLevel]
        record.score = row[DB.srScore]
        record.rank = row[DB.srRank]
        record.clearKind = row[DB.srClearKind]
        record.flareSkill = row[DB.srFlareSkill]
        record.flareRank = row[DB.srFlareRank]
        record.jacketPath = row[DB.srJacketPath]
        return record
    }
}
