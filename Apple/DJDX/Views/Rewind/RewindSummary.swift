import Foundation

enum RewindSeason {
    static func featuredYear(on date: Date = .now) -> Int {
        let components = Calendar.current.dateComponents([.year, .month], from: date)
        let year = components.year ?? 2026
        return components.month == 1 ? year - 1 : year
    }

    static func isInSeason(on date: Date = .now) -> Bool {
#if REWIND_ALWAYS_AVAILABLE
        return true
#else
        let month = Calendar.current.component(.month, from: date)
        return month == 12 || month == 1
#endif
    }
}

struct RewindMonth: Identifiable, Sendable {
    let month: Int
    let clears: Int
    let scoreUpdates: Int

    var id: Int { month }
    var activity: Int { clears + scoreUpdates }
}

struct RewindHighlight: Identifiable, @unchecked Sendable {
    let chart: RewindChart
    let previous: RewindChart?

    var id: String { chart.key }
    var scoreDelta: Int { chart.score - (previous?.score ?? 0) }
}

struct RewindCount: Identifiable, Sendable {
    let key: String
    let count: Int

    var id: String { key }
}

struct RewindSongPlays: Identifiable, @unchecked Sendable {
    let chart: RewindChart
    let plays: Int

    var id: String { chart.songKey }
}

struct RewindTowerSummary: Sendable {
    let keys: Int
    let scratches: Int
    let activeDays: Int
    let busiestDay: Date?
    let busiestDayNotes: Int
}

struct RewindSessionSummary: Sendable {
    let sessions: Int
    let totalDuration: TimeInterval
    let plays: Int
    let longestDuration: TimeInterval
    let topVenue: String?
}

struct RewindSummary: @unchecked Sendable {
    let game: Game
    let year: Int
    let importCount: Int
    let activeMonths: Set<Int>
    let firstImportDate: Date
    let lastImportDate: Date
    let hasBaseline: Bool
    let lampUpgradeCount: Int
    let newClearCount: Int
    let lampsByType: [RewindCount]
    let gradeUpgradeCount: Int
    let gradesByType: [RewindCount]
    let scoreUpdateCount: Int
    let scoreGained: Int
    let hardestClear: RewindHighlight?
    let biggestJumps: [RewindHighlight]
    let mostPlayed: [RewindSongPlays]
    let playsThisYear: Int?
    let months: [RewindMonth]
    let tower: RewindTowerSummary?
    let sessions: RewindSessionSummary?

    var bestMonth: RewindMonth? {
        months.filter { $0.activity > 0 }.max { $0.activity < $1.activity }
    }

    var hasProgress: Bool {
        lampUpgradeCount > 0 || scoreUpdateCount > 0 || gradeUpgradeCount > 0
    }
}
