import Foundation
import ObjectiveC
import SQLite

nonisolated enum DatabaseActivityError: Error {
    case suspending
}

nonisolated final class DatabaseActivity: @unchecked Sendable {

    static let shared = DatabaseActivity()

    nonisolated(unsafe) private static var tokenKey: UInt8 = 0

    private static let startTimeout: TimeInterval = 0.25
    private static let drainTimeout: TimeInterval = 2.0

    private let condition = NSCondition()
    private var activeCount = 0
    private var session: ActivitySession?

    private init() {}

    func open(_ path: String, readonly: Bool = false) throws -> Connection {
        try beginAccess()
        do {
            let connection = try Connection(path, readonly: readonly)
            let token = ReleaseToken { [weak self] in self?.endAccess() }
            objc_setAssociatedObject(connection, &Self.tokenKey, token, .OBJC_ASSOCIATION_RETAIN)
            return connection
        } catch {
            endAccess()
            throw error
        }
    }

    private func beginAccess() throws {
        condition.lock()

        if let existing = session, existing.isExpiring {
            condition.unlock()
            throw DatabaseActivityError.suspending
        }

        activeCount += 1

        let shouldStart: Bool
        let currentSession: ActivitySession
        if let existing = session {
            currentSession = existing
            shouldStart = false
        } else {
            let newSession = ActivitySession()
            session = newSession
            currentSession = newSession
            shouldStart = true
        }
        condition.unlock()

        if shouldStart {
            startAssertion(for: currentSession)
        }

        condition.lock()
        if !currentSession.isStarted {
            let deadline = Date().addingTimeInterval(Self.startTimeout)
            while !currentSession.isStarted && Date() < deadline {
                if !condition.wait(until: deadline) {
                    break
                }
            }
        }

        if currentSession.isExpiring {
            activeCount = max(0, activeCount - 1)
            if activeCount == 0 {
                currentSession.isFinished = true
                if session === currentSession {
                    session = nil
                }
                condition.broadcast()
            }
            condition.unlock()
            throw DatabaseActivityError.suspending
        }

        condition.unlock()
    }

    private func endAccess() {
        condition.lock()
        activeCount = max(0, activeCount - 1)
        if activeCount == 0 {
            if let current = session {
                current.isFinished = true
                session = nil
            }
            condition.broadcast()
        }
        condition.unlock()
    }

    private func startAssertion(for target: ActivitySession) {
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Database access") { [weak self] expired in
            guard let self else { return }
            if expired {
                self.handleExpiration(for: target)
            } else {
                self.holdAssertion(for: target)
            }
        }
    }

    private func holdAssertion(for target: ActivitySession) {
        condition.lock()
        target.isStarted = true
        condition.broadcast()
        while !target.isFinished && activeCount > 0 {
            condition.wait()
        }
        if session === target {
            session = nil
        }
        condition.unlock()
    }

    private func handleExpiration(for target: ActivitySession) {
        condition.lock()
        target.isStarted = true
        target.isExpiring = true
        condition.broadcast()

        let deadline = Date().addingTimeInterval(Self.drainTimeout)
        while activeCount > 0 && Date() < deadline {
            if !condition.wait(until: deadline) {
                break
            }
        }

        target.isFinished = true
        if session === target {
            session = nil
        }
        condition.broadcast()
        condition.unlock()
    }
}

extension Connection {
    nonisolated static func tracked(_ path: String, readonly: Bool = false) throws -> Connection {
        try DatabaseActivity.shared.open(path, readonly: readonly)
    }
}

nonisolated private final class ActivitySession: @unchecked Sendable {
    var isStarted = false
    var isExpiring = false
    var isFinished = false
}

nonisolated private final class ReleaseToken {
    let onRelease: () -> Void

    init(onRelease: @escaping () -> Void) {
        self.onRelease = onRelease
    }

    deinit {
        onRelease()
    }
}
