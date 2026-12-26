import Foundation

enum IIDXWebImportLogic {

    enum ExtractionAction: Equatable, Sendable {
        case loadTower(scoreCSV: String)
        case complete(scoreCSV: String, towerCSV: String?)
        case fail(ImportFailedReason)
    }

    enum ImportOutcome: Equatable, Sendable {
        case succeeded(Int)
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
                return .fail(.serverError)
            }
            if value.hasPrefix("ERR:") {
                let reason = failureReason(forSentinel: String(value.dropFirst(4)))
                if let scoreCSV = pendingScoreCSV, reason == .noPlayData {
                    return .complete(scoreCSV: scoreCSV, towerCSV: nil)
                }
                return .fail(reason)
            }
            if let scoreCSV = pendingScoreCSV {
                return .complete(scoreCSV: scoreCSV, towerCSV: value)
            }
            return .complete(scoreCSV: value, towerCSV: nil)
        }
        guard let value, !value.isEmpty else {
            return .fail(.serverError)
        }
        if value.hasPrefix("ERR:") {
            return .fail(failureReason(forSentinel: String(value.dropFirst(4))))
        }
        guard supportsTower else {
            return .complete(scoreCSV: value, towerCSV: nil)
        }
        return .loadTower(scoreCSV: value)
    }

    static func executeImport(
        isolation: isolated (any Actor)? = #isolation,
        csvString: String,
        towerData: String?,
        importMain: (String) async throws -> Int,
        importTower: (String) async throws -> Int
    ) async -> ImportOutcome {
        do {
            if let towerData {
                _ = try await importTower(towerData)
            }
            let committed = try await importMain(csvString)
            guard committed > 0 else {
                return .failed(.noPlayData)
            }
            return .succeeded(committed)
        } catch {
            return .failed(.serverError)
        }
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
