import SwiftUI

// Maps to the スコアグレード column in the SDVX CSV.
enum SDVXGrade: String, Codable {
    case s = "S"
    case aaaPlus = "AAA+"
    case aaa = "AAA"
    case aaPlus = "AA+"
    case aa = "AA"
    case aPlus = "A+"
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"
    case none = "---"
    case unknown = ""

    static let sorted: [SDVXGrade] = [
        .s, .aaaPlus, .aaa, .aaPlus, .aa, .aPlus, .a, .b, .c, .d
    ]

    static var sortedStrings: [String] {
        sorted.map { $0.rawValue }
    }

    static func color(for grade: String) -> Color {
        switch grade {
        case "S": return .primary
        case "AAA+": return .pink
        case "AAA": return .orange
        case "AA+": return .yellow
        case "AA": return .green
        case "A+": return .mint
        case "A": return .teal
        case "B": return .blue
        case "C": return .indigo
        case "D": return .red
        default: return .gray
        }
    }

    // Minimum score (out of 10,000,000) required for each grade
    static let thresholds: [(grade: SDVXGrade, score: Int)] = [
        (.c, 6_500_000), (.b, 7_500_000), (.a, 8_700_000), (.aPlus, 9_000_000),
        (.aa, 9_300_000), (.aaPlus, 9_500_000), (.aaa, 9_700_000), (.aaaPlus, 9_800_000),
        (.s, 9_900_000)
    ]

    static func grade(forScore score: Int) -> SDVXGrade {
        guard score > 0 else { return .none }
        return thresholds.last { score >= $0.score }?.grade ?? .d
    }
}
