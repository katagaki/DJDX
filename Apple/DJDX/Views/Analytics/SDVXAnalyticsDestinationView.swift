import Charts
import OrderedCollections
import SwiftUI

struct SDVXAnalyticsDestinationView: View {

    @Bindable var model: SDVXAnalyticsModel
    let path: SDVXAnalyticsPath
    var namespace: Namespace.ID

    var body: some View {
        Group {
            switch path {
            case .clearBreakdownDetail:
                ClearBreakdownDetailView(clearTypePerLevel: model.clearTypePerLevel,
                                         order: SDVXClearType.sortedStringsWithoutNoPlay,
                                         color: { SDVXClearType(rawValue: $0)?.color ?? .gray })
                    .navigationTitle("Analytics.SDVX.ClearBreakdown")
                    .navigationTransition(.zoom(sourceID: "SDVX.clearBreakdown", in: namespace))
            case .gradeBreakdownDetail:
                SDVXGradeBreakdownDetailView(gradePerDifficulty: model.gradePerDifficulty)
                    .navigationTitle("Analytics.SDVX.GradeBreakdown")
                    .navigationTransition(.zoom(sourceID: "SDVX.gradeBreakdown", in: namespace))
            case .volforceTrendDetail:
                TrendDetailView(points: model.volforceHistory, color: .purple,
                                format: SDVXAnalyticsModel.formatVolforce)
                    .navigationTitle("Analytics.SDVX.VolforceTrend")
                    .navigationTransition(.zoom(sourceID: "SDVX.volforceTrend", in: namespace))
            case .newHighScoresDetail:
                SDVXNewHighScoresDetailView(newHighScores: model.newHighScores)
                    .navigationTitle("Analytics.NewHighScores")
                    .navigationTransition(.zoom(sourceID: "SDVX.newHighScores", in: namespace))
            case .newClearsDetail(let clearType):
                SDVXNewClearsDetailView(newClears: model.newClears[clearType] ?? [])
                    .navigationTitle(Text(verbatim: clearType))
                    .navigationTransition(.zoom(sourceID: transitionID, in: namespace))
            case .newGradesDetail(let grade):
                SDVXNewGradesDetailView(newGrades: model.newGrades[grade] ?? [])
                    .navigationTitle(Text(verbatim: grade))
                    .navigationTransition(.zoom(sourceID: transitionID, in: namespace))
            }
        }
        .appBackgroundGradient()
        .navigationBarTitleDisplayMode(.inline)
    }

    private var transitionID: String {
        SDVXAnalyticsCard.allCases.first { $0.destination == path }?.transitionID ?? ""
    }
}

// MARK: - Shared label

struct SDVXLevelLabel: View {
    let difficulty: SDVXDifficulty
    let level: String

    var body: some View {
        LevelBadge(name: difficulty.rawValue, level: level, tint: difficulty.color)
    }
}

// MARK: - Last Play detail views

struct SDVXNewClearsDetailView: View {
    let newClears: [SDVXNewClearEntry]

