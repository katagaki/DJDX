import Foundation

struct IIDXSessionSummary: Sendable {
    var playCount: Int = 0
    var reviewCount: Int = 0
    var clearTypes: [String: Int] = [:]

    init() {}

    init(plays: [IIDXCapturedPlay]) {
        for play in plays {
            add(count: 1, clearType: play.clearType, state: play.state)
        }
    }

    mutating func add(count: Int, clearType: String, state: IIDXCapturedPlayState) {
        playCount += count
        if state == .needsReview { reviewCount += count }
        clearTypes[clearType, default: 0] += count
    }
}
