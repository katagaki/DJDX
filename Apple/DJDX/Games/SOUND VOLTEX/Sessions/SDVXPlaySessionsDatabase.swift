import Foundation
import SQLite

final class SDVXPlaySessionsDatabase: Sendable {

    static let shared = SDVXPlaySessionsDatabase()

    let databasePath: String

    // MARK: - SDVXCapturedPlay Table

    static let playTable = Table("SDVXCapturedPlay")
    static let pID = SQLite.Expression<String>("id")
    static let pSessionID = SQLite.Expression<String>("sessionID")
    static let pCaptureDate = SQLite.Expression<Double>("captureDate")
    static let pSource = SQLite.Expression<String>("source")
    static let pRawImageFilename = SQLite.Expression<String>("rawImageFilename")
    static let pState = SQLite.Expression<String>("state")
    static let pSongTitle = SQLite.Expression<String?>("songTitle")
    static let pIsSongMatched = SQLite.Expression<Bool>("isSongMatched")
    static let pDifficulty = SQLite.Expression<String>("difficulty")
    static let pLevel = SQLite.Expression<String>("level")
    static let pScore = SQLite.Expression<Int>("score")
    static let pEXScore = SQLite.Expression<Int>("exScore")
    static let pSCritical = SQLite.Expression<Int>("sCritical")
    static let pCritical = SQLite.Expression<Int>("critical")
    static let pNear = SQLite.Expression<Int>("near")
    static let pError = SQLite.Expression<Int>("error")
    static let pMaxChain = SQLite.Expression<Int>("maxChain")
    static let pClearType = SQLite.Expression<String>("clearType")
    static let pOCRConfidence = SQLite.Expression<Double>("ocrConfidence")
    static let pParseError = SQLite.Expression<String?>("parseError")
    static let pProcessedAt = SQLite.Expression<Double?>("processedAt")
    static let pMinHeartRate = SQLite.Expression<Int?>("minHeartRate")
    static let pMaxHeartRate = SQLite.Expression<Int?>("maxHeartRate")

    // MARK: - Initialization

    init(fileName: String = "PlaySessionsSDVX.db") {
        databasePath = SharedContainer.containerURL.appendingPathComponent(fileName).path
        createTablesIfNeeded()
    }

    func getReadConnection() throws -> Connection {
        let connection = try Connection.tracked(databasePath, readonly: true)
        connection.busyTimeout = 5.0
        return connection
    }

    func getWriteConnection() throws -> Connection {
        let connection = try Connection.tracked(databasePath)
        connection.busyTimeout = 5.0
        return connection
    }

    private func createTablesIfNeeded() {
        do {
            let database = try Connection.tracked(databasePath)
            try database.run(Self.playTable.create(ifNotExists: true) { table in
                table.column(Self.pID, primaryKey: true)
                table.column(Self.pSessionID)
                table.column(Self.pCaptureDate)
                table.column(Self.pSource, defaultValue: IIDXCapturedPlaySource.camera.rawValue)
                table.column(Self.pRawImageFilename, defaultValue: "")
                table.column(Self.pState, defaultValue: IIDXCapturedPlayState.pending.rawValue)
                table.column(Self.pSongTitle)
                table.column(Self.pIsSongMatched, defaultValue: false)
                table.column(Self.pDifficulty, defaultValue: "")
                table.column(Self.pLevel, defaultValue: "")
                table.column(Self.pScore, defaultValue: 0)
                table.column(Self.pEXScore, defaultValue: 0)
                table.column(Self.pSCritical, defaultValue: 0)
                table.column(Self.pCritical, defaultValue: 0)
                table.column(Self.pNear, defaultValue: 0)
                table.column(Self.pError, defaultValue: 0)
                table.column(Self.pMaxChain, defaultValue: 0)
                table.column(Self.pClearType, defaultValue: SDVXClearType.noPlay.rawValue)
                table.column(Self.pOCRConfidence, defaultValue: 0.0)
                table.column(Self.pParseError)
                table.column(Self.pProcessedAt)
                table.column(Self.pMinHeartRate)
                table.column(Self.pMaxHeartRate)
            })
            try database.run(Self.playTable.createIndex(Self.pSessionID, ifNotExists: true))
            try database.run(Self.playTable.createIndex(Self.pState, ifNotExists: true))
        } catch {
            debugPrint("Failed to create SDVX session tables: \(error)")
        }
    }

    // MARK: - Play CRUD

    @discardableResult
    func insertPlay(_ play: SDVXCapturedPlay) -> Bool {
        guard let database = try? getWriteConnection() else { return false }
        do {
            try database.run(Self.playTable.insert(or: .replace, setters(for: play)))
            return true
        } catch {
            debugPrint("Failed to insert captured play: \(error)")
            return false
        }
    }

    func updatePlay(_ play: SDVXCapturedPlay) {
        guard let database = try? getWriteConnection() else { return }
        try? database.run(Self.playTable.filter(Self.pID == play.id).update(setters(for: play)))
    }

    func updatePlayState(id: String, state: IIDXCapturedPlayState) {
        guard let database = try? getWriteConnection() else { return }
        try? database.run(Self.playTable.filter(Self.pID == id).update(Self.pState <- state.rawValue))
    }

    func updatePlayHeartRate(id: String, min: Int, max: Int) {
        guard let database = try? getWriteConnection() else { return }
        try? database.run(Self.playTable.filter(Self.pID == id).update(
            Self.pMinHeartRate <- min,
            Self.pMaxHeartRate <- max
        ))
    }

