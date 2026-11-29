import SwiftUI

struct ScaledSize<Content: View>: View {
    @ScaledMetric private var scaledSize: CGFloat
    private let minimumSize: CGFloat
    private let content: (CGFloat) -> Content

    init(_ size: CGFloat, relativeTo textStyle: Font.TextStyle = .footnote,
         @ViewBuilder content: @escaping (CGFloat) -> Content) {
        minimumSize = size
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: textStyle)
        self.content = content
    }

    var body: some View {
        content(max(scaledSize, minimumSize))
    }
}

extension View {
    func scaledFont(size: CGFloat, relativeTo textStyle: Font.TextStyle = .footnote,
                    _ font: @escaping (CGFloat) -> Font) -> some View {
        ScaledSize(size, relativeTo: textStyle) { self.font(font($0)) }
    }
}
