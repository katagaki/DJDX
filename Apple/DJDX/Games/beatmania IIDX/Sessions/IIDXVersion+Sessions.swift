import Foundation

extension IIDXVersion {
    var includesSessions: Bool {
        self == .zinrai && Game.stored.supportsSessions
    }
}
