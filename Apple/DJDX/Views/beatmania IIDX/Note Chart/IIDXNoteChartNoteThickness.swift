import SwiftUI

enum IIDXNoteChartNoteThickness: String, CaseIterable, Identifiable {
    case thin
    case regular
    case thick

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .thin: "NoteChart.NoteThickness.Thin"
        case .regular: "NoteChart.NoteThickness.Regular"
        case .thick: "NoteChart.NoteThickness.Thick"
        }
    }

    var weight: CGFloat {
        switch self {
        case .thin: 8.0
        case .regular: 10.0
        case .thick: 13.0
        }
    }
}
