import Foundation
import SQLite

extension IIDXImporter {

    func deleteImport(_ entry: IIDXImportEntry) async {
        guard let database = try? IIDXPlayDataDatabase.current.getWriteConnection() else { return }
        let col = IIDXPlayDataDatabase.self
        let id = entry.group.id
        let songRecords = col.songRecordTable.filter(col.srImportGroupID == id)
        let notesRadars = col.notesRadarTable.filter(col.nrImportGroupID == id)
        let lampEligibleImports = col.lampEligibleImportTable.filter(col.leImportGroupID == id)
        try? database.transaction {
            if let playType = entry.playType?.rawValue {
                try database.run(songRecords.filter(col.srPlayType == playType).delete())
                try database.run(notesRadars.filter(col.nrPlayType == playType).delete())
                try database.run(lampEligibleImports.filter(col.lePlayType == playType).delete())
            }
            if try database.scalar(songRecords.count) == 0 {
                try database.run(notesRadars.delete())
                try database.run(lampEligibleImports.delete())
                try database.run(col.importGroupTable.filter(col.igID == id).delete())
            }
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
