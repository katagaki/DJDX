import Foundation

struct DetectedRegion {
    let label: String
    let text: String
}

// Run: sh Tests/run-sdvx-session-tests.sh
@main
struct SDVXSessionTests {
    static func main() {
        judgmentsAreReconciledWithScore()
        missingJudgmentIsRecovered()
        perfectScoreHasNoNearOrError()
        chainAndExScoreSettlePerfects()
        knownLevelRejectsMisread()
        resultIsParsed()
        clearTypesFollowGauge()
        importedClearTypesAreRecognized()
        unmatchedSongNeedsReview()
        levelDigitsOverrideText()
        crashKeepsDisplayedScore()
        incompleteReadingsNeedReview()
        importsAreNotMutated()
        bestsAreReconciledIndependently()
        capturesNeedingReviewAreIgnored()
        unplayedCatalogEntryIsReplaced()
        print("SDVX session tests passed")
    }

    static func judgmentsAreReconciledWithScore() {
        let expected = SDVXJudgements(sCritical: 1500, critical: 90, near: 8, error: 2)
        var values = regions(expected).reduce(into: [String: Int]()) { $0[$1.label] = Int($1.text) }
        values["early_near"] = 7
        let solution = SDVXJudgementSolver.solve(values: values, score: expected.score)
        expect(solution?.judgements == expected, "The score must select the correct reading")
        expect(solution?.confidence == 1.0, "An exact score match is certain")
    }

    static func missingJudgmentIsRecovered() {
        let expected = SDVXJudgements(sCritical: 1500, critical: 90, near: 8, error: 2)
        let values = regions(expected).filter { !$0.label.hasSuffix("near") }
            .reduce(into: [String: Int]()) { $0[$1.label] = Int($1.text) }
        let solution = SDVXJudgementSolver.solve(values: values, score: expected.score)
        expect(solution?.judgements.near == 8, "An unread judgment must be recovered from the score")
    }

    static func perfectScoreHasNoNearOrError() {
        let expected = SDVXJudgements(sCritical: 1500, critical: 90)
        let solution = SDVXJudgementSolver.solve(
            values: regions(expected).reduce(into: [:]) { $0[$1.label] = Int($1.text) }, score: 10_000_000
        )
        expect(solution?.judgements == expected, "A perfect score has only criticals")
    }

    static func chainAndExScoreSettlePerfects() {
        var values = ["total_scritical": 2239, "chip_scritical": 351, "long_scritical": 416,
                      "tsumami_scritical": 1472, "chip_critical": 134, "early_critical": 29, "late_critical": 5]
        let unsettled = SDVXJudgementSolver.solve(values: values, score: 10_000_000)
        expect(unsettled?.confidence ?? 1.0 < 0.6, "An unsettled reading must need review")
        for (label, value) in ["max_chain": 2273, "ex_score": 5667] {
            values[label] = value
            let solution = SDVXJudgementSolver.solve(values: values, score: 10_000_000)
            expect(solution?.judgements.critical == 34 && solution?.confidence == 1.0, "\(label) must settle it")
            values[label] = nil
        }
    }

    static func knownLevelRejectsMisread() {
        let judgments = SDVXJudgements(sCritical: 1500, critical: 90, near: 8, error: 2)
        let parse = parse(judgments, title: "Another Chart", chart: "MXM 17", level: "117")
        expect(parse.level == "17", "The known level must reject a misread decimal")
    }

    static func resultIsParsed() {
        let parse = parse(SDVXJudgements(sCritical: 1500, critical: 90, near: 8, error: 2))
        expect(parse.songTitle == "Song Title" && parse.isSongMatched, "The title must be matched")
        expect(parse.difficulty == .maximum && parse.level == "18.3", "The chart must be read")
        expect(parse.clearType == .complete, "An effective gauge clear is a complete")
        expect(parse.confidence >= 0.6, "A clean result must not need review")
    }

