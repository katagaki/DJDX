import Foundation

enum LampServer {
    static var currentSource: String {
        if Game.stored == .iidxInfinitas { return "infinitas" }
        let version = IIDXVersion(rawValue: UserDefaults.standard.integer(forKey: "Global.IIDX.Version")) ?? .zinrai
        return "arcade-\(version.rawValue)"
    }

    static func songKey(for title: String) -> String {
        title.precomposedStringWithCompatibilityMapping.lowercased().filter { !$0.isWhitespace }
    }

    static func difficultyKey(for level: IIDXLevel) -> String? {
        switch level {
        case .beginner: "BEGINNER"
        case .normal: "NORMAL"
        case .hyper: "HYPER"
        case .another: "ANOTHER"
        case .leggendaria: "LEGGENDARIA"
        case .all, .unknown: nil
        }
    }
}

struct LampSnapshotFile: Decodable, Sendable {
    struct Chart: Decodable, Sendable {
        let n: Int
        let lamps: [Int]
        let scores: [[Int]]
    }

    let generatedAt: Int?
    let lampOrder: [String]
    let scoreBucketWidth: Int
    let songs: [String: [String: [String: Chart]]]
}

actor LampSnapshotStore {
    static let shared = LampSnapshotStore()

    private let refreshInterval: TimeInterval = 300
    private var files: [String: (file: LampSnapshotFile, fetchedAt: Date)] = [:]
    private var inFlight: [String: Task<LampSnapshotFile?, Never>] = [:]

    func snapshot(title: String, level: IIDXLevel, playType: IIDXPlayType,
                  noteCount: Int?, source: String = LampServer.currentSource) async -> LampChartSnapshot? {
        guard let difficulty = LampServer.difficultyKey(for: level),
              let file = await file(for: source),
              let chart = file.songs[LampServer.songKey(for: title)]?[playType.displayName()]?[difficulty] else {
            return nil
        }
        return LampChartSnapshot(chart: chart, lampOrder: file.lampOrder,
                                 bucketWidth: file.scoreBucketWidth, noteCount: noteCount,
                                 generatedAt: file.generatedAt)
    }

    private func file(for source: String) async -> LampSnapshotFile? {
        guard LampClient.serverURL != nil else { return nil }
        if let cached = files[source], Date.now.timeIntervalSince(cached.fetchedAt) < refreshInterval {
            return cached.file
        }
        if let task = inFlight[source] { return await task.value }
        let fallback = files[source]?.file
        let task = Task { await Self.fetch(source: source) ?? fallback }
        inFlight[source] = task
        let file = await task.value
        inFlight[source] = nil
        if let file { files[source] = (file, .now) }
        return file
    }

    private static func cacheURL(for source: String, extension pathExtension: String) -> URL {
        URL.cachesDirectory.appending(path: "Lamp", directoryHint: .isDirectory)
            .appending(path: "iidx-\(source).\(pathExtension)")
    }

    private static func fetch(source: String) async -> LampSnapshotFile? {
        guard let serverURL = LampClient.serverURL else { return nil }
        let dataURL = cacheURL(for: source, extension: "json")
        let etagURL = cacheURL(for: source, extension: "etag")
        let cachedData = try? Data(contentsOf: dataURL)

        var request = URLRequest(url: serverURL.appending(path: "v1/snapshots/iidx/\(source).json"))
        request.timeoutInterval = 15
        if cachedData != nil, let etag = try? String(contentsOf: etagURL, encoding: .utf8) {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }

        var data = cachedData
        if let (body, response) = try? await URLSession.shared.data(for: request),
           let http = response as? HTTPURLResponse {
            switch http.statusCode {
            case 200:
                data = body
                try? FileManager.default.createDirectory(at: dataURL.deletingLastPathComponent(),
                                                         withIntermediateDirectories: true)
                try? body.write(to: dataURL, options: .atomic)
                if let etag = http.value(forHTTPHeaderField: "ETag") {
                    try? etag.write(to: etagURL, atomically: true, encoding: .utf8)
                }
            case 404:
                data = nil
                try? FileManager.default.removeItem(at: dataURL)
                try? FileManager.default.removeItem(at: etagURL)
            default:
                break
            }
        }
        return data.flatMap { try? JSONDecoder().decode(LampSnapshotFile.self, from: $0) }
    }
}
