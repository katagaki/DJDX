import Foundation

final class SDVXCapturedPlay: Identifiable, @unchecked Sendable {
    let id: String
    var sessionID: String
    var captureDate: Date
    var source: IIDXCapturedPlaySource
    var rawImageFilename: String
    var state: IIDXCapturedPlayState

    var songTitle: String?
    var isSongMatched: Bool = false
    var difficulty: SDVXDifficulty = .unknown
    var level: String = ""
    var score: Int = 0
    var exScore: Int = 0
    var sCritical: Int = 0
    var critical: Int = 0
    var near: Int = 0
    var error: Int = 0
    var maxChain: Int = 0
    var clearType: SDVXClearType = .noPlay

    var ocrConfidence: Double = 0.0
    var parseError: String?
    var processedAt: Date?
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

    var isReviewed: Bool { state == .done }

    var grade: SDVXGrade { .grade(forScore: score) }

    var hasConfidentResult: Bool {
        isSongMatched
            && difficulty != .unknown
            && !level.isEmpty
            && score > 0
            && clearType != .unknown
            && clearType != .noPlay
    }

    func asSongRecord() -> SDVXSongRecord {
        let record = SDVXSongRecord()
        record.title = songTitle ?? String(localized: "Sessions.UnknownSong")
        record.difficulty = difficulty.rawValue
        record.level = level
        record.clearType = clearType.rawValue
        record.grade = grade.rawValue
        record.highScore = score
        record.exScore = exScore
        return record
    }

    func adopt(from other: SDVXCapturedPlay) {
        songTitle = other.songTitle
        isSongMatched = other.isSongMatched
        difficulty = other.difficulty
        level = other.level
        score = other.score
        exScore = other.exScore
        sCritical = other.sCritical
        critical = other.critical
        near = other.near
        error = other.error
        maxChain = other.maxChain
        clearType = other.clearType
        ocrConfidence = other.ocrConfidence
        parseError = other.parseError
        processedAt = other.processedAt
        minHeartRate = other.minHeartRate
        maxHeartRate = other.maxHeartRate
        state = other.state
    }

    func apply(_ parse: SDVXResultParse) {
        songTitle = parse.songTitle
        isSongMatched = parse.isSongMatched
        difficulty = parse.difficulty
        level = parse.level
        score = parse.score
        exScore = parse.exScore
        sCritical = parse.judgements.sCritical
        critical = parse.judgements.critical
        near = parse.judgements.near
        error = parse.judgements.error
        maxChain = parse.maxChain
        clearType = parse.clearType
        ocrConfidence = parse.confidence
    }
}
