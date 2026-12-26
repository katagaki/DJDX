import Foundation

enum DDRPlayStyle: String, Codable, CaseIterable {
    case single = "SINGLE"
    case double = "DOUBLE"

    var abbreviation: String {
        switch self {
        case .single: "SP"
        case .double: "DP"
        }
    }
}
