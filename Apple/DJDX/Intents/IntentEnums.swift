import AppIntents

enum IntentGame: String, AppEnum {
    case iidx
    case infinitas
    case sdvx
    case polarisChord
    case ddr

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Intents.Game.Type"
    static let caseDisplayRepresentations: [IntentGame: DisplayRepresentation] = [
        .iidx: DisplayRepresentation(title: "beatmania IIDX", image: .init(named: "Icon.IIDX"),
                                     synonyms: ["IIDX"]),
        .infinitas: DisplayRepresentation(title: "beatmania IIDX INFINITAS", image: .init(named: "Icon.IIDX"),
                                     synonyms: ["INFINITAS"]),
        .sdvx: DisplayRepresentation(title: "SOUND VOLTEX", image: .init(named: "Icon.SDVX"),
                                     synonyms: ["SDVX"]),
        .polarisChord: DisplayRepresentation(title: "ポラリスコード", image: .init(named: "Icon.PolarisChord"),
                                     synonyms: ["Polaris Chord", "ぽらりこ"]),
        .ddr: DisplayRepresentation(title: "DanceDanceRevolution", image: .init(named: "Icon.DDR"),
                                     synonyms: ["DDR"])
    ]

    var game: Game {
        switch self {
        case .iidx: .iidxArcade
        case .infinitas: .iidxInfinitas
        case .sdvx: .soundVoltex
        case .polarisChord: .polarisChord
        case .ddr: .danceDanceRevolution
        }
    }
}

enum IntentGameView: String, AppEnum {
    case playData
    case analytics

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Intents.View.Type"
    static let caseDisplayRepresentations: [IntentGameView: DisplayRepresentation] = [
        .playData: DisplayRepresentation(title: "ViewTitle.Scores"),
        .analytics: DisplayRepresentation(title: "ViewTitle.Analytics")
    ]
}

enum IntentIIDXPlayType: String, AppEnum {
    case single
    case double

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Shared.PlayType"
    static let caseDisplayRepresentations: [IntentIIDXPlayType: DisplayRepresentation] = [
        .single: DisplayRepresentation(title: "SP"),
        .double: DisplayRepresentation(title: "DP")
    ]

    var playType: IIDXPlayType {
        self == .single ? .single : .double
    }
}

enum IntentDDRPlayStyle: String, AppEnum {
    case single
    case double

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Shared.PlayType"
    static let caseDisplayRepresentations: [IntentDDRPlayStyle: DisplayRepresentation] = [
        .single: DisplayRepresentation(title: "SINGLE"),
        .double: DisplayRepresentation(title: "DOUBLE")
    ]

    var style: DDRPlayStyle {
        self == .single ? .single : .double
    }
}

enum IntentError: Error, CustomLocalizedStringResourceConvertible {
    case noData
    case chartNotFound

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noData: "Intents.Error.NoData"
        case .chartNotFound: "Intents.Error.ChartNotFound"
        }
    }
}
