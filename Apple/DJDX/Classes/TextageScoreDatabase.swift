import Foundation
import SQLite

final class TextageScoreDatabase: Sendable {

    static let shared = TextageScoreDatabase()

    let databasePath: String

    // MARK: - TextageScore Table

    static let scoreTable = Table("TextageScore")
    static let scorePath = SQLite.Expression<String>("path")
    static let scoreLastModified = SQLite.Expression<String?>("lastModified")
    static let scoreData = SQLite.Expression<Data>("data")

    // MARK: - Initialization

    private init() {
        databasePath = SharedContainer.containerURL.appendingPathComponent("ExD_TextageScores.db").path
        createTablesIfNeeded()
    }

    // MARK: - Connection

    func getReadConnection() throws -> Connection {
        try Connection.tracked(databasePath, readonly: true)
    }

    func getWriteConnection() throws -> Connection {
        try Connection.tracked(databasePath)
    }

    // MARK: - Table Creation

    private func createTablesIfNeeded() {
        do {
            let database = try Connection.tracked(databasePath)
            try database.run(Self.scoreTable.create(ifNotExists: true) { table in
                table.column(Self.scorePath, primaryKey: true)
                table.column(Self.scoreLastModified)
                table.column(Self.scoreData)
            })
        } catch {
            debugPrint("Failed to create Textage score tables: \(error)")
        }
    }
}