    func reviewedPlays() -> [SDVXCapturedPlay] {
        plays(matching: Self.playTable
            .filter(Self.pState == IIDXCapturedPlayState.done.rawValue)
            .order(Self.pCaptureDate.desc))
    }

    func plays(forSession sessionID: String) -> [SDVXCapturedPlay] {
        plays(matching: Self.playTable.filter(Self.pSessionID == sessionID).order(Self.pCaptureDate.asc))
    }

    func incompletePlays() -> [SDVXCapturedPlay] {
        plays(matching: Self.playTable.filter(
            Self.pState == IIDXCapturedPlayState.pending.rawValue ||
            Self.pState == IIDXCapturedPlayState.processing.rawValue
        ).order(Self.pCaptureDate.asc))
    }

    func play(id: String) -> SDVXCapturedPlay? {
        plays(matching: Self.playTable.filter(Self.pID == id).limit(1)).first
    }

    func referencedImageFilenames() -> [String]? {
        guard let database = try? getReadConnection(),
              let rows = try? database.prepare(Self.playTable.select(Self.pRawImageFilename)) else {
            return nil
        }
        return rows.map { $0[Self.pRawImageFilename] }
    }

    func sessionSummaries() -> [String: IIDXSessionSummary] {
        guard let database = try? getReadConnection() else { return [:] }
        let count = Self.pID.count
        let query = Self.playTable
            .select(Self.pSessionID, Self.pClearType, Self.pState, count)
            .group(Self.pSessionID, Self.pClearType, Self.pState)
        guard let rows = try? database.prepare(query) else { return [:] }
        var summaries: [String: IIDXSessionSummary] = [:]
        for row in rows {
            summaries[row[Self.pSessionID], default: IIDXSessionSummary()].add(
                count: row[count],
                clearType: row[Self.pClearType],
                state: IIDXCapturedPlayState(rawValue: row[Self.pState]) ?? .pending
            )
        }
        return summaries
    }

    @discardableResult
    func deletePlay(id: String) -> Bool {
        deletePlays(plays(matching: Self.playTable.filter(Self.pID == id)))
    }

    @discardableResult
    func deletePlays(forSession sessionID: String) -> Bool {
        deletePlays(plays(forSession: sessionID))
    }

    private func deletePlays(_ plays: [SDVXCapturedPlay]) -> Bool {
        guard !plays.isEmpty else { return true }
        guard let database = try? getWriteConnection() else { return false }
        do {
            try database.run(Self.playTable.filter(plays.map(\.id).contains(Self.pID)).delete())
        } catch {
            debugPrint("Failed to delete captured plays: \(error)")
            return false
        }
        for play in plays {
            IIDXSessionImageStore.shared.delete(filename: play.rawImageFilename)
        }
        return true
    }

    // MARK: - Row mapping

    private func plays(matching query: Table) -> [SDVXCapturedPlay] {
        guard let database = try? getReadConnection(),
              let rows = try? database.prepare(query) else { return [] }
        return rows.map { Self.play(from: $0) }
    }

    private func setters(for play: SDVXCapturedPlay) -> [Setter] {
        [
            Self.pID <- play.id,
            Self.pSessionID <- play.sessionID,
            Self.pCaptureDate <- play.captureDate.timeIntervalSince1970,
            Self.pSource <- play.source.rawValue,
            Self.pRawImageFilename <- play.rawImageFilename,
            Self.pState <- play.state.rawValue,
            Self.pSongTitle <- play.songTitle,
            Self.pIsSongMatched <- play.isSongMatched,
            Self.pDifficulty <- play.difficulty.rawValue,
            Self.pLevel <- play.level,
            Self.pScore <- play.score,
            Self.pEXScore <- play.exScore,
            Self.pSCritical <- play.sCritical,
            Self.pCritical <- play.critical,
            Self.pNear <- play.near,
            Self.pError <- play.error,
            Self.pMaxChain <- play.maxChain,
            Self.pClearType <- play.clearType.rawValue,
            Self.pOCRConfidence <- play.ocrConfidence,
            Self.pParseError <- play.parseError,
            Self.pProcessedAt <- play.processedAt?.timeIntervalSince1970,
            Self.pMinHeartRate <- play.minHeartRate,
            Self.pMaxHeartRate <- play.maxHeartRate
        ]
    }

    private static func play(from row: Row) -> SDVXCapturedPlay {
        let play = SDVXCapturedPlay(
            id: row[pID],
            sessionID: row[pSessionID],
            captureDate: Date(timeIntervalSince1970: row[pCaptureDate]),
            source: IIDXCapturedPlaySource(rawValue: row[pSource]) ?? .camera,
            rawImageFilename: row[pRawImageFilename],
            state: IIDXCapturedPlayState(rawValue: row[pState]) ?? .pending
        )
        play.songTitle = row[pSongTitle]
        play.isSongMatched = row[pIsSongMatched]
        play.difficulty = SDVXDifficulty(rawValue: row[pDifficulty]) ?? .unknown
        play.level = row[pLevel]
        play.score = row[pScore]
        play.exScore = row[pEXScore]
        play.sCritical = row[pSCritical]
        play.critical = row[pCritical]
        play.near = row[pNear]
        play.error = row[pError]
        play.maxChain = row[pMaxChain]
        play.clearType = SDVXClearType(rawValue: row[pClearType]) ?? .unknown
        play.ocrConfidence = row[pOCRConfidence]
        play.parseError = row[pParseError]
        play.processedAt = row[pProcessedAt].map { Date(timeIntervalSince1970: $0) }
        play.minHeartRate = row[pMinHeartRate]
        play.maxHeartRate = row[pMaxHeartRate]
        return play
    }
}
