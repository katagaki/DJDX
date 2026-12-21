import Foundation

enum IIDXScoreScope: String {
    case all, imported, sessions

    static func current(version: IIDXVersion) -> Self {
        guard Game.stored.supportsSessions, version == .zinrai else { return .imported }
        return Self(rawValue: UserDefaults.standard.string(forKey: "ScoresView.Source") ?? "") ?? .all
    }
}
