import Foundation
import SwiftSoup

enum ExternalDataSourceID: String, CaseIterable, Identifiable {
    case textage
    case sdvxIn
    case bemaniWiki
    case bm2dx

    var id: Self { self }
}

@MainActor
@Observable
final class ExternalDataPrefetcher {
    enum Status: Equatable {
        case idle
        case downloading(Double)
        case completed(Int)
        case failed
    }

    static let shared = ExternalDataPrefetcher()

    static let orderedSources: [ExternalDataSourceID] = [
        .textage,
        .sdvxIn,
        .bemaniWiki,
        .bm2dx
    ]

    private(set) var statuses: [ExternalDataSourceID: Status] = [:]
    private var tasks: [ExternalDataSourceID: Task<Void, Never>] = [:]

    func status(for source: ExternalDataSourceID) -> Status {
        statuses[source] ?? .idle
    }

    func startIfNeeded(iidxVersion: IIDXVersion) {
        for source in Self.orderedSources {
            if case .downloading = status(for: source) { continue }
            if case .completed = status(for: source) { continue }
            tasks[source]?.cancel()
            tasks[source] = Task {
                let existing = await ExternalDataReloader.entryCount(for: source)
                if existing > 0 {
                    statuses[source] = .completed(existing)
                    tasks[source] = nil
                    return
                }
                await download(source, iidxVersion: iidxVersion)
            }
        }
    }

    func retry(_ source: ExternalDataSourceID, iidxVersion: IIDXVersion) {
        if case .downloading = status(for: source) { return }
        tasks[source]?.cancel()
        tasks[source] = Task {
            await download(source, iidxVersion: iidxVersion)
        }
    }

    private func download(_ source: ExternalDataSourceID, iidxVersion: IIDXVersion) async {
        statuses[source] = .downloading(0.0)
        let count = await ExternalDataReloader.reload(source, iidxVersion: iidxVersion,
                                                      includesNoteCharts: false) { done, total in
            let progress = total > 0 ? Double(done) / Double(total) : 0.0
            self.statuses[source] = .downloading(progress)
        }
        statuses[source] = count > 0 ? .completed(count) : .failed
        tasks[source] = nil
    }
}

@MainActor
struct ExternalDataReloader {
    typealias Progress = @MainActor @Sendable (Int, Int) -> Void

    @discardableResult
    static func reload(
        _ id: ExternalDataSourceID,
        iidxVersion: IIDXVersion,
        includesNoteCharts: Bool = true,
        progress: @escaping Progress = { _, _ in }
    ) async -> Int {
        let count: Int = switch id {
        case .textage: await reloadTextage(includesNoteCharts: includesNoteCharts, progress: progress)
        case .sdvxIn: await reloadSDVXIn(progress: progress)
        case .bemaniWiki: await reloadBemaniWiki(version: iidxVersion, progress: progress)
        case .bm2dx: await reloadBM2DX(progress: progress)
        }
        if !Task.isCancelled {
            NotificationCenter.default.post(name: .externalDataChanged, object: nil)
        }
        return count
    }

    static func entryCount(for id: ExternalDataSourceID) async -> Int {
        switch id {
        case .textage: await IIDXReader().textageChartCount()
        case .sdvxIn: await SDVXReader().sdvxInChartCount()
        case .bemaniWiki: await completeBemaniWikiCount()
        case .bm2dx: await IIDXReader().chartRadarDataCount()
        }
    }

    static func delete(_ id: ExternalDataSourceID) async {
        switch id {
        case .textage:
            await TextageImporter().deleteAllCharts()
            await TextageChartViewerImporter().deleteAllCharts()
            await TextageScoreStore.shared.deleteAll()
            _ = await refreshingInfinitasCharts(0)
        case .sdvxIn:
            await SDVXInImporter().deleteAllCharts()
        case .bemaniWiki:
            await IIDXImporter().deleteAllSongs()
            await DDRMetadataImporter().deleteAllSongMeta()
            _ = await refreshingInfinitasCharts(0)
        case .bm2dx:
            await IIDXImporter().deleteAllNotesRadarEntries()
        }
        NotificationCenter.default.post(name: .externalDataChanged, object: nil)
    }

    private static func refreshingInfinitasCharts(_ count: Int) async -> Int {
        await IIDXImporter().refreshInfinitasChartData()
        await MainActor.run {
            NotificationCenter.default.post(name: .dataImported, object: nil)
        }
        return count
    }

    // MARK: - Textage

    private static func reloadTextage(includesNoteCharts: Bool, progress: @escaping Progress) async -> Int {
        progress(0, 2)
        await reloadTextageChartViewer()
        progress(1, 2)
        guard !Task.isCancelled else { return await IIDXReader().textageChartCount() }
        let count = await refreshingInfinitasCharts(await reloadTextageIndex())
        progress(2, 2)
        if includesNoteCharts, !Task.isCancelled {
            await TextageScoreStore.shared.downloadAll(await IIDXReader().textageScoreReferences(), progress: progress)
        }
        return count
    }

