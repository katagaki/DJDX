package com.tsubuzaki.djdxgo.data.sessions

import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.editRatio
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXDJLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import java.text.Normalizer
import kotlin.math.abs
import kotlin.math.floor

class IIDXSongCandidate(
    val id: Long,
    override val title: String,
    val playType: IIDXPlayType,
    val difficulties: Map<IIDXLevel, Int>,
    val noteCounts: Map<IIDXLevel, Int> = emptyMap(),
    val artist: String = ""
) : SuggestibleSong {
    override val compact: String = title.compact
    val visualTitle: String =
        if (title.any { it in "ΛΠΙΣ0" }) {
            title.replace('Λ', 'A').replace('Π', 'N').replace('Ι', 'I').replace('Σ', 'Z').replace('0', 'O').compact
        } else {
            compact
        }
    val artistCompact: String by lazy { artist.compact }

    fun matchesChart(level: IIDXLevel?, difficulty: Int, playType: IIDXPlayType): Boolean =
        this.playType == playType && level != null && difficulties[level] == difficulty
}

data class IIDXResultParse(
    var songTitle: String? = null,
    var matchedSongID: Long? = null,
    var level: IIDXLevel? = null,
    var difficulty: Int = 0,
    var playType: IIDXPlayType = IIDXPlayType.SINGLE,
    var exScore: Int = 0,
    var perfectGreat: Int = 0,
    var great: Int = 0,
    var good: Int = 0,
    var bad: Int = 0,
    var poor: Int = 0,
    var miss: Int = 0,
    var clearType: String = IIDXClearType.NO_PLAY.value,
    var djLevel: String = IIDXDJLevel.NONE.value,
    var confidence: Double = 0.0
)

object IIDXResultParser {
    private const val NEAR_CHART_THRESHOLD = 0.40
    private const val CHART_CATEGORY_THRESHOLD = 0.28
    private const val WIDE_TITLE_THRESHOLD = 0.34

    private val grades = listOf("AAA", "AA", "A", "B", "C", "D", "E", "F")
    private val whitespace = Regex("[ \\t\\n]")
    private val bracketMismatch = Regex("「([^「」『』]+)』")
    private val doubleBadge = Regex("\\bDP\\b")
    private val threeBarTitle = Regex("^[≡三=川][+十][≡三=川]$")

    private val levelKeywords = listOf(
        "LEGGENDARIA" to IIDXLevel.LEGGENDARIA,
        "EGGENDARIA" to IIDXLevel.LEGGENDARIA,
        "ANOTHER" to IIDXLevel.ANOTHER,
        "HYPER" to IIDXLevel.HYPER,
        "NORMAL" to IIDXLevel.NORMAL,
        "BEGINNER" to IIDXLevel.BEGINNER
    )

    private val clearTypeKeywords = listOf(
        "NOPLAY" to IIDXClearType.NO_PLAY,
        "FULLCOMBO" to IIDXClearType.FULL_COMBO_CLEAR,
        "FULLCONBO" to IIDXClearType.FULL_COMBO_CLEAR,
        "FCOMBO" to IIDXClearType.FULL_COMBO_CLEAR,
        "EXHARD" to IIDXClearType.EX_HARD_CLEAR,
        "EXHCLEAR" to IIDXClearType.EX_HARD_CLEAR,
        "EXCLEAR" to IIDXClearType.EX_HARD_CLEAR,
        "HARDCLEAR" to IIDXClearType.HARD_CLEAR,
        "HCLEAR" to IIDXClearType.HARD_CLEAR,
        "EASYCLEAR" to IIDXClearType.EASY_CLEAR,
        "ECLEAR" to IIDXClearType.EASY_CLEAR,
        "CCLEAR" to IIDXClearType.EASY_CLEAR,
        "ASSIST" to IIDXClearType.ASSIST_CLEAR,
        "ACLEAR" to IIDXClearType.ASSIST_CLEAR,
        "AGLEAR" to IIDXClearType.ASSIST_CLEAR,
        "FAILED" to IIDXClearType.FAILED,
        "FAILE" to IIDXClearType.FAILED,
        "NORMALCLEAR" to IIDXClearType.CLEAR,
        "NCLEAR" to IIDXClearType.CLEAR
    )

