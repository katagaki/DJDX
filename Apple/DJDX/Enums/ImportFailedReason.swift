import Foundation

enum ImportFailedReason {
    case noPremiumCourse
    case noPremiumPass
    case noEAmusementPass
    case noPlayData
    case serverError
    case maintenance
    case scoresAlreadyImported
}
