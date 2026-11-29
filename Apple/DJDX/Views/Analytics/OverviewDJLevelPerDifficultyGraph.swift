import Charts
import SwiftUI

struct OverviewDJLevelPerDifficultyGraph: View {
    @Binding var graphData: [Int: [IIDXDJLevel: Int]]
    @Binding var difficulty: Int

    static let visibleLevels: [IIDXDJLevel] = [.djC, .djB, .djA, .djAA, .djAAA]
    static let visibleLevelStrings: [String] = visibleLevels.map { $0.rawValue }

    var filteredData: [(key: IIDXDJLevel, value: Int)] {
        let data = graphData[difficulty] ?? [:]
        return Self.visibleLevels.map { level in
            (key: level, value: data[level] ?? 0)
        }
    }

    var body: some View {
        Chart(filteredData, id: \.key) { djLevel, count in
            BarMark(
                x: .value("Shared.IIDX.DJLevel", djLevel.rawValue),
                y: .value("Shared.ClearCount", count),
                width: .inset(8.0)
            )
            .foregroundStyle(by: .value("Shared.IIDX.DJLevel", djLevel.rawValue))
        }
              .chartXAxis {
                  AxisMarks(values: Self.visibleLevelStrings) { value in
                      AxisValueLabel {
                          if let djLevel = value.as(String.self) {
                              IIDXMetallicText.djLevel(djLevel)
                                  .playline(.caption2)
                                  .fixedSize()
                          }
                      }
                  }
              }
              .chartXScale(domain: Self.visibleLevelStrings)
              .chartForegroundStyleScale(
                  domain: IIDXDJLevel.chartColorDomain,
                  range: IIDXDJLevel.chartColorRange
              )
              .chartLegend(.hidden)
    }
}
