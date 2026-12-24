package com.tsubuzaki.djdxgo.data.sessions

import com.tsubuzaki.djdxgo.data.SongTitleMatcher
import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.editRatio
import com.tsubuzaki.djdxgo.data.sdvx.SDVXClearType
import com.tsubuzaki.djdxgo.data.sdvx.SDVXDifficulty
import kotlin.math.abs

class SDVXSongCandidate(
    override val title: String,
    val levels: Map<String, String> = emptyMap(),
    val key: String = SongTitleMatcher.key(title)
) : SuggestibleSong {
    override val compact: String by lazy { title.compact }
}

data class SDVXResultParse(
    val songTitle: String? = null,
    val isSongMatched: Boolean = false,
    val difficulty: SDVXDifficulty? = null,
    val level: String = "",
    val score: Int = 0,
    val exScore: Int = 0,
    val judgements: SDVXJudgements = SDVXJudgements(),
    val maxChain: Int = 0,
    val clearType: SDVXClearType? = null,
    val confidence: Double = 0.0
)

object SDVXResultParser {
    private class Label(val difficulty: SDVXDifficulty?, val levels: List<String>)

    private class TitleMatch(val song: SDVXSongCandidate?, val confidence: Double)

    internal class ChartWord(val difficulty: SDVXDifficulty?, val ratio: Double, val rest: String)

    private enum class Banner { COMPLETE, ULTIMATECHAIN, PERFECT, CRASH, TRACKCRASH }

    private enum class Gauge { EFFECTIVE, EXCESSIVE, MAXXIVE, PERMISSIVE, BLASTIVE }

    fun parse(regions: List<DetectedRegion>, songs: List<SDVXSongCandidate>): SDVXResultParse {
        if (regions.isEmpty()) return SDVXResultParse()
        val texts = regions.asReversed().associate { it.label to it.text }
        val values = texts.mapNotNull { (label, text) -> text.toIntOrNull()?.let { label to it } }.toMap()

        val solution = SDVXJudgementSolver.solve(
            values, headlineNumber(texts["score_now"], 8), isCrash(banner(texts["clear_type"]))
        )
        val judgements = solution?.judgements ?: SDVXJudgements()
        val total = judgements.total
        val exScore = if (judgements.sCritical > 0) {
            SDVXJudgementSolver.exScore(values, judgements, headlineNumber(texts["ex_score"], 5))
        } else {
            0
        }
        val maxChain = if (total > 0 && judgements.error == 0) {
            total
        } else {
            values["max_chain"]?.takeIf { total == 0 || it <= total } ?: 0
        }
        val clearType = clearType(
            texts["clear_type"], texts["rate_type"], texts["rate_value"], judgements,
            isReliable = (solution?.confidence ?: 0.0) >= 0.7
        )

        val label = chartLabel(texts["difficulty_label"].orEmpty(), texts["level"])
        val title = matchTitle(texts["song_title"], label, songs)
        val readLevel = label.levels.firstOrNull().orEmpty()
        val (difficulty, level) = title.song?.let { resolveChart(label.difficulty, readLevel, label.levels, it.levels) }
            ?: (label.difficulty to readLevel)

        val hits = total - judgements.error
        val isChainPlausible = maxChain <= hits && maxChain.toLong() * (judgements.error + 1) >= hits
        val isChartRead = label.difficulty != null && level.isNotEmpty()
        val confidence = minOf(solution?.confidence ?: 0.0, title.confidence)
        return SDVXResultParse(
            songTitle = title.song?.title ?: texts["song_title"]?.substringBefore("\n"),
            isSongMatched = title.song != null,
            difficulty = difficulty,
            level = level,
            score = solution?.score ?: 0,
            exScore = exScore,
            judgements = judgements,
            maxChain = maxChain,
            clearType = clearType,
            confidence = if (isChartRead && clearType != null && isChainPlausible) confidence else minOf(confidence, 0.5)
        )
    }

    // MARK: Chart

    private fun chartLabel(text: String, digits: String?): Label {
        val match = difficulty(text)
        val rest = match.rest.map { digitConfusions[it] ?: it }.joinToString("")
        val bare = if (match.difficulty == null) bareLevel(text) else null
        val (decimals, integers) = listOfNotNull(level(rest), bare).partition { "." in it }
        return Label(match.difficulty, listOfNotNull(digits?.let(::level)) + decimals + integers)
    }

