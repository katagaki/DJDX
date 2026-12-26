import Foundation

enum IIDXWebImportLogic {

    enum ExtractionAction: Equatable, Sendable {
        case loadTower(scoreCSV: String)
        case complete(scoreCSV: String, towerCSV: String?, towerFailed: Bool = false)
        case fail(ImportFailedReason)
    }

    enum ImportOutcome: Equatable, Sendable {
        case succeeded(Int, towerFailed: Bool = false)
        case failed(ImportFailedReason)
    }

    static func extractionAction(
        value: String?,
        isTowerStyle: Bool,
        pendingScoreCSV: String?,
        supportsTower: Bool
    ) -> ExtractionAction {
        if isTowerStyle {
            guard let value, !value.isEmpty else {
                return towerFailureAction(reason: .serverError, pendingScoreCSV: pendingScoreCSV)
            }
            if value.hasPrefix("ERR:") {
                let sentinel = String(value.dropFirst(4))
                if let scoreCSV = pendingScoreCSV, sentinel == "empty" {
                    return .complete(scoreCSV: scoreCSV, towerCSV: nil, towerFailed: false)
                }
                return towerFailureAction(
                    reason: failureReason(forSentinel: sentinel),
                    pendingScoreCSV: pendingScoreCSV
                )
            }
            if let scoreCSV = pendingScoreCSV {
                return .complete(scoreCSV: scoreCSV, towerCSV: value, towerFailed: false)
            }
            return .complete(scoreCSV: value, towerCSV: nil, towerFailed: false)
        }
        guard let value, !value.isEmpty else {
            return .fail(.serverError)
        }
        if value.hasPrefix("ERR:") {
            return .fail(failureReason(forSentinel: String(value.dropFirst(4))))
        }
        guard supportsTower else {
            return .complete(scoreCSV: value, towerCSV: nil, towerFailed: false)
        }
        return .loadTower(scoreCSV: value)
    }

    static func towerFailureAction(
        reason: ImportFailedReason,
        pendingScoreCSV: String?
    ) -> ExtractionAction {
        guard let scoreCSV = pendingScoreCSV else {
            return .fail(reason)
        }
        if reason == .noPlayData {
            return .complete(scoreCSV: scoreCSV, towerCSV: nil, towerFailed: false)
        }
        return .complete(scoreCSV: scoreCSV, towerCSV: nil, towerFailed: true)
    }

    static func executeImport(
        isolation: isolated (any Actor)? = #isolation,
        csvString: String,
        towerData: String?,
        towerFetchFailed: Bool = false,
        importMain: (String) async throws -> Int,
        importTower: (String) async throws -> Int
    ) async -> ImportOutcome {
        let committed: Int
        do {
            committed = try await importMain(csvString)
        } catch {
            return .failed(.serverError)
        }
        guard committed > 0 else {
            return .failed(.noPlayData)
        }
        var towerFailed = towerFetchFailed
        if let towerData {
            do {
                _ = try await importTower(towerData)
            } catch {
                towerFailed = true
            }
        }
        return .succeeded(committed, towerFailed: towerFailed)
    }

    static func failureReason(forSentinel sentinel: String) -> ImportFailedReason {
        switch sentinel {
        case "1", "5": return .noPremiumCourse
        case "premiumPass": return .noPremiumPass
        case "2": return .noEAmusementPass
        case "3": return .noPlayData
        case "maintenance": return .maintenance
        default: return .serverError
        }
    }

    static func failureReason(forErrorPageURL urlString: String) -> ImportFailedReason {
        if let range = urlString.range(of: "err=") {
            return failureReason(forSentinel: String(urlString[range.upperBound...]))
        }
        return .serverError
    }

    @MainActor
    final class Session {
        enum StepResult: Equatable, Sendable {
            case loadTower
            case finished(ImportOutcome)
            case ignored
        }

        private let supportsTower: Bool
        private let importMain: @Sendable (String) async throws -> Int
        private let importTower: @Sendable (String) async throws -> Int
        private let onSavedScoresAfterLeave: @MainActor () -> Void

