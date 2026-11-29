import SwiftUI

struct IIDXMetallicText: View {
    let text: String
    let isFullCombo: Bool
    let style: (Double) -> any ShapeStyle
    let kerning: CGFloat
    var font: Font = .iidxMetallic(.caption)

    var body: some View {
        FullComboRainbowTimeline(isActive: isFullCombo) { phase in
            Text(verbatim: text)
                .font(font)
                .kerning(kerning)
                .foregroundStyle(style(phase))
                .strokeText(color: .black, width: 0.3)
        }
    }

    func playline(_ textStyle: Font.TextStyle, width: ScorelineFont.Width = .expanded) -> IIDXMetallicText {
        var copy = self
        copy.font = .iidxMetallic(textStyle, width: width)
        return copy
    }

    func playline(size: CGFloat) -> IIDXMetallicText {
        var copy = self
        copy.font = .iidxMetallic(size: size)
        return copy
    }

    func playlineChipFont(size: CGFloat) -> some View {
        ScaledSize(size + 1.0) { playline(size: $0) }
    }

    static func clearType(_ clearType: String, label: String? = nil) -> IIDXMetallicText {
        IIDXMetallicText(
            text: label ?? clearType,
            isFullCombo: clearType == IIDXClearType.fullComboClear.rawValue,
            style: { IIDXClearType.style(for: clearType, phase: $0) },
            kerning: -0.3
        )
    }

    static func djLevel(_ djLevel: String) -> IIDXMetallicText {
        IIDXMetallicText(
            text: djLevel,
            isFullCombo: false,
            style: { _ in IIDXDJLevel.style(for: djLevel) },
            kerning: 0.0
        )
    }
}

extension Font {
    static func iidxMetallic(_ textStyle: Font.TextStyle, width: ScorelineFont.Width = .expanded) -> Font {
        .playline(textStyle, weight: .bold, width: width)
    }

    static func iidxMetallic(size: CGFloat) -> Font {
        .playline(size: size, weight: .bold, width: .expanded)
    }
}