    internal fun difficulty(text: String): ChartWord {
        val words = latinized(text).replace(",", ".").replace("W", "VV").split(" ")
        var best = ChartWord(null, 0.5, "")
        for (index in words.indices) {
            val letters = words[index].take(3)
            if (letters.length != 3) continue
            for (difficulty in SDVXDifficulty.entries) {
                val ratio = editRatio(letters, difficulty.abbreviation)
                if (ratio < best.ratio) {
                    best = ChartWord(difficulty, ratio, words.drop(index).joinToString("").drop(3))
                }
            }
        }
        return best
    }

    internal fun bareLevel(text: String): String? = text.split(" ").lastOrNull { "." in it }?.let(::level)

    private fun level(text: String): String? {
        val digits = text.filter { it in '0'..'9' }
        val whole = digits.take(2).toIntOrNull()?.takeIf { it in 1..20 } ?: return null
        return when {
            digits.length <= 2 -> whole.toString()
            digits.length == 3 -> "$whole.${digits.last()}"
            else -> null
        }
    }

    private fun resolveChart(
        read: SDVXDifficulty?,
        level: String,
        readings: List<String>,
        levels: Map<String, String>
    ): Pair<SDVXDifficulty?, String> {
        val difficulty = read ?: levels.filterValues { wholeLevel(it) == wholeLevel(level) }.keys.singleOrNull()
            ?.takeIf { level.isNotEmpty() }
            ?.let { slot -> slotDifficulties.firstOrNull { it.sdvxInSlot == slot } }
        val known = difficulty?.let { levels[it.sdvxInSlot] } ?: return difficulty to level
        val knownWhole = wholeLevel(known)
        val readWhole = wholeLevel(level)
        val reading = readings.firstOrNull { wholeLevel(it) == knownWhole }
        val resolved = when {
            reading != null -> reading
            knownWhole != null && readWhole != null && abs(knownWhole - readWhole) > 1 -> known
            else -> level
        }
        val isKnown = "." !in resolved && (resolved.isEmpty() || wholeLevel(resolved) == knownWhole)
        return difficulty to if (isKnown) known else resolved
    }

    internal fun wholeLevel(level: String): Int? = level.toDoubleOrNull()?.toInt()

    // MARK: Title

    private fun matchTitle(text: String?, label: Label, songs: List<SDVXSongCandidate>): TitleMatch {
        class Ranked(val song: SDVXSongCandidate, val ratio: Double, val cost: Double)

        val needles = text.orEmpty().split("\n").map(SongTitleMatcher::key).filter { it.isNotEmpty() }.toSet()
        if (needles.isEmpty()) return TitleMatch(null, 0.0)
        val readings = label.levels.mapNotNull(::wholeLevel).toSet()

        val ranked = songs.mapNotNull { song ->
            if (song.key.isEmpty()) return@mapNotNull null
            val ratio = needles.minOf { distance(it, song.key) }
            if (ratio > 0.4) return@mapNotNull null
            val known = label.difficulty?.let { song.levels[it.sdvxInSlot] }?.let(::wholeLevel)
            val adjustment = when {
                readings.isEmpty() || label.difficulty == null -> 0.0
                known != null -> if (known in readings) -0.1 else 0.1
                song.levels.isNotEmpty() -> 0.05
                else -> 0.0
            }
            Ranked(song, ratio, ratio + adjustment)
        }.sortedWith(compareBy({ it.cost }, { it.song.title }))
        val best = ranked.firstOrNull()?.takeIf { it.cost <= 0.3 } ?: return TitleMatch(null, 0.3)
        val isAmbiguous = ranked.getOrNull(1)?.let {
            it.cost - best.cost < 0.04 && it.song.key != best.song.key
        } ?: false
        val isUnsupported = best.song.key.length == 1 && best.cost >= best.ratio
        return TitleMatch(best.song, if (isAmbiguous || isUnsupported) 0.5 else 1 - best.ratio)
    }

