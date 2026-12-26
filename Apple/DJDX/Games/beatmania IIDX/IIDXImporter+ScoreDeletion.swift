import Foundation
import SQLite

extension IIDXImporter {

    func deleteImportGroup(id: String) async {
        guard let database = try? IIDXPlayDataDatabase.current.getWriteConnection() else { return }
        let col = IIDXPlayDataDatabase.self
        try? database.transaction {
            try database.run(col.songRecordTable.filter(col.srImportGroupID == id).delete())
            try database.run(col.notesRadarTable.filter(col.nrImportGroupID == id).delete())
            try database.run(col.lampEligibleImportTable.filter(col.leImportGroupID == id).delete())
            try database.run(col.importGroupTable.filter(col.igID == id).delete())
        }
        await IIDXSessionCaptureProcessor.shared.invalidateSongCandidates()
    }

    func deleteAllScoreData() async {
        let col = IIDXPlayDataDatabase.self
        for playDataDatabase in [IIDXPlayDataDatabase.shared, .infinitas] {
            guard let database = try? playDataDatabase.getWriteConnection() else { continue }
            try? database.transaction {
                try database.run(col.songRecordTable.delete())
                try database.run(col.notesRadarTable.delete())
                try database.run(col.lampEligibleImportTable.delete())
                try database.run(col.importGroupTable.delete())
            }
        }
        await IIDXSessionCaptureProcessor.shared.invalidateSongCandidates()
    }
}
