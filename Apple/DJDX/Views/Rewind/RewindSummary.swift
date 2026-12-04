import Foundation

enum RewindSeason {
    static func isInSeason(on date: Date = .now) -> Bool {
#if REWIND_ALWAYS_AVAILABLE
        return true
#else
        return Calendar.current.component(.month, from: date) == 9
#endif
    }

    static func seasonKey(on date: Date = .now) -> Int {
        Calendar.current.component(.year, from: date)
    }

    static func seasonID(for date: Date) -> Int {
        let components = Calendar.current.dateComponents([.year, .month], from: date)
        let year = components.year ?? 2026
        return (components.month ?? 1) >= 9 ? year + 1 : year
    }

    static func featuredSeasonID(on date: Date = .now) -> Int {
        seasonID(for: date) - (isInSeason(on: date) ? 1 : 0)
    }

    static func bounds(for seasonID: Int) -> (start: Date, end: Date) {
        let calendar = Calendar.current
        let start = calendar.date(from: DateComponents(year: seasonID - 1, month: 9, day: 1)) ?? .distantPast
        let end = calendar.date(from: DateComponents(year: seasonID, month: 9, day: 1)) ?? .distantFuture
        return (start, end)
    }

    static func title(for seasonID: Int) -> String {
        "\(seasonID - 1)–\(String(format: "%02d", seasonID % 100))"
    }
}

struct RewindEdition: Hashable, Identifiable, Sendable {
    let id: Int
    let title: String
}

struct RewindMonth: Identifiable, Sendable {
    let date: Date
    let clears: Int
    let scoreUpdates: Int

    var id: Date { date }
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
    let edition: RewindEdition
    let importCount: Int
    let monthSpan: [Date]
    let activeMonths: Set<Date>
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
    let playsInEdition: Int?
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
