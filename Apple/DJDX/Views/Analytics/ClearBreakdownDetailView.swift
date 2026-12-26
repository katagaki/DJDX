import OrderedCollections
import SwiftUI

struct ClearBreakdownDetailView: View {
    let clearTypePerLevel: [Int: OrderedDictionary<String, Int>]
    let order: [String]
    let color: (String) -> Color

    var populatedLevels: [Int] {
        clearTypePerLevel.filter { _, counts in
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
                Section {
                    ForEach(populatedLevels, id: \.self) { level in
                        ClearTypeLevelRow(
                            counts: clearTypePerLevel[level] ?? [:], level: level, order: order, fill: color
                        )
                        .listRowBackground(Color.clear)
                    }
                } header: {
                    Text("Shared.Level")
                        .sectionListHeader()
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

struct ClearTypeLevelRow<Fill: View>: View {
    let counts: OrderedDictionary<String, Int>
    let level: Int
    let order: [String]
    @ViewBuilder let fill: (String) -> Fill

    var total: Int { counts.values.reduce(0, +) }

    var segments: [(type: String, count: Int)] {
        order.compactMap { type in
            let count = counts[type] ?? 0
            return count > 0 ? (type, count) : nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6.0) {
            HStack {
                LevelNumberBadge(level: String(level))
                Spacer()
                Text("Shared.SongCount.\(total)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            GeometryReader { geometry in
                HStack(spacing: 0.0) {
                    ForEach(segments, id: \.type) { segment in
                        fill(segment.type)
                            .frame(width: geometry.size.width * CGFloat(segment.count) / CGFloat(max(total, 1)))
                    }
                }
            }
            .frame(height: 16.0)
        }
        .padding(.vertical, 4.0)
    }
}