    static func clearTypesFollowGauge() {
        let judgments = SDVXJudgements(sCritical: 1500, critical: 90, near: 8, error: 2)
        expect(parse(judgments, gauge: "EXCESSIVE RATE").clearType == .excessive, "Excessive")
        expect(parse(judgments, gauge: "MAXXIVE RATE").clearType == .maxxive, "Maxxive")
        expect(parse(judgments, banner: "CRASH").clearType == .played, "Crash")
        expect(parse(SDVXJudgements(sCritical: 1500, critical: 90, near: 8)).clearType == .ultimateChain, "UC")
        expect(parse(SDVXJudgements(sCritical: 1500, critical: 90)).clearType == .perfectUltimateChain, "PUC")
    }

    static func importedClearTypesAreRecognized() {
        let expected: [String: SDVXClearType] = [
            "PLAYED": .played, "COMPLETE": .complete, "EXCESSIVE COMPLETE": .excessive,
            "MAXXIVE COMPLETE": .maxxive, "ULTIMATE CHAIN": .ultimateChain, "PERFECT": .perfectUltimateChain
        ]
        for (value, clearType) in expected {
            let record = SDVXSongRecord(csvRowData: ["クリアランク": value])
            expect(record.clearTypeEnum == clearType, "CSV clear rank \(value) was not recognized")
        }
    }

    static func unmatchedSongNeedsReview() {
        let parse = parse(SDVXJudgements(sCritical: 1500, critical: 90, near: 8, error: 2), title: "zzzzzzzzzz")
        expect(!parse.isSongMatched && parse.confidence < 0.6, "An unknown title must need review")
    }

    static func importsAreNotMutated() {
        let record = imported(9_500_000, .complete)
        _ = SDVXUnifiedScores.merge(imports: [record], plays: [play(9_900_000, .ultimateChain)])
        expect(record.highScore == 9_500_000 && record.clearTypeEnum == .complete, "Merging must copy imports")
    }

    static func bestsAreReconciledIndependently() {
        let best = play(9_800_000, .complete)
        let lamp = play(9_400_000, .maxxive)
        for plays in [[best, lamp], [lamp, best]] {
            let merged = SDVXUnifiedScores.merge(imports: [imported(9_500_000, .excessive)], plays: plays)
            expect(merged.records.count == 1, "Captures of an imported chart must not add records")
            expect(merged.records[0].highScore == 9_800_000 && merged.records[0].grade == "AAA+", "Best score")
            expect(merged.records[0].clearTypeEnum == .maxxive, "Best lamp")
            expect(merged.provisional[SDVXUnifiedScores.key(for: merged.records[0])] == 9_500_000, "Baseline")
        }
        let same = SDVXUnifiedScores.merge(imports: [imported(9_500_000, .complete)],
                                           plays: [play(9_500_000, .complete)])
        expect(same.provisional.isEmpty, "An identical capture is not a provisional best")
    }

    static func capturesNeedingReviewAreIgnored() {
        let pending = play(9_800_000, .complete)
        pending.state = .needsReview
        expect(SDVXUnifiedScores.merge(imports: [], plays: [pending]).records.isEmpty, "Review comes first")
    }

    static func unplayedCatalogEntryIsReplaced() {
        let merged = SDVXUnifiedScores.merge(imports: [imported(0, .noPlay)], plays: [play(9_800_000, .complete)])
        expect(merged.records.count == 1 && merged.records[0].highScore == 9_800_000, "Catalog entry is reused")
    }

    static func levelDigitsOverrideText() {
        let judgments = SDVXJudgements(sCritical: 1500, critical: 90, near: 8, error: 2)
        expect(parse(judgments, chart: "MXM 18.5", level: "18.6").level == "18.6", "Level digits must win over text")
        expect(parse(judgments, chart: "MXM 18.б").level == "18.6", "A Cyrillic lookalike must be read as a digit")
        expect(parse(judgments, chart: "MXM", level: "18.6").level == "18.6", "Level digits must fill a missing level")
    }