    fun parse(regions: List<DetectedRegion>, songs: List<IIDXSongCandidate>): IIDXResultParse {
        val byLabel = regions.associate { it.label to it.text }
        fun text(label: String): String? = byLabel[label]?.trim()?.takeIf { it.isNotEmpty() }
        fun headline(label: String): Int? = headlineNumber(text(label))

        val parse = IIDXResultParse()
        var hits = 0

        val style = text("play_style")
        parse.playType = if (style != null) {
            detectPlayType(style)
        } else {
            detectPlayType(text("difficulty_label"), text("stage_label"), text("notes_count"))
        }
        var ocrDifficulty = 0
        detectChart(text("difficulty_label"))?.let { (level, difficulty) ->
            parse.level = level
            ocrDifficulty = difficulty
            parse.difficulty = if (isPlausible(difficulty, level, parse.playType, songs)) difficulty else 0
        }

        var noteRange: IntRange? = null
        val poorCount = headline("judge_poor")
        val badCount = headline("judge_bad")
            ?: poorCount?.let { poor -> headline("miss_count_now")?.minus(poor) }
        val score = headline("score_now")
        var early = headline("judge_pgreat") to headline("judge_great")
        if (score != null) early = reconcileJudges(score, null, early.first, early.second)
        val good = headline("judge_good")
        val (earlyPerfect, earlyGreat) = early
        if (earlyPerfect != null && earlyPerfect >= 0 && earlyGreat != null && earlyGreat >= 0 && good != null &&
            badCount != null && badCount >= 0 && poorCount != null &&
            listOf(earlyPerfect, earlyGreat, good, badCount, poorCount).all { it < 10000 } &&
            2 * earlyPerfect + earlyGreat == score
        ) {
            val minimum = earlyPerfect + earlyGreat + good + badCount
            noteRange = minimum..minimum + poorCount
        }
        val observedNotes = headline("notes_count")
        val (matched, rawTitle) = resolveTitle(
            text("song_title"), text("song_artist"), songs, observedNotes, noteRange,
            parse.level, parse.difficulty, parse.playType
        )
        val chartMatch = matched?.takeIf { it.playType == parse.playType }
        if (matched != null) {
            parse.songTitle = matched.title
            parse.matchedSongID = matched.id
            if (parse.level == null && chartMatch != null) {
                val levels = chartMatch.noteCounts.filterValues { it == observedNotes }.keys
                if (levels.size == 1) {
                    parse.level = levels.first()
                } else if (noteRange != null) {
                    chartMatch.noteCounts.filterValues { it in noteRange }.keys.singleOrNull()?.let { parse.level = it }
                }
            }
            parse.level?.let { level -> chartMatch?.difficulties?.get(level) }?.let { parse.difficulty = it }
            hits += 1
        } else if (rawTitle != null) {
            parse.songTitle = rawTitle
        }

        if (ocrDifficulty == 1 && (parse.level == IIDXLevel.ANOTHER || parse.level == IIDXLevel.LEGGENDARIA) &&
            chartMatch?.difficulties?.get(parse.level) == null
        ) {
            parse.difficulty = 11
        }
        if (parse.level != null) hits += 1

        var isClearTypeAmbiguous = false
        text("clear_type_now")?.let(::clearTypeOf)?.let { (value, ambiguous) ->
            parse.clearType = value.value
            isClearTypeAmbiguous = ambiguous
            hits += 1
        }

        val chartNotes = parse.level?.let { chartMatch?.noteCounts?.get(it) }
        val notes = chartNotes ?: observedNotes
        if (score != null) {
            parse.exScore = sanitizedScore(score)
            hits += 1
        }
        val missRead = headline("miss_count_now")
        if (missRead != null) {
            parse.miss = missRead
            hits += 1
        }
        val perfectRead = headline("judge_pgreat")
        val greatRead = headline("judge_great")
        var (perfect, great) = reconcileJudges(parse.exScore, notes, perfectRead, greatRead)
        val truncated = perfect
        if (notes != null && truncated != null && truncated > 0 && great == null &&
            parse.exScore - truncated > notes && parse.exScore <= notes * 2
        ) {
            (parse.exScore - notes..parse.exScore / 2)
                .filter { it.toString().endsWith(truncated.toString()) }
                .singleOrNull()
                ?.let {
                    perfect = it
                    great = parse.exScore - 2 * it
                }
        }
        perfect?.let { parse.perfectGreat = it; hits += 1 }
        great?.let { parse.great = it; hits += 1 }
        good?.let { parse.good = it }
        val badRead = headline("judge_bad")
        badRead?.let { parse.bad = it }
        poorCount?.let { parse.poor = it }

        if (poorCount == null && badRead != null && parse.miss >= parse.bad && parse.miss < 10000) {
            parse.poor = parse.miss - parse.bad
        }
        if (chartNotes != null && perfect != null && great != null &&
            parse.clearType == IIDXClearType.FULL_COMBO_CLEAR.value && good == null &&
            parse.exScore == 2 * parse.perfectGreat + parse.great &&
            parse.perfectGreat + parse.great <= chartNotes && parse.miss == 0
        ) {
            parse.good = chartNotes - parse.perfectGreat - parse.great
        }
        if (badRead == null && poorCount != null && parse.miss >= parse.poor && parse.miss < 10000) {
            parse.bad = parse.miss - parse.poor
        }

        val breaks = headline("combo_break")
        if (chartNotes != null && breaks != null && breaks >= parse.bad && breaks <= parse.miss &&
            parse.exScore == 2 * parse.perfectGreat + parse.great &&
            parse.clearType != IIDXClearType.FAILED.value && text("clear_type_now") != null
        ) {
            val expected = chartNotes - parse.perfectGreat - parse.great - breaks
            val judged = parse.perfectGreat + parse.great + parse.good
            if (judged + parse.miss < chartNotes && parse.good > 0 && expected / 10 == parse.good) {
                parse.good = expected
            } else if (judged + parse.bad > chartNotes && expected >= 0 && parse.good == parse.great &&
                observedNotes == chartNotes && parse.miss == parse.bad + parse.poor
            ) {
                parse.good = expected
            }
        }

        val areJudgesVerified = parse.exScore > 0 && perfectRead != null && greatRead != null &&
            parse.exScore == 2 * parse.perfectGreat + parse.great
        val derived = notes?.takeIf { areNotesPlausible(it, parse) }?.let { derivedDJLevel(parse.exScore, it) }
        val judged = parse.perfectGreat + parse.great + parse.good + parse.bad
        val areNotesVerified = notes != null && notes in judged..judged + parse.poor
        val boundedGrade = noteRange?.let { range ->
            if ("CLEAR" !in parse.clearType || parse.good <= 0 ||
                (parse.miss != parse.bad + parse.poor && missRead != null)
            ) {
                return@let null
            }
            derivedDJLevel(parse.exScore, range.last)?.takeIf { it == derivedDJLevel(parse.exScore, range.first) }
        }
        val classified = text("dj_level_now")?.let(::gradeOf)
        val derivedGrade = derived ?: boundedGrade
        val isDerivedTrusted = areJudgesVerified &&
            (chartNotes != null || areNotesVerified || (derived == null && boundedGrade != null))
        val grade = if (isDerivedTrusted && derivedGrade != null) derivedGrade else classified ?: derivedGrade
        val hasGradeConflict = !(isDerivedTrusted && derivedGrade != null) && classified != null &&
            derivedGrade != null && gradeDistance(classified, derivedGrade) > 1
        if (grade != null) {
            parse.djLevel = grade
            hits += 1
        }

        parse.confidence = minOf(1.0, (hits + if (areJudgesVerified) 1.0 else 0.0) / 8.0)
        if (hasGradeConflict || isClearTypeAmbiguous) parse.confidence = minOf(parse.confidence, 0.5)
        return parse
    }

