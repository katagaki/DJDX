import SwiftUI

struct RewindLampLabel: View {
    let game: Game
    let lamp: String
    var size: CGFloat = 15.0

    var body: some View {
        switch game {
        case .iidxArcade, .iidxInfinitas:
            IIDXMetallicText.clearType(lamp, label: IIDXClearType.abbreviation(for: lamp))
                .playline(size: size)
        case .soundVoltex:
            let clearType = SDVXClearType(rawValue: lamp) ?? .unknown
            Text(verbatim: clearType.abbreviation)
                .font(.playline(size: size))
                .foregroundStyle(clearType.color)
        case .danceDanceRevolution:
            Text(verbatim: lamp.uppercased())
                .font(.playline(size: size))
                .foregroundStyle(DDRSongRecord.clearColor(for: lamp))
        case .polarisChord:
            let clearType = PolarisChordClearType(rawValue: lamp) ?? .unknown
            Text(verbatim: clearType.abbreviation)
                .font(.playline(size: size))
                .foregroundStyle(clearType.color)
        case .popn:
            let medal = PopnMedal(rawValue: lamp) ?? .noPlay
            Text(verbatim: medal.abbreviation)
                .font(.playline(size: size))
                .foregroundStyle(medal.clearType.color)
        }
    }

    static func railStyle(game: Game, lamp: String) -> AnyShapeStyle {
        switch game {
        case .iidxArcade, .iidxInfinitas:
            if lamp == IIDXClearType.fullComboClear.rawValue {
                return ShareCardEntry.iidxLampStyle(for: lamp)
            }
            return AnyShapeStyle(IIDXClearType.color(for: lamp))
        case .soundVoltex:
            return AnyShapeStyle((SDVXClearType(rawValue: lamp) ?? .unknown).color)
        case .danceDanceRevolution:
            return AnyShapeStyle(DDRSongRecord.clearColor(for: lamp))
        case .polarisChord:
            return AnyShapeStyle((PolarisChordClearType(rawValue: lamp) ?? .unknown).color)
        case .popn:
            return AnyShapeStyle((PopnMedal(rawValue: lamp) ?? .noPlay).clearType.color)
        }
    }
}

struct RewindGradeLabel: View {
    let game: Game
    let grade: String
    var size: CGFloat = 15.0

    var body: some View {
        switch game {
        case .iidxArcade, .iidxInfinitas:
            IIDXMetallicText.djLevel(grade)
                .playline(size: size)
        case .soundVoltex:
            Text(verbatim: grade)
                .font(.system(size: size, weight: .black))
                .fontWidth(.expanded)
                .sdvxGradeText()
        case .danceDanceRevolution:
            Text(verbatim: DDRSongRecord.rankDisplay(forStem: grade))
                .font(.system(size: size, weight: .black))
                .fontWidth(.expanded)
                .foregroundStyle(DDRSongRecord.rankColor(forStem: grade))
        case .polarisChord:
            let gradeEnum = PolarisChordGrade(rawValue: grade) ?? PolarisChordGrade.unknown
            Text(verbatim: grade)
                .font(.system(size: size, weight: .black))
                .fontWidth(.expanded)
                .foregroundStyle(AnyShapeStyle(gradeEnum.style(colorScheme: .dark)))
        case .popn:
            let rank = PopnRank(rawValue: grade) ?? .none
            Text(verbatim: grade)
                .font(.system(size: size, weight: .black))
                .fontWidth(.expanded)
                .foregroundStyle(AnyShapeStyle(rank.style(colorScheme: .dark)))
        }
    }
}

struct RewindCountTile<Label: View>: View {
    let count: Int
    let railStyle: AnyShapeStyle
    @ViewBuilder var label: Label

    var body: some View {
        HStack(spacing: 10.0) {
            Rectangle()
                .fill(railStyle)
                .frame(width: 4.0)
            label
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 4.0)
            Text(count, format: .number)
                .font(.scoreline(size: 20.0))
                .foregroundStyle(.white)
        }
        .padding(.trailing, 12.0)
        .frame(height: 44.0)
        .background(.black.opacity(0.35))
        .clipShape(.rect)
    }
}

struct RewindCountUp: View {
    let value: Int
    var size: CGFloat = 72.0

    @State private var displayedValue: Int = 0

    var body: some View {
        Text(displayedValue, format: .number)
            .font(.scoreline(size: size))
            .contentTransition(.numericText(value: Double(displayedValue)))
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .onAppear {
                withAnimation(.smooth(duration: 1.2).delay(0.15)) {
                    displayedValue = value
                }
            }
    }
}
