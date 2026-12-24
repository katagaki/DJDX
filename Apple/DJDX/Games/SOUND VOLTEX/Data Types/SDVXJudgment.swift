import SwiftUI

enum SDVXJudgment: String, CaseIterable {
    case sCritical = "S-CRITICAL"
    case critical = "CRITICAL"
    case near = "NEAR"
    case error = "ERROR"

    var color: Color {
        switch self {
        case .sCritical: return .orange
        case .critical: return .yellow
        case .near: return .pink
        case .error: return .gray
        }
    }
}
