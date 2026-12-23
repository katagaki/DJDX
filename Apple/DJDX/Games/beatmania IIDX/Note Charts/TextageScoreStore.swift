import Foundation
import SQLite

actor TextageScoreStore {

    typealias DB = TextageScoreDatabase

    static let shared = TextageScoreStore()

    private static let maximumConcurrentDownloads = 4

    enum StoreError: Error {
        case unavailable
        case notFound
    }

    private enum DownloadResult {
        case saved
        case unchanged
        case failed
    }

    // MARK: Charts

    func chart(for request: IIDXNoteChartRequest) async throws -> IIDXNoteChart {
        let html: String
        if let stored = storedHTML(for: request.reference) {
            html = stored
        } else {
            html = try await download(request.reference)
        }
        return try TextageScoreDecoder.chart(html: html, level: request.level, playType: request.playType)
    }

    func refreshedChart(for request: IIDXNoteChartRequest) async throws -> IIDXNoteChart {
        let html = try await download(request.reference)
        return try TextageScoreDecoder.chart(html: html, level: request.level, playType: request.playType)
    }

    // MARK: Offline Library

    func count() -> Int {
        guard let database = try? DB.shared.getReadConnection() else { return 0 }
        return (try? database.scalar(DB.scoreTable.count)) ?? 0
    }

    func deleteAll() {
        guard let database = try? DB.shared.getWriteConnection() else { return }
        _ = try? database.run(DB.scoreTable.delete())
        _ = try? database.run("VACUUM")
    }

    func downloadAll(_ references: [TextageScoreReference],
                     progress: @MainActor @Sendable (Int, Int) -> Void) async {
        let stored = storedModificationDates()
        let missing = references.filter { stored[$0.path] == nil }
        let ordered = missing + references.filter { stored[$0.path] != nil }
        var completed = 0
        var consecutiveFailures = 0
        await progress(0, ordered.count)
        await withTaskGroup(of: DownloadResult.self) { group in
            var remaining = ordered.makeIterator()
            func enqueue() {
                guard !Task.isCancelled, consecutiveFailures < 20, let reference = remaining.next() else { return }
                let lastModified = stored[reference.path] ?? nil
                group.addTask { await self.update(reference, lastModified: lastModified) }
            }
            for _ in 0..<Self.maximumConcurrentDownloads { enqueue() }
            for await result in group {
                completed += 1
                consecutiveFailures = result == .failed ? consecutiveFailures + 1 : 0
                await progress(completed, ordered.count)
                enqueue()
            }
        }
    }

    private func update(_ reference: TextageScoreReference, lastModified: String?) async -> DownloadResult {
        do {
            return try await fetch(reference, lastModified: lastModified) == nil ? .unchanged : .saved
        } catch StoreError.notFound {
            return .unchanged
        } catch {
            return .failed
        }
    }

    // MARK: Network

    private func download(_ reference: TextageScoreReference) async throws -> String {
        guard let data = try await fetch(reference, lastModified: nil),
              let html = data.decodedAsTextageTable() else { throw StoreError.unavailable }
        return html
    }

    private func fetch(_ reference: TextageScoreReference, lastModified: String?) async throws -> Data? {
        guard let url = reference.url else { throw StoreError.notFound }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20.0)
        if let lastModified {
            request.setValue(lastModified, forHTTPHeaderField: "If-Modified-Since")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw StoreError.unavailable }
        switch response.statusCode {
        case 200:
            try save(data, for: reference, lastModified: response.value(forHTTPHeaderField: "Last-Modified"))
            return data
        case 304: return nil
        case 404: throw StoreError.notFound
        default: throw StoreError.unavailable
        }
    }

    // MARK: Storage

    private func storedHTML(for reference: TextageScoreReference) -> String? {
        guard let database = try? DB.shared.getReadConnection(),
              let row = try? database.pluck(DB.scoreTable.filter(DB.scorePath == reference.path)),
              let data = try? (row[DB.scoreData] as NSData).decompressed(using: .lzfse) as Data else { return nil }
        return data.decodedAsTextageTable()
    }

    private func storedModificationDates() -> [String: String?] {
        guard let database = try? DB.shared.getReadConnection(),
              let rows = try? database.prepare(DB.scoreTable.select(DB.scorePath, DB.scoreLastModified)) else {
            return [:]
        }
        return Dictionary(rows.map { ($0[DB.scorePath], $0[DB.scoreLastModified]) }) { $1 }
    }

    private func save(_ data: Data, for reference: TextageScoreReference, lastModified: String?) throws {
        let compressed = try (data as NSData).compressed(using: .lzfse) as Data
        try DB.shared.getWriteConnection().run(DB.scoreTable.insert(
            or: .replace,
            DB.scorePath <- reference.path,
            DB.scoreLastModified <- lastModified,
            DB.scoreData <- compressed
        ))
    }
}
