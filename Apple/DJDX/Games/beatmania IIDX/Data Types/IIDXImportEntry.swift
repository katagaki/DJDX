import Foundation

struct IIDXImportEntry: Identifiable {
    let group: ImportGroup
    let playType: IIDXPlayType?

    var id: String { "\(group.id).\(playType?.rawValue ?? "")" }
}
