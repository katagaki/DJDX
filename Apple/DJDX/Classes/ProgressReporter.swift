import Foundation
import SwiftUI
import UIKit

@Observable
@MainActor
final class ProgressReporter {
    var isShowing: Bool = false
    var title: String = ""
    var message: String = ""
    var percentage: Int = 0
    var isIndeterminate: Bool = false
    var onCancel: (() -> Void)?

    func show(
        title: String,
        message: String,
        isIndeterminate: Bool = false,
        onCancel: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.isIndeterminate = isIndeterminate
        self.onCancel = onCancel
        percentage = 0
        UIApplication.shared.isIdleTimerDisabled = true
        withAnimation {
            isShowing = true
        }
    }

    func hide() {
        onCancel = nil
        UIApplication.shared.isIdleTimerDisabled = false
        withAnimation {
            isShowing = false
        }
    }

    func updateProgress(_ percentage: Int) {
        self.percentage = percentage
    }

    func updateTitle(_ title: LocalizedStringResource) {
        self.title = String(localized: title)
    }

    func updateMessage(_ message: LocalizedStringResource) {
        self.message = String(localized: message)
    }

    func updateCancelAction(_ onCancel: (() -> Void)?) {
        self.onCancel = onCancel
    }
}
