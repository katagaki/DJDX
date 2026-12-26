import OrderedCollections
import SwiftUI

struct ClearTypeOverviewListView: View {

    @Binding var graphData: [Int: OrderedDictionary<String, Int>]

    @AppStorage(wrappedValue: [], "Analytics.ClearType.Overall.CardLevels") var cardLevels: Set<String>

    var populatedDifficulties: [Int] {
        graphData.filter { _, counts in
            counts.values.contains(where: { $0 > 0 })
        }.keys.sorted()
    }

    var body: some View {
        List {
            Section {
                OverviewClearTypeOverallGraph(
                    graphData: $graphData
                )
                .chartLegend(.hidden)
                .frame(height: 280.0)
                .padding(.vertical, 8.0)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                ClearTypeLegend()
                    .listRowInsets(EdgeInsets(top: 0.0, leading: 16.0, bottom: 8.0, trailing: 16.0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            Section {
                ForEach(populatedDifficulties, id: \.self) { difficulty in
                    ClearTypeLevelRow(
                        counts: graphData[difficulty] ?? [:],
                        level: difficulty,
                        order: IIDXClearType.sortedStringsWithoutNoPlay
                    ) { clearType in
                        if clearType == IIDXClearType.fullComboClear.rawValue {
                            FullComboRainbowFill()
                        } else {
                            IIDXClearType.color(for: clearType)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
            } header: {
                Text("Shared.Level")
                    .sectionListHeader()
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                AnalyticsCardItemsMenu(
                    items: (1...12).reversed().map(String.init),
                    automaticItems: populatedDifficulties.suffix(3).map(String.init),
                    selection: $cardLevels
                ) { "LEVEL \($0)" }
            }
        }
    }
}
