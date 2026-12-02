import SwiftUI

struct HiddenWhileKeyboardVisible: ViewModifier {
    @State private var isKeyboardVisible = false

    func body(content: Content) -> some View {
        VStack(spacing: 0.0) {
            if !isKeyboardVisible {
                content
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardVisible = false
        }
    }
}

extension View {
    func hiddenWhileKeyboardVisible() -> some View {
        modifier(HiddenWhileKeyboardVisible())
    }
}
