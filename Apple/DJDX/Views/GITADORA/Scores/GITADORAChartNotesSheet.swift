import SwiftUI

struct GITADORAChartNotesSheet: View {

    var record: GITADORASongRecord

    var body: some View {
        NavigationStack {
            List {
                Section {
                    GITADORAScoreRow(record: record)
                        .listRowInsets(EdgeInsets())
                }
                ChartNotesSection(game: .gitadora, title: record.title,
                                  chart: record.chartNoteTarget.chart)
            }
            .sheetList()
            .scrollDismissesKeyboard(.interactively)
            .sheetChrome("Scores.Notes")
        }
    }
}
