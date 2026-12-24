package com.tsubuzaki.djdxgo.sessions

import com.tsubuzaki.djdxgo.data.sdvx.SDVXClearType
import com.tsubuzaki.djdxgo.data.sdvx.SDVXDifficulty
import com.tsubuzaki.djdxgo.data.sessions.DetectedRegion
import com.tsubuzaki.djdxgo.data.sessions.RegionBox
import com.tsubuzaki.djdxgo.data.sessions.SDVXJudgementSolver
import com.tsubuzaki.djdxgo.data.sessions.SDVXJudgements
import com.tsubuzaki.djdxgo.data.sessions.SDVXResultParse
import com.tsubuzaki.djdxgo.data.sessions.SDVXResultParser
import com.tsubuzaki.djdxgo.data.sessions.SDVXSongCandidate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SDVXSessionTest {
    private val clean = SDVXJudgements(sCritical = 1500, critical = 90, near = 8, error = 2)

    @Test
    fun judgmentsAreReconciledWithScore() {
        val solution = SDVXJudgementSolver.solve(values(clean) + ("early_near" to 7), clean.score)
        assertEquals(clean, solution?.judgements)
        assertEquals(1.0, solution!!.confidence, 0.0)
    }

    @Test
    fun missingJudgmentIsRecovered() {
        val values = values(clean).filterKeys { !it.endsWith("near") }
        assertEquals(8, SDVXJudgementSolver.solve(values, clean.score)?.judgements?.near)
    }

    @Test
    fun perfectScoreHasNoNearOrError() {
        val expected = SDVXJudgements(sCritical = 1500, critical = 90)
        assertEquals(expected, SDVXJudgementSolver.solve(values(expected), 10_000_000)?.judgements)
    }

    @Test
    fun chainAndExScoreSettlePerfects() {
        val values = mapOf(
            "total_scritical" to 2239, "chip_scritical" to 351, "long_scritical" to 416, "tsumami_scritical" to 1472,
            "chip_critical" to 134, "early_critical" to 29, "late_critical" to 5
        )
        assertTrue(SDVXJudgementSolver.solve(values, 10_000_000)!!.confidence < 0.6)
        for (settled in listOf("max_chain" to 2273, "ex_score" to 5667)) {
            val solution = SDVXJudgementSolver.solve(values + settled, 10_000_000)!!
            assertEquals(34, solution.judgements.critical)
            assertEquals(1.0, solution.confidence, 0.0)
        }
    }

    @Test
    fun knownLevelRejectsMisread() {
        assertEquals("17", parse(clean, title = "Another Chart", chart = "MXM 17", level = "117").level)
    }

    @Test
    fun resultIsParsed() {
        val parse = parse(clean)
        assertEquals("Song Title", parse.songTitle)
        assertTrue(parse.isSongMatched)
        assertEquals(SDVXDifficulty.MAXIMUM, parse.difficulty)
        assertEquals("18.3", parse.level)
        assertEquals(SDVXClearType.COMPLETE, parse.clearType)
        assertTrue(parse.confidence >= 0.6)
    }

    @Test
    fun clearTypesFollowGauge() {
        assertEquals(SDVXClearType.EXCESSIVE_COMPLETE, parse(clean, gauge = "EXCESSIVE RATE").clearType)
        assertEquals(SDVXClearType.MAXXIVE_COMPLETE, parse(clean, gauge = "MAXXIVE RATE").clearType)
        assertEquals(SDVXClearType.PLAYED, parse(clean, banner = "CRASH").clearType)
        assertEquals(SDVXClearType.ULTIMATE_CHAIN, parse(clean.copy(error = 0)).clearType)
        assertEquals(SDVXClearType.PERFECT_ULTIMATE_CHAIN, parse(clean.copy(near = 0, error = 0)).clearType)
    }

    @Test
    fun importedClearTypesAreRecognized() {
        val expected = mapOf(
            "PLAYED" to SDVXClearType.PLAYED, "COMPLETE" to SDVXClearType.COMPLETE,
            "EXCESSIVE COMPLETE" to SDVXClearType.EXCESSIVE_COMPLETE,
            "MAXXIVE COMPLETE" to SDVXClearType.MAXXIVE_COMPLETE,
            "ULTIMATE CHAIN" to SDVXClearType.ULTIMATE_CHAIN, "PERFECT" to SDVXClearType.PERFECT_ULTIMATE_CHAIN
        )
        for ((value, clearType) in expected) {
            assertEquals(clearType, SDVXClearType.fromValue(SDVXClearType.normalized(value)))
        }
    }

    @Test
    fun unmatchedSongNeedsReview() {
        val parse = parse(clean, title = "zzzzzzzzzz")
        assertFalse(parse.isSongMatched)
        assertTrue(parse.confidence < 0.6)
    }

    @Test
    fun levelDigitsOverrideText() {
        assertEquals("18.6", parse(clean, chart = "MXM 18.5", level = "18.6").level)
        assertEquals("18.6", parse(clean, chart = "MXM 18.б").level)
        assertEquals("18.6", parse(clean, chart = "MXM", level = "18.6").level)
    }

    @Test
    fun joinedLettersAreRecognized() {
        assertEquals(SDVXDifficulty.VIVID, parse(clean, chart = "WD 18.3").difficulty)
    }

    @Test
    fun crashKeepsDisplayedScore() {
        val judgments = SDVXJudgements(sCritical = 1540, critical = 15, near = 0, error = 1)
        val crash = parse(judgments, banner = "CRASH", chain = 1555, score = 9_917_091)
        assertEquals(9_917_091, crash.score)
        assertEquals(judgments, crash.judgements)
        assertTrue(crash.confidence >= 0.6)
    }

    @Test
    fun incompleteReadingsNeedReview() {
        assertTrue(parse(clean, chart = "").confidence < 0.6)
        assertTrue(parse(clean, gauge = "VARIATIVE RATE").confidence < 0.6)
        assertTrue(parse(clean, chain = 154).confidence < 0.6)
        assertTrue(parse(clean, title = "[-/E>", chart = "EXH 18.6").confidence < 0.6)
    }

    private fun values(judgments: SDVXJudgements): Map<String, Int> = mapOf(
        "chip_scritical" to judgments.sCritical - 300, "long_scritical" to 200, "tsumami_scritical" to 100,
        "chip_critical" to judgments.critical, "chip_near" to judgments.near, "chip_error" to judgments.error,
        "long_error" to 0, "tsumami_error" to 0,
        "early_critical" to judgments.critical / 2, "late_critical" to judgments.critical - judgments.critical / 2,
        "early_near" to judgments.near / 2, "late_near" to judgments.near - judgments.near / 2,
        "early_error" to judgments.error / 2, "late_error" to judgments.error - judgments.error / 2,
        "total_scritical" to judgments.sCritical
    )

    private fun parse(
        judgments: SDVXJudgements,
        gauge: String = "EFFECTIVE RATE",
        banner: String = "COMPLETE",
        title: String = "Song Title",
        chart: String = "MXM 18.3",
        level: String = "",
        chain: Int = 700,
        score: Int = judgments.score
    ): SDVXResultParse {
        val texts = mapOf(
            "score_now" to "%08d".format(score), "difficulty_label" to chart, "level" to level,
            "clear_type" to banner, "rate_type" to gauge, "max_chain" to chain.toString(),
            "rate_value" to "85.0%", "song_title" to title
        )
        val regions = (values(judgments).mapValues { it.value.toString() } + texts).map { (label, text) ->
            DetectedRegion(label, text, RegionBox(0.0, 0.0, 0.0, 0.0), 1f)
        }
        return SDVXResultParser.parse(
            regions,
            listOf(
                SDVXSongCandidate("Song Title", mapOf("m" to "18")),
                SDVXSongCandidate("Another Chart", mapOf("m" to "17")),
                SDVXSongCandidate("[E]", mapOf("m" to "17"))
            )
        )
    }
}
