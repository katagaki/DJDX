import Charts
import OrderedCollections
import SwiftUI

struct DDRAnalyticsDestinationView: View {

    @Bindable var model: DDRAnalyticsModel
    let path: DDRAnalyticsPath
    var namespace: Namespace.ID

    var body: some View {
        Group {
            switch path {
            case .clearBreakdownDetail:
                ClearBreakdownDetailView(clearTypePerLevel: model.clearTypePerLevel,
                                         order: DDRSongRecord.clearBreakdownOrder,
                                         color: { DDRSongRecord.clearColor(for: $0) })
                    .navigationTitle("Analytics.DDR.ClearBreakdown")
                    .navigationTransition(.zoom(sourceID: "DDR.clearBreakdown", in: namespace))
            case .rankBreakdownDetail:
                DDRRankBreakdownDetailView(rankPerLevel: model.rankPerLevel)
                    .navigationTitle("Analytics.DDR.RankBreakdown")
                    .navigationTransition(.zoom(sourceID: "DDR.rankBreakdown", in: namespace))
            case .flareSkillTrendDetail:
                TrendDetailView(points: model.flareSkillHistory, color: .orange,
                                format: DDRAnalyticsModel.formatFlareSkill)
                    .navigationTitle("Analytics.DDR.FlareSkillTrend")
                    .navigationTransition(.zoom(sourceID: "DDR.flareSkillTrend", in: namespace))
            }
        }
        .appBackgroundGradient()
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct DDRRankBreakdownDetailView: View {
    let rankPerLevel: [Int: OrderedDictionary<String, Int>]

    var populatedLevels: [Int] {
        rankPerLevel.filter { _, counts in
            counts.values.contains(where: { $0 > 0 })
        }.keys.sorted()
    }

    var body: some View {
        List {
            if populatedLevels.isEmpty {
                Text("Analytics.NoData")
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(populatedLevels, id: \.self) { level in
                    Section {
                        Chart(rankElements(for: level), id: \.key) { element in
                            BarMark(
                                x: .value("Rank", DDRSongRecord.rankDisplay(forStem: element.key)),
                                y: .value("Shared.ClearCount", element.value)
                            )
                            .foregroundStyle(DDRSongRecord.rankColor(forStem: element.key))
                        }
                        .frame(height: 140.0)
                        .listRowBackground(Color.clear)
                    } header: {
                        LevelNumberBadge(level: String(level))
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    func rankElements(for level: Int) -> [(key: String, value: Int)] {
        let counts = rankPerLevel[level] ?? [:]
        return DDRSongRecord.rankOrder.compactMap { rank in
            let count = counts[rank] ?? 0
            return count > 0 ? (rank, count) : nil
        }
    }
}

struct DDRFlareSkillSuggestionRow: View {
    let suggestion: DDRFlareSkillSuggestion

    var body: some View {
        var row = DDRScoreRow(record: suggestion.record) {
            AnalyticsSuggestionTarget {
                Text(verbatim: "FLARE \(DDRFlareSkill.rankLabel(suggestion.targetFlareRank))")
                    .foregroundStyle(.secondary)
                    .font(.playline(.caption, weight: .regular))
                AnalyticsSuggestionGain(text: "+\(suggestion.flareSkillGain)")
            }
        }
        row.verticalPadding = 5.0
        return row
    }
}
