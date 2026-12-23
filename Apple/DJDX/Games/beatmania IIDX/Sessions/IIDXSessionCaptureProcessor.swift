import CoreGraphics
import Foundation
import SQLite

actor IIDXSessionCaptureProcessor {
    static let shared = IIDXSessionCaptureProcessor()

    static let acceptableConfidence = 0.6

    private let database = IIDXPlaySessionsDatabase.shared
    private var songCandidates: [IIDXSongCandidate]?
    private var pendingImages: [String: CGImage] = [:]
    private var queue: [String] = []
    private var isDraining = false

    func prewarm() async {
        async let readerWarm: Void = IIDXResultReader.prewarm()
        _ = loadSongCandidates()
        await readerWarm
    }

    func invalidateSongCandidates() {
        songCandidates = nil
    }

    func submit(_ playID: String, image: CGImage? = nil) {
        if let image { pendingImages[playID] = image }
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
            let playID = queue.removeFirst()
            await process(playID)
        }
        isDraining = false
        await IIDXSessionBackgroundActivity.shared.end()
    }

    private func process(_ playID: String) async {
        let inMemoryImage = pendingImages.removeValue(forKey: playID)
        guard let play = database.play(id: playID) else { return }
        database.updatePlayState(id: playID, state: .processing)
        notify(playID)

        do {
            let regions: [DetectedRegion]
            let songs: [IIDXSongCandidate]
            if let cachedSongs = songCandidates {
                if let inMemoryImage {
                    regions = try await IIDXResultReader.detect(cgImage: inMemoryImage)
                } else {
                    guard let imageData = IIDXSessionImageStore.shared.data(for: play.rawImageFilename) else {
                        fail(play, message: "Image unavailable")
                        return
                    }
                    regions = try await IIDXResultReader.detect(imageData: imageData)
                }
                songs = cachedSongs
            } else {
                async let fetchedSongs = Task.detached(priority: .userInitiated) {
                    Self.fetchSongCandidates()
                }.value
                if let inMemoryImage {
                    regions = try await IIDXResultReader.detect(cgImage: inMemoryImage)
                } else {
                    guard let imageData = IIDXSessionImageStore.shared.data(for: play.rawImageFilename) else {
                        fail(play, message: "Image unavailable")
                        return
                    }
                    regions = try await IIDXResultReader.detect(imageData: imageData)
                }
                let loaded = await fetchedSongs
                songCandidates = loaded
                songs = loaded
            }
            IIDXSessionImageStore.shared.writeRecognizedText(recognizedText(from: regions), id: playID)
            let parse = IIDXResultParser.heal(IIDXResultParser.parse(regions: regions, songs: songs))
            play.apply(parse)
            play.processedAt = .now
            play.parseError = nil
            let recognitionFailed = regions.contains { $0.recognitionFailed }
            let acceptable = parse.confidence >= Self.acceptableConfidence
                && !recognitionFailed
                && play.hasConfidentResult
            play.state = acceptable ? .done : .needsReview
            database.updatePlay(play)
            notify(playID)
        } catch {
            fail(play, message: error.localizedDescription)
        }
        await IIDXSessionLiveActivityController.shared.refresh(sessionID: play.sessionID)
        await IIDXSessionLiveActivityController.shared.pushSessionInfoToWatch(sessionID: play.sessionID)
    }

    private func fail(_ play: IIDXCapturedPlay, message: String) {
        play.state = .failed
        play.parseError = message
        play.processedAt = .now
        database.updatePlay(play)
        notify(play.id)
    }

    private static let titleRegionLabels: Set<String> = ["song_title", "song_artist"]

    private func recognizedText(from regions: [DetectedRegion]) -> RecognizedTextResult {
        func box(_ region: DetectedRegion) -> RecognizedTextBox {
            RecognizedTextBox(
                text: region.text.replacingOccurrences(of: "\n", with: " "),
                originX: region.box.minX, originY: region.box.minY,
                width: region.box.width, height: region.box.height
            )
        }
        return RecognizedTextResult(
            numeric: regions.filter { !Self.titleRegionLabels.contains($0.label) }.map(box),
            title: regions.filter { Self.titleRegionLabels.contains($0.label) }.map(box)
        )
    }

    private func loadSongCandidates() -> [IIDXSongCandidate] {
        if let songCandidates { return songCandidates }
        let loaded = Self.fetchSongCandidates()
        songCandidates = loaded
        return loaded
    }

    private nonisolated func notify(_ playID: String) {
        NotificationCenter.default.post(name: .capturedPlayDidChange, object: playID)
    }

    static func fetchSongCandidates() -> [IIDXSongCandidate] {
        var byKey: [String: IIDXSongCandidate] = [:]
        for candidate in fetchScoreSongCandidates() {
            byKey[key(for: candidate)] = candidate
        }
        for candidate in fetchBEMANIWikiCandidates() {
            let key = key(for: candidate)
            guard let existing = byKey[key] else {
                byKey[key] = candidate
                continue
            }
            var mergedDifficulties = existing.difficulties
            for (level, value) in candidate.difficulties where mergedDifficulties[level] == nil {
                mergedDifficulties[level] = value
            }
            var mergedNoteCounts = existing.noteCounts
            for (level, value) in candidate.noteCounts where mergedNoteCounts[level] == nil {
                mergedNoteCounts[level] = value
            }
            byKey[key] = IIDXSongCandidate(
                id: existing.id, title: existing.title, compact: existing.compact,
                playType: existing.playType, difficulties: mergedDifficulties,
                noteCounts: mergedNoteCounts, artist: existing.artist
            )
        }
        return Array(byKey.values)
    }

    private static func key(for candidate: IIDXSongCandidate) -> String {
        candidate.compact + "|" + candidate.playType.rawValue
    }
}

