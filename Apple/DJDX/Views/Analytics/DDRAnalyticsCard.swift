import SwiftUI

enum DDRAnalyticsPath: Hashable {
    case clearBreakdownDetail
    case rankBreakdownDetail
    case flareSkillTrendDetail
}

enum DDRAnalyticsCard: String, Codable, Hashable, CaseIterable, SectionedAnalyticsCard {
    case clearBreakdown
    case rankBreakdown
    case flareSkillTrend

    static var defaultOrder: [DDRAnalyticsCard] { allCases }

    static var defaultVisible: Set<DDRAnalyticsCard> { Set(allCases) }

    var section: AnalyticsSection { .overview }

    var destination: DDRAnalyticsPath? {
        switch self {
        case .clearBreakdown: return .clearBreakdownDetail
        case .rankBreakdown: return .rankBreakdownDetail
        case .flareSkillTrend: return .flareSkillTrendDetail
        }
    }

    var transitionID: String { "DDR.\(rawValue)" }
}