    fun heal(parse: IIDXResultParse): IIDXResultParse = parse.copy().apply {
        if (exScore == 0 && perfectGreat + great > 0) {
            exScore = 2 * perfectGreat + great
        } else if (exScore > 0 && great == 0 && perfectGreat > 0 && exScore - 2 * perfectGreat >= 0) {
            great = exScore - 2 * perfectGreat
        } else if (exScore > 0 && perfectGreat == 0 && great > 0 && exScore - great >= 0 && (exScore - great) % 2 == 0) {
            perfectGreat = (exScore - great) / 2
        }
        if (miss == 0 && bad + poor > 0) miss = bad + poor
    }

    // region Numbers

    private fun sanitizedScore(value: Int): Int = if (value in 10000..99999 && value % 10 == 1) value / 10 else value

    private fun reconcileJudges(exScore: Int, notes: Int?, perfect: Int?, great: Int?): Pair<Int?, Int?> {
        if (exScore <= 0) return perfect to great
        fun fits(total: Int) = notes == null || total <= notes
        if (perfect != null && great == null) {
            val derived = exScore - 2 * perfect
            if (derived >= 0 && fits(perfect + derived)) return perfect to derived
        } else if (great != null && perfect == null) {
            val remainder = exScore - great
            if (remainder >= 0 && remainder % 2 == 0 && fits(remainder / 2 + great)) return remainder / 2 to great
        }
        return perfect to great
    }

