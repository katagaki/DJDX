import Foundation
import SQLite

actor SDVXSessionCaptureProcessor {
    static let shared = SDVXSessionCaptureProcessor()

    static let acceptableConfidence = 0.6

    private let database = SDVXPlaySessionsDatabase.shared
    private var songCandidates: [SDVXSongCandidate]?
    private var queue: [String] = []
    private var isDraining = false

    func submit(_ playID: String) {
        if !queue.contains(playID) { queue.append(playID) }
        Task { await drain() }
    }

    func reprocess(_ playID: String) {
        database.updatePlayState(id: playID, state: .pending)
        notify(playID)
        submit(playID)
    }

    func recover() async {
        for play in database.incompletePlays() where !queue.contains(play.id) {
            queue.append(play.id)
        }
        await drain()
    }

    private func drain() async {
        guard !isDraining, !queue.isEmpty else { return }
        isDraining = true
        await IIDXSessionBackgroundActivity.shared.begin()
        while !queue.isEmpty {
            await process(queue.removeFirst())
        }
        songCandidates = nil
        isDraining = false
        await IIDXSessionBackgroundActivity.shared.end()
    }

    private func process(_ playID: String) async {
        guard let play = database.play(id: playID) else { return }
        database.updatePlayState(id: playID, state: .processing)
        notify(playID)

        let staged = IIDXLiveResultAccumulator.shared.takeStaged(for: playID)
        guard let imageData = IIDXSessionImageStore.shared.data(for: play.rawImageFilename) else {
            finish(play, state: .failed, message: "Image unavailable")
            return
        }
        do {
            let songs = loadSongCandidates()
            let photo = SDVXResultParser.parse(regions: try await SDVXResultReader.detect(imageData: imageData),
                                               songs: songs)
            let live = SDVXResultParser.parse(regions: staged, songs: songs)
            play.apply(photo.merging(live: live))
            let isAcceptable = play.ocrConfidence >= Self.acceptableConfidence && play.hasConfidentResult
            finish(play, state: isAcceptable ? .done : .needsReview, message: nil)
        } catch {
            finish(play, state: .failed, message: error.localizedDescription)
        }
        await IIDXSessionLiveActivityController.shared.refresh(sessionID: play.sessionID)
        await IIDXSessionLiveActivityController.shared.pushSessionInfoToWatch(sessionID: play.sessionID)
    }

    private func finish(_ play: SDVXCapturedPlay, state: IIDXCapturedPlayState, message: String?) {
        if let current = database.play(id: play.id) {
            play.minHeartRate = current.minHeartRate
            play.maxHeartRate = current.maxHeartRate
        }
        play.state = state
        play.parseError = message
        play.processedAt = .now
        database.updatePlay(play)
        notify(play.id)
    }

    private nonisolated func notify(_ playID: String) {
        NotificationCenter.default.post(name: .capturedPlayDidChange, object: playID)
    }

    // MARK: - Songs

    private func loadSongCandidates() -> [SDVXSongCandidate] {
        if let songCandidates { return songCandidates }
        let loaded = Self.fetchSongCandidates()
        songCandidates = loaded
        return loaded
    }

    static func fetchSongCandidates() -> [SDVXSongCandidate] {
        var byKey: [String: SDVXSongCandidate] = [:]
        func add(title: String, slot: String, level: String) {
            let key = SongTitleMatcher.key(for: title)
            guard !key.isEmpty else { return }
            if byKey[key] == nil { byKey[key] = SDVXSongCandidate(title: title) }
            guard byKey[key]?.levels[slot] == nil else { return }
            byKey[key]?.levels[slot] = level
        }

        let play = SDVXPlayDataDatabase.self
        if let database = try? play.shared.getReadConnection(),
           let rows = try? database.prepare(play.songRecordTable
            .select(play.srTitle, play.srDifficulty, play.srLevel)
            .order(play.srID.desc)) {
            for row in rows {
                let difficulty = SDVXDifficulty(rawValue: row[play.srDifficulty]) ?? .unknown
                add(title: row[play.srTitle], slot: difficulty.sdvxInSlot, level: row[play.srLevel])
            }
        }

        let charts = SDVXInDatabase.self
        if let database = try? charts.shared.getReadConnection(),
           let rows = try? database.prepare(charts.chartTable) {
            for row in rows where row[charts.chartLevel] > 0 {
                add(title: row[charts.chartTitle], slot: row[charts.chartSlot],
                    level: String(row[charts.chartLevel]))
            }
        }
        return Array(byKey.values)
    }
}