        private(set) var savedScoreCount: Int?
        private(set) var isSaving: Bool = false
        private(set) var hasResolved: Bool = false
        private(set) var hasLeft: Bool = false

        init(
            supportsTower: Bool,
            importMain: @escaping @Sendable (String) async throws -> Int,
            importTower: @escaping @Sendable (String) async throws -> Int,
            onSavedScoresAfterLeave: @escaping @MainActor () -> Void = {}
        ) {
            self.supportsTower = supportsTower
            self.importMain = importMain
            self.importTower = importTower
            self.onSavedScoresAfterLeave = onSavedScoresAfterLeave
        }

        func handleExtracted(value: String?, isTowerStyle: Bool) async -> StepResult {
            guard !hasResolved, !hasLeft, !isSaving else { return .ignored }
            if !isTowerStyle {
                guard let value, !value.isEmpty else {
                    hasResolved = true
                    return .finished(.failed(.serverError))
                }
                if value.hasPrefix("ERR:") {
                    hasResolved = true
                    return .finished(.failed(IIDXWebImportLogic.failureReason(forSentinel: String(value.dropFirst(4)))))
                }
                isSaving = true
                let committed: Int
                do {
                    committed = try await importMain(value)
                } catch {
                    isSaving = false
                    hasResolved = true
                    return hasLeft ? .ignored : .finished(.failed(.serverError))
                }
                isSaving = false
                guard committed > 0 else {
                    hasResolved = true
                    return hasLeft ? .ignored : .finished(.failed(.noPlayData))
                }
                savedScoreCount = committed
                if hasLeft {
                    hasResolved = true
                    onSavedScoresAfterLeave()
                    return .ignored
                }
                if supportsTower {
                    return .loadTower
                }
                hasResolved = true
                return .finished(.succeeded(committed, towerFailed: false))
            }

            if let committed = savedScoreCount {
                guard let value, !value.isEmpty else {
                    hasResolved = true
                    return .finished(.succeeded(committed, towerFailed: true))
                }
                if value.hasPrefix("ERR:") {
                    hasResolved = true
                    let sentinel = String(value.dropFirst(4))
                    let isNoData = sentinel == "empty"
                        || IIDXWebImportLogic.failureReason(forSentinel: sentinel) == .noPlayData
                    return .finished(.succeeded(committed, towerFailed: !isNoData))
                }
                isSaving = true
                var towerFailed = false
                do {
                    _ = try await importTower(value)
                } catch {
                    towerFailed = true
                }
                isSaving = false
                hasResolved = true
                if hasLeft {
                    onSavedScoresAfterLeave()
                    return .ignored
                }
                return .finished(.succeeded(committed, towerFailed: towerFailed))
            }

            guard let value, !value.isEmpty else {
                hasResolved = true
                return .finished(.failed(.serverError))
            }
            if value.hasPrefix("ERR:") {
                hasResolved = true
                return .finished(.failed(IIDXWebImportLogic.failureReason(forSentinel: String(value.dropFirst(4)))))
            }
            isSaving = true
            do {
                let committed = try await importMain(value)
                isSaving = false
                hasResolved = true
                if hasLeft {
                    if committed > 0 { onSavedScoresAfterLeave() }
                    return .ignored
                }
                guard committed > 0 else {
                    return .finished(.failed(.noPlayData))
                }
                return .finished(.succeeded(committed, towerFailed: false))
            } catch {
                isSaving = false
                hasResolved = true
                return hasLeft ? .ignored : .finished(.failed(.serverError))
            }
        }

        func handleFailure(reason: ImportFailedReason) -> StepResult {
            guard !hasResolved, !hasLeft, !isSaving else { return .ignored }
            hasResolved = true
            if let committed = savedScoreCount {
                return .finished(.succeeded(committed, towerFailed: reason != .noPlayData))
            }
            return .finished(.failed(reason))
        }

        func leave() -> Bool {
            guard !hasResolved, !hasLeft else { return false }
            hasLeft = true
            if savedScoreCount != nil {
                hasResolved = true
                return true
            }
            return false
        }
    }
}