    var body: some View {
        List {
            if newClears.isEmpty {
                Text("Analytics.NoData")
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(newClears) { entry in
                    HStack(alignment: .center, spacing: 8.0) {
                        VStack(alignment: .leading, spacing: 2.0) {
                            Text(entry.songTitle)
                                .bold()
                                .fontWidth(.condensed)
                            HStack(spacing: 4.0) {
                                Text(verbatim: SDVXClearType(rawValue: entry.previousClearType)?.abbreviation
                                     ?? entry.previousClearType)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .strikethrough()
                                Image(systemName: "arrow.right")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(verbatim: SDVXClearType(rawValue: entry.clearType)?.abbreviation
                                     ?? entry.clearType)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(SDVXClearType(rawValue: entry.clearType)?.color ?? .primary)
                            }
                        }
                        Spacer(minLength: 0.0)
                        SDVXLevelLabel(difficulty: entry.difficulty, level: entry.level)
                    }
                    .padding(.vertical, 2.0)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

struct SDVXNewGradesDetailView: View {
    let newGrades: [SDVXNewGradeEntry]

    var body: some View {
        List {
            if newGrades.isEmpty {
                Text("Analytics.NoData")
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(newGrades) { entry in
                    HStack(alignment: .center, spacing: 8.0) {
                        VStack(alignment: .leading, spacing: 2.0) {
                            Text(entry.songTitle)
                                .bold()
                                .fontWidth(.condensed)
                            HStack(spacing: 4.0) {
                                Text(verbatim: entry.previousGrade)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fontWidth(.expanded)
                                    .strikethrough()
                                Image(systemName: "arrow.right")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(verbatim: entry.grade)
                                    .font(.caption.weight(.semibold))
                                    .fontWidth(.expanded)
                                    .foregroundStyle(LinearGradient(colors: [.yellow, .orange],
                                                                    startPoint: .top, endPoint: .bottom))
                            }
                            .fontWeight(.black)
                        }
                        Spacer(minLength: 0.0)
                        SDVXLevelLabel(difficulty: entry.difficulty, level: entry.level)
                    }
                    .padding(.vertical, 2.0)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

struct SDVXNewHighScoresDetailView: View {
    let newHighScores: [SDVXNewHighScoreEntry]

    var body: some View {
        List {
            if newHighScores.isEmpty {
                Text("Analytics.NoData")
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(newHighScores) { entry in
                    HStack(alignment: .center, spacing: 8.0) {
                        VStack(alignment: .leading, spacing: 2.0) {
                            Text(entry.songTitle)
                                .bold()
                                .fontWidth(.condensed)
                            HStack(spacing: 4.0) {
                                Text("\(entry.previousScore)")
                                    .font(.scoreline(.caption, weight: .medium))
                                    .fontWidth(.standard)
                                    .foregroundStyle(.secondary)
                                    .strikethrough()
                                Image(systemName: "arrow.right")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text("\(entry.newScore)")
                                    .font(.scoreline(.caption, weight: .bold))
                                    .fontWidth(.standard)
                                    .foregroundStyle(.orange)
                                Text("Analytics.NewHighScore.\(entry.newScore - entry.previousScore)")
                                    .font(.scoreline(.caption2, weight: .bold))
                                    .fontWidth(.standard)
                                    .foregroundStyle(.orange.opacity(0.8))
                            }
                            if entry.newGrade != entry.previousGrade {
                                HStack(spacing: 4.0) {
                                    Text(verbatim: entry.previousGrade)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fontWidth(.expanded)
                                        .strikethrough()
                                    Image(systemName: "arrow.right")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Text(verbatim: entry.newGrade)
                                        .font(.caption.weight(.semibold))
                                        .fontWidth(.expanded)
                                        .foregroundStyle(LinearGradient(colors: [.yellow, .orange],
                                                                        startPoint: .top, endPoint: .bottom))
                                }
                                .fontWeight(.black)
                            }
                        }
                        Spacer(minLength: 0.0)
                        SDVXLevelLabel(difficulty: entry.difficulty, level: entry.level)
                    }
                    .padding(.vertical, 2.0)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

// MARK: - Overview expansion detail views

struct SDVXGradeBreakdownDetailView: View {
    let gradePerDifficulty: [SDVXDifficulty: OrderedDictionary<String, Int>]

    var populatedDifficulties: [SDVXDifficulty] {
        SDVXDifficulty.sorted.filter { difficulty in
            (gradePerDifficulty[difficulty]?.values.contains(where: { $0 > 0 })) ?? false
        }
    }

    var body: some View {
        List {
            if populatedDifficulties.isEmpty {
                Text("Analytics.NoData")
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(populatedDifficulties, id: \.self) { difficulty in
                    Section {
                        Chart(gradeElements(for: difficulty), id: \.key) { element in
                            BarMark(
                                x: .value("Shared.SDVX.Grade", element.key),
                                y: .value("Shared.ClearCount", element.value)
                            )
                            .foregroundStyle(SDVXGrade.color(for: element.key))
                        }
                        .frame(height: 140.0)
                        .listRowBackground(Color.clear)
                    } header: {
                        Text(verbatim: difficulty.abbreviation)
                            .foregroundStyle(difficulty.color)
                            .sectionListHeader()
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    func gradeElements(for difficulty: SDVXDifficulty) -> [(key: String, value: Int)] {
        let counts = gradePerDifficulty[difficulty] ?? [:]
        return SDVXGrade.sortedStrings.map { grade in
            (grade, counts[grade] ?? 0)
        }
    }
}
