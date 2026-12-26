import Charts
import OrderedCollections
import SwiftUI

struct PolarisChordAnalyticsDestinationView: View {

    @Bindable var model: PolarisChordAnalyticsModel
    let path: PolarisChordAnalyticsPath
    var namespace: Namespace.ID

    var body: some View {
        Group {
            switch path {
            case .clearBreakdownDetail:
                ClearBreakdownDetailView(clearTypePerLevel: model.clearTypePerLevel,
                                         order: PolarisChordClearType.sortedStringsWithoutNoPlay,
                                         color: { PolarisChordClearType(rawValue: $0)?.color ?? .gray })
                    .navigationTitle("Analytics.PolarisChord.ClearBreakdown")
                    .navigationTransition(.zoom(sourceID: "PolarisChord.clearBreakdown", in: namespace))
            case .gradeBreakdownDetail:
                PolarisChordGradeBreakdownDetailView(gradePerDifficulty: model.gradePerDifficulty)
                    .navigationTitle("Analytics.PolarisChord.GradeBreakdown")
                    .navigationTransition(.zoom(sourceID: "PolarisChord.gradeBreakdown", in: namespace))
            case .newHighScoresDetail:
                PolarisChordNewHighScoresDetailView(newHighScores: model.newHighScores)
                    .navigationTitle("Analytics.NewHighScores")
                    .navigationTransition(.zoom(sourceID: "PolarisChord.newHighScores", in: namespace))
            case .newClearsDetail(let clearType):
                PolarisChordNewClearsDetailView(newClears: model.newClears[clearType] ?? [])
                    .navigationTitle(Text(verbatim: clearType))
                    .navigationTransition(.zoom(sourceID: transitionID, in: namespace))
            case .newGradesDetail(let grade):
                PolarisChordNewGradesDetailView(newGrades: model.newGrades[grade] ?? [])
                    .navigationTitle(Text(verbatim: grade))
                    .navigationTransition(.zoom(sourceID: transitionID, in: namespace))
            }
        }
        .appBackgroundGradient()
        .navigationBarTitleDisplayMode(.inline)
    }

    private var transitionID: String {
        PolarisChordAnalyticsCard.allCases.first { $0.destination == path }?.transitionID ?? ""
    }
}

// MARK: - Shared label

struct PolarisChordLevelLabel: View {
    let difficulty: PolarisChordDifficulty
    let level: String

    var body: some View {
        LevelBadge(name: difficulty.rawValue, level: level, tint: difficulty.color)
    }
}

private struct PolarisChordGradeText: View {
    @Environment(\.colorScheme) private var colorScheme
    let grade: String
    var strikethrough: Bool = false

    var body: some View {
        let gradeEnum = PolarisChordGrade(rawValue: grade) ?? .unknown
        Group {
            if strikethrough {
                Text(verbatim: grade)
                    .strikethrough()
                    .foregroundStyle(.secondary)
            } else {
                Text(verbatim: grade)
                    .foregroundStyle(AnyShapeStyle(gradeEnum.style(colorScheme: colorScheme)))
            }
        }
        .font(.caption.weight(.semibold))
        .fontWidth(.expanded)
    }
}

// MARK: - Overview expansion detail views

struct PolarisChordGradeBreakdownDetailView: View {
    @Environment(\.colorScheme) private var colorScheme

    let gradePerDifficulty: [PolarisChordDifficulty: OrderedDictionary<String, Int>]

    var populatedDifficulties: [PolarisChordDifficulty] {
        PolarisChordDifficulty.sorted.filter { difficulty in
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
                                x: .value("Shared.PolarisChord.Grade", element.key),
                                y: .value("Shared.ClearCount", element.value)
                            )
                            .foregroundStyle(gradeStyle(element.key))
                        }
                        .frame(height: 140.0)
                        .listRowBackground(Color.clear)
                    } header: {
                        Text(verbatim: difficulty.rawValue)
                            .foregroundStyle(difficulty.color)
                            .sectionListHeader()
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    func gradeElements(for difficulty: PolarisChordDifficulty) -> [(key: String, value: Int)] {
        let counts = gradePerDifficulty[difficulty] ?? [:]
        return PolarisChordGrade.sortedStrings.map { grade in
            (grade, counts[grade] ?? 0)
        }
    }

    func gradeStyle(_ rawValue: String) -> AnyShapeStyle {
        let grade = PolarisChordGrade(rawValue: rawValue) ?? .unknown
        return AnyShapeStyle(grade.style(colorScheme: colorScheme))
    }
}

// MARK: - Last Play detail views

struct PolarisChordNewClearsDetailView: View {
    let newClears: [PolarisChordNewClearEntry]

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
                                Text(verbatim: PolarisChordClearType(rawValue: entry.previousClearType)?.abbreviation
                                     ?? entry.previousClearType)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .strikethrough()
                                Image(systemName: "arrow.right")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                let clear = PolarisChordClearType(rawValue: entry.clearType)
                                Text(verbatim: clear?.abbreviation ?? entry.clearType)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(clear?.color ?? .primary)
                            }
                        }
                        Spacer(minLength: 0.0)
                        PolarisChordLevelLabel(difficulty: entry.difficulty, level: entry.level)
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

struct PolarisChordNewGradesDetailView: View {
    let newGrades: [PolarisChordNewGradeEntry]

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
                                PolarisChordGradeText(grade: entry.previousGrade, strikethrough: true)
                                Image(systemName: "arrow.right")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                PolarisChordGradeText(grade: entry.grade)
                            }
                            .fontWeight(.black)
                        }
                        Spacer(minLength: 0.0)
                        PolarisChordLevelLabel(difficulty: entry.difficulty, level: entry.level)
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

struct PolarisChordNewHighScoresDetailView: View {
    let newHighScores: [PolarisChordNewHighScoreEntry]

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
                                    .font(.scoreline(.caption, weight: .bold))
                                    .fontWidth(.standard)
                                    .foregroundStyle(.secondary)
                                    .strikethrough()
                                Image(systemName: "arrow.right")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text("\(entry.newScore)")
                                    .font(.scoreline(.caption, weight: .bold))
                                    .fontWidth(.standard)
                                    .foregroundStyle(.primary)
                            }
                            if entry.newGrade != entry.previousGrade {
                                HStack(spacing: 4.0) {
                                    PolarisChordGradeText(grade: entry.previousGrade, strikethrough: true)
                                    Image(systemName: "arrow.right")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    PolarisChordGradeText(grade: entry.newGrade)
                                }
                                .fontWeight(.black)
                            }
                        }
                        Spacer(minLength: 0.0)
                        PolarisChordLevelLabel(difficulty: entry.difficulty, level: entry.level)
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
