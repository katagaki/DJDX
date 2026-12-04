import Charts
import SwiftUI

enum RewindPage: Hashable {
    case intro
    case imports
    case tower
    case sessions
    case plays
    case lamps
    case hardestClear
    case jumps
    case grades
    case months
    case finale

    static func pages(for summary: RewindSummary) -> [RewindPage] {
        var pages: [RewindPage] = [.intro, .imports]
        if summary.tower != nil { pages.append(.tower) }
        if summary.sessions != nil { pages.append(.sessions) }
        if !summary.mostPlayed.isEmpty { pages.append(.plays) }
        if summary.lampUpgradeCount > 0 { pages.append(.lamps) }
        if summary.hardestClear != nil { pages.append(.hardestClear) }
        if summary.scoreUpdateCount > 0 { pages.append(.jumps) }
        if summary.gradeUpgradeCount > 0 { pages.append(.grades) }
        if summary.bestMonth != nil, summary.months.count >= 2 { pages.append(.months) }
        pages.append(.finale)
        return pages
    }

    var tint: Color? {
        switch self {
        case .intro, .finale: nil
        case .imports: .blue
        case .tower: .cyan
        case .sessions: .green
        case .plays: .pink
        case .lamps: .yellow
        case .hardestClear: .red
        case .jumps: .orange
        case .grades: .purple
        case .months: .indigo
        }
    }
}

struct RewindPageLayout<Content: View>: View {
    let header: LocalizedStringKey
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16.0) {
            Text(header)
                .font(.playline(size: 15.0))
                .textCase(.uppercase)
                .foregroundStyle(.white.opacity(0.75))
            content
        }
        .frame(maxWidth: 520.0, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.horizontal, 24.0)
    }
}

struct RewindHeroNumber: View {
    let value: Int
    let unit: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 2.0) {
            RewindCountUp(value: value)
            Text(unit)
                .font(.playline(size: 20.0))
        }
    }
}

struct RewindStatLine: View {
    let label: LocalizedStringKey
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.playline(size: 15.0, weight: .regular))
                .foregroundStyle(.white.opacity(0.75))
            Spacer(minLength: 8.0)
            Text(verbatim: value)
                .font(value.first?.isNumber == true ? .scoreline(size: 18.0) : .playline(size: 16.0))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.vertical, 10.0)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(.white.opacity(0.15))
                .frame(height: 0.5)
        }
    }
}

struct RewindRows: View {
    let entries: [ShareCardEntry]

    var body: some View {
        VStack(spacing: 0.0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                if index > 0 {
                    Rectangle()
                        .fill(.white.opacity(0.12))
                        .frame(height: 0.5)
                        .padding(.leading, 18.0)
                }
                ShareCardRow(entry: entry)
            }
        }
        .background(.black.opacity(0.4))
        .clipShape(.rect(cornerRadius: 14.0))
    }
}

struct RewindPageView: View {
    let page: RewindPage
    let summary: RewindSummary
    let profileName: String?

    var game: Game { summary.game }

    var body: some View {
        switch page {
        case .intro: intro
        case .imports: imports
        case .tower: tower
        case .sessions: sessions
        case .plays: plays
        case .lamps: lamps
        case .hardestClear: hardestClear
        case .jumps: jumps
        case .grades: grades
        case .months: months
        case .finale: EmptyView()
        }
    }

