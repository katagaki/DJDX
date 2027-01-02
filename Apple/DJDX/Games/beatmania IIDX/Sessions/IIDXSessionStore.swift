import Foundation
import Observation

@MainActor
@Observable
final class IIDXSessionStore {

    var activeSession: IIDXPlaySession?
    var plays: [CapturedPlay] = []
    var sessions: [IIDXPlaySession] = []
    var summaries: [String: IIDXSessionSummary] = [:]
    var pendingCaptureRequest: Bool = false
    var isActiveSessionMinimized: Bool = false

    private let database = IIDXPlaySessionsDatabase.shared
    private let sdvxDatabase = SDVXPlaySessionsDatabase.shared

    func bootstrap() {
        activeSession = database.activeSession()
        loadSessions()
        if let activeSession {
            plays = plays(for: activeSession)
        }
    }

    func loadSessions() {
        sessions = database.allSessions()
        summaries = database.sessionSummaries()
            .merging(SDVXPlaySessionsDatabase.shared.sessionSummaries()) { first, _ in first }
    }

    func refreshPlays() {
        guard let activeSession else { plays = []; return }
        plays = plays(for: activeSession)
    }

    @discardableResult
    func startSession(id: String? = nil, game: Game = .storedForSessions) -> IIDXPlaySession {
        let session = IIDXPlaySession(id: id ?? UUID().uuidString, game: game)
        database.createSession(session)
        activeSession = session
        isActiveSessionMinimized = false
        plays = []
        loadSessions()
        IIDXSessionLiveActivityController.shared.start(session)
        IIDXSessionWorkoutBridge.shared.startWorkout(session: session)
        IIDXSessionLiveActivityController.shared.pushSessionInfoToWatch(sessionID: session.id)
        NotificationCenter.default.post(name: .playSessionDidChange, object: session.id)
        return session
    }

    @discardableResult
    func adoptRemoteSession(id: String) -> IIDXPlaySession {
        guard let existing = database.session(id: id), existing.isActive else {
            return startSession(id: id)
        }
        activeSession = existing
        plays = plays(for: existing)
        loadSessions()
        IIDXSessionLiveActivityController.shared.reconcile()
        IIDXSessionWorkoutBridge.shared.reconcileActiveSession()
        IIDXSessionLiveActivityController.shared.pushSessionInfoToWatch(sessionID: existing.id)
        NotificationCenter.default.post(name: .playSessionDidChange, object: existing.id)
        return existing
    }

    func endSession() {
        guard let activeSession else { return }
        guard database.endSession(id: activeSession.id) else { return }
        let endedID = activeSession.id
        let duration = Date.now.timeIntervalSince(activeSession.startDate)
        if duration < 60.0, plays(for: activeSession).isEmpty {
            database.deleteSession(id: endedID)
        }
        IIDXSessionWorkoutBridge.shared.endWorkout(session: activeSession)
        self.activeSession = nil
        isActiveSessionMinimized = false
        plays = []
        loadSessions()
        IIDXSessionLiveActivityController.shared.end()
        NotificationCenter.default.post(name: .playSessionDidChange, object: endedID)
    }

    func capture(_ imageData: Data, source: IIDXCapturedPlaySource) {
        guard let activeSession else { return }
        let id = UUID().uuidString
        let captureDate = Date()
        let filename = IIDXSessionImageStore.filename(for: id)
        let game = activeSession.game
        let isInserted = switch game {
        case .soundVoltex:
            sdvxDatabase.insertPlay(SDVXCapturedPlay(
                id: id, sessionID: activeSession.id, captureDate: captureDate,
                source: source, rawImageFilename: filename
            ))
        default:
            database.insertPlay(IIDXCapturedPlay(
                id: id, sessionID: activeSession.id, captureDate: captureDate,
                source: source, rawImageFilename: filename
            ))
        }
        guard isInserted else { return }
        IIDXSessionWorkoutBridge.shared.setWorkoutPaused(false)
        refreshPlays()
        IIDXSessionLiveActivityController.shared.refresh(sessionID: activeSession.id)
        IIDXSessionLiveActivityController.shared.pushSessionInfoToWatch(sessionID: activeSession.id)
        Task.detached(priority: .userInitiated) {
            let images = IIDXSessionImageStore.shared
            let image = IIDXSessionImageStore.decodeUpright(imageData)
            if let image {
                images.stageInFlight(image, filename: filename)
                images.write(image, id: id, fallbackData: imageData)
            } else {
                images.write(imageData, id: id)
            }
            let request = SessionImageRecognition(image: image)
            switch game {
            case .soundVoltex: await SDVXSessionCaptureProcessor.shared.submit(id, request: request)
            default: await IIDXSessionCaptureProcessor.shared.submit(id, request: request)
            }
        }
        snapshotHeartRate(playID: id, game: game, at: captureDate)
    }

    func requestCapture() {
        isActiveSessionMinimized = false
        pendingCaptureRequest = true
    }

    private func snapshotHeartRate(playID: String, game: Game, at date: Date) {
        Task {
            guard let range = await IIDXSessionWorkoutBridge.shared.heartRateRange(ending: date) else { return }
            switch game {
            case .soundVoltex: sdvxDatabase.updatePlayHeartRate(id: playID, min: range.min, max: range.max)
            default: database.updatePlayHeartRate(id: playID, min: range.min, max: range.max)
            }
            refreshPlays()
            NotificationCenter.default.post(name: .capturedPlayDidChange, object: playID)
        }
    }

    func reprocess(_ play: CapturedPlay, allowsRotation: Bool) {
        Task {
            switch play {
            case .iidx: await IIDXSessionCaptureProcessor.shared.reprocess(play.id, allowsRotation: allowsRotation)
            case .sdvx: await SDVXSessionCaptureProcessor.shared.reprocess(play.id, allowsRotation: allowsRotation)
            }
        }
    }

    func saveCorrected(_ play: IIDXCapturedPlay) {
        play.state = .done
        database.updatePlay(play)
        refreshPlays()
        NotificationCenter.default.post(name: .capturedPlayDidChange, object: play.id)
    }

    func saveCorrected(_ play: SDVXCapturedPlay) {
        play.state = .done
        sdvxDatabase.updatePlay(play)
        refreshPlays()
        NotificationCenter.default.post(name: .capturedPlayDidChange, object: play.id)
    }

    func deletePlay(_ play: CapturedPlay) {
        let isDeleted = switch play {
        case .iidx: database.deletePlay(id: play.id)
        case .sdvx: sdvxDatabase.deletePlay(id: play.id)
        }
        guard isDeleted else { return }
        refreshPlays()
        NotificationCenter.default.post(name: .capturedPlayDidChange, object: play.id)
    }

    func deleteSession(_ session: IIDXPlaySession) {
        guard database.deleteSession(id: session.id) else { return }
        if activeSession?.id == session.id { activeSession = nil; plays = [] }
        loadSessions()
        NotificationCenter.default.post(name: .playSessionDidChange, object: session.id)
    }

    func plays(for session: IIDXPlaySession) -> [CapturedPlay] {
        CapturedPlay.plays(forSession: session.id, game: session.game)
    }

    func reloadPlay(_ play: CapturedPlay) {
        switch play {
        case .iidx(let play):
            if let fresh = database.play(id: play.id) { play.adopt(from: fresh) }
        case .sdvx(let play):
            if let fresh = sdvxDatabase.play(id: play.id) { play.adopt(from: fresh) }
        }
    }
}
