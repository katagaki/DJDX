import Foundation
import SQLite

enum ChartRecord: Sendable {
    case iidx(IIDXSongRecord, IIDXLevel)
    case sdvx(SDVXSongRecord)
    case ddr(DDRSongRecord)
    case polarisChord(PolarisChordSongRecord)
}

struct ChartEntry: Sendable {
    let reference: ChartReference
    let artist: String
    let level: String
    let record: ChartRecord

    var levelLabel: String {
        level.isEmpty ? reference.chartLabel : "\(reference.chartLabel) · LEVEL \(level)"
    }

    var subtitle: String {
        "\(reference.game.displayName) · \(levelLabel)"
    }

    var hasScore: Bool {
        switch record {
        case .iidx(let record, let level): (record.score(for: level)?.score ?? 0) > 0
        case .sdvx(let record): record.highScore > 0
        case .ddr(let record): record.hasScore
        case .polarisChord(let record): record.achievementRateValue > 0
        }
    }
}

enum ChartCatalog {

    static let games: [Game] = [.iidxArcade, .iidxInfinitas, .soundVoltex, .polarisChord, .danceDanceRevolution]

    // MARK: Versions

    static var iidxVersion: IIDXVersion {
        storedVersion("Global.IIDX.Version") ?? .zinrai
    }

    static var sdvxVersion: SDVXVersion {
        storedVersion("Global.SDVX.Version") ?? .nabla
    }

    static var polarisChordVersion: PolarisChordVersion {
        storedVersion("Global.PolarisChord.Version") ?? .polarisChord
    }

    static var ddrVersion: DDRVersion {
        storedVersion("Global.DDR.Version") ?? .world
    }

    private static func storedVersion<V: RawRepresentable>(_ key: String) -> V? where V.RawValue == Int {
        (UserDefaults.standard.object(forKey: key) as? Int).flatMap(V.init(rawValue:))
    }

    // MARK: Fingerprints

    static func fingerprint(for game: Game) async -> String? {
        switch game {
        case .iidxArcade, .iidxInfinitas:
            let groupIDs = [IIDXPlayType.single, .double].map {
                latestIIDXImportGroupID(for: game, playType: $0) ?? ""
            }
            guard groupIDs.contains(where: { !$0.isEmpty }) else { return nil }
            return (groupIDs + [String(iidxVersion.rawValue)]).joined(separator: "|")
        case .soundVoltex:
            return await SDVXReader().latestImportGroupID(for: sdvxVersion)
        case .polarisChord:
            return await PolarisChordReader().latestImportGroupID(for: polarisChordVersion)
        case .danceDanceRevolution:
            guard let id = await DDRReader().latestImportGroupID(for: ddrVersion) else { return nil }
            return "\(id)|\(await DDRMetadataImporter().songMetaCount())"
        }
    }

    // MARK: Entries

    static func entries(for game: Game) async -> [ChartEntry] {
        switch game {
        case .iidxArcade, .iidxInfinitas:
            return iidxEntries(for: game)
        case .soundVoltex:
            return await SDVXReader().latestSongRecords(for: sdvxVersion).map { record in
                ChartEntry(
                    reference: ChartReference(game: game, playStyle: "", difficulty: record.difficulty,
                                              title: record.title),
                    artist: "", level: record.level, record: .sdvx(record)
                )
            }
        case .polarisChord:
            return await PolarisChordReader().latestSongRecords(for: polarisChordVersion).map { record in
                ChartEntry(
                    reference: ChartReference(game: game, playStyle: "", difficulty: record.difficulty,
                                              title: record.title),
                    artist: "", level: record.level, record: .polarisChord(record)
                )
            }
        case .danceDanceRevolution:
            return await DDRReader().latestSongRecords(for: ddrVersion).map { record in
                ChartEntry(
                    reference: ChartReference(game: game, playStyle: record.style, difficulty: record.difficulty,
                                              title: record.title),
                    artist: "", level: record.level > 0 ? String(record.level) : "", record: .ddr(record)
                )
            }
        }
    }

    static func entry(for reference: ChartReference) async -> ChartEntry? {
        await entries(for: reference.game).first { $0.reference == reference }
    }

    static func search(_ query: String, limit: Int = 50) async -> [ChartEntry] {
        let needle = query.compact
        guard !needle.isEmpty else { return [] }
        var results: [ChartEntry] = []
        for game in games {
            let matches = await entries(for: game).filter { $0.reference.title.compact.contains(needle) }
            results.append(contentsOf: matches)
            if results.count >= limit { break }
        }
        return Array(results.prefix(limit))
    }

    // MARK: IIDX

    static func iidxDifficultyName(for level: IIDXLevel) -> String {
        guard let index = IIDXLevel.sorted.firstIndex(of: level) else { return "" }
        return songLevelCSVHeaders[index]
    }

    private static func latestIIDXImportGroupID(for game: Game, playType: IIDXPlayType) -> String? {
        let playData = IIDXPlayDataDatabase.database(for: game)
        guard let database = try? playData.getReadConnection() else { return nil }
        let recordQuery = IIDXPlayDataDatabase.songRecordTable
            .select(distinct: IIDXPlayDataDatabase.srImportGroupID)
            .filter(IIDXPlayDataDatabase.srPlayType == playType.rawValue)
        let groupIDs = (try? database.prepare(recordQuery).map { $0[IIDXPlayDataDatabase.srImportGroupID] }) ?? []
        var query = IIDXPlayDataDatabase.importGroupTable
            .filter(groupIDs.contains(IIDXPlayDataDatabase.igID))
            .order(IIDXPlayDataDatabase.igImportDate.desc)
            .limit(1)
        if !playData.isVersionless {
            query = query.filter(IIDXPlayDataDatabase.igIIDXVersion == iidxVersion.rawValue)
        }
        return (try? database.pluck(query))?[IIDXPlayDataDatabase.igID]
    }

    private static func iidxEntries(for game: Game) -> [ChartEntry] {
        guard let database = try? IIDXPlayDataDatabase.database(for: game).getReadConnection() else {
            return []
        }
        let records = [IIDXPlayType.single, .double].flatMap { playType -> [IIDXSongRecord] in
            guard let groupID = latestIIDXImportGroupID(for: game, playType: playType) else { return [] }
            let query = IIDXPlayDataDatabase.songRecordTable
                .filter(IIDXPlayDataDatabase.srImportGroupID == groupID
                        && IIDXPlayDataDatabase.srPlayType == playType.rawValue)
                .order(IIDXPlayDataDatabase.srTitle.asc)
            return (try? database.prepare(query).map { IIDXReader.songRecord(from: $0) }) ?? []
        }
        return records.flatMap { record in
            IIDXLevel.sorted.compactMap { level -> ChartEntry? in
                guard let score = record.score(for: level), score.difficulty > 0 else { return nil }
                return ChartEntry(
                    reference: ChartReference(game: game, playStyle: record.playType.rawValue,
                                              difficulty: iidxDifficultyName(for: level), title: record.title),
                    artist: record.artist, level: String(score.difficulty), record: .iidx(record, level)
                )
            }
        }
    }
}
