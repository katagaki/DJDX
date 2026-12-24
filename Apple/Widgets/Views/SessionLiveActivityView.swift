import ActivityKit
import SwiftUI
import WidgetKit

struct SessionLiveActivityView: View {
    @Environment(\.activityFamily) private var activityFamily
    let context: ActivityViewContext<SessionActivityAttributes>

    static let captureURL = URL(string: "djdx://session/capture")!

    var body: some View {
        if activityFamily == .small {
            watchBody
        } else {
            phoneBody
        }
    }

    private var timerStart: Date {
        context.state.runningStart ?? context.attributes.sessionStart
    }

    private var timeText: Text {
        if context.state.isPaused, let elapsed = context.state.pausedElapsed {
            return Text(verbatim: Self.formattedElapsed(elapsed))
        }
        return Text(timerStart, style: .timer)
    }

    private static func formattedElapsed(_ interval: TimeInterval) -> String {
        let total = Int(max(0, interval))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    private var watchBody: some View {
        VStack(alignment: .leading, spacing: 6.0) {
            HStack(spacing: 6.0) {
                if context.state.isPaused {
                    Image(systemName: "pause.fill")
                        .foregroundStyle(.orange)
                }
                timeText
            }
            .font(.system(size: 28.0, weight: .bold).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            VStack(alignment: .leading, spacing: 3.0) {
                if let heartRate = context.state.heartRate {
                    Label("\(heartRate)", systemImage: "heart.fill")
                }
                if let activeCalories = context.state.activeCalories {
                    Label("\(activeCalories)", systemImage: "flame.fill")
                }
                Label("\(context.state.playCount)", systemImage: "opticaldisc")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14.0)
        .padding(.vertical, 10.0)
    }

    private var phoneBody: some View {
        VStack(spacing: 0) {
            metricsBar
            HStack(spacing: 14.0) {
                GameIconImage(assetName: context.attributes.gameIconAssetName, size: 36.0)
                SessionResultLabel(
                    title: context.state.lastSongTitle ?? context.attributes.gameShortName,
                    rank: context.state.lastDJLevel,
                    clearType: context.state.lastClearType,
                    score: context.state.lastScore,
                    isSoundVoltex: context.attributes.isSoundVoltex,
                    detailLayout: .stacked,
                    titleSpacing: 7.0,
                    titleSize: 20.0
                )
                Spacer()
                CaptureButton(size: 36.0)
            }
            .padding()
        }
        .activityBackgroundTint(.clear)
    }

    private var metricsBar: some View {
        HStack(spacing: 0.0) {
            metricCell(icon: context.state.isPaused ? "pause.fill" : "stopwatch", valueWidth: 64.0) {
                timeText
            }
            Spacer(minLength: 12.0)
            HStack(spacing: 10.0) {
                if let heartRate = context.state.heartRate {
                    metricCell(icon: "heart.fill") {
                        Text(verbatim: "\(heartRate)")
                    }
                }
                if let activeCalories = context.state.activeCalories {
                    metricCell(icon: "flame.fill") {
                        Text(verbatim: "\(activeCalories)")
                    }
                }
                metricCell(icon: "opticaldisc") {
                    Text(verbatim: "\(context.state.playCount)")
                }
            }
        }
        .font(.system(size: 13.0, weight: .semibold))
        .fontDesign(.rounded)
        .foregroundStyle(.primary)
        .padding(.horizontal)
        .padding(.vertical, 8.0)
        .frame(maxWidth: .infinity)
        .background(Color("AccentColor").opacity(0.5))
    }

    private func metricCell(icon: String, valueWidth: CGFloat = 38.0,
                            @ViewBuilder value: () -> some View) -> some View {
        HStack(spacing: 5.0) {
            Image(systemName: icon)
                .frame(width: 18.0)
            value()
                .monospacedDigit()
                .frame(width: valueWidth, alignment: .leading)
        }
        .lineLimit(1)
    }
}

enum SessionResultDetailLayout {
    case inline, stacked
}

struct SessionResultLabel: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    var rank: String?
    var clearType: String?
    var score: Int?
    var isSoundVoltex: Bool = false
    var alignment: HorizontalAlignment = .leading
    var detailLayout: SessionResultDetailLayout = .inline
    var titleSpacing: CGFloat = 3.0
    var titleSize: CGFloat = 17.0
    var rankSize: CGFloat = 15.0
    var detailSize: CGFloat = 12.0

    var body: some View {
        VStack(alignment: alignment, spacing: titleSpacing) {
            Text(verbatim: title)
                .font(.system(size: titleSize, weight: isSoundVoltex ? .bold : .heavy))
                .fontWidth(isSoundVoltex ? .standard : .compressed)
                .lineLimit(1)
            if rank != nil || clearType != nil || score != nil {
                switch detailLayout {
                case .inline: inlineDetails
                case .stacked: stackedDetails
                }
            }
        }
    }

    private var inlineDetails: some View {
        HStack(spacing: 6.0) {
            if let rank {
                RankText(rank: rank, isSoundVoltex: isSoundVoltex, size: rankSize)
            }
            if let clearType {
                Text(verbatim: clearTypeAbbreviation(clearType))
                    .font(.playline(size: detailSize, weight: .bold, width: .expanded))
                    .kerning(-0.3)
                    .foregroundStyle(clearTypeStyle(clearType))
            }
            if clearType != nil, score != nil {
                Text(verbatim: "·")
                    .foregroundStyle(.secondary)
            }
            if let score {
                Text(verbatim: "\(score)")
                    .monospacedDigit()
                    .foregroundStyle(scoreStyle)
            }
        }
        .font(.system(size: detailSize, weight: .heavy))
        .fontWidth(.expanded)
        .lineLimit(1)
    }

    private var stackedDetails: some View {
        HStack(spacing: 8.0) {
            if let rank {
                RankText(rank: rank, isSoundVoltex: isSoundVoltex, size: 34.0)
            }
            VStack(alignment: .leading, spacing: 3.0) {
                if let clearType {
                    Text(verbatim: clearTypeAbbreviation(clearType))
                        .font(.playline(size: detailSize, weight: .bold, width: .expanded))
                        .kerning(-0.3)
                        .foregroundStyle(clearTypeStyle(clearType))
                }
                if let score {
                    Text(verbatim: "\(score)")
                        .monospacedDigit()
                        .foregroundStyle(scoreStyle)
                }
            }
            .font(.system(size: detailSize, weight: .heavy))
            .fontWidth(.expanded)
            .lineLimit(1)
            .layoutPriority(1.0)
        }
    }

    private var scoreStyle: LinearGradient {
        isSoundVoltex ? .sdvxScore : LinearGradient(colors: [.cyan, .blue], startPoint: .top, endPoint: .bottom)
    }

    private func clearTypeAbbreviation(_ clearType: String) -> String {
        switch clearType {
        case "FULLCOMBO CLEAR": return "F-COMBO"
        case "CLEAR": return "CLEAR"
        case "EASY CLEAR": return "E-CLEAR"
        case "ASSIST CLEAR": return "A-CLEAR"
        case "HARD CLEAR": return "H-CLEAR"
        case "EX HARD CLEAR": return "EXH-CLEAR"
        case "FAILED": return "FAILED"
        case "PLAYED": return "PLAY"
        case "COMPLETE": return "COMP"
        case "EXCESSIVE COMPLETE": return "EXC"
        case "MAXXIVE COMPLETE": return "MAXX"
        case "ULTIMATE CHAIN": return "UC"
        case "PERFECT ULTIMATE CHAIN": return "PUC"
        default: return clearType
        }
    }

    private func clearTypeStyle(_ clearType: String) -> AnyShapeStyle {
        func whiteOr(_ color: Color) -> Color { colorScheme == .dark ? .white : color }
        switch clearType {
        case "FULLCOMBO CLEAR":
            return AnyShapeStyle(LinearGradient(colors: [.cyan, whiteOr(.blue), .purple],
                                                startPoint: .top, endPoint: .bottom))
        case "FAILED":
            return AnyShapeStyle(LinearGradient(colors: [.orange, .red, .orange],
                                                startPoint: .top, endPoint: .bottom))
        case "EASY CLEAR":
            return AnyShapeStyle(LinearGradient(colors: [whiteOr(.mint), .green, whiteOr(.mint)],
                                                startPoint: .top, endPoint: .bottom))
        case "ASSIST CLEAR":
            return AnyShapeStyle(LinearGradient(colors: [whiteOr(.indigo), .purple, whiteOr(.indigo)],
                                                startPoint: .top, endPoint: .bottom))
        case "CLEAR":
            return AnyShapeStyle(LinearGradient(colors: [whiteOr(.blue), .cyan, whiteOr(.blue)],
                                                startPoint: .top, endPoint: .bottom))
        case "HARD CLEAR":
            return AnyShapeStyle(LinearGradient(colors: [whiteOr(.red), .pink, whiteOr(.red)],
                                                startPoint: .top, endPoint: .bottom))
        case "EX HARD CLEAR":
            return AnyShapeStyle(LinearGradient(colors: [whiteOr(.orange), .yellow, whiteOr(.orange)],
                                                startPoint: .top, endPoint: .bottom))
        case "PLAYED": return AnyShapeStyle(.gray)
        case "COMPLETE": return AnyShapeStyle(.green)
        case "EXCESSIVE COMPLETE": return AnyShapeStyle(.red)
        case "MAXXIVE COMPLETE": return AnyShapeStyle(.indigo)
        case "ULTIMATE CHAIN", "PERFECT ULTIMATE CHAIN": return AnyShapeStyle(.pink)
        default:
            return AnyShapeStyle(.primary)
        }
    }
}

struct RankText: View {
    @Environment(\.colorScheme) private var colorScheme

    let rank: String
    var isSoundVoltex: Bool = false
    var size: CGFloat = 20.0

    var body: some View {
        Text(verbatim: rank)
            .font(.playline(size: size, weight: .bold, width: .expanded))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(djLevelStyle)
    }

    private var djLevelStyle: LinearGradient {
        if isSoundVoltex { return .sdvxGrade }
        switch colorScheme {
        case .dark:
            return LinearGradient(colors: [.white, .cyan], startPoint: .top, endPoint: .bottom)
        default:
            return LinearGradient(colors: [.cyan, .blue], startPoint: .top, endPoint: .bottom)
        }
    }
}

struct CaptureButton: View {
    var size: CGFloat = 22.0

    var body: some View {
        Link(destination: SessionLiveActivityView.captureURL) {
            Image(systemName: "camera.fill")
                .font(.system(size: size * 0.6, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size + 18.0, height: size + 18.0)
                .background(Color("AccentColor"), in: Circle())
        }
    }
}

struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            SessionLiveActivityView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text(verbatim: context.attributes.gameShortName)
                    } icon: {
                        GameIconImage(assetName: context.attributes.gameIconAssetName, size: 16.0)
                    }
                    .font(.system(size: 12.0))
                    .padding(.leading, 4.0)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HStack(spacing: 4.0) {
                        Text(verbatim: "\(context.state.playCount)")
                            .monospacedDigit()
                            .fontWeight(.bold)
                        Text("Sessions.Plays")
                            .foregroundStyle(.secondary)
                    }
                    .font(.system(size: 12.0))
                    .lineLimit(1)
                    .padding(.trailing, 4.0)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 8.0) {
                        SessionResultLabel(
                            title: context.state.lastSongTitle ?? context.attributes.gameShortName,
                            clearType: context.state.lastClearType,
                            score: context.state.lastScore,
                            isSoundVoltex: context.attributes.isSoundVoltex,
                            titleSize: 15.0,
                            detailSize: 11.0
                        )
                        Spacer()
                        if let rank = context.state.lastDJLevel {
                            RankText(rank: rank, isSoundVoltex: context.attributes.isSoundVoltex, size: 22.0)
                                .layoutPriority(1.0)
                        }
                    }
                    .padding(.horizontal, 4.0)
                    .padding(.top, 6.0)
                }
            } compactLeading: {
                GameIconImage(assetName: context.attributes.gameIconAssetName, size: 18.0)
            } compactTrailing: {
                Text(verbatim: "\(context.state.playCount)")
                    .font(.system(size: 16.0, weight: .semibold))
                    .monospacedDigit()
            } minimal: {
                GameIconImage(assetName: context.attributes.gameIconAssetName, size: 18.0)
            }
        }
        .supplementalActivityFamilies([.small])
    }
}

struct GameIconImage: View {
    let assetName: String
    var size: CGFloat = 24.0

    var body: some View {
        Image(assetName)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(.primary)
            .frame(width: size, height: size)
    }
}
