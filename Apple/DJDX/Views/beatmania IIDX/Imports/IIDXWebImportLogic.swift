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
}
