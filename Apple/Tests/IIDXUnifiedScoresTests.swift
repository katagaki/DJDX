import Foundation

struct DetectedRegion {
    let label: String
    let text: String
}

// Run: sh Tests/run-unified-scores-tests.sh
@main
struct IIDXUnifiedScoresTests {
    static func main() {
        bestsAreReconciledIndependently()
        importsAreNotMutated()
        importedLampWithoutScoreIsKept()
        unknownMissCountsAreIgnored()
        fullComboMissCountIsZero()
        capturesNeedingReviewAreIgnored()
        playStylesAndLevelsStaySeparate()
        improvedChartsAreCountedOnce()
        print("Unified scores tests passed")
    }

    static func bestsAreReconciledIndependently() {
        let best = play(2600, 14, "CLEAR")
        let lamp = play(2200, 7, "EX HARD CLEAR")
        for plays in [[best, lamp], [lamp, best], [best, lamp, best, lamp]] {
            let merged = merge(imported(2500, 9, "HARD CLEAR"), plays)
            expect(merged.records.count == 1, "Captures of an imported chart must not add records")
            expectScore(merged, 2600, 7, "EX HARD CLEAR")
            expect(merged.provisional["song"]?[.another] == 2500, "The imported score is the baseline")
        }
        let same = merge(imported(2500, 9, "HARD CLEAR"), [play(2500, 9, "HARD CLEAR")])
        expect(same.provisional.isEmpty, "An identical capture is not a provisional best")
        let first = IIDXUnifiedScores.merge(imports: [], plays: [best, lamp], metadata: [:])
        expectScore(first, 2600, 7, "EX HARD CLEAR")
    }

    static func improvedChartsAreCountedOnce() {
        func count(_ plays: [IIDXCapturedPlay]) -> Int {
            IIDXUnifiedScores.improvedChartCount(baseline: [imported(2500, 9, "CLEAR")], plays: plays)
        }
        expect(count([]) == 0, "No plays means no improvement")
        expect(count([play(2400, 20, "CLEAR")]) == 0, "A worse play is not an improvement")
        expect(count([play(2500, 9, "CLEAR")]) == 0, "A matching play is not an improvement")
        expect(count([play(2400, 3, "CLEAR")]) == 0, "A lower miss count alone is not an improvement")
        expect(count([play(2600, 20, "FAILED")]) == 1, "A better score is an improvement")
        expect(count([play(2400, 20, "HARD CLEAR")]) == 1, "A better lamp is an improvement")
        expect(count([play(2600, 20, "FAILED"), play(2700, 4, "HARD CLEAR")]) == 1, "Each chart counts once")
        expect(IIDXUnifiedScores.improvedChartCount(baseline: [], plays: [play(1500, 90, "FAILED")]) == 1,
               "A first play is an improvement")
    }

    static func importsAreNotMutated() {
        let record = imported(2500, 9, "HARD CLEAR")
        _ = merge(record, [play(2600, 3, "FULLCOMBO CLEAR")])
        expect(record.anotherScore.score == 2500 && record.anotherScore.missCount == 9
               && record.anotherScore.clearType == "HARD CLEAR", "Merging must copy imported records")
    }

    static func importedLampWithoutScoreIsKept() {
        let failed = play(1500, 180, "FAILED")
        expectScore(merge(imported(0, 0, "CLEAR"), [failed]), 1500, 180, "CLEAR")
        expectScore(merge(imported(0, 0, "CLEAR"), [failed, play(1900, 60, "HARD CLEAR")]), 1900, 60, "HARD CLEAR")
        expectScore(merge(imported(0, 0, "NO PLAY"), [failed]), 1500, 180, "FAILED")
    }

    static func unknownMissCountsAreIgnored() {
        expectScore(merge(imported(2000, 0, "FAILED"), [play(2200, 40, "CLEAR")]), 2200, 40, "CLEAR")
        expectScore(merge(imported(2300, 0, "FAILED"), [play(2200, 40, "CLEAR")]), 2300, 40, "CLEAR")
        expectScore(merge(imported(2000, 30, "CLEAR"), [play(2200, 0, "FAILED")]), 2200, 30, "CLEAR")
        expectScore(merge(imported(2000, 0, "FAILED"), [play(2200, 0, "FAILED")]), 2200, 0, "FAILED")
    }

    static func fullComboMissCountIsZero() {
        expectScore(merge(imported(2500, 0, "FULLCOMBO CLEAR"), [play(2600, 5, "CLEAR")]),
                    2600, 0, "FULLCOMBO CLEAR")
        expectScore(merge(imported(2500, 9, "CLEAR"), [play(2400, 0, "FULLCOMBO CLEAR"), play(2600, 5, "CLEAR")]),
                    2600, 0, "FULLCOMBO CLEAR")
    }

    static func capturesNeedingReviewAreIgnored() {
        let unreviewed = play(3000, 0, "FULLCOMBO CLEAR")
        unreviewed.state = .needsReview
        let merged = merge(imported(2500, 9, "CLEAR"), [unreviewed])
        expectScore(merged, 2500, 9, "CLEAR")
        expect(merged.provisional.isEmpty, "Captures needing review are not provisional bests")
    }

    static func playStylesAndLevelsStaySeparate() {
        let double = play(2000, 7, "CLEAR")
        double.playType = .double
        expect(merge(imported(2500, 9, "CLEAR"), [double]).records.count == 2, "SP and DP must stay separate")
        let hyper = play(2600, 3, "HARD CLEAR")
        hyper.level = .hyper
        let merged = merge(imported(2500, 9, "CLEAR"), [hyper])
        expect(merged.records[0].hyperScore.score == 2600, "A capture fills its own level")
        expectScore(merged, 2500, 9, "CLEAR")
    }

    static func play(_ score: Int, _ miss: Int, _ lamp: String) -> IIDXCapturedPlay {
        let play = IIDXCapturedPlay(sessionID: "1", source: .camera, rawImageFilename: "", state: .done)
        play.songTitle = "Song"
        play.level = .another
        play.difficulty = 12
        play.exScore = score
        play.miss = miss
        play.clearType = lamp
        play.djLevel = "AA"
        return play
    }

    static func imported(_ score: Int, _ miss: Int, _ lamp: String) -> IIDXSongRecord {
        play(score, miss, lamp).asSongRecord()
    }

    static func merge(_ record: IIDXSongRecord, _ plays: [IIDXCapturedPlay]) -> IIDXUnifiedScores {
        IIDXUnifiedScores.merge(imports: [record], plays: plays, metadata: [:])
    }

    static func expectScore(_ merged: IIDXUnifiedScores, _ score: Int, _ miss: Int, _ lamp: String,
                            line: Int = #line) {
        let best = merged.records[0].anotherScore
        expect(best.score == score && best.missCount == miss && best.clearType == lamp,
               "Expected \(score), \(miss), \(lamp); got \(best.score), \(best.missCount), \(best.clearType)",
               line: line)
    }

    static func expect(_ condition: Bool, _ message: String, line: Int = #line) {
        guard !condition else { return }
        print("Line \(line): \(message)")
        exit(1)
    }
}
