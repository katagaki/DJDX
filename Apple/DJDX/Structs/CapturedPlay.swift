import Foundation

enum CapturedPlay: Identifiable, Sendable {
    case iidx(IIDXCapturedPlay)
    case sdvx(SDVXCapturedPlay)

    var id: String {
        switch self {
        case .iidx(let play): play.id
        case .sdvx(let play): play.id
        }
    }

    var captureDate: Date {
        switch self {
        case .iidx(let play): play.captureDate
        case .sdvx(let play): play.captureDate
        }
    }

    var rawImageFilename: String {
        switch self {
        case .iidx(let play): play.rawImageFilename
        case .sdvx(let play): play.rawImageFilename
        }
    }

    var state: IIDXCapturedPlayState {
        switch self {
        case .iidx(let play): play.state
        case .sdvx(let play): play.state
        }
    }

    var songTitle: String? {
        switch self {
        case .iidx(let play): play.songTitle
        case .sdvx(let play): play.songTitle
        }
    }

    var clearType: String {
        switch self {
        case .iidx(let play): play.clearType
        case .sdvx(let play): play.clearType.rawValue
        }
    }

    var heartRate: (min: Int, max: Int)? {
        let (minimum, maximum) = switch self {
        case .iidx(let play): (play.minHeartRate, play.maxHeartRate)
        case .sdvx(let play): (play.minHeartRate, play.maxHeartRate)
        }
        guard let minimum, let maximum else { return nil }
        return (minimum, maximum)
    }

    static func plays(forSession sessionID: String, game: Game) -> [CapturedPlay] {
        switch game {
        case .soundVoltex: SDVXPlaySessionsDatabase.shared.plays(forSession: sessionID).map(CapturedPlay.sdvx)
        default: IIDXPlaySessionsDatabase.shared.plays(forSession: sessionID).map(CapturedPlay.iidx)
        }
    }

    static func referencedImageFilenames() -> [String]? {
        guard let iidx = IIDXPlaySessionsDatabase.shared.referencedImageFilenames(),
              let sdvx = SDVXPlaySessionsDatabase.shared.referencedImageFilenames() else { return nil }
        return iidx + sdvx
    }
}
