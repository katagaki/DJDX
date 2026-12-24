import SwiftUI

struct IIDXNoteChartArrangementPicker: UIViewRepresentable {

    @Binding var arrangement: IIDXNoteChartArrangement

    private static let options = IIDXNoteChartArrangement.allCases

    func makeCoordinator() -> Coordinator {
        Coordinator(arrangement: $arrangement)
    }

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = UISegmentedControl(items: Self.options.map { String(localized: $0.label) })
        control.apportionsSegmentWidthsByContent = true
        control.accessibilityLabel = String(localized: "NoteChart.Arrangement")
        control.addTarget(context.coordinator, action: #selector(Coordinator.valueChanged(_:)), for: .valueChanged)
        return control
    }

    func updateUIView(_ control: UISegmentedControl, context: Context) {
        context.coordinator.arrangement = $arrangement
        let index = Self.options.firstIndex(of: arrangement) ?? UISegmentedControl.noSegment
        if control.selectedSegmentIndex != index { control.selectedSegmentIndex = index }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISegmentedControl, context: Context) -> CGSize? {
        let size = uiView.intrinsicContentSize
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    @MainActor
    final class Coordinator: NSObject {
        var arrangement: Binding<IIDXNoteChartArrangement>

        init(arrangement: Binding<IIDXNoteChartArrangement>) {
            self.arrangement = arrangement
        }

        @objc func valueChanged(_ control: UISegmentedControl) {
            guard options.indices.contains(control.selectedSegmentIndex) else { return }
            arrangement.wrappedValue = options[control.selectedSegmentIndex]
        }
    }
}
