import Foundation
import SQLite
import SwiftSoup

actor DDRMetadataImporter {

    typealias DB = DDRMetadataDatabase

    static func mergedMetas(oldSongs: [DDRSongMeta]?, newSongs: [DDRSongMeta]?) -> [DDRSongMeta]? {
        ImportValidation.mergedDDRSongMetas(oldSongs: oldSongs, newSongs: newSongs)
    }

    func reloadBemaniWikiData(
        version: DDRVersion = .world,
        progress: (@MainActor @Sendable (Int, Int) -> Void)? = nil
    ) async -> Int {
        await progress?(0, 2)
        let oldSongs = await fetchPage(version.bemaniWikiOldSongsPageURL())
            .map { parseSongs(from: $0, baseVersion: nil) }
        guard !Task.isCancelled else { return songMetaCount() }
        await progress?(1, 2)
        let newSongs = await fetchPage(version.bemaniWikiNewSongsPageURL())
            .map { parseSongs(from: $0, baseVersion: DDRVersion.worldVersionNumber) }
        guard !Task.isCancelled else { return songMetaCount() }
        await progress?(2, 2)
        let storedCount = songMetaCount()
        guard let metas = Self.mergedMetas(oldSongs: oldSongs, newSongs: newSongs) else {
            return storedCount
        }
        guard replaceAll(with: metas) else { return storedCount }
        return songMetaCount()
    }

    private func fetchPage(_ url: URL) async -> String? {
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return String(bytes: data, encoding: .utf8)
    }

    func parseSongs(from html: String, baseVersion: Int?) -> [DDRSongMeta] {
        guard let document = try? SwiftSoup.parse(html),
              let body = document.body(),
              let tables = try? body.select("table") else {
            return []
        }
        var result: [DDRSongMeta] = []
        var versionIndex = 0
        for table in tables {
            guard let rows = try? table.select("tr") else { continue }
            for row in rows {
                guard let cells = try? row.select("td, th") else { continue }
                let count = cells.count
                if count == 1 {
                    if let text = try? cells.first()?.text(), isVersionHeader(text) {
                        versionIndex += 1
                    }
                    continue
                }
                guard count >= 14 else { continue }
                let texts = cells.array().map { (try? $0.text()) ?? "" }
                let title = SongTitleMatcher.stripWikiFootnote(texts[count - 14])
                guard !title.isEmpty else { continue }
                let levels = Array(texts[(count - 9)...])
                result.append(DDRSongMeta(
                    title: title,
                    version: baseVersion ?? versionIndex,
                    levelStrings: levels
                ))
            }
        }
        return result
    }

    private func isVersionHeader(_ text: String) -> Bool {
        text.contains("DDR") || text.contains("DanceDance")
    }

    @discardableResult
    private func replaceAll(with metas: [DDRSongMeta]) -> Bool {
        guard !metas.isEmpty, let database = try? DB.shared.getWriteConnection() else { return false }
        do {
            try database.transaction {
                try database.run(DB.songMetaTable.delete())
                for meta in metas {
                    try database.run(DB.songMetaTable.insert(or: .replace,
                        DB.smTitleCompact <- meta.titleCompact(),
                        DB.smTitle <- meta.title,
                        DB.smVersion <- meta.version,
                        DB.smSPBeginner <- meta.spBeginner,
                        DB.smSPBasic <- meta.spBasic,
                        DB.smSPDifficult <- meta.spDifficult,
                        DB.smSPExpert <- meta.spExpert,
                        DB.smSPChallenge <- meta.spChallenge,
                        DB.smDPBasic <- meta.dpBasic,
                        DB.smDPDifficult <- meta.dpDifficult,
                        DB.smDPExpert <- meta.dpExpert,
                        DB.smDPChallenge <- meta.dpChallenge
                    ))
                }
            }
            return true
        } catch {
            debugPrint("Failed to replace DDR metadata: \(error)")
            return false
        }
    }

    func songMetaCount() -> Int {
        guard let database = try? DB.shared.getReadConnection() else { return 0 }
        return (try? database.scalar(DB.songMetaTable.count)) ?? 0
    }

    func deleteAllSongMeta() {
        guard let database = try? DB.shared.getWriteConnection() else { return }
        _ = try? database.run(DB.songMetaTable.delete())
    }

    static func meta(from row: Row) -> DDRSongMeta {
        let meta = DDRSongMeta()
        meta.title = row[DB.smTitle]
        meta.version = row[DB.smVersion]
        meta.spBeginner = row[DB.smSPBeginner]
        meta.spBasic = row[DB.smSPBasic]
        meta.spDifficult = row[DB.smSPDifficult]
        meta.spExpert = row[DB.smSPExpert]
        meta.spChallenge = row[DB.smSPChallenge]
        meta.dpBasic = row[DB.smDPBasic]
        meta.dpDifficult = row[DB.smDPDifficult]
        meta.dpExpert = row[DB.smDPExpert]
        meta.dpChallenge = row[DB.smDPChallenge]
        return meta
    }
}