    private fun areNotesPlausible(notes: Int, parse: IIDXResultParse): Boolean {
        val judges = listOf(parse.perfectGreat, parse.great, parse.good, parse.bad)
        return notes > 0 && judges.all { it < 10000 } && notes >= judges.sum()
    }

    private fun gradeDistance(lhs: String, rhs: String): Int {
        val left = IIDXDJLevel.sortIndex(lhs)
        val right = IIDXDJLevel.sortIndex(rhs)
        return if (left < 0 || right < 0) 0 else abs(left - right)
    }

    private fun derivedDJLevel(exScore: Int, notes: Int): String? {
        if (exScore <= 0 || notes <= 0 || exScore > notes * 2) return null
        val rate = exScore.toDouble() / (notes * 2)
        return when {
            rate >= 8.0 / 9.0 -> IIDXDJLevel.AAA
            rate >= 7.0 / 9.0 -> IIDXDJLevel.AA
            rate >= 6.0 / 9.0 -> IIDXDJLevel.A
            rate >= 5.0 / 9.0 -> IIDXDJLevel.B
            rate >= 4.0 / 9.0 -> IIDXDJLevel.C
            rate >= 3.0 / 9.0 -> IIDXDJLevel.D
            rate >= 2.0 / 9.0 -> IIDXDJLevel.E
            else -> IIDXDJLevel.F
        }.value
    }

    private fun headlineNumber(text: String?): Int? =
        text?.lineSequence()?.filter { it.isNotEmpty() }?.firstNotNullOfOrNull(::digits)

    private fun digits(text: String): Int? {
        val mapped = text.uppercase().replace(" ", "").map(::confusedDigit).joinToString("")
        val best = Regex("[0-9]+").findAll(mapped).map { it.value }.maxByOrNull { it.length } ?: return null
        return if (best.length > 5) null else best.toInt()
    }

    private fun confusedDigit(character: Char): Char = when (character) {
        'I', 'L', '|' -> '1'
        'O', 'Q' -> '0'
        'S' -> '5'
        'B' -> '8'
        'Z' -> '2'
        'G' -> '9'
        else -> character
    }

    // endregion

    // region Title

