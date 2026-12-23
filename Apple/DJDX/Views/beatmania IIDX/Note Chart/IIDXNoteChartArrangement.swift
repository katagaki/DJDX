import SwiftUI

enum IIDXNoteChartArrangement: String, CaseIterable, Identifiable {
    case regular
    case mirror
    case random

    var id: Self { self }

    var label: LocalizedStringKey {
        switch self {
        case .regular: "NoteChart.Arrangement.Regular"
        case .mirror: "NoteChart.Arrangement.Mirror"
        case .random: "NoteChart.Arrangement.Random"
        }
    }

    func laneMap() -> [Int] {
        [0, 8].flatMap { offset in
            let keys = Array(1...7)
            let arranged: [Int] = switch self {
            case .regular: keys
            case .mirror: keys.reversed()
            case .random: keys.shuffled()
            }
            return ([0] + arranged).map { $0 + offset }
        }
    }
}
