import Foundation

struct RewindAnalyzer: Sendable {

    struct Group: Sendable {
        let id: String
        let date: Date
        let edition: Int
    }

    let game: Game
    let iidxPlayType: IIDXPlayType
    let ddrStyle: DDRPlayStyle

    // MARK: Data Access

    func importGroups() async -> [Group] {
        switch game {
        case .iidxArcade:
            return await IIDXReader().allImportGroups().map {
                Group(id: $0.id, date: $0.importDate, edition: ($0.iidxVersion ?? .epolis).rawValue)
            }
        case .iidxInfinitas:
            return await IIDXReader().allImportGroups().map {
                Group(id: $0.id, date: $0.importDate, edition: RewindSeason.seasonID(for: $0.importDate))
            }
        case .soundVoltex:
            return await SDVXReader().allImportGroups().compactMap { group in
                group.version.map { Group(id: group.id, date: group.date, edition: $0.rawValue) }
            }
            .sorted { $0.date < $1.date }
        case .polarisChord:
            return await PolarisChordReader().allImportGroups().compactMap { group in
                group.version.map { Group(id: group.id, date: group.date, edition: $0.rawValue) }
            }
            .sorted { $0.date < $1.date }
        case .danceDanceRevolution:
            return await DDRReader().allImportGroups().compactMap { group in
                group.version.map { Group(id: group.id, date: group.date, edition: $0.rawValue) }
            }
            .sorted { $0.date < $1.date }
        }
    }

    func charts(for group: Group) async -> [String: RewindChart] {
        let charts: [RewindChart]
        switch game {
        case .iidxArcade, .iidxInfinitas:
            let records = await IIDXReader().songRecords(for: group.id, playType: iidxPlayType)
            let version = game == .iidxArcade ? IIDXVersion(rawValue: group.edition) ?? .epolis : .epolis
            charts = RewindChart.charts(from: records, version: version)
        case .soundVoltex:
            charts = RewindChart.charts(from: await SDVXReader().songRecords(for: group.id))
        case .polarisChord:
            charts = RewindChart.charts(from: await PolarisChordReader().songRecords(for: group.id))
        case .danceDanceRevolution:
            charts = RewindChart.charts(from: await DDRReader().songRecords(for: group.id), style: ddrStyle)
        }
        return Dictionary(charts.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: Editions

    func editions() async -> [RewindEdition] {
        Set(await importGroups().map(\.edition))
            .sorted(by: >)
            .map { RewindEdition(id: $0, title: title(for: $0)) }
    }

    func featuredEdition(in editions: [RewindEdition]) -> RewindEdition? {
        if game == .iidxInfinitas {
            return editions.first { $0.id == RewindSeason.featuredSeasonID() }
        }
        return editions.first
    }

    func title(for edition: Int) -> String {
        switch game {
        case .iidxArcade: IIDXVersion(rawValue: edition)?.marketingName ?? String(edition)
        case .iidxInfinitas: RewindSeason.title(for: edition)
        case .soundVoltex: SDVXVersion(rawValue: edition)?.marketingName ?? String(edition)
        case .polarisChord: PolarisChordVersion(rawValue: edition)?.marketingName ?? String(edition)
        case .danceDanceRevolution: DDRVersion(rawValue: edition)?.marketingName ?? String(edition)
        }
    }

    // MARK: Summary

    func summary(for edition: RewindEdition) async -> RewindSummary? {
        let calendar = Calendar.current
        let groups = await importGroups()
        let editionGroups = groups.filter { $0.edition == edition.id }
        guard let firstGroup = editionGroups.first, let lastGroup = editionGroups.last else { return nil }

        let previousGroup = groups.last { $0.edition < edition.id }
        let baselineGroup = previousGroup ?? firstGroup
        let windowStart: Date
        let windowEnd: Date
        let spanStart: Date
        let spanEnd: Date
        if game == .iidxInfinitas {
            (windowStart, windowEnd) = RewindSeason.bounds(for: edition.id)
            spanStart = windowStart
            spanEnd = windowEnd.addingTimeInterval(-1.0)
        } else {
            windowStart = previousGroup?.date ?? .distantPast
            windowEnd = groups.contains { $0.edition > edition.id } ? lastGroup.date : .distantFuture
            spanStart = firstGroup.date
            spanEnd = lastGroup.date
        }
        let monthSpan = Self.months(from: spanStart, to: spanEnd)
        let monthEnds: [(month: Date, group: Group)] = monthSpan.compactMap { month in
            editionGroups.last { calendar.isDate($0.date, equalTo: month, toGranularity: .month) }.map { (month, $0) }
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
                let last = lastPlayCounts[chart.songKey] ?? (previousGroup == nil ? chart.songPlayCount : 0)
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
            edition: edition,
            importCount: editionGroups.count,
            monthSpan: monthSpan,
            activeMonths: Set(editionGroups.compactMap { calendar.dateInterval(of: .month, for: $0.date)?.start }),
            firstImportDate: firstGroup.date,
            lastImportDate: lastGroup.date,
            hasBaseline: previousGroup != nil,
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
            playsInEdition: supportsPlayCounts && previousGroup != nil ? playsPerSong.values.reduce(0, +) : nil,
            months: months,
            tower: game == .iidxArcade ? await towerSummary(from: windowStart, to: windowEnd) : nil,
            sessions: game.supportsSessions ? sessionSummary(from: windowStart, to: windowEnd) : nil
        )
    }

    static func months(from start: Date, to end: Date) -> [Date] {
        let calendar = Calendar.current
        guard var month = calendar.dateInterval(of: .month, for: start)?.start else { return [] }
        var months: [Date] = []
        while month <= end {
            months.append(month)
            guard let next = calendar.date(byAdding: .month, value: 1, to: month) else { break }
            month = next
        }
        return months
    }

    static func month(_ month: Date, from previous: [String: RewindChart],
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
        return RewindMonth(date: month, clears: clears, scoreUpdates: scoreUpdates)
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