    private fun resolveTitle(
        titleText: String?,
        artist: String?,
        songs: List<IIDXSongCandidate>,
        notes: Int?,
        noteRange: IntRange?,
        level: IIDXLevel?,
        difficulty: Int,
        playType: IIDXPlayType
    ): Pair<IIDXSongCandidate?, String?> {
        val rawTitle = titleText?.let(::rawTitleCandidate)
        if (songs.isEmpty()) return null to rawTitle

        val (pool, threshold) = candidatePool(songs, level, difficulty, playType)
        val needles = titleNeedles(titleText.orEmpty())
        val isObscured = rawTitle?.uppercase() == "FAILED"
        val rawCount = rawTitle?.length ?: 0
        val hasChart = level != null && difficulty > 0

        fun fitsRange(song: IIDXSongCandidate, range: IntRange) = song.playType == playType &&
            song.noteCounts.any { (key, count) ->
                (level == null || key == level) && count in range &&
                    (difficulty == 0 || song.difficulties[key] == difficulty)
            }

        pool.firstOrNull { it.compact.isNotEmpty() && it.compact in needles }?.let { return it to null }
        if (notes != null && hasChart && isObscured) {
            pool.filter {
                it.matchesChart(level, difficulty, playType) && it.noteCounts[level] == notes && it.title.length == 1
            }.singleOrNull()?.let { return it to null }
        }
        if (noteRange != null && noteRange.first > 0) {
            val compatible = pool.filter { fitsRange(it, noteRange) }
            if (notes != null && rawTitle.isNullOrEmpty() && hasChart) {
                compatible.filter { song ->
                    val count = song.noteCounts[level]
                    song.title.length == 1 && count != null &&
                        (count == notes || (song.title.none(Char::isLetterOrDigit) &&
                            editRatio(count.toString(), notes.toString()) <= 0.25))
                }.singleOrNull()?.let { return it to null }
            }
            if (artist != null && "\n" in artist) {
                val adjacent = titleNeedles(artist).filter { it.length >= 4 }
                compatible.filter { it.compact in adjacent }.singleOrNull()?.let { return it to null }
            }
            compatible.filter { song -> needles.any { isFragment(it, song.compact) } }
                .singleOrNull()?.let { return it to null }
            if (notes != null && notes in noteRange && hasChart) {
                val candidate = compatible.filter { it.noteCounts[level] == notes }.singleOrNull()
                if (candidate != null && songs.none { it.compact in needles } &&
                    (needles.isEmpty() || isObscured || needles.any { resembles(it, candidate.compact, level) })
                ) {
                    return candidate to null
                }
            }
        }
        if (rawTitle != null && threeBarTitle.containsMatchIn(
                Normalizer.normalize(rawTitle.filterNot(Char::isWhitespace), Normalizer.Form.NFKC)
            )
        ) {
            pool.filter { song ->
                song.playType == playType && song.title == "≡+≡" && song.noteCounts.any { (key, value) ->
                    (level == null || level == key) && (difficulty == 0 || song.difficulties[key] == difficulty) &&
                        (noteRange?.contains(value) ?: hasChart)
                }
            }.singleOrNull()?.let { return it to null }
        }
        if (noteRange != null && rawCount <= 1) {
            val glyph = rawTitle.orEmpty().uppercase()
            pool.filter { song ->
                val isGlyph = when (song.title) {
                    "∀" -> glyph in listOf("A", "∀", "Ɐ")
                    "〆" -> level != null && glyph in listOf("", "〆", "メ", "乄")
                    else -> false
                }
                isGlyph && fitsRange(song, noteRange)
            }.singleOrNull()?.let { return it to null }
        }
        val firstArtist = artist?.lineSequence()?.firstOrNull()?.compact
        if (noteRange != null && firstArtist != null && firstArtist.length >= 3 && rawCount <= 3) {
            pool.filter { it.title.length <= 3 && fitsRange(it, noteRange) }.filter {
                it.artistCompact == firstArtist ||
                    (firstArtist.length >= 8 && editRatio(it.artistCompact, firstArtist) <= 0.2)
            }.singleOrNull()?.let { return it to null }
        }
        if (rawTitle != null && (rawTitle.length == 1 || rawTitle.none(Char::isLetterOrDigit))) {
            pool.filter {
                it.playType == playType && it.title == rawTitle &&
                    (difficulty == 0 || (level != null && it.difficulties[level] == difficulty))
            }.singleOrNull()?.let { return it to null }
        }
        if (notes != null && notes > 0 && level != null) {
            matchByNotes(pool, needles, rawTitle, artist, notes, noteRange, level, difficulty, playType)
                ?.let { return it to null }
        }
        if (needles.isEmpty()) return null to rawTitle
        bestMatch(needles, pool, threshold)?.let { return it to null }
        if (noteRange != null) {
            val possible = pool.filter {
                it.matchesChart(level, difficulty, playType) && (it.noteCounts[level] ?: -1) in noteRange
            }
            possible.filter { song ->
                song.compact.length == 2 && needles.any { it.length == 2 && it.first() == song.compact.first() }
            }.singleOrNull()?.let { return it to null }
            bestMatch(needles.filter { it.length >= 6 }.map { it.reversed() }, possible, 0.45)?.let { return it to null }
        }
        val sameType = songs.filter { it.playType == playType }
        if (sameType.size != pool.size) {
            bestMatch(needles, sameType, WIDE_TITLE_THRESHOLD)?.let { return it to null }
        }
        if (sameType.size != songs.size) {
            bestMatch(needles, songs, WIDE_TITLE_THRESHOLD)?.let { return it to null }
        }
        return null to rawTitle
    }

