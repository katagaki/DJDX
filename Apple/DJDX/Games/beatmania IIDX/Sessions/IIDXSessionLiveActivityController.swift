import ActivityKit
import Foundation

@MainActor
final class IIDXSessionLiveActivityController {
    static let shared = IIDXSessionLiveActivityController()

    private var activity: Activity<SessionActivityAttributes>?
    private var sessionID: String?
    private let database = IIDXPlaySessionsDatabase.shared
    private var latestHeartRate: Int?
    private var latestActiveCalories: Int?
    private var isPaused: Bool = false
    private var pausedElapsed: TimeInterval?
    private var runningStart: Date?
    private var metricsUpdate: Task<Void, Never>?
    private var lastMetricsUpdate: Date?

    private static let metricsInterval: TimeInterval = 10.0

    func start(_ session: IIDXPlaySession) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        end()
        resetTransientState()
        let attributes = SessionActivityAttributes(
            sessionID: session.id,
            sessionStart: session.startDate,
            gameShortName: session.game.shortName,
            gameIconAssetName: session.game == .soundVoltex ? "GameIconSDVX" : "GameIconIIDX"
        )
        let content = ActivityContent(state: contentState(for: session.id), staleDate: nil)
        guard let activity = try? Activity.request(attributes: attributes, content: content) else {
            self.activity = nil
            sessionID = nil
            return
        }
        self.activity = activity
        sessionID = session.id
    }

    func reconcile() {
        let activeSession = database.activeSession()
        var adopted: Activity<SessionActivityAttributes>?
        for existing in Activity<SessionActivityAttributes>.activities {
            if let activeSession,
               existing.attributes.sessionID == activeSession.id,
               existing.activityState == .active {
                adopted = existing
            } else {
                endActivity(existing, sessionID: existing.attributes.sessionID)
            }
        }

        guard let activeSession else {
            activity = nil
            sessionID = nil
            return
        }

        if let adopted {
            activity = adopted
            sessionID = activeSession.id
            refresh(sessionID: activeSession.id)
        } else {
            start(activeSession)
        }
    }

    private func endActivity(_ activity: Activity<SessionActivityAttributes>, sessionID: String) {
        let content = ActivityContent(state: contentState(for: sessionID), staleDate: nil)
        nonisolated(unsafe) let target = activity
        Task { await target.end(content, dismissalPolicy: .immediate) }
    }

    func refresh(sessionID: String) {
        guard sessionID == self.sessionID, let activity else { return }
        let content = ActivityContent(state: contentState(for: sessionID), staleDate: nil)
        nonisolated(unsafe) let target = activity
        Task { await target.update(content) }
    }

    func pushSessionInfoToWatch(sessionID: String) {
        let state = contentState(for: sessionID)
        IIDXSessionWorkoutBridge.shared.pushSessionInfo(
            sessionID: sessionID,
            game: database.session(id: sessionID)?.game ?? .iidxArcade,
            playCount: state.playCount,
            lastSongTitle: state.lastSongTitle,
            lastDJLevel: state.lastDJLevel,
            lastClearType: state.lastClearType,
            lastScore: state.lastScore,
            lastResultSummary: state.lastResultSummary
        )
    }

    func updateMetrics(sessionID: String, heartRate: Int?, activeCalories: Int?) {
        guard sessionID == self.sessionID, activity != nil else { return }
        latestHeartRate = heartRate
        latestActiveCalories = activeCalories
        scheduleMetricsUpdate()
    }

    private func scheduleMetricsUpdate() {
        guard metricsUpdate == nil else { return }
        let elapsed = lastMetricsUpdate.map { Date.now.timeIntervalSince($0) } ?? Self.metricsInterval
        let delay = max(0.0, Self.metricsInterval - elapsed)
        metricsUpdate = Task { @MainActor [weak self] in
            if delay > 0.0 { try? await Task.sleep(for: .seconds(delay)) }
            guard let self else { return }
            self.metricsUpdate = nil
            guard !Task.isCancelled, let sessionID = self.sessionID else { return }
            self.lastMetricsUpdate = .now
            self.refresh(sessionID: sessionID)
        }
    }

    func updatePauseState(sessionID: String, isPaused: Bool, pausedElapsed: TimeInterval?, runningStart: Date?) {
        guard sessionID == self.sessionID, let activity else { return }
        self.isPaused = isPaused
        self.pausedElapsed = pausedElapsed
        self.runningStart = runningStart
        let content = ActivityContent(state: contentState(for: sessionID), staleDate: nil)
        nonisolated(unsafe) let target = activity
        Task { await target.update(content) }
    }

    private func resetTransientState() {
        metricsUpdate?.cancel()
        metricsUpdate = nil
        lastMetricsUpdate = nil
        latestHeartRate = nil
        latestActiveCalories = nil
        isPaused = false
        pausedElapsed = nil
        runningStart = nil
    }

    func end() {
        metricsUpdate?.cancel()
        metricsUpdate = nil
        guard let activity, let sessionID else { return }
        let content = ActivityContent(state: contentState(for: sessionID), staleDate: nil)
        nonisolated(unsafe) let target = activity
        Task { await target.end(content, dismissalPolicy: .immediate) }
        self.activity = nil
        self.sessionID = nil
    }

    private func contentState(for sessionID: String) -> SessionActivityAttributes.ContentState {
        let game = database.session(id: sessionID)?.game ?? .iidxArcade
        let plays = CapturedPlay.plays(forSession: sessionID, game: game)
        let last = plays.last.map(Self.result)
        let isProcessing = plays.contains { !$0.state.isTerminal }
        return SessionActivityAttributes.ContentState(
            playCount: plays.count,
            lastSongTitle: plays.last?.songTitle,
            lastDJLevel: last?.rank,
            lastClearType: last?.clearType,
            lastScore: last?.score,
            lastResultSummary: last?.summary,
            bestThisSession: Self.best(plays),
            heartRate: latestHeartRate,
            activeCalories: latestActiveCalories,
            isPaused: isPaused,
            pausedElapsed: pausedElapsed,
            runningStart: runningStart,
            isProcessing: isProcessing
        )
    }

    private struct Result {
        var rank: String?
        var clearType: String?
        var clearTypeAbbreviation: String?
        var score: Int?

        var summary: String? {
            let parts = [clearTypeAbbreviation, rank, score.map(String.init)].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
    }

    private static func result(_ play: CapturedPlay) -> Result {
        switch play {
        case .iidx(let play):
            let hasClearType = play.clearType != IIDXClearType.noPlay.rawValue
            return Result(
                rank: play.djLevel != IIDXDJLevel.none.rawValue ? play.djLevel : nil,
                clearType: hasClearType ? play.clearType : nil,
                clearTypeAbbreviation: hasClearType ? IIDXClearType.abbreviation(for: play.clearType) : nil,
                score: play.exScore > 0 ? play.exScore : nil
            )
        case .sdvx(let play):
            let hasClearType = play.clearType != .noPlay && play.clearType != .unknown
            return Result(
                rank: play.grade != .none ? play.grade.rawValue : nil,
                clearType: hasClearType ? play.clearType.rawValue : nil,
                clearTypeAbbreviation: hasClearType ? play.clearType.abbreviation : nil,
                score: play.score > 0 ? play.score : nil
            )
        }
    }

    private static func best(_ plays: [CapturedPlay]) -> String? {
        let levels = plays.compactMap { play -> IIDXDJLevel? in
            guard case .iidx(let play) = play else { return nil }
            return IIDXDJLevel(rawValue: play.djLevel)
        }.filter { $0 != .none }
        if let best = levels.max(by: { $0 < $1 }) { return best.rawValue }
        let scores = plays.compactMap { play -> Int? in
            guard case .sdvx(let play) = play, play.score > 0 else { return nil }
            return play.score
        }
        return scores.max().map { SDVXGrade.grade(forScore: $0).rawValue }
    }
}
