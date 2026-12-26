import Foundation

@main
struct IIDXWebImporterTests {
    private enum SampleError: Error {
        case writeFailed
    }

    static func main() async {
        testTowerOnlyExtractionErrors()
        testTowerExtractionErrorsDuringScoreImport()
        testTowerFailureActionFallback()
        await testTowerOnlyEmptyImportFails()
        await testScoresSavedFirstAndKeptWhenTowerFails()
        await testValidImportsSucceed()
        await testLeavingDuringTowerKeepsSavedScores()
        await testSessionSavesScoresOnceAcrossTowerOutcomes()
        print("IIDX web importer tests passed")
    }

    private static func testTowerOnlyExtractionErrors() {
        expect(
            IIDXWebImportLogic.extractionAction(
                value: nil, isTowerStyle: true, pendingScoreCSV: nil, supportsTower: true
            ) == .fail(.serverError),
            "Nil value in Tower-only mode must fail"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "", isTowerStyle: true, pendingScoreCSV: nil, supportsTower: true
            ) == .fail(.serverError),
            "Empty value in Tower-only mode must fail"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "ERR:empty", isTowerStyle: true, pendingScoreCSV: nil, supportsTower: true
            ) == .fail(.serverError),
            "ERR:empty in Tower-only mode must fail"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "ERR:3", isTowerStyle: true, pendingScoreCSV: nil, supportsTower: true
            ) == .fail(.noPlayData),
            "ERR:3 in Tower-only mode must fail with noPlayData"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "ERR:maintenance", isTowerStyle: true, pendingScoreCSV: nil, supportsTower: true
            ) == .fail(.maintenance),
            "ERR:maintenance in Tower-only mode must fail with maintenance"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "プレー日,鍵盤,スクラッチ\n2026/01/01,500,50\n",
                isTowerStyle: true, pendingScoreCSV: nil, supportsTower: true
            ) == .complete(scoreCSV: "プレー日,鍵盤,スクラッチ\n2026/01/01,500,50\n", towerCSV: nil, towerFailed: false),
            "Valid Tower CSV in Tower-only mode must complete once without duplicate towerCSV"
        )
    }

    private static func testTowerExtractionErrorsDuringScoreImport() {
        let scoreCSV = "score-csv"
        expect(
            IIDXWebImportLogic.extractionAction(
                value: scoreCSV, isTowerStyle: false, pendingScoreCSV: nil, supportsTower: true
            ) == .loadTower(scoreCSV: scoreCSV),
            "Arcade score import must proceed to load Tower"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: nil, isTowerStyle: true, pendingScoreCSV: scoreCSV, supportsTower: true
            ) == .complete(scoreCSV: scoreCSV, towerCSV: nil, towerFailed: true),
            "Nil Tower response during score import must keep scores and flag Tower failure"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "ERR:empty", isTowerStyle: true, pendingScoreCSV: scoreCSV, supportsTower: true
            ) == .complete(scoreCSV: scoreCSV, towerCSV: nil, towerFailed: false),
            "ERR:empty Tower response during score import means no Tower data and is not an error"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "ERR:3", isTowerStyle: true, pendingScoreCSV: scoreCSV, supportsTower: true
            ) == .complete(scoreCSV: scoreCSV, towerCSV: nil, towerFailed: false),
            "ERR:3 (no Tower play data) during score import proceeds with scores and no Tower error"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "ERR:maintenance", isTowerStyle: true, pendingScoreCSV: scoreCSV, supportsTower: true
            ) == .complete(scoreCSV: scoreCSV, towerCSV: nil, towerFailed: true),
            "ERR:maintenance on Tower during score import must keep scores and flag Tower failure"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "ERR:server", isTowerStyle: true, pendingScoreCSV: scoreCSV, supportsTower: true
            ) == .complete(scoreCSV: scoreCSV, towerCSV: nil, towerFailed: true),
            "ERR:server on Tower during score import must keep scores and flag Tower failure"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "tower-csv", isTowerStyle: true, pendingScoreCSV: scoreCSV, supportsTower: true
            ) == .complete(scoreCSV: scoreCSV, towerCSV: "tower-csv", towerFailed: false),
            "Valid Tower CSV during score import must pass both CSVs"
        )
    }

    private static func testTowerFailureActionFallback() {
        let scoreCSV = "score-csv"
        expect(
            IIDXWebImportLogic.towerFailureAction(reason: .serverError, pendingScoreCSV: nil) == .fail(.serverError),
            "Error without pending scores must fail"
        )
        expect(
            IIDXWebImportLogic.towerFailureAction(reason: .noPlayData, pendingScoreCSV: scoreCSV)
                == .complete(scoreCSV: scoreCSV, towerCSV: nil, towerFailed: false),
            "Error page with noPlayData during Tower phase proceeds without Tower error"
        )
        expect(
            IIDXWebImportLogic.towerFailureAction(reason: .serverError, pendingScoreCSV: scoreCSV)
                == .complete(scoreCSV: scoreCSV, towerCSV: nil, towerFailed: true),
            "Navigation or watchdog failure during Tower phase must keep scores and flag Tower failure"
        )
    }

    private static func testTowerOnlyEmptyImportFails() async {
        let outcome = await IIDXWebImportLogic.executeImport(
            csvString: "プレー日,鍵盤,スクラッチ\n",
            towerData: nil,
            importMain: { _ in 0 },
            importTower: { _ in
                expect(false, "importTower should not be called in Tower-only mode")
                return 0
            }
        )
        expect(outcome == .failed(.noPlayData), "Tower-only import saving 0 rows must fail with noPlayData")
    }

    private static func testScoresSavedFirstAndKeptWhenTowerFails() async {
        var order: [String] = []
        let writeFailOutcome = await IIDXWebImportLogic.executeImport(
            csvString: "score-csv",
            towerData: "tower-csv",
            importMain: { _ in
                order.append("scores")
                return 100
            },
            importTower: { _ in
                order.append("tower")
                throw SampleError.writeFailed
            }
        )
        expect(order == ["scores", "tower"], "Scores must be saved before Tower")
        expect(
            writeFailOutcome == .succeeded(100, towerFailed: true),
            "Tower write error during score import must keep saved scores and flag towerFailed"
        )

        var fetchFailScoresSaved = false
        let fetchFailOutcome = await IIDXWebImportLogic.executeImport(
            csvString: "score-csv",
            towerData: nil,
            towerFetchFailed: true,
            importMain: { _ in
                fetchFailScoresSaved = true
                return 80
            },
            importTower: { _ in
                expect(false, "importTower should not be called when towerData is nil")
                return 0
            }
        )
        expect(fetchFailScoresSaved, "Scores must still be saved when Tower fetch failed")
        expect(
            fetchFailOutcome == .succeeded(80, towerFailed: true),
            "Tower fetch failure during score import must keep saved scores and flag towerFailed"
        )
    }

    private static func testValidImportsSucceed() async {
        var order: [String] = []
        let scoreOutcome = await IIDXWebImportLogic.executeImport(
            csvString: "score-csv",
            towerData: "tower-csv",
            importMain: { _ in
                order.append("scores")
                return 42
            },
            importTower: { _ in
                order.append("tower")
                return 3
            }
        )
        expect(order == ["scores", "tower"], "Scores must be imported before Tower")
        expect(scoreOutcome == .succeeded(42, towerFailed: false), "Valid score + tower import must succeed")

        let towerOnlyOutcome = await IIDXWebImportLogic.executeImport(
            csvString: "tower-csv",
            towerData: nil,
            importMain: { _ in 5 },
            importTower: { _ in 0 }
        )
        expect(towerOnlyOutcome == .succeeded(5, towerFailed: false), "Tower-only import saving rows must succeed")
    }

    @MainActor
    private static func testLeavingDuringTowerKeepsSavedScores() async {
        let lock = NSLock()
        nonisolated(unsafe) var savedMain: [String] = []
        nonisolated(unsafe) var savedTower: [String] = []

        let session = IIDXWebImportLogic.Session(
            supportsTower: true,
            importMain: { csv in
                lock.withLock { savedMain.append(csv) }
                return 88
            },
            importTower: { csv in
                lock.withLock { savedTower.append(csv) }
                return 1
            }
        )

        let step1 = await session.handleExtracted(value: "score-csv", isTowerStyle: false)
        expect(step1 == .loadTower, "Arcade score import must save scores and then request Tower page")
        expect(lock.withLock { savedMain } == ["score-csv"], "Scores must already be saved before loading the Tower page")

        let hadSavedScores = session.leave()
        expect(hadSavedScores, "Leaving during Tower must report that scores were already saved")
        expect(session.leave() == false, "Duplicate leave must be ignored")

        let lateTower = await session.handleExtracted(value: "tower-csv", isTowerStyle: true)
        expect(lateTower == .ignored, "Late Tower response after leaving must be ignored")
        let lateTimeout = session.handleFailure(reason: .serverError)
        expect(lateTimeout == .ignored, "Late watchdog failure after leaving must be ignored")
        expect(lock.withLock { savedMain } == ["score-csv"], "Saved scores must remain persisted once")
        expect(lock.withLock { savedTower }.isEmpty, "Tower must not be saved after leaving")

        var notifiedAfterLeave = false
        nonisolated(unsafe) var inFlightSaved: [String] = []
        nonisolated(unsafe) var resumeImport: CheckedContinuation<Int, Never>?
        let inFlightSession = IIDXWebImportLogic.Session(
            supportsTower: true,
            importMain: { csv in
                let count = await withCheckedContinuation { continuation in
                    lock.withLock { resumeImport = continuation }
                }
                lock.withLock { inFlightSaved.append(csv) }
                return count
            },
            importTower: { _ in 0 },
            onSavedScoresAfterLeave: {
                notifiedAfterLeave = true
            }
        )

        let extractTask = Task { @MainActor in
            await inFlightSession.handleExtracted(value: "in-flight-csv", isTowerStyle: false)
        }
        while lock.withLock({ resumeImport == nil }) {
            await Task.yield()
        }
        expect(inFlightSession.leave() == false, "Leaving before save commits does not notify twice")
        lock.withLock { resumeImport }?.resume(returning: 40)
        let inFlightResult = await extractTask.value
        expect(inFlightResult == .ignored, "Finishing score save after leave must not load Tower or trigger alerts")
        expect(lock.withLock { inFlightSaved } == ["in-flight-csv"], "In-flight score save must finish even if user left")
        expect(notifiedAfterLeave, "Leaving while scores save must notify parent once save finishes")
    }

    @MainActor
    private static func testSessionSavesScoresOnceAcrossTowerOutcomes() async {
        let lock = NSLock()
        nonisolated(unsafe) var mainCount = 0
        nonisolated(unsafe) var towerCount = 0

        let successSession = IIDXWebImportLogic.Session(
            supportsTower: true,
            importMain: { _ in
                lock.withLock { mainCount += 1 }
                return 42
            },
            importTower: { _ in
                lock.withLock { towerCount += 1 }
                return 3
            }
        )
        expect(await successSession.handleExtracted(value: "scores", isTowerStyle: false) == .loadTower, "Score phase must save scores and load Tower")
        expect(
            await successSession.handleExtracted(value: "tower", isTowerStyle: true)
                == .finished(.succeeded(42, towerFailed: false)),
            "Tower phase must complete with original score count"
        )
        expect(lock.withLock { mainCount } == 1, "Scores must only be saved once")
        expect(lock.withLock { towerCount } == 1, "Tower must only be saved once")
        expect(successSession.leave() == false, "Dismissing after normal completion must not trigger leave cleanup")
        expect(successSession.handleFailure(reason: .serverError) == .ignored, "Duplicate failure after completion must be ignored")

        nonisolated(unsafe) var timeoutMainCount = 0
        let timeoutSession = IIDXWebImportLogic.Session(
            supportsTower: true,
            importMain: { _ in
                lock.withLock { timeoutMainCount += 1 }
                return 55
            },
            importTower: { _ in 0 }
        )
        expect(await timeoutSession.handleExtracted(value: "scores", isTowerStyle: false) == .loadTower, "Score phase must load Tower")
        expect(
            timeoutSession.handleFailure(reason: .serverError)
                == .finished(.succeeded(55, towerFailed: true)),
            "Watchdog timeout during Tower must succeed with towerFailed"
        )
        expect(lock.withLock { timeoutMainCount } == 1, "Timeout path must not re-save scores")

        let writeFailSession = IIDXWebImportLogic.Session(
            supportsTower: true,
            importMain: { _ in 30 },
            importTower: { _ in throw SampleError.writeFailed }
        )
        expect(await writeFailSession.handleExtracted(value: "scores", isTowerStyle: false) == .loadTower, "Score phase must load Tower")
        expect(
            await writeFailSession.handleExtracted(value: "tower", isTowerStyle: true)
                == .finished(.succeeded(30, towerFailed: true)),
            "Tower write failure must keep saved scores and flag towerFailed"
        )

        let emptyTowerSession = IIDXWebImportLogic.Session(
            supportsTower: true,
            importMain: { _ in 25 },
            importTower: { _ in
                expect(false, "importTower must not run on ERR:empty")
                return 0
            }
        )
        expect(await emptyTowerSession.handleExtracted(value: "scores", isTowerStyle: false) == .loadTower, "Score phase must load Tower")
        expect(
            await emptyTowerSession.handleExtracted(value: "ERR:empty", isTowerStyle: true)
                == .finished(.succeeded(25, towerFailed: false)),
            "Empty Tower must succeed without towerFailed"
        )

        let scoreFailSession = IIDXWebImportLogic.Session(
            supportsTower: true,
            importMain: { _ in throw SampleError.writeFailed },
            importTower: { _ in 0 }
        )
        expect(
            await scoreFailSession.handleExtracted(value: "scores", isTowerStyle: false)
                == .finished(.failed(.serverError)),
            "Score save error must fail immediately without loading Tower"
        )
    }

    private static func expect(_ condition: Bool, _ message: String) {
        guard !condition else { return }
        print("FAILED: \(message)")
        exit(1)
    }
}
