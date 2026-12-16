import Foundation

struct RewindAnalyzer: Sendable {

    struct Group: Sendable {
        let id: String
        let date: Date
    }

    let game: Game
    let iidxPlayType: IIDXPlayType
    let iidxVersion: IIDXVersion
    let ddrStyle: DDRPlayStyle

    // MARK: Data Access

    func importGroups() async -> [Group] {
        switch game {
        case .iidxArcade, .iidxInfinitas:
            return await IIDXReader().allImportGroups().map { Group(id: $0.id, date: $0.importDate) }
        case .soundVoltex:
            return await SDVXReader().allImportGroups().map { Group(id: $0.id, date: $0.date) }
                .sorted { $0.date < $1.date }
        case .polarisChord:
            return await PolarisChordReader().allImportGroups().map { Group(id: $0.id, date: $0.date) }
                .sorted { $0.date < $1.date }
        case .danceDanceRevolution:
            return await DDRReader().allImportGroups().map { Group(id: $0.id, date: $0.date) }
                .sorted { $0.date < $1.date }
        case .gitadora:
            return await GITADORAReader().allImportGroups().map { Group(id: $0.id, date: $0.date) }
                .sorted { $0.date < $1.date }
        }
    }

    func charts(for group: Group) async -> [String: RewindChart] {
        let charts: [RewindChart]
        switch game {
        case .iidxArcade, .iidxInfinitas:
            let records = await IIDXReader().songRecords(for: group.id, playType: iidxPlayType)
            charts = RewindChart.charts(from: records, version: iidxVersion)
        case .soundVoltex:
            charts = RewindChart.charts(from: await SDVXReader().songRecords(for: group.id))
        case .polarisChord:
            charts = RewindChart.charts(from: await PolarisChordReader().songRecords(for: group.id))
        case .danceDanceRevolution:
            charts = RewindChart.charts(from: await DDRReader().songRecords(for: group.id), style: ddrStyle)
        case .gitadora:
            charts = RewindChart.charts(from: await GITADORAReader().songRecords(for: group.id))
        }
        return Dictionary(charts.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func availableYears() async -> [Int] {
        let calendar = Calendar.current
        let years = Set(await importGroups().map { calendar.component(.year, from: $0.date) })
        return years.sorted(by: >)
    }

    // MARK: Summary

    func summary(for year: Int) async -> RewindSummary? {
        let calendar = Calendar.current
        guard let yearStart = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
              let yearEnd = calendar.date(byAdding: .year, value: 1, to: yearStart) else { return nil }
        let groups = await importGroups()
        let groupsInYear = groups.filter { $0.date >= yearStart && $0.date < yearEnd }
        guard let firstGroup = groupsInYear.first, let lastGroup = groupsInYear.last else { return nil }

        let preYearGroup = groups.last { $0.date < yearStart }
        let baselineGroup = preYearGroup ?? firstGroup
        let monthEnds: [(month: Int, group: Group)] = (1...12).compactMap { month in
            groupsInYear.last { calendar.component(.month, from: $0.date) == month }.map { (month, $0) }
        }

        let baseline = await charts(for: baselineGroup)
        var previous = baseline
        var final = baseline
        var months: [RewindMonth] = []
        var lastPlayCounts: [String: Int] = [:]
        var playsPerSong: [String: Int] = [:]
        for chart in baseline.values {
            lastPlayCounts[chart.songKey] = chart.songPlayCount
        }
        for (month, group) in monthEnds {
            let current = group.id == baselineGroup.id ? baseline : await charts(for: group)
            months.append(Self.month(month, from: previous, to: current))
            var seenSongs: Set<String> = []
            for chart in current.values where seenSongs.insert(chart.songKey).inserted {
                let last = lastPlayCounts[chart.songKey] ?? (preYearGroup == nil ? chart.songPlayCount : 0)
                let gained = chart.songPlayCount >= last ? chart.songPlayCount - last : chart.songPlayCount
                if gained > 0 {
                    playsPerSong[chart.songKey, default: 0] += gained
                }
                lastPlayCounts[chart.songKey] = chart.songPlayCount
            }
            previous = current
            final = current
        }

        var lampUpgrades: [RewindHighlight] = []
        var newClearCount = 0
        var gradeUpgrades: [RewindChart] = []
        var scoreUpdates: [RewindHighlight] = []
        for chart in final.values {
            let before = baseline[chart.key]
            if chart.isCleared, chart.lampRank > (before?.lampRank ?? 0) {
                lampUpgrades.append(RewindHighlight(chart: chart, previous: before))
                if !(before?.isCleared ?? false) {
                    newClearCount += 1
                }
            }
            if chart.gradeRank > (before?.gradeRank ?? 0) {
                gradeUpgrades.append(chart)
            }
            if chart.score > (before?.score ?? 0) {
                scoreUpdates.append(RewindHighlight(chart: chart, previous: before))
            }
        }

        let hardestClear = lampUpgrades.max { lhs, rhs in
            if lhs.chart.levelValue != rhs.chart.levelValue {
                return lhs.chart.levelValue < rhs.chart.levelValue
            }
            if lhs.chart.lampRank != rhs.chart.lampRank {
                return lhs.chart.lampRank < rhs.chart.lampRank
            }
            if lhs.chart.score != rhs.chart.score {
                return lhs.chart.score < rhs.chart.score
            }
            return lhs.chart.key > rhs.chart.key
        }
        let biggestJumps = scoreUpdates
            .filter { ($0.previous?.score ?? 0) > 0 }
            .sorted { $0.scoreDelta != $1.scoreDelta ? $0.scoreDelta > $1.scoreDelta : $0.id < $1.id }
            .prefix(5)

        let supportsPlayCounts = game.isIIDXFamily || game == .soundVoltex
        let mostPlayed: [RewindSongPlays] = supportsPlayCounts ? Self.mostPlayed(
            playsPerSong: playsPerSong, charts: final
        ) : []

        return RewindSummary(
            game: game,
            year: year,
            importCount: groupsInYear.count,
            activeMonths: Set(groupsInYear.map { calendar.component(.month, from: $0.date) }),
            firstImportDate: firstGroup.date,
            lastImportDate: lastGroup.date,
            hasBaseline: preYearGroup != nil,
            lampUpgradeCount: lampUpgrades.count,
            newClearCount: newClearCount,
            lampsByType: Self.counts(of: lampUpgrades.map(\.chart), by: \.lamp, rank: \.lampRank),
            gradeUpgradeCount: gradeUpgrades.count,
            gradesByType: Self.counts(of: gradeUpgrades, by: \.grade, rank: \.gradeRank),
            scoreUpdateCount: scoreUpdates.count,
            scoreGained: scoreUpdates.reduce(0) { $0 + $1.scoreDelta },
            hardestClear: hardestClear,
            biggestJumps: Array(biggestJumps),
            mostPlayed: mostPlayed,
            playsThisYear: supportsPlayCounts && preYearGroup != nil ? playsPerSong.values.reduce(0, +) : nil,
            months: months,
            tower: game == .iidxArcade ? await towerSummary(from: yearStart, to: yearEnd) : nil,
            sessions: game.supportsSessions ? sessionSummary(from: yearStart, to: yearEnd) : nil
        )
    }

    static func month(_ month: Int, from previous: [String: RewindChart],
                      to current: [String: RewindChart]) -> RewindMonth {
        var clears = 0
        var scoreUpdates = 0
        for chart in current.values {
            let before = previous[chart.key]
            if chart.isCleared, chart.lampRank > (before?.lampRank ?? 0) {
                clears += 1
            }
            if chart.score > (before?.score ?? 0) {
                scoreUpdates += 1
            }
        }
        return RewindMonth(month: month, clears: clears, scoreUpdates: scoreUpdates)
    }

    static func counts(of charts: [RewindChart], by key: KeyPath<RewindChart, String>,
                       rank: KeyPath<RewindChart, Int>) -> [RewindCount] {
        var counts: [String: Int] = [:]
        var ranks: [String: Int] = [:]
        for chart in charts {
            counts[chart[keyPath: key], default: 0] += 1
            ranks[chart[keyPath: key]] = chart[keyPath: rank]
        }
        return counts
            .sorted { (ranks[$0.key] ?? 0) > (ranks[$1.key] ?? 0) }
            .map { RewindCount(key: $0.key, count: $0.value) }
    }

    static func mostPlayed(playsPerSong: [String: Int], charts: [String: RewindChart]) -> [RewindSongPlays] {
        var representative: [String: RewindChart] = [:]
        for chart in charts.values where chart.score > 0 || chart.lampRank > 0 {
            if let existing = representative[chart.songKey], existing.levelValue >= chart.levelValue {
                continue
            }
            representative[chart.songKey] = chart
        }
        return playsPerSong
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .compactMap { songKey, plays in
                representative[songKey].map { RewindSongPlays(chart: $0, plays: plays) }
            }
            .prefix(5)
            .map { $0 }
    }

    // MARK: IIDX Extras

    func towerSummary(from start: Date, to end: Date) async -> RewindTowerSummary? {
        let entries = await IIDXReader().allTowerEntries().filter { $0.playDate >= start && $0.playDate < end }
        guard !entries.isEmpty else { return nil }
        let calendar = Calendar.current
        var notesPerDay: [Date: Int] = [:]
        for entry in entries {
            notesPerDay[calendar.startOfDay(for: entry.playDate), default: 0] += entry.keyCount + entry.scratchCount
        }
        let busiest = notesPerDay.max { $0.value < $1.value }
        return RewindTowerSummary(
            keys: entries.reduce(0) { $0 + $1.keyCount },
            scratches: entries.reduce(0) { $0 + $1.scratchCount },
            activeDays: notesPerDay.count,
            busiestDay: busiest?.key,
            busiestDayNotes: busiest?.value ?? 0
        )
    }

    func sessionSummary(from start: Date, to end: Date) -> RewindSessionSummary? {
        let database = IIDXPlaySessionsDatabase.shared
        let sessions = database.allSessions().filter {
            $0.game == game && $0.endDate != nil && $0.startDate >= start && $0.startDate < end
        }
        guard !sessions.isEmpty else { return nil }
        var venues: [String: Int] = [:]
        for session in sessions {
            if let venue = session.venue?.trimmingCharacters(in: .whitespacesAndNewlines), !venue.isEmpty {
                venues[venue, default: 0] += 1
            }
        }
        return RewindSessionSummary(
            sessions: sessions.count,
            totalDuration: sessions.reduce(0.0) { $0 + $1.duration },
            plays: sessions.reduce(0) { $0 + database.plays(forSession: $1.id).count },
            longestDuration: sessions.map(\.duration).max() ?? 0.0,
            topVenue: venues.max { $0.value < $1.value }?.key
        )
    }
}