    private fun isFragment(needle: String, title: String): Boolean {
        if (needle.length >= 5 && needle[0] == needle[1] && title == needle.drop(1)) return true
        if (needle.length >= 3 && needle.any { it.code > 127 } && title.endsWith(needle)) return true
        if (needle.length >= 7 && abs(title.length - needle.length) <= 1 && editRatio(title, needle) <= 0.15) return true
        if (needle.length < 6 || title.length <= needle.length) return false
        val words = needle.split(Regex("[^\\p{L}\\p{N}]+"))
        if (words.count { it.length >= 3 && it in title } >= 2) return true
        return needle in title || needle.dropLast(1) in title ||
            editRatio(title.takeLast(needle.length), needle) <= 0.2 ||
            editRatio(title.takeLast(needle.length - 1), needle.dropLast(1)) <= 0.15
    }

    private fun resembles(needle: String, title: String, level: IIDXLevel?): Boolean =
        needle.length >= 5 && (
            needle.length == title.length ||
                (needle.length >= 10 && title.length >= 10 && needle.endsWith(title.take(3).reversed())) ||
                (level == IIDXLevel.LEGGENDARIA && needle.any { it in title } && editRatio(needle, title) <= 0.8)
            )

    private fun matchByNotes(
        pool: List<IIDXSongCandidate>,
        needles: List<String>,
        rawTitle: String?,
        artist: String?,
        notes: Int,
        noteRange: IntRange?,
        level: IIDXLevel,
        difficulty: Int,
        playType: IIDXPlayType
    ): IIDXSongCandidate? {
        val sameNotes = pool.filter { it.playType == playType && it.noteCounts[level] == notes }
        val chart = sameNotes.filter { it.difficulties[level] == difficulty }
        val isInRange = noteRange != null && notes in noteRange
        val rawCount = rawTitle?.length ?: 0
        val artistCompact = artist?.compact
        if (artistCompact != null && artistCompact.length >= 3) {
            chart.filter {
                it.artistCompact == artistCompact ||
                    (artistCompact.length >= 5 && editRatio(it.artistCompact, artistCompact) <= 0.20)
            }.singleOrNull()?.let { return it }
        }
        if (isInRange) {
            chart.filter { song ->
                val name = song.compact.replace("æ", "ae").filter(Char::isLetterOrDigit)
                needles.any { needle ->
                    val letters = needle.filter(Char::isLetterOrDigit)
                    letters.length >= 7 && editRatio(letters, name) <= 0.35
                }
            }.singleOrNull()?.let { return it }
            chart.filter { song ->
                needles.any { needle ->
                    val prefix = needle.takeWhile(Char::isLetterOrDigit)
                    prefix.length >= 2 && isKanjiTitle(prefix) && song.compact.startsWith(prefix)
                }
            }.singleOrNull()?.let { return it }
            val kanjiLengths = needles.filter(::isKanjiTitle).map { it.length }.toSet()
            chart.filter { it.title.length in kanjiLengths && isKanjiTitle(it.title) }.singleOrNull()?.let { return it }
            chart.singleOrNull()?.let {
                if ((it.title.length <= 3 || it.title.none(Char::isLetterOrDigit)) && rawCount <= 3) return it
            }
            if (!rawTitle.isNullOrEmpty() && rawTitle.compact == artistCompact) {
                sameNotes.singleOrNull()?.let { return it }
            }
        }
        sameNotes.filter { song -> needles.any { song.compact.startsWith(it) } }.singleOrNull()?.let { return it }
        if (needles.isEmpty()) {
            val short = chart.filter { it.compact.length == 1 }.singleOrNull()
            if (short != null && (chart.size == 1 || artistCompact?.isEmpty() == false)) return short
            return null
        }
        bestMatch(needles, sameNotes, 0.55)?.let { return it }
        val length = needles.singleOrNull()?.length
        if (isInRange && sameNotes.size > 1 && length != null && length >= 5) {
            return sameNotes.filter { abs(it.compact.length - length) <= 2 }
                .singleOrNull()?.takeIf { it.compact.length == length }
        }
        return null
    }

