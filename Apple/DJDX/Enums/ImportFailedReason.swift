import Foundation

enum ImportFailedReason {
    case noPremiumCourse
    case noPremiumPass
    case noEAmusementPass
    case noPlayData
    case serverError
    case maintenance
    case scoresAlreadyImported

    var message: String {
        switch self {
        case .noPremiumCourse: NSLocalizedString("Alert.Import.Error.Subtitle.NoPremiumCourse", comment: "")
        case .noPremiumPass: NSLocalizedString("Alert.Import.Error.Subtitle.NoPremiumPass", comment: "")
        case .noEAmusementPass: NSLocalizedString("Alert.Import.Error.Subtitle.NoEAmusementPass", comment: "")
        case .noPlayData: NSLocalizedString("Alert.Import.Error.Subtitle.NoPlayData", comment: "")
        case .serverError: NSLocalizedString("Alert.Import.Error.Subtitle.ServerError", comment: "")
        case .maintenance: NSLocalizedString("Alert.Import.Error.Subtitle.Maintenance", comment: "")
        case .scoresAlreadyImported: NSLocalizedString("Alert.Import.Error.Subtitle.ScoresAlreadyImported", comment: "")
        }
    }
}