    private static func reloadTextageIndex() async -> Int {
        guard let titleURL = URL(string: "https://textage.cc/score/titletbl.js"),
              let accessURL = URL(string: "https://textage.cc/score/actbl.js") else { return 0 }

        var titleTableText: String?
        var accessTableText: String?

        if let (data, _) = try? await URLSession.shared.data(from: titleURL) {
            titleTableText = data.decodedAsTextageTable()
        }

        if let (data, _) = try? await URLSession.shared.data(from: accessURL) {
            accessTableText = data.decodedAsTextageTable()
        }

        guard !Task.isCancelled, let titleTableText, let accessTableText else {
            return await IIDXReader().textageChartCount()
        }
        let charts = TextageTableParser.charts(titleTableText: titleTableText,
                                               accessTableText: accessTableText)
        guard !charts.isEmpty else { return await IIDXReader().textageChartCount() }
        await TextageImporter().replaceAllCharts(charts)
        return await IIDXReader().textageChartCount()
    }

    // MARK: - Textage Chart Viewer

    private static func reloadTextageChartViewer() async {
        guard let url = URL(string: "https://textage-chart-viewer.vercel.app/api/songs"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let response = try? JSONDecoder().decode(TextageChartViewerSongsResponse.self, from: data) else {
            return
        }

        var charts: [TextageChartViewerChart] = []
        for song in response.data {
            let rawTitle = song.title + (song.subtitle ?? "")
            let unescapedTitle = ((try? Entities.unescape(rawTitle)) ?? rawTitle)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let chart = TextageChartViewerChart(
                songId: song.songId,
                version: song.version,
                title: unescapedTitle,
                spBeginner: song.levels.spBeginner,
                spNormal: song.levels.spNormal,
                spHyper: song.levels.spHyper,
                spAnother: song.levels.spAnother,
                spLeggendaria: song.levels.spLeggendaria,
                dpBeginner: song.levels.dpBeginner,
                dpNormal: song.levels.dpNormal,
                dpHyper: song.levels.dpHyper,
                dpAnother: song.levels.dpAnother,
                dpLeggendaria: song.levels.dpLeggendaria
            )
            let hasAnyChart = [
                chart.spBeginner, chart.spNormal, chart.spHyper, chart.spAnother, chart.spLeggendaria,
                chart.dpBeginner, chart.dpNormal, chart.dpHyper, chart.dpAnother, chart.dpLeggendaria
            ].contains { $0 > 0 }
            if hasAnyChart, !chart.title.isEmpty {
                charts.append(chart)
            }
        }

        guard !Task.isCancelled, !charts.isEmpty else { return }
        await TextageChartViewerImporter().replaceAllCharts(charts)
    }

    // MARK: - sdvx.in

    private static func reloadSDVXIn(progress: Progress) async -> Int {
        var charts: [SDVXInChart] = []
        let fileCount = await sdvxInSongFileCount()

        progress(0, fileCount)
        var isComplete = true
        for fileNumber in 1...fileCount {
            guard !Task.isCancelled else { return await SDVXReader().sdvxInChartCount() }
            defer { progress(fileNumber, fileCount) }
            let fileSlug = String(format: "%02d", fileNumber)
            guard let url = URL(string: "https://sdvx.in/sdvx/_/json/songs\(fileSlug).json"),
                  let (data, _) = try? await URLSession.shared.data(from: url),
                  let songs = try? JSONDecoder().decode([SDVXInSong].self, from: data) else {
                isComplete = false
                continue
            }
            charts.append(contentsOf: songs.flatMap(\.charts))
        }

        guard !Task.isCancelled else { return await SDVXReader().sdvxInChartCount() }
        let storedCount = await SDVXReader().sdvxInChartCount()
        guard !charts.isEmpty, isComplete || storedCount == 0 else { return storedCount }
        await SDVXInImporter().replaceAllCharts(charts)
        return await SDVXReader().sdvxInChartCount()
    }

    private static func sdvxInSongFileCount() async -> Int {
        let fallbackCount = 7
        guard let url = URL(string: "https://sdvx.in/sdvx/_/data.js"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let script = String(data: data, encoding: .utf8),
              let match = script.firstMatch(of: /FILE_COUNT:\s*(\d+)/),
              let count = Int(match.1), count > 0 else { return fallbackCount }
        return count
    }

    // MARK: - BEMANIWiki

    private static func completeBemaniWikiCount() async -> Int {
        let iidxCount = await IIDXReader().bemaniWikiSongCount()
        let ddrCount = await DDRMetadataImporter().songMetaCount()
        return iidxCount > 0 && ddrCount > 0 ? iidxCount + ddrCount : 0
    }

    private static func reloadBemaniWiki(version: IIDXVersion, progress: @escaping Progress) async -> Int {
        _ = await refreshingInfinitasCharts(await reloadWikiIIDX(version: version) { done, total in
            progress(done, total * 2)
        })
        if !Task.isCancelled {
            _ = await DDRMetadataImporter().reloadBemaniWikiData { done, total in
                progress(total + done, total * 2)
            }
        }
        return await completeBemaniWikiCount()
    }

    // MARK: - BEMANIWiki (beatmania IIDX note counts)

    private static func reloadWikiIIDX(version: IIDXVersion, progress: Progress) async -> Int {
        let importer = IIDXImporter()
        progress(0, 2)
        var iidxSongs: [IIDXSong] = []
        let latestSongs = await songsForLatestVersion(version: version)
        iidxSongs.append(contentsOf: latestSongs ?? [])
        guard !Task.isCancelled else { return await IIDXReader().bemaniWikiSongCount() }
        progress(1, 2)
        let existingSongs = await songsForExistingVersions(version: version)
        iidxSongs.append(contentsOf: existingSongs ?? [])
        guard !Task.isCancelled else { return await IIDXReader().bemaniWikiSongCount() }
        let levels = await levelsForLatestVersion(version: version)
        guard !Task.isCancelled else { return await IIDXReader().bemaniWikiSongCount() }
        let storedCount = await IIDXReader().bemaniWikiSongCount()
        let isComplete = latestSongs != nil && !(existingSongs ?? []).isEmpty && levels != nil
        guard !iidxSongs.isEmpty, isComplete || storedCount == 0 else { return storedCount }
        for song in iidxSongs {
            if let entry = levels?[song.title.compact] {
                song.spLevels = entry.single
                song.dpLevels = entry.double
            }
        }
        progress(2, 2)
        await importer.replaceAllSongs(iidxSongs)
        await Task.detached(priority: .utility) {
            IIDXSessionCaptureProcessor.backfillDifficultiesFromBEMANIWiki()
        }.value
        await IIDXSessionCaptureProcessor.shared.invalidateSongCandidates()
        return await IIDXReader().bemaniWikiSongCount()
    }

    private static func songsForLatestVersion(version: IIDXVersion) async -> [IIDXSong]? {
        do {
            var iidxSongsFromWiki: [IIDXSong] = []
            let data = try await pageData(from: version.bemaniWikiLatestVersionPageURL())
            if let htmlString = String(bytes: data, encoding: .utf8),
               let htmlDocument = try? SwiftSoup.parse(htmlString),
               let htmlDocumentBody = htmlDocument.body(),
               let documentContents = try? htmlDocumentBody.select("#contents").first(),
               let documentBody = try? documentContents.select("#body").first() {
                let indexOfHeader = documentBody.children().firstIndex { element in
                    (element.tag().getName() == "h3" || element.tag().getName() == "h4") &&
                    (try? element.text().contains("総ノーツ数")) ?? false
                }
                if let indexOfHeader {
                    let documentAfterHeader = Elements(Array(documentBody.children()[
                        indexOfHeader..<documentBody.children().count
                    ]))
                    if let tables = try? documentAfterHeader.select("div.ie5") {
                        for table in tables {
                            if let tableRows = try? table.select("tr") {
                                for tableRow in tableRows {
                                    if let tableRowColumns = try? tableRow.select("td"),
                                       tableRowColumns.count == 13 {
                                        let tableColumnData = tableRowColumns.compactMap({ try? $0.text() })
                                        if tableColumnData.count == 13 {
                                            iidxSongsFromWiki.append(IIDXSong(tableColumnData))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            return iidxSongsFromWiki
        } catch {
            debugPrint(error.localizedDescription)
            return nil
        }
    }

    private static func songsForExistingVersions(version: IIDXVersion) async -> [IIDXSong]? {
        do {
            var iidxSongsFromWiki: [IIDXSong] = []
            let data = try await pageData(from: version.bemaniWikiExistingVersionsPageURL())
            if let htmlString = String(bytes: data, encoding: .utf8),
               let htmlDocument = try? SwiftSoup.parse(htmlString),
               let htmlDocumentBody = htmlDocument.body(),
               let documentContents = try? htmlDocumentBody.select("#contents").first(),
               let documentBody = try? documentContents.select("#body").first(),
               let tables = try? documentBody.select("div.ie5") {
                for table in tables {
                    if let tableRows = try? table.select("tr") {
                        for tableRow in tableRows {
                            if let tableRowColumns = try? tableRow.select("td"),
                               tableRowColumns.count == 13 {
                                let tableColumnData = tableRowColumns.compactMap({ try? $0.text() })
                                if tableColumnData.count == 13 {
                                    iidxSongsFromWiki.append(IIDXSong(tableColumnData))
                                }
                            }
                        }
                    }
                }
            }
            return iidxSongsFromWiki
        } catch {
            debugPrint(error.localizedDescription)
            return nil
        }
    }

    private static func pageData(from url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    // MARK: - bm2dx.com

    private static func reloadBM2DX(progress: Progress) async -> Int {
        let importer = IIDXImporter()
        progress(0, 1)
        var allEntries: [ChartRadarData] = []

        do {
            let url = URL(string: "https://bm2dx.com/IIDX/notes_radar/notes_radar_data.json.gz")!
            let (data, _) = try await URLSession.shared.data(from: url)
            guard let decompressedData = data.gunzip() else { return 0 }
            guard let json = try? JSONSerialization.jsonObject(with: decompressedData) as? [String: Any],
                  let midDict = json["mid"] as? [String: String],
                  let radarSP = json["radar_sp"] as? [[Any]],
                  let radarDP = json["radar_dp"] as? [[Any]],
                  !radarSP.isEmpty, !radarDP.isEmpty else {
                return 0
            }

            for (playType, rows) in [("SP", radarSP), ("DP", radarDP)] {
                for row in rows {
                    guard row.count == 10,
                          let mid = row[0] as? String,
                          let title = midDict[mid],
                          let difficulty = row[1] as? Int,
                          let noteCount = row[3] as? Int,
                          let notes = row[4] as? Double,
                          let chord = row[5] as? Double,
                          let peak = row[6] as? Double,
                          let charge = row[7] as? Double,
                          let scratch = row[8] as? Double,
                          let soflan = row[9] as? Double else { return 0 }

                    guard notes + chord + peak + charge + scratch + soflan > 0.0 else { continue }
                    allEntries.append(ChartRadarData(
                        title: title,
                        playType: playType,
                        difficulty: difficulty,
                        noteCount: noteCount,
                        radarData: RadarData(notes: notes, chord: chord, peak: peak,
                                             charge: charge, scratch: scratch, soflan: soflan)
                    ))
                }
            }
        } catch {
            debugPrint("Failed to fetch BM2DX data: \(error)")
        }

        guard !Task.isCancelled, await importer.replaceAllNotesRadarEntries(allEntries) else {
            return await IIDXReader().chartRadarDataCount()
        }
        progress(1, 1)
        return await IIDXReader().chartRadarDataCount()
    }
}

private struct TextageChartViewerSongsResponse: Decodable {
    struct Song: Decodable {
        var songId: String
        var version: Int
        var title: String
        var subtitle: String?
        var levels: Levels
    }

    struct Levels: Decodable {
        var spBeginner: Int
        var spNormal: Int
        var spHyper: Int
        var spAnother: Int
        var spLeggendaria: Int
        var dpBeginner: Int
        var dpNormal: Int
        var dpHyper: Int
        var dpAnother: Int
        var dpLeggendaria: Int
    }

    var data: [Song]
}

@MainActor
extension ExternalDataReloader {
    static func levelsForLatestVersion(version: IIDXVersion) async -> [String: IIDXSongLevels]? {
        do {
            var levels: [String: IIDXSongLevels] = [:]
            let data = try await pageData(from: version.bemaniWikiLatestVersionPageURL())
            if let htmlString = String(bytes: data, encoding: .utf8),
               let htmlDocument = try? SwiftSoup.parse(htmlString),
               let htmlDocumentBody = htmlDocument.body(),
               let documentContents = try? htmlDocumentBody.select("#contents").first(),
               let documentBody = try? documentContents.select("#body").first() {
                let indexOfHeader = documentBody.children().firstIndex { element in
                    (element.tag().getName() == "h3" || element.tag().getName() == "h4") &&
                    (try? element.text().contains("総ノーツ数")) ?? false
                }
                let scope = indexOfHeader.map {
                    Elements(Array(documentBody.children()[0..<$0]))
                } ?? documentBody.children()
                if let tables = try? scope.select("div.ie5") {
                    for table in tables {
                        guard let tableRows = try? table.select("tr") else { continue }
                        for tableRow in tableRows {
                            guard let tableRowColumns = try? tableRow.select("td"),
                                  tableRowColumns.count == 13 else { continue }
                            let columnData = tableRowColumns.compactMap { try? $0.text() }
                            if let parsed = IIDXSong.parseLevelRow(columnData) {
                                levels[parsed.compactTitle] = parsed.levels
                            }
                        }
                    }
                }
            }
            return levels
        } catch {
            debugPrint(error.localizedDescription)
            return nil
        }
    }
}
