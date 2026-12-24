import SwiftUI

struct SDVXScoreText: ViewModifier {
    var outlineWidth: CGFloat

    func body(content: Content) -> some View {
        content
            .fontWidth(.standard)
            .fontWeight(.semibold)
            .monospacedDigit()
            .foregroundStyle(LinearGradient.sdvxScore)
            .strokeText(color: .sdvxScoreOutline, width: outlineWidth)
    }
}

extension View {
    func sdvxScoreText(outlineWidth: CGFloat = 0.3) -> some View {
        modifier(SDVXScoreText(outlineWidth: outlineWidth))
    }

    func sdvxGradeText(outlineWidth: CGFloat = 0.3) -> some View {
        foregroundStyle(LinearGradient.sdvxGrade)
            .strokeText(color: .sdvxGradeOutline, width: outlineWidth)
    }
}
