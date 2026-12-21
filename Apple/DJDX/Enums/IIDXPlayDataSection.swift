import Foundation

enum IIDXPlayDataSection: Hashable, Identifiable {
    case overview
    case lastPlay
    case perLevel
    case goals
    case sessions
    case suggestion(AnalyticsSuggestionCardID)

    static let orderKey = "Analytics.SectionOrder"
    static let defaultOrder: [IIDXPlayDataSection] = [.overview, .lastPlay, .perLevel, .goals, .sessions]
        + AnalyticsSuggestionCardID.iidxCards.map { .suggestion($0) }

    var id: String {
        switch self {
        case .overview: "overview"
        case .lastPlay: "lastPlay"
        case .perLevel: "perLevel"
        case .goals: "goals"
        case .sessions: "sessions"
        case .suggestion(let cardID): cardID.rawValue
        }
    }

    static func order(from stored: String) -> [IIDXPlayDataSection] {
        let saved = stored.split(separator: ",").compactMap { id in defaultOrder.first { $0.id == id } }
        return saved + defaultOrder.filter { !saved.contains($0) }
    }

    static func stored(_ order: [IIDXPlayDataSection]) -> String {
        order.map(\.id).joined(separator: ",")
    }
}
