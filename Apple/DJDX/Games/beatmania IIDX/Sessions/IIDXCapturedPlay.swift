import Foundation

final class IIDXCapturedPlay: Identifiable, @unchecked Sendable {
    var id: String = UUID().uuidString
    var sessionID: String = ""
    var captureDate: Date = .now
    var source: IIDXCapturedPlaySource = .camera
    var rawImageFilename: String = ""
    var state: IIDXCapturedPlayState = .pending

    var songTitle: String?
    var matchedSongID: Int64?
    var level: IIDXLevel = .unknown
    var difficulty: Int = 0
    var playType: IIDXPlayType = .single
    var exScore: Int = 0
    var perfectGreat: Int = 0
    var great: Int = 0
    var good: Int = 0
    var bad: Int = 0
    var poor: Int = 0
    var miss: Int = 0
    var clearType: String = IIDXClearType.noPlay.rawValue
    var djLevel: String = IIDXDJLevel.none.rawValue

    var ocrConfidence: Double = 0.0
    var parseError: String?
    var processedAt: Date?
    var gaugeData: Data?
    var minHeartRate: Int?
    var maxHeartRate: Int?

    init(id: String = UUID().uuidString,
         sessionID: String,
         captureDate: Date = .now,
         source: IIDXCapturedPlaySource,
         rawImageFilename: String,
         state: IIDXCapturedPlayState = .pending) {
        self.id = id
        self.sessionID = sessionID
        self.captureDate = captureDate
        self.source = source
        self.rawImageFilename = rawImageFilename
        self.state = state
    }

    var isReviewed: Bool {
        state == .done
    }

    var hasConfidentResult: Bool {
        matchedSongID != nil
            && level != .unknown
            && difficulty > 0
            && exScore > 0
            && perfectGreat + great > 0
            && clearType != IIDXClearType.unknown.rawValue
            && clearType != IIDXClearType.noPlay.rawValue
            && djLevel != IIDXDJLevel.none.rawValue
    }

    func chartKey() -> String {
        "\((songTitle ?? "").compact)|\(playType.displayName())|\(level.rawValue)"
    }

    func asSongRecord(metadata: [String: IIDXSongMetadata] = [:]) -> IIDXSongRecord {
        let record = IIDXSongRecord()
        record.title = songTitle ?? String(localized: "Sessions.UnknownSong")
        if let songTitle, let match = metadata[songTitle.compact] {
            record.title = match.title
            record.version = match.version
            record.genre = match.genre
            record.artist = match.artist
        }
        record.playType = playType
        record.lastPlayDate = captureDate
        let score = levelScore()
        switch level {
        case .beginner: record.beginnerScore = score
        case .normal: record.normalScore = score
        case .hyper: record.hyperScore = score
        case .another: record.anotherScore = score
        case .leggendaria: record.leggendariaScore = score
        default: break
        }
        return record
    }

    func levelScore() -> IIDXLevelScore {
        IIDXLevelScore(
            level: level,
            difficulty: difficulty,
            score: exScore,
            perfectGreatCount: perfectGreat,
            greatCount: great,
            missCount: miss,
            clearType: clearType,
            djLevel: djLevel
        )
    }

    func adopt(from other: IIDXCapturedPlay) {
        songTitle = other.songTitle
        matchedSongID = other.matchedSongID
        level = other.level
        difficulty = other.difficulty
        playType = other.playType
        exScore = other.exScore
        perfectGreat = other.perfectGreat
        great = other.great
        good = other.good
        bad = other.bad
        poor = other.poor
        miss = other.miss
        clearType = other.clearType
        djLevel = other.djLevel
        ocrConfidence = other.ocrConfidence
        parseError = other.parseError
        processedAt = other.processedAt
        state = other.state
    }

    func apply(_ parse: IIDXResultParse) {
        songTitle = parse.songTitle
        matchedSongID = parse.matchedSongID
        level = parse.level
        difficulty = parse.difficulty
        playType = parse.playType
        exScore = parse.exScore
        perfectGreat = parse.perfectGreat
        great = parse.great
        good = parse.good
        bad = parse.bad
        poor = parse.poor
        miss = parse.miss
        clearType = parse.clearType
        djLevel = parse.djLevel
        ocrConfidence = parse.confidence
    }
}

extension IIDXCapturedPlay {
    func scoreRate(songCompactTitles: [String: IIDXSong]) -> Float? {
        guard let title = songTitle,
              let song = songCompactTitles[title.compact],
              let noteCount = (playType == .single ? song.spNoteCount : song.dpNoteCount)?.noteCount(for: level),
              noteCount > 0 else { return nil }
        return Float(exScore) / Float(noteCount * 2)
    }
}