    var intro: some View {
        VStack(spacing: 18.0) {
            if let iconResource = game.iconResource {
                Image(iconResource)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 88.0, height: 88.0)
                    .clipShape(.rect(cornerRadius: 20.0))
                    .shadow(color: .black.opacity(0.35), radius: 16.0, y: 8.0)
            }
            VStack(spacing: 0.0) {
                Text(verbatim: "REWIND")
                    .font(.playline(size: 44.0, weight: .heavy, width: .expanded))
                    .lineLimit(1)
                Text(verbatim: summary.edition.title)
                    .font(.playline(size: 48.0, weight: .heavy, width: .expanded))
                    .lineLimit(2)
            }
            .minimumScaleFactor(0.5)
            VStack(spacing: 4.0) {
                Text(verbatim: game.displayName)
                    .font(.playline(size: 17.0))
                if let profileName, !profileName.isEmpty {
                    Text(verbatim: profileName)
                        .font(.playline(size: 15.0, weight: .regular))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
            Text("Rewind.Intro.Subtitle")
                .font(.playline(size: 15.0, weight: .regular))
                .foregroundStyle(.white.opacity(0.75))
                .padding(.top, 12.0)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24.0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var imports: some View {
        RewindPageLayout(header: "Rewind.Imports.Header") {
            RewindHeroNumber(value: summary.importCount, unit: "Rewind.Imports.Unit")
            Text("Rewind.Imports.Months.\(summary.activeMonths.count).\(summary.monthSpan.count)")
                .font(.playline(size: 17.0, weight: .regular))
            RewindMonthGrid(months: summary.monthSpan, activeMonths: summary.activeMonths)
                .padding(.vertical, 8.0)
            VStack(spacing: 0.0) {
                RewindStatLine(label: "Rewind.Imports.First",
                               value: summary.firstImportDate.formatted(date: .abbreviated, time: .omitted))
                RewindStatLine(label: "Rewind.Imports.Last",
                               value: summary.lastImportDate.formatted(date: .abbreviated, time: .omitted))
            }
        }
    }

    @ViewBuilder var tower: some View {
        if let tower = summary.tower {
            RewindPageLayout(header: "Rewind.Tower.Header") {
                RewindHeroNumber(value: tower.keys + tower.scratches, unit: "Rewind.Tower.Unit")
                VStack(spacing: 0.0) {
                    RewindStatLine(label: "Shared.IIDX.Keys", value: tower.keys.formatted())
                    RewindStatLine(label: "Shared.IIDX.Scratch", value: tower.scratches.formatted())
                    RewindStatLine(label: "Rewind.Tower.ActiveDays", value: tower.activeDays.formatted())
                    if let busiestDay = tower.busiestDay {
                        RewindStatLine(label: "Rewind.Tower.BusiestDay",
                                       value: busiestDay.formatted(.dateTime.month().day()))
                    }
                }
            }
        }
    }

    @ViewBuilder var sessions: some View {
        if let sessions = summary.sessions {
            RewindPageLayout(header: "Rewind.Sessions.Header") {
                RewindHeroNumber(value: sessions.sessions, unit: "Rewind.Sessions.Unit")
                VStack(spacing: 0.0) {
                    RewindStatLine(label: "Rewind.Sessions.Time", value: Self.duration(sessions.totalDuration))
                    RewindStatLine(label: "Rewind.Sessions.Longest", value: Self.duration(sessions.longestDuration))
                    RewindStatLine(label: "Rewind.Sessions.Plays", value: sessions.plays.formatted())
                    if let venue = sessions.topVenue {
                        RewindStatLine(label: "Rewind.Sessions.Venue", value: venue)
                    }
                }
            }
        }
    }

    var plays: some View {
        RewindPageLayout(header: "Rewind.Plays.Header") {
            if let playsInEdition = summary.playsInEdition, playsInEdition > 0 {
                RewindHeroNumber(value: playsInEdition, unit: "Rewind.Plays.Unit")
            }
            Text("Rewind.Plays.Caption")
                .font(.playline(size: 17.0, weight: .regular))
            RewindRows(entries: summary.mostPlayed.map { item in
                var entry = item.chart.entry()
                entry.metrics = [ShareCardMetric("×\(item.plays)", style: Color.white, typeface: .score)]
                return entry
            })
        }
    }

    var lamps: some View {
        RewindPageLayout(header: "Rewind.Lamps.Header") {
            RewindHeroNumber(value: summary.lampUpgradeCount, unit: "Rewind.Lamps.Unit")
            if summary.newClearCount > 0 {
                Text("Rewind.Lamps.NewClears.\(summary.newClearCount)")
                    .font(.playline(size: 17.0, weight: .regular))
            }
            VStack(spacing: 4.0) {
                ForEach(summary.lampsByType) { lamp in
                    RewindCountTile(count: lamp.count,
                                    railStyle: RewindLampLabel.railStyle(game: game, lamp: lamp.key)) {
                        RewindLampLabel(game: game, lamp: lamp.key, size: 17.0)
                    }
                }
            }
        }
    }

    @ViewBuilder var hardestClear: some View {
        if let highlight = summary.hardestClear {
            RewindPageLayout(header: "Rewind.Hardest.Header") {
                Text("Rewind.Hardest.Caption")
                    .font(.playline(size: 22.0))
                RewindRows(entries: [highlight.chart.entry()])
                    .padding(.vertical, 12.0)
                HStack(spacing: 12.0) {
                    if let previous = highlight.previous, previous.lampRank > 0 {
                        RewindLampLabel(game: game, lamp: previous.lamp, size: 20.0)
                    } else {
                        Text(verbatim: "NO PLAY")
                            .font(.playline(size: 20.0))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    Image(systemName: "arrow.right")
                        .font(.system(size: 18.0, weight: .bold))
                        .foregroundStyle(.white.opacity(0.75))
                    RewindLampLabel(game: game, lamp: highlight.chart.lamp, size: 26.0)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            }
        }
    }

    var jumps: some View {
        RewindPageLayout(header: "Rewind.Jumps.Header") {
            if game.isIIDXFamily {
                VStack(alignment: .leading, spacing: 2.0) {
                    IIDXScoreText(text: "+" + summary.scoreGained.formatted(), size: 60.0)
                        .visualEffect { content, proxy in
                            let availableWidth = proxy.bounds(of: .named("RewindHeroFit"))?.width ?? proxy.size.width
                            let scale = proxy.size.width > availableWidth ? availableWidth / proxy.size.width : 1.0
                            return content.scaleEffect(scale, anchor: .leading)
                        }
                        .frame(minWidth: 0.0, maxWidth: .infinity, alignment: .leading)
                        .coordinateSpace(.named("RewindHeroFit"))
                    Text("Rewind.Jumps.Unit.EX")
                        .font(.playline(size: 20.0))
                }
            } else {
                RewindHeroNumber(value: summary.scoreUpdateCount, unit: "Rewind.Jumps.Unit")
            }
            if !summary.biggestJumps.isEmpty {
                RewindRows(entries: summary.biggestJumps.map { $0.chart.entry(scoreDelta: $0.scoreDelta) })
            }
        }
    }

    var grades: some View {
        RewindPageLayout(header: "Rewind.Grades.Header") {
            RewindHeroNumber(value: summary.gradeUpgradeCount, unit: "Rewind.Grades.Unit")
            VStack(spacing: 4.0) {
                ForEach(summary.gradesByType.prefix(6)) { grade in
                    RewindCountTile(count: grade.count, railStyle: AnyShapeStyle(Color.white.opacity(0.6))) {
                        RewindGradeLabel(game: game, grade: grade.key, size: 17.0)
                    }
                }
            }
        }
    }

    var months: some View {
        RewindPageLayout(header: "Rewind.Months.Header") {
            if let bestMonth = summary.bestMonth {
                Text("Rewind.Months.Best.\(Self.monthName(bestMonth.date))")
                    .font(.playline(size: 26.0))
            }
            Chart(summary.months) { month in
                BarMark(
                    x: .value(Self.monthAxisLabel, Self.monthKey(month.date)),
                    y: .value(Self.activityAxisLabel, month.activity)
                )
                .foregroundStyle(month.date == summary.bestMonth?.date ? Color.white : Color.white.opacity(0.4))
                .clipShape(.rect(cornerRadius: 3.0))
            }
            .chartXScale(domain: summary.monthSpan.map { Self.monthKey($0) })
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let key = value.as(String.self), let date = Self.date(fromMonthKey: key) {
                            Text(verbatim: Self.shortMonthName(date))
                        }
                    }
                    .foregroundStyle(.white.opacity(0.75))
                }
            }
            .frame(height: 220.0)
        }
    }

    static let monthAxisLabel: String = "Month"
    static let activityAxisLabel: String = "Activity"

    static func duration(_ interval: TimeInterval) -> String {
        Duration.seconds(interval).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    static func monthName(_ date: Date) -> String {
        let month = Calendar.current.component(.month, from: date)
        let symbols = Calendar.current.standaloneMonthSymbols
        return symbols.indices.contains(month - 1) ? symbols[month - 1] : ""
    }

    static func shortMonthName(_ date: Date) -> String {
        let month = Calendar.current.component(.month, from: date)
        let symbols = Calendar.current.veryShortStandaloneMonthSymbols
        let short = Calendar.current.shortStandaloneMonthSymbols
        guard short.indices.contains(month - 1) else { return "" }
        return Set(symbols).count == symbols.count ? symbols[month - 1] : short[month - 1]
    }

    static func monthKey(_ date: Date) -> String {
        String(Int(date.timeIntervalSince1970))
    }

    static func date(fromMonthKey key: String) -> Date? {
        Double(key).map { Date(timeIntervalSince1970: $0) }
    }
}

struct RewindMonthGrid: View {
    let months: [Date]
    let activeMonths: Set<Date>

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6.0), count: 6), spacing: 6.0) {
            ForEach(months, id: \.self) { month in
                let isActive = activeMonths.contains(month)
                Text(verbatim: RewindPageView.shortMonthName(month))
                    .font(.playline(size: 13.0))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36.0)
                    .foregroundStyle(isActive ? Color.black : Color.white.opacity(0.5))
                    .background(isActive ? Color.white : Color.white.opacity(0.12))
                    .clipShape(.rect(cornerRadius: 6.0))
            }
        }
    }
}
