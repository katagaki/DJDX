import Foundation
import SQLite

actor SDVXInImporter {

    typealias DB = SDVXInDatabase

    func replaceAllCharts(_ charts: [SDVXInChart]) async {
        guard let database = try? DB.shared.getWriteConnection() else { return }
        try? database.transaction {
            _ = try? database.run(DB.chartTable.delete())
            for chart in charts {
                _ = try? database.run(DB.chartTable.insert(
                    or: .replace,
                    DB.chartCode <- chart.code,
                    DB.chartSlot <- chart.slot,
                    DB.chartTitle <- chart.title,
                    DB.chartTitleCompact <- chart.title.compact,
                    DB.chartLevel <- chart.level
                ))
            }
        }
        await SDVXSessionCaptureProcessor.shared.invalidateSongCandidates()
    }

    func deleteAllCharts() async {
        guard let database = try? DB.shared.getWriteConnection() else { return }
        _ = try? database.run(DB.chartTable.delete())
        await SDVXSessionCaptureProcessor.shared.invalidateSongCandidates()
    }
}