extension IIDXSessionCaptureProcessor {
    static func fetchScoreSongCandidates() -> [IIDXSongCandidate] {
        let columns = IIDXPlayDataDatabase.self
        guard let database = try? IIDXPlayDataDatabase.shared.getReadConnection(),
              let rows = try? database.prepare(columns.songRecordTable.order(columns.srID.desc)) else {
            return []
        }
        var seen = Set<String>()
        var candidates: [IIDXSongCandidate] = []
        for row in rows {
            let title = row[columns.srTitle]
            let playTypeRaw = row[columns.srPlayType]
            let key = title.compact + "|" + playTypeRaw
            guard !title.isEmpty, seen.insert(key).inserted else { continue }
            let playType = IIDXPlayType(rawValue: playTypeRaw) ?? .single
            var difficulties: [IIDXLevel: Int] = [:]
            let pairs: [(IIDXLevel, Int)] = [
                (.beginner, row[columns.srBeginnerDifficulty]),
                (.normal, row[columns.srNormalDifficulty]),
                (.hyper, row[columns.srHyperDifficulty]),
                (.another, row[columns.srAnotherDifficulty]),
                (.leggendaria, row[columns.srLeggendariaDifficulty])
            ]
            for (level, value) in pairs where value > 0 {
                difficulties[level] = value
            }
            candidates.append(IIDXSongCandidate(
                id: row[columns.srID],
                title: title,
                compact: title.compact,
                playType: playType,
                difficulties: difficulties,
                noteCounts: scoreNoteCounts(row, double: playType == .double),
                artist: row[columns.srArtist]
            ))
        }
        return candidates
    }

    static func fetchBEMANIWikiCandidates() -> [IIDXSongCandidate] {
        let col = BEMANIWikiDatabase.self
        guard let database = try? BEMANIWikiDatabase.shared.getReadConnection(),
              let rows = try? database.prepare(col.songTable) else {
            return []
        }
        var candidates: [IIDXSongCandidate] = []
        for row in rows {
            let title = row[col.songTitle]
            guard !title.isEmpty else { continue }
            let compact = title.compact
            let identifier = row[col.songID]
            let singleLevels: [(IIDXLevel, SQLite.Expression<Int?>)] = [
                (.beginner, col.songSPBeginnerLevel), (.normal, col.songSPNormalLevel),
                (.hyper, col.songSPHyperLevel), (.another, col.songSPAnotherLevel),
                (.leggendaria, col.songSPLeggendariaLevel)
            ]
            let doubleLevels: [(IIDXLevel, SQLite.Expression<Int?>)] = [
                (.normal, col.songDPNormalLevel), (.hyper, col.songDPHyperLevel),
                (.another, col.songDPAnotherLevel), (.leggendaria, col.songDPLeggendariaLevel)
            ]
            let single = makeCandidate(id: identifier, title: title, compact: compact, playType: .single,
                                       difficulties: levelInts(row, singleLevels),
                                       noteCounts: bemaniWikiNoteCounts(row, double: false))
            let double = makeCandidate(id: identifier, title: title, compact: compact, playType: .double,
                                       difficulties: levelInts(row, doubleLevels),
                                       noteCounts: bemaniWikiNoteCounts(row, double: true))
            if single == nil, double == nil {
                candidates.append(IIDXSongCandidate(
                    id: identifier, title: title, compact: compact, playType: .single,
                    difficulties: [:], noteCounts: bemaniWikiNoteCounts(row, double: false)
                ))
                continue
            }
            if let single { candidates.append(single) }
            if let double { candidates.append(double) }
        }
        return candidates
    }

