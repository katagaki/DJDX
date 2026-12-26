import SwiftUI

struct SDVXDetailRow: View {
    var title: String
    var value: String
    var style: any ShapeStyle
    var isNumeric: Bool = false

    init(_ title: String, value: String, style: any ShapeStyle) {
        self.title = title
        self.value = value
        self.style = style
    }

    init(_ title: String, value: Int, style: any ShapeStyle) {
        self.title = title
        self.value = value.formatted(.number)
        self.style = style
        self.isNumeric = true
    }

    var body: some View {
        HStack {
            Text(verbatim: title)
            Spacer()
            Text(verbatim: value)
                .font(isNumeric ? .scoreline(.caption) : .playline(.caption))
                .foregroundStyle(style)
        }
        .font(.playline(.caption))
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}

struct SDVXNoteTypeDetailRow: View {
    var title: String
    var value: String
    var style: any ShapeStyle

    init(_ title: String, value: Int, style: any ShapeStyle) {
        self.title = title
        self.value = value.formatted(.number)
        self.style = style
    }

    var body: some View {
        VStack(spacing: 4.0) {
            Text(verbatim: title)
                .font(.playline(.caption))
                .foregroundStyle(style)
            Text(verbatim: value)
                .font(.scoreline(.caption))
        }
        .frame(maxWidth: .infinity)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}
