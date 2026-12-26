import Foundation

final class IIDXTowerEntry: @unchecked Sendable {
    var playDate: Date = Date.distantPast
    var keyCount: Int = 0
    var scratchCount: Int = 0

    init(playDate: Date, keyCount: Int, scratchCount: Int) {
        self.playDate = playDate
        self.keyCount = keyCount
        self.scratchCount = scratchCount
    }
}

extension [IIDXTowerEntry] {
    var recentChartEntries: [IIDXTowerEntry] {
        let thirtyDaysAgo = Calendar.current.date(byAdding: .day, value: -30, to: .now)!
        let recentEntries = prefix(while: { $0.playDate >= thirtyDaysAgo })
        return (recentEntries.count >= 5 ? recentEntries : prefix(5)).reversed()
    }

    var totalKeyCount: Int { reduce(0) { $0 + $1.keyCount } / 100 }

    var totalScratchCount: Int { reduce(0) { $0 + $1.scratchCount } / 100 }
}