    static func crashKeepsDisplayedScore() {
        let judgments = SDVXJudgements(sCritical: 1540, critical: 15, near: 0, error: 1)
        let crash = parse(judgments, banner: "CRASH", chain: 1555, score: 9_917_091)
        expect(crash.score == 9_917_091 && crash.judgements == judgments, "A crash must keep its displayed score")
        expect(crash.confidence >= 0.6, "A clean crash must not need review")
    }

    static func incompleteReadingsNeedReview() {
        let judgments = SDVXJudgements(sCritical: 1500, critical: 90, near: 8, error: 2)
        expect(parse(judgments, chart: "").confidence < 0.6, "An unread chart must need review")
        expect(parse(judgments, gauge: "VARIATIVE RATE").confidence < 0.6, "An unknown gauge must need review")
        expect(parse(judgments, chain: 154).confidence < 0.6, "An impossible chain must need review")
        expect(parse(judgments, title: "[-/E>", chart: "EXH 18.6").confidence < 0.6, "A noise title must need review")
    }

    static func regions(_ judgments: SDVXJudgements) -> [DetectedRegion] {
        [
            ("chip_scritical", judgments.sCritical - 300), ("long_scritical", 200), ("tsumami_scritical", 100),
            ("chip_critical", judgments.critical), ("chip_near", judgments.near), ("chip_error", judgments.error),
            ("long_error", 0), ("tsumami_error", 0),
            ("early_critical", judgments.critical / 2), ("late_critical", judgments.critical - judgments.critical / 2),
            ("early_near", judgments.near / 2), ("late_near", judgments.near - judgments.near / 2),
            ("early_error", judgments.error / 2), ("late_error", judgments.error - judgments.error / 2),
            ("total_scritical", judgments.sCritical)
        ].map { DetectedRegion(label: $0.0, text: String($0.1)) }
    }

    static func parse(_ judgments: SDVXJudgements, gauge: String = "EFFECTIVE RATE", banner: String = "COMPLETE",
                      title: String = "Song Title", chart: String = "MXM 18.3",
                      level: String = "", chain: Int = 700, score: Int? = nil) -> SDVXResultParse {
        let texts = [
            DetectedRegion(label: "score_now", text: String(format: "%08d", score ?? judgments.score)),
            DetectedRegion(label: "difficulty_label", text: chart), DetectedRegion(label: "level", text: level),
            DetectedRegion(label: "clear_type", text: banner),
            DetectedRegion(label: "rate_type", text: gauge),
            DetectedRegion(label: "max_chain", text: String(chain)),
            DetectedRegion(label: "rate_value", text: "85.0%"),
            DetectedRegion(label: "song_title", text: title)
        ]
        return SDVXResultParser.parse(regions: regions(judgments) + texts, songs: [
            SDVXSongCandidate(title: "Song Title", levels: ["m": "18"]),
            SDVXSongCandidate(title: "Another Chart", levels: ["m": "17"]),
            SDVXSongCandidate(title: "[E]", levels: ["m": "17"])
        ])
    }

    static func imported(_ score: Int, _ clearType: SDVXClearType) -> SDVXSongRecord {
        let record = SDVXSongRecord()
        record.title = "Song Title"
        record.difficulty = SDVXDifficulty.maximum.rawValue
        record.level = "18"
        record.highScore = score
        record.grade = SDVXGrade.grade(forScore: score).rawValue
        record.clearType = clearType.rawValue
        return record
    }

    static func play(_ score: Int, _ clearType: SDVXClearType) -> SDVXCapturedPlay {
        let play = SDVXCapturedPlay(sessionID: "session", source: .camera, rawImageFilename: "", state: .done)
        play.songTitle = "Song Title"
        play.isSongMatched = true
        play.difficulty = .maximum
        play.level = "18.3"
        play.score = score
        play.clearType = clearType
        return play
    }

    static func expect(_ condition: Bool, _ message: String, line: Int = #line) {
        guard !condition else { return }
        print("FAILED (line \(line)): \(message)")
        exit(1)
    }
}
