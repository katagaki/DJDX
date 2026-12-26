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

    private static func expect(_ condition: Bool, _ message: String) {
        guard !condition else { return }
        print("FAILED: \(message)")
        exit(1)
    }
}
