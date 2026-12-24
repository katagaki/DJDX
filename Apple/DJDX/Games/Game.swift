import SwiftUI

enum Game: Int, Codable, CaseIterable, Identifiable {
    case iidxArcade = 0
    case iidxInfinitas = 2
    case soundVoltex = 1
    case polarisChord = 3
    case danceDanceRevolution = 4

    var id: Int { rawValue }

    var displayName: String {
        switch self {
        case .iidxArcade: "beatmania IIDX"
        case .soundVoltex: "SOUND VOLTEX"
        case .iidxInfinitas: "beatmania IIDX INFINITAS"
        case .polarisChord: "ポラリスコード"
        case .danceDanceRevolution: "DanceDanceRevolution"
        }
    }

    var shortName: String {
        switch self {
        case .iidxArcade: "IIDX"
        case .soundVoltex: "SDVX"
        case .iidxInfinitas: "INFINITAS"
        case .polarisChord: "ぽらりこ"
        case .danceDanceRevolution: "DDR"
        }
    }

    var iconResource: ImageResource? {
        switch self {
        case .iidxArcade, .iidxInfinitas: .iconIIDX
        case .soundVoltex: .iconSDVX
        case .polarisChord: .iconPolarisChord
        case .danceDanceRevolution: .iconDDR
        }
    }

    func accentColor(
        iidxVersion: IIDXVersion,
        sdvxVersion: SDVXVersion,
        polarisChordVersion: PolarisChordVersion,
        ddrVersion: DDRVersion
    ) -> Color {
        switch self {
        case .iidxArcade, .iidxInfinitas: iidxVersion.color
        case .soundVoltex: sdvxVersion.color
        case .polarisChord: polarisChordVersion.color
        case .danceDanceRevolution: ddrVersion.color
        }
    }

    func backgroundGradientColors(accentColor: Color, colorScheme: ColorScheme) -> [Color] {
        let colors = [accentColor.opacity(0.18), accentColor.opacity(0.06), .clear]
        return colorScheme == .dark ? colors.reversed() : colors
    }

    var isAvailable: Bool {
        switch self {
        case .iidxArcade, .iidxInfinitas, .soundVoltex, .polarisChord, .danceDanceRevolution: true
        }
    }

    // IIDX AC and INFINITAS share the same data structure (SP/DP, 5 difficulties, EX score).
    var isIIDXFamily: Bool {
        switch self {
        case .iidxArcade, .iidxInfinitas: true
        case .soundVoltex, .polarisChord, .danceDanceRevolution: false
        }
    }

    var supportsPlayType: Bool { isIIDXFamily }

    var iidxFilterKeyPrefix: String {
        self == .iidxInfinitas ? "ScoresView.Infinitas" : "ScoresView"
    }

    static var stored: Game {
        (UserDefaults.standard.object(forKey: "Global.SelectedGame") as? Int).flatMap(Game.init) ?? .iidxArcade
    }

    var supportsSessions: Bool {
        switch self {
        case .iidxArcade, .soundVoltex: true
        case .iidxInfinitas, .polarisChord, .danceDanceRevolution: false
        }
    }

    static var storedForSessions: Game {
        stored.supportsSessions ? stored : .iidxArcade
    }

    var supportsTower: Bool {
        switch self {
        case .iidxArcade: true
        case .soundVoltex, .iidxInfinitas, .polarisChord, .danceDanceRevolution: false
        }
    }

    // The qpro + notes radar profile section is IIDX-AC-only for now.
    var supportsProfile: Bool {
        self == .iidxArcade
    }

    var databaseFileName: String {
        switch self {
        case .iidxArcade: "PlayData.db"
        case .soundVoltex: "PlayDataSDVX.db"
        case .iidxInfinitas: "PlayDataInfinitas.db"
        case .polarisChord: "PlayDataPolarisChord.db"
        case .danceDanceRevolution: "PlayDataDDR.db"
        }
    }
}
