import Foundation
import SQLite

final class IIDXPlaySessionsDatabase: Sendable {

    static let shared = IIDXPlaySessionsDatabase()

    let databasePath: String

    // MARK: - IIDXPlaySession Table

    static let sessionTable = Table("PlaySession")
    static let sID = SQLite.Expression<String>("id")
    static let sGame = SQLite.Expression<Int>("game")
    static let sStartDate = SQLite.Expression<Double>("startDate")
    static let sEndDate = SQLite.Expression<Double?>("endDate")
    static let sTitle = SQLite.Expression<String?>("title")
    static let sVenue = SQLite.Expression<String?>("venue")
    static let sWorkoutUUID = SQLite.Expression<String?>("workoutUUID")
    static let sLiveActivityID = SQLite.Expression<String?>("liveActivityID")
    static let sNotes = SQLite.Expression<String?>("notes")

    // MARK: - IIDXCapturedPlay Table

    static let playTable = Table("CapturedPlay")
    static let pID = SQLite.Expression<String>("id")
    static let pSessionID = SQLite.Expression<String>("sessionID")
    static let pCaptureDate = SQLite.Expression<Double>("captureDate")
    static let pSource = SQLite.Expression<String>("source")
    static let pRawImageFilename = SQLite.Expression<String>("rawImageFilename")
    static let pState = SQLite.Expression<String>("state")
    static let pSongTitle = SQLite.Expression<String?>("songTitle")
    static let pMatchedSongID = SQLite.Expression<Int64?>("matchedSongID")
    static let pLevel = SQLite.Expression<String>("level")
    static let pDifficulty = SQLite.Expression<Int>("difficulty")
    static let pPlayType = SQLite.Expression<String>("playType")
    static let pExScore = SQLite.Expression<Int>("exScore")
    static let pPerfectGreat = SQLite.Expression<Int>("perfectGreat")
    static let pGreat = SQLite.Expression<Int>("great")
    static let pGood = SQLite.Expression<Int>("good")
    static let pBad = SQLite.Expression<Int>("bad")
    static let pPoor = SQLite.Expression<Int>("poor")
    static let pMiss = SQLite.Expression<Int>("miss")
    static let pClearType = SQLite.Expression<String>("clearType")
    static let pDJLevel = SQLite.Expression<String>("djLevel")
    static let pOCRConfidence = SQLite.Expression<Double>("ocrConfidence")
    static let pParseError = SQLite.Expression<String?>("parseError")
    static let pProcessedAt = SQLite.Expression<Double?>("processedAt")
    static let pGaugeData = SQLite.Expression<Blob?>("gaugeData")
    static let pMinHeartRate = SQLite.Expression<Int?>("minHeartRate")
    static let pMaxHeartRate = SQLite.Expression<Int?>("maxHeartRate")

    // MARK: - Initialization

