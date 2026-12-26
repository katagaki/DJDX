import SwiftUI

struct IIDXDetailRow: View {
    var title: String
    var value: String
    var style: any ShapeStyle
    var isIIDXScore: Bool = false

    init(_ title: String, score: Int) {
        self.init(title, value: score, style: Color.iidxScore)
        self.isIIDXScore = true
    }

    init(_ title: String, value: String, style: any ShapeStyle) {
        self.title = title
        self.value = value
        self.style = style
    }

    init(_ title: String, value: Int, style: any ShapeStyle) {
        self.title = title
        self.value = String(value)
        self.style = style
    }

    var body: some View {
        HStack {
            Text(title)
                .font(.playline(.caption))
                .lineLimit(1)
                .foregroundStyle(.secondary)
            Spacer()
            if isIIDXScore {
                IIDXScoreText(text: value, width: .condensed)
            } else {
                Text(value)
                    .font(.scoreline(.caption))
                    .fontWidth(.standard)
                    .foregroundStyle(style)
            }
        }
    }
}