    private static func makeCandidate(
        id: Int64, title: String, compact: String, playType: IIDXPlayType,
        difficulties: [IIDXLevel: Int], noteCounts: [IIDXLevel: Int]
    ) -> IIDXSongCandidate? {
        guard !difficulties.isEmpty else { return nil }
        return IIDXSongCandidate(
            id: id, title: title, compact: compact, playType: playType,
            difficulties: difficulties, noteCounts: noteCounts
        )
    }

    private static func levelInts(
        _ row: Row, _ columns: [(IIDXLevel, SQLite.Expression<Int?>)]
    ) -> [IIDXLevel: Int] {
        var result: [IIDXLevel: Int] = [:]
        for (level, column) in columns {
            if let value = (try? row.get(column)) ?? nil, value > 0 { result[level] = value }
        }
        return result
    }

    private static func scoreNoteCounts(_ row: Row, double: Bool) -> [IIDXLevel: Int] {
        let col = IIDXPlayDataDatabase.self
        let columns: [(IIDXLevel, SQLite.Expression<Int?>)] = double ? [
            (.beginner, col.songDPBeginnerNoteCount), (.normal, col.songDPNormalNoteCount),
            (.hyper, col.songDPHyperNoteCount), (.another, col.songDPAnotherNoteCount),
            (.leggendaria, col.songDPLeggendariaNoteCount)
        ] : [
            (.beginner, col.songSPBeginnerNoteCount), (.normal, col.songSPNormalNoteCount),
            (.hyper, col.songSPHyperNoteCount), (.another, col.songSPAnotherNoteCount),
            (.leggendaria, col.songSPLeggendariaNoteCount)
        ]
        return levelInts(row, columns)
    }

    private static func bemaniWikiNoteCounts(_ row: Row, double: Bool) -> [IIDXLevel: Int] {
        let col = BEMANIWikiDatabase.self
        let columns: [(IIDXLevel, SQLite.Expression<Int?>)] = double ? [
            (.beginner, col.songDPBeginnerNoteCount), (.normal, col.songDPNormalNoteCount),
            (.hyper, col.songDPHyperNoteCount), (.another, col.songDPAnotherNoteCount),
            (.leggendaria, col.songDPLeggendariaNoteCount)
        ] : [
            (.beginner, col.songSPBeginnerNoteCount), (.normal, col.songSPNormalNoteCount),
            (.hyper, col.songSPHyperNoteCount), (.another, col.songSPAnotherNoteCount),
            (.leggendaria, col.songSPLeggendariaNoteCount)
        ]
        return levelInts(row, columns)
    }

    static func backfillDifficultiesFromBEMANIWiki() {
        let candidates = fetchBEMANIWikiCandidates()
        guard !candidates.isEmpty else { return }
        var lookup: [String: [IIDXLevel: Int]] = [:]
        for candidate in candidates {
            lookup[candidate.compact + "|" + candidate.playType.rawValue] = candidate.difficulties
        }
        let database = IIDXPlaySessionsDatabase.shared
        for session in database.allSessions() {
            for play in database.plays(forSession: session.id) where play.difficulty == 0 {
                guard play.level != .unknown,
                      let title = play.songTitle, !title.isEmpty,
                      let difficulties = lookup[title.compact + "|" + play.playType.rawValue],
                      let value = difficulties[play.level] else { continue }
                play.difficulty = value
                database.updatePlay(play)
            }
        }
    }
}
