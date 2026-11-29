import SwiftUI

struct SheetChrome: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    let title: LocalizedStringKey

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
    }
}

extension View {
    func sheetChrome(_ title: LocalizedStringKey) -> some View {
        modifier(SheetChrome(title: title))
    }

    func sheetList() -> some View {
        listStyle(.insetGrouped)
    }
}
