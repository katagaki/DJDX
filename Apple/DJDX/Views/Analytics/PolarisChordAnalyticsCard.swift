import SwiftUI

enum PolarisChordAnalyticsCard: String, Codable, Hashable, CaseIterable, SectionedAnalyticsCard {
    case clearBreakdown
    case gradeBreakdown
    case newHighScores
    case newGradeSSSPlus
    case newGradeSSS
    case newGradeSS
    case newGradeS
    case newClearSuccess
    case newClearFullCombo
    case newClearAllPerfect

    static var defaultOrder: [PolarisChordAnalyticsCard] { allCases }

    static var defaultVisible: Set<PolarisChordAnalyticsCard> { Set(allCases) }

    var section: AnalyticsSection {
        switch self {
        case .clearBreakdown, .gradeBreakdown: return .overview
        default: return .lastPlay
        }
    }

    var clearType: String? {
        switch self {
        case .newClearSuccess: return PolarisChordClearType.success.rawValue
        case .newClearFullCombo: return PolarisChordClearType.fullCombo.rawValue
        case .newClearAllPerfect: return PolarisChordClearType.allPerfect.rawValue
        default: return nil
        }
    }

    var grade: String? {
        switch self {
        case .newGradeSSSPlus: return PolarisChordGrade.sssPlus.rawValue
        case .newGradeSSS: return PolarisChordGrade.sss.rawValue
        case .newGradeSS: return PolarisChordGrade.ss.rawValue
        case .newGradeS: return PolarisChordGrade.s.rawValue
        default: return nil
        }
    }

    var destination: PolarisChordAnalyticsPath? {
        switch self {
        case .clearBreakdown: return .clearBreakdownDetail
        case .gradeBreakdown: return .gradeBreakdownDetail
        case .newHighScores: return .newHighScoresDetail
        default:
            if let clearType { return .newClearsDetail(clearType: clearType) }
            if let grade { return .newGradesDetail(grade: grade) }
            return nil
        }
    }

    var transitionID: String { "PolarisChord.\(rawValue)" }

    var iconColor: Color {
        if self == .newHighScores { return .primary }
        if let clearType { return PolarisChordClearType(rawValue: clearType)?.color ?? .gray }
        return .orange
    }

    var titleText: Text {
        switch self {
        case .newHighScores: return Text("Analytics.NewHighScores")
        default:
            if let clearType {
                return Text(verbatim: PolarisChordClearType(rawValue: clearType)?.abbreviation ?? clearType)
            }
            if let grade { return Text(verbatim: grade) }
            return Text(verbatim: "")
        }
    }
}
