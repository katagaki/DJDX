import Foundation

@main
struct IIDXWebImporterTests {
    private enum SampleError: Error {
        case writeFailed
    }

    static func main() async {
        testTowerOnlyExtractionErrors()
        testTowerExtractionErrorsDuringScoreImport()
        await testTowerOnlyEmptyImportFails()
        await testTowerWriteErrorDuringScoreImportIsReported()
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
            ) == .complete(scoreCSV: "プレー日,鍵盤,スクラッチ\n2026/01/01,500,50\n", towerCSV: nil),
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
            ) == .fail(.serverError),
            "Nil Tower response during score import must report serverError"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "ERR:empty", isTowerStyle: true, pendingScoreCSV: scoreCSV, supportsTower: true
            ) == .fail(.serverError),
            "ERR:empty Tower response during score import must report serverError"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "ERR:maintenance", isTowerStyle: true, pendingScoreCSV: scoreCSV, supportsTower: true
            ) == .fail(.maintenance),
            "ERR:maintenance during score import must report maintenance"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "ERR:3", isTowerStyle: true, pendingScoreCSV: scoreCSV, supportsTower: true
            ) == .complete(scoreCSV: scoreCSV, towerCSV: nil),
            "ERR:3 (no Tower play data) during score import may proceed with scores"
        )
        expect(
            IIDXWebImportLogic.extractionAction(
                value: "tower-csv", isTowerStyle: true, pendingScoreCSV: scoreCSV, supportsTower: true
            ) == .complete(scoreCSV: scoreCSV, towerCSV: "tower-csv"),
            "Valid Tower CSV during score import must pass both CSVs"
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

    private static func testTowerWriteErrorDuringScoreImportIsReported() async {
        let outcome = await IIDXWebImportLogic.executeImport(
            csvString: "score-csv",
            towerData: "tower-csv",
            importMain: { _ in 100 },
            importTower: { _ in throw SampleError.writeFailed }
        )
        expect(outcome == .failed(.serverError), "Tower write error during score import must report serverError")
    }

    private static func testValidImportsSucceed() async {
        var towerImported = false
        let scoreOutcome = await IIDXWebImportLogic.executeImport(
            csvString: "score-csv",
            towerData: "tower-csv",
            importMain: { _ in 42 },
            importTower: { _ in
                towerImported = true
                return 3
            }
        )
        expect(towerImported, "Tower CSV must be imported during score import")
        expect(scoreOutcome == .succeeded(42), "Valid score + tower import must succeed")

        let towerOnlyOutcome = await IIDXWebImportLogic.executeImport(
            csvString: "tower-csv",
            towerData: nil,
            importMain: { _ in 5 },
            importTower: { _ in 0 }
        )
        expect(towerOnlyOutcome == .succeeded(5), "Tower-only import saving rows must succeed")
    }

    private static func expect(_ condition: Bool, _ message: String) {
        guard !condition else { return }
        print("FAILED: \(message)")
        exit(1)
    }
}