    private fun candidatePool(
        songs: List<IIDXSongCandidate>,
        level: IIDXLevel?,
        difficulty: Int,
        playType: IIDXPlayType
    ): Pair<List<IIDXSongCandidate>, Double> {
        if (level == null) return songs to CHART_CATEGORY_THRESHOLD
        val category = songs.filter { it.playType == playType && it.difficulties[level] != null }
        if (difficulty > 0) {
            val near = category.filter { abs(it.difficulties.getValue(level) - difficulty) <= 1 }
            if (near.isNotEmpty()) return near to NEAR_CHART_THRESHOLD
        }
        return category.ifEmpty { songs } to CHART_CATEGORY_THRESHOLD
    }

    private fun bestMatch(
        needles: List<String>,
        pool: List<IIDXSongCandidate>,
        threshold: Double
    ): IIDXSongCandidate? {
        for (needle in needles) {
            pool.firstOrNull { it.compact == needle || it.visualTitle == needle }?.let { return it }
        }
        var best: IIDXSongCandidate? = null
        var bestScore = Double.MAX_VALUE
        for (needle in needles) {
            if (needle.length < 3) continue
            for (song in pool) {
                if (song.compact.length < 2) continue
                val score = matchScore(needle, song.compact, threshold)
                    ?: song.visualTitle.takeIf { it != song.compact }?.let { matchScore(needle, it, threshold) }
                    ?: continue
                if (score < bestScore) {
                    best = song
                    bestScore = score
                }
            }
        }
        return best
    }

    private fun matchScore(needle: String, candidate: String, threshold: Double): Double? {
        val longest = maxOf(needle.length, candidate.length)
        val drift = abs(needle.length - candidate.length).toDouble() / longest
        if (needle in candidate || candidate in needle) return drift.takeIf { it <= 0.5 }
        if (drift > 0.4) return null
        val distance = levenshtein(needle, candidate, floor(threshold * longest + 1e-9).toInt()) ?: return null
        val ratio = distance.toDouble() / longest
        return if (ratio <= threshold) 1.0 + ratio else null
    }