    init(fileName: String = "PlaySessions.db") {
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

            try database.run(Self.sessionTable.create(ifNotExists: true) { table in
                table.column(Self.sID, primaryKey: true)
                table.column(Self.sGame, defaultValue: Game.iidxArcade.rawValue)
                table.column(Self.sStartDate)
                table.column(Self.sEndDate)
                table.column(Self.sTitle)
                table.column(Self.sVenue)
                table.column(Self.sWorkoutUUID)
                table.column(Self.sLiveActivityID)
                table.column(Self.sNotes)
            })

            try database.run(Self.playTable.create(ifNotExists: true) { table in
                table.column(Self.pID, primaryKey: true)
                table.column(Self.pSessionID)
                table.column(Self.pCaptureDate)
                table.column(Self.pSource, defaultValue: IIDXCapturedPlaySource.camera.rawValue)
                table.column(Self.pRawImageFilename, defaultValue: "")
                table.column(Self.pState, defaultValue: IIDXCapturedPlayState.pending.rawValue)
                table.column(Self.pSongTitle)
                table.column(Self.pMatchedSongID)
                table.column(Self.pLevel, defaultValue: "")
                table.column(Self.pDifficulty, defaultValue: 0)
                table.column(Self.pPlayType, defaultValue: IIDXPlayType.single.rawValue)
                table.column(Self.pExScore, defaultValue: 0)
                table.column(Self.pPerfectGreat, defaultValue: 0)
                table.column(Self.pGreat, defaultValue: 0)
                table.column(Self.pGood, defaultValue: 0)
                table.column(Self.pBad, defaultValue: 0)
                table.column(Self.pPoor, defaultValue: 0)
                table.column(Self.pMiss, defaultValue: 0)
                table.column(Self.pClearType, defaultValue: IIDXClearType.noPlay.rawValue)
                table.column(Self.pDJLevel, defaultValue: IIDXDJLevel.none.rawValue)
                table.column(Self.pOCRConfidence, defaultValue: 0.0)
                table.column(Self.pParseError)
                table.column(Self.pProcessedAt)
                table.column(Self.pGaugeData)
                table.column(Self.pMinHeartRate)
                table.column(Self.pMaxHeartRate)
            })

            try? database.run(Self.playTable.addColumn(Self.pMinHeartRate))
            try? database.run(Self.playTable.addColumn(Self.pMaxHeartRate))
            try? database.run(Self.playTable.addColumn(Self.pGood, defaultValue: 0))
            try? database.run(Self.playTable.addColumn(Self.pBad, defaultValue: 0))
            try? database.run(Self.playTable.addColumn(Self.pPoor, defaultValue: 0))

            try database.run(Self.playTable.createIndex(Self.pSessionID, ifNotExists: true))
            try database.run(Self.playTable.createIndex(Self.pState, ifNotExists: true))
            try database.run(Self.sessionTable.createIndex(Self.sStartDate, ifNotExists: true))
        } catch {
            debugPrint("Failed to create session tables: \(error)")
        }
    }

    // MARK: - Session CRUD

    func createSession(_ session: IIDXPlaySession) {
        guard let database = try? getWriteConnection() else { return }
        try? database.run(Self.sessionTable.insert(or: .replace,
            Self.sID <- session.id,
            Self.sGame <- session.game.rawValue,
            Self.sStartDate <- session.startDate.timeIntervalSince1970,
            Self.sEndDate <- session.endDate?.timeIntervalSince1970,
            Self.sTitle <- session.title,
            Self.sVenue <- session.venue,
            Self.sWorkoutUUID <- session.workoutUUID,
            Self.sLiveActivityID <- session.liveActivityID,
            Self.sNotes <- session.notes
        ))
    }

    func updateSession(_ session: IIDXPlaySession) {
        guard let database = try? getWriteConnection() else { return }
        try? database.run(Self.sessionTable.filter(Self.sID == session.id).update(
            Self.sEndDate <- session.endDate?.timeIntervalSince1970,
            Self.sTitle <- session.title,
            Self.sVenue <- session.venue,
            Self.sWorkoutUUID <- session.workoutUUID,
            Self.sLiveActivityID <- session.liveActivityID,
            Self.sNotes <- session.notes
        ))
    }

    @discardableResult
    func endSession(id: String, endDate: Date = .now) -> Bool {
        guard let database = try? getWriteConnection() else { return false }
        do {
            try database.run(Self.sessionTable.filter(Self.sID == id).update(
                Self.sEndDate <- endDate.timeIntervalSince1970
            ))
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    func deleteSession(id: String) -> Bool {
        let session = session(id: id)
        let capturedPlays = plays(forSession: id)
        guard let database = try? getWriteConnection() else { return false }
        do {
            try database.transaction {
                try database.run(Self.playTable.filter(Self.pSessionID == id).delete())
                try database.run(Self.sessionTable.filter(Self.sID == id).delete())
            }
        } catch {
            debugPrint("Failed to delete session: \(error)")
            return false
        }
        if let workoutUUID = session?.workoutUUID {
            IIDXSessionWorkoutBridge.dismissWorkoutUUID(workoutUUID)
        }
        SDVXPlaySessionsDatabase.shared.deletePlays(forSession: id)
        for play in capturedPlays {
            IIDXSessionImageStore.shared.delete(filename: play.rawImageFilename)
        }
        return true
    }

    func activeSession() -> IIDXPlaySession? {
        guard let database = try? getReadConnection() else { return nil }
        let query = Self.sessionTable.filter(Self.sEndDate == nil)
            .order(Self.sStartDate.desc).limit(1)
        guard let row = try? database.pluck(query) else { return nil }
        return Self.session(from: row)
    }

    func allSessions() -> [IIDXPlaySession] {
        guard let database = try? getReadConnection() else { return [] }
        let query = Self.sessionTable.order(Self.sStartDate.desc)
        guard let rows = try? database.prepare(query) else { return [] }
        return rows.map { Self.session(from: $0) }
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

    func session(id: String) -> IIDXPlaySession? {
        guard let database = try? getReadConnection() else { return nil }
        guard let row = try? database.pluck(Self.sessionTable.filter(Self.sID == id)) else { return nil }
        return Self.session(from: row)
    }

    // MARK: - Play CRUD

    @discardableResult
    func insertPlay(_ play: IIDXCapturedPlay) -> Bool {
        guard let database = try? getWriteConnection() else { return false }
        do {
            try database.run(Self.playTable.insert(or: .replace, setters(for: play)))
            return true
        } catch {
            debugPrint("Failed to insert captured play: \(error)")
            return false
        }
    }

    func updatePlay(_ play: IIDXCapturedPlay) {
        guard let database = try? getWriteConnection() else { return }
        try? database.run(Self.playTable.filter(Self.pID == play.id).update(setters(for: play)))
    }

    func updatePlayState(id: String, state: IIDXCapturedPlayState) {
        guard let database = try? getWriteConnection() else { return }
        try? database.run(Self.playTable.filter(Self.pID == id).update(Self.pState <- state.rawValue))
    }

    func reviewedPlays(playType: IIDXPlayType) -> [IIDXCapturedPlay] {
        guard let database = try? getReadConnection() else { return [] }
        let query = Self.playTable.filter(Self.pPlayType == playType.rawValue &&
            Self.pState == IIDXCapturedPlayState.done.rawValue).order(Self.pCaptureDate.desc)
        guard let rows = try? database.prepare(query) else { return [] }
        return rows.map { Self.play(from: $0) }
    }

    func plays(forSession sessionID: String) -> [IIDXCapturedPlay] {
        guard let database = try? getReadConnection() else { return [] }
        let query = Self.playTable.filter(Self.pSessionID == sessionID).order(Self.pCaptureDate.asc)
        guard let rows = try? database.prepare(query) else { return [] }
        return rows.map { Self.play(from: $0) }
    }

    func referencedImageFilenames() -> [String]? {
        guard let database = try? getReadConnection(),
              let rows = try? database.prepare(Self.playTable.select(Self.pRawImageFilename)) else {
            return nil
        }
        return rows.map { $0[Self.pRawImageFilename] }
    }

    func play(id: String) -> IIDXCapturedPlay? {
        guard let database = try? getReadConnection() else { return nil }
        guard let row = try? database.pluck(Self.playTable.filter(Self.pID == id)) else { return nil }
        return Self.play(from: row)
    }

    func incompletePlays() -> [IIDXCapturedPlay] {
        guard let database = try? getReadConnection() else { return [] }
        let query = Self.playTable.filter(
            Self.pState == IIDXCapturedPlayState.pending.rawValue ||
            Self.pState == IIDXCapturedPlayState.processing.rawValue
        ).order(Self.pCaptureDate.asc)
        guard let rows = try? database.prepare(query) else { return [] }
        return rows.map { Self.play(from: $0) }
    }

    @discardableResult
    func deletePlay(id: String) -> Bool {
        let capturedPlay = play(id: id)
        guard let database = try? getWriteConnection() else { return false }
        do {
            try database.run(Self.playTable.filter(Self.pID == id).delete())
        } catch {
            debugPrint("Failed to delete captured play: \(error)")
            return false
        }
        if let capturedPlay {
            IIDXSessionImageStore.shared.delete(filename: capturedPlay.rawImageFilename)
        }
        return true
    }

    // MARK: - Row mapping

    private func setters(for play: IIDXCapturedPlay) -> [Setter] {
        [
            Self.pID <- play.id,
            Self.pSessionID <- play.sessionID,
            Self.pCaptureDate <- play.captureDate.timeIntervalSince1970,
            Self.pSource <- play.source.rawValue,
            Self.pRawImageFilename <- play.rawImageFilename,
            Self.pState <- play.state.rawValue,
            Self.pSongTitle <- play.songTitle,
            Self.pMatchedSongID <- play.matchedSongID,
            Self.pLevel <- play.level.rawValue,
            Self.pDifficulty <- play.difficulty,
            Self.pPlayType <- play.playType.rawValue,
            Self.pExScore <- play.exScore,
            Self.pPerfectGreat <- play.perfectGreat,
            Self.pGreat <- play.great,
            Self.pGood <- play.good,
            Self.pBad <- play.bad,
            Self.pPoor <- play.poor,
            Self.pMiss <- play.miss,
            Self.pClearType <- play.clearType,
            Self.pDJLevel <- play.djLevel,
            Self.pOCRConfidence <- play.ocrConfidence,
            Self.pParseError <- play.parseError,
            Self.pProcessedAt <- play.processedAt?.timeIntervalSince1970,
            Self.pGaugeData <- play.gaugeData.map { Blob(bytes: [UInt8]($0)) },
            Self.pMinHeartRate <- play.minHeartRate,
            Self.pMaxHeartRate <- play.maxHeartRate
        ]
    }

    func updatePlayHeartRate(id: String, min: Int, max: Int) {
        guard let database = try? getWriteConnection() else { return }
        try? database.run(Self.playTable.filter(Self.pID == id).update(
            Self.pMinHeartRate <- min,
            Self.pMaxHeartRate <- max
        ))
    }

    private static func session(from row: Row) -> IIDXPlaySession {
        IIDXPlaySession(
            id: row[sID],
            game: Game(rawValue: row[sGame]) ?? .iidxArcade,
            startDate: Date(timeIntervalSince1970: row[sStartDate]),
            endDate: row[sEndDate].map { Date(timeIntervalSince1970: $0) },
            title: row[sTitle],
            venue: row[sVenue],
            workoutUUID: row[sWorkoutUUID],
            liveActivityID: row[sLiveActivityID],
            notes: row[sNotes]
        )
    }

    private static func play(from row: Row) -> IIDXCapturedPlay {
        let play = IIDXCapturedPlay(
            id: row[pID],
            sessionID: row[pSessionID],
            captureDate: Date(timeIntervalSince1970: row[pCaptureDate]),
            source: IIDXCapturedPlaySource(rawValue: row[pSource]) ?? .camera,
            rawImageFilename: row[pRawImageFilename],
            state: IIDXCapturedPlayState(rawValue: row[pState]) ?? .pending
        )
        play.songTitle = row[pSongTitle]
        play.matchedSongID = row[pMatchedSongID]
        play.level = IIDXLevel(rawValue: row[pLevel]) ?? .unknown
        play.difficulty = row[pDifficulty]
        play.playType = IIDXPlayType(rawValue: row[pPlayType]) ?? .single
        play.exScore = row[pExScore]
        play.perfectGreat = row[pPerfectGreat]
        play.great = row[pGreat]
        play.good = row[pGood]
        play.bad = row[pBad]
        play.poor = row[pPoor]
        play.miss = row[pMiss]
        play.clearType = row[pClearType]
        play.djLevel = row[pDJLevel]
        play.ocrConfidence = row[pOCRConfidence]
        play.parseError = row[pParseError]
        play.processedAt = row[pProcessedAt].map { Date(timeIntervalSince1970: $0) }
        play.gaugeData = row[pGaugeData].map { Data($0.bytes) }
        play.minHeartRate = row[pMinHeartRate]
        play.maxHeartRate = row[pMaxHeartRate]
        return play
    }
}