    private fun distance(needle: String, title: String): Double {
        if (needle == title) return 0.0
        val shorter = minOf(needle.length, title.length)
        val longer = maxOf(needle.length, title.length)
        if (shorter >= 6 && needle.length < title.length &&
            editRatio(title.take(needle.length), needle) <= 0.1
        ) {
            return 0.2
        }
        if ((longer - shorter).toDouble() / longer > 0.4) return 1.0
        return editRatio(needle, title)
    }

    // MARK: Clear Type

    private fun clearType(
        bannerText: String?,
        gaugeText: String?,
        rate: String?,
        judgements: SDVXJudgements,
        isReliable: Boolean
    ): SDVXClearType? {
        val banner = banner(bannerText)
        val gauge = gauge(gaugeText)
        if (isCrash(banner)) return SDVXClearType.PLAYED
        if (isReliable && judgements.total > 0 && judgements.error == 0) {
            return if (judgements.near == 0) SDVXClearType.PERFECT_ULTIMATE_CHAIN else SDVXClearType.ULTIMATE_CHAIN
        }
        if (banner == Banner.PERFECT) return SDVXClearType.PERFECT_ULTIMATE_CHAIN
        if (banner == Banner.ULTIMATECHAIN) return SDVXClearType.ULTIMATE_CHAIN
        if (banner == null) {
            val percentage = rate?.filter { it in '0'..'9' || it == '.' }?.toDoubleOrNull()
            if (percentage == null || gauge == null) return null
            if (if (gauge == Gauge.EFFECTIVE) percentage < 70 else percentage <= 0) return SDVXClearType.PLAYED
        }
        return when (gauge) {
            Gauge.EXCESSIVE -> SDVXClearType.EXCESSIVE_COMPLETE
            Gauge.MAXXIVE -> SDVXClearType.MAXXIVE_COMPLETE
            Gauge.EFFECTIVE, Gauge.PERMISSIVE, Gauge.BLASTIVE -> SDVXClearType.COMPLETE
            null -> null
        }
    }

    internal fun isGauge(text: String): Boolean = gauge(text) != null

    internal fun hasBanner(text: String): Boolean = banner(text) != null

    internal fun needsGauge(text: String): Boolean = banner(text).let { it == null || it == Banner.COMPLETE }

    private fun isCrash(banner: Banner?) = banner == Banner.CRASH || banner == Banner.TRACKCRASH

    private fun banner(text: String?): Banner? = closest(text, Banner.entries)

    private fun gauge(text: String?): Gauge? = closest(text?.substringBefore(" "), Gauge.entries)

    private fun <Word : Enum<Word>> closest(text: String?, words: List<Word>): Word? {
        val letters = latinized(text ?: return null).filter(Char::isLetter)
        if (letters.length < 4) return null
        return words.map { it to editRatio(letters, it.name) }.filter { it.second <= 0.34 }.minByOrNull { it.second }?.first
    }

    // MARK: Characters

    private fun latinized(text: String): String =
        text.replace('ı', '1').uppercase().map { lookalikes[it] ?: it }.joinToString("")

    private fun headlineNumber(text: String?, count: Int): Int? {
        val digits = text.orEmpty().filter { it != ' ' }.map { digitConfusions[it] ?: it }.filter { it in '0'..'9' }
        return if (digits.size in count - 1..count) digits.joinToString("").toInt() else null
    }

    private val slotDifficulties = listOf(
        SDVXDifficulty.NOVICE, SDVXDifficulty.ADVANCED, SDVXDifficulty.EXHAUST,
        SDVXDifficulty.MAXIMUM, SDVXDifficulty.ULTIMATE
    )

    private val lookalikes = mapOf(
        'А' to 'A', 'В' to 'B', 'Е' to 'E', 'Н' to 'H', 'І' to 'I', 'К' to 'K', 'М' to 'M', 'О' to 'O',
        'Р' to 'P', 'С' to 'C', 'Т' to 'T', 'Х' to 'X', '×' to 'X', 'Б' to '6'
    )

    private val digitConfusions = mapOf(
        'O' to '0', 'o' to '0', 'D' to '0', 'Q' to '0', 'I' to '1', 'l' to '1', '|' to '1', 'Z' to '2',
        'S' to '5', 's' to '5', 'B' to '8', 'G' to '6', 'g' to '9', 'q' to '9', 'A' to '4'
    )
}