    private fun levenshtein(lhs: String, rhs: String, maxDistance: Int): Int? {
        if (abs(lhs.length - rhs.length) > maxDistance) return null
        var previous = IntArray(rhs.length + 1) { it }
        var current = IntArray(rhs.length + 1)
        for (row in 1..lhs.length) {
            current[0] = row
            var rowMinimum = row
            for (column in 1..rhs.length) {
                val cost = if (lhs[row - 1] == rhs[column - 1]) 0 else 1
                val value = minOf(previous[column] + 1, current[column - 1] + 1, previous[column - 1] + cost)
                current[column] = value
                if (value < rowMinimum) rowMinimum = value
            }
            if (rowMinimum > maxDistance) return null
            previous = current.also { current = previous }
        }
        return previous[rhs.length].takeIf { it <= maxDistance }
    }

    private fun isKanjiTitle(title: String): Boolean =
        title.isNotEmpty() && title.codePoints().allMatch(Character::isIdeographic)

    private fun titleNeedles(text: String): List<String> =
        (text.lines().filter { it.isNotEmpty() } + text)
            .map { bracketMismatch.replace(it, "「$1」").compact }
            .filter { it.length >= 2 }
            .distinct()

    private fun rawTitleCandidate(text: String): String =
        text.lines().map { it.trim() }.filter { it.isNotEmpty() }.maxByOrNull { it.length } ?: text.trim()

    // endregion

    // region Chart and value maps

    private fun detectPlayType(vararg texts: String?): IIDXPlayType {
        val joined = texts.filterNotNull().joinToString(" ").uppercase()
        return if ("DOUBLE" in joined || doubleBadge.containsMatchIn(joined)) IIDXPlayType.DOUBLE else IIDXPlayType.SINGLE
    }

    private fun isPlausible(
        difficulty: Int,
        level: IIDXLevel,
        playType: IIDXPlayType,
        songs: List<IIDXSongCandidate>
    ): Boolean {
        if (difficulty <= 0) return false
        val minimum = songs.filter { it.playType == playType }.mapNotNull { it.difficulties[level] }.minOrNull()
        return minimum == null || difficulty >= minimum
    }

    private fun detectChart(text: String?): Pair<IIDXLevel, Int>? {
        if (text == null) return null
        val upper = text.uppercase()
        val level = levelKeywords.firstOrNull { it.first in upper }?.second ?: return null
        val parts = text.split(whitespace).filter { it.isNotEmpty() }
        if (parts.takeLast(2) == listOf("I", "I")) return level to 11
        return level to (parts.firstNotNullOfOrNull(::difficultyToken) ?: 0)
    }

    private fun difficultyToken(text: String): Int? {
        val cleaned = text.uppercase().filter(Char::isLetterOrDigit)
        if (cleaned.isEmpty() || cleaned.length > 3) return null
        return cleaned.map(::confusedDigit).joinToString("").toIntOrNull()?.takeIf { it in 1..12 }
    }

    private fun clearTypeOf(text: String): Pair<IIDXClearType, Boolean>? {
        var fallback: Pair<IIDXClearType, Boolean>? = null
        for (line in text.lines().filter { it.isNotEmpty() } + text) {
            val label = clearTypeLabel(line)
            if (label == "WCLEAR" || line.uppercase() == "10-CLEAR" || (label == "CLEAR" && line.startsWith("11"))) {
                return IIDXClearType.HARD_CLEAR to false
            }
            if (label.isEmpty()) continue
            clearTypeKeywords.firstOrNull { it.first in label }?.let { return it.second to false }
            if (fallback == null && "CLEAR" in label) fallback = IIDXClearType.CLEAR to (label != "CLEAR")
        }
        return fallback
    }

    private fun clearTypeLabel(text: String): String = text.uppercase().filter(Char::isLetter)
        .replace("CLEARTYPE", "")
        .replace("CLCAR", "CLEAR")
        .replace("CLEAF", "CLEAR")
        .replace(Regex("CLCA$"), "CLEAR")
        .replace("CUEAR", "CLEAR")

    private fun gradeOf(text: String): String? {
        val components = text.uppercase().split(whitespace)
        return grades.firstOrNull { it in components }
    }

    // endregion
}
