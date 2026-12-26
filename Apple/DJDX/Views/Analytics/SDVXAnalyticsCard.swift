import SwiftUI

enum SDVXAnalyticsCard: String, Codable, Hashable, CaseIterable, SectionedAnalyticsCard {
    case clearBreakdown
    case gradeBreakdown
    case volforceTrend
    case newHighScores
    case newClearComplete
    case newClearExcessive
    case newClearMaxxive
    case newClearUltimateChain
    case newClearPerfectUC
    case newGradeS
    case newGradeAAAPlus
    case newGradeAAA
    case newGradeAAPlus
    case newGradeAA
    case newGradeAPlus
    case newGradeA

    static var defaultOrder: [SDVXAnalyticsCard] { allCases }

    static var defaultVisible: Set<SDVXAnalyticsCard> {
        [
            .clearBreakdown, .gradeBreakdown, .volforceTrend,
            .newHighScores,
            .newClearComplete, .newClearExcessive, .newClearMaxxive,
            .newClearUltimateChain, .newClearPerfectUC,
            .newGradeS, .newGradeAAAPlus, .newGradeAAA
        ]
    }

    var section: AnalyticsSection {
        switch self {
        case .clearBreakdown, .gradeBreakdown, .volforceTrend: return .overview
        default: return .lastPlay
        }
    }

    var clearType: String? {
        switch self {
        case .newClearComplete: return SDVXClearType.complete.rawValue
        case .newClearExcessive: return SDVXClearType.excessive.rawValue
        case .newClearMaxxive: return SDVXClearType.maxxive.rawValue
        case .newClearUltimateChain: return SDVXClearType.ultimateChain.rawValue
        case .newClearPerfectUC: return SDVXClearType.perfectUltimateChain.rawValue
        default: return nil
        }
    }

    var grade: String? {
        switch self {
        case .newGradeS: return SDVXGrade.s.rawValue
        case .newGradeAAAPlus: return SDVXGrade.aaaPlus.rawValue
        case .newGradeAAA: return SDVXGrade.aaa.rawValue
        case .newGradeAAPlus: return SDVXGrade.aaPlus.rawValue
        case .newGradeAA: return SDVXGrade.aa.rawValue
        case .newGradeAPlus: return SDVXGrade.aPlus.rawValue
        case .newGradeA: return SDVXGrade.a.rawValue
        default: return nil
        }
    }

    var destination: SDVXAnalyticsPath? {
        switch self {
        case .clearBreakdown: return .clearBreakdownDetail
        case .gradeBreakdown: return .gradeBreakdownDetail
        case .volforceTrend: return .volforceTrendDetail
        case .newHighScores: return .newHighScoresDetail
        default:
            if let clearType { return .newClearsDetail(clearType: clearType) }
            if let grade { return .newGradesDetail(grade: grade) }
            return nil
        }
    }

    var transitionID: String { "SDVX.\(rawValue)" }

    var iconColor: Color {
        if self == .newHighScores { return .primary }
        if let clearType { return SDVXClearType(rawValue: clearType)?.color ?? .gray }
        return .orange
    }

    var titleText: Text {
        switch self {
        case .newHighScores: return Text("Analytics.NewHighScores")
        default:
            if let clearType {
                return Text(verbatim: SDVXClearType(rawValue: clearType)?.abbreviation ?? clearType)
            }
            if let grade { return Text(verbatim: grade) }
            return Text(verbatim: "")
        }
    }
}
