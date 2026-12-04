package com.tsubuzaki.djdxgo.ui.iidx

import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.datastore.preferences.core.Preferences
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.SongTitleIndex
import com.tsubuzaki.djdxgo.data.SongTitleMatcher
import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.external.IIDXSong
import com.tsubuzaki.djdxgo.data.external.TextageChart
import com.tsubuzaki.djdxgo.data.external.TextageChartViewerChart
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXDJLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevelScore
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.data.iidx.IIDXSongRecord
import com.tsubuzaki.djdxgo.data.iidx.IIDXVersion
import com.tsubuzaki.djdxgo.data.settingFlow

enum class IIDXSortMode(val value: String, @StringRes val labelRes: Int) {
    TITLE("title", R.string.scores_sort_title),
    CLEAR_TYPE("clearType", R.string.scores_sort_clear_type),
    DJ_LEVEL("djLevel", R.string.scores_sort_dj_level),
    SCORE_RATE("scoreRate", R.string.scores_sort_score_rate),
    SCORE("score", R.string.scores_sort_score),
    MISS_COUNT("missCount", R.string.scores_sort_miss_count),
    DIFFICULTY("difficulty", R.string.scores_sort_difficulty),
    LAST_PLAY_DATE("lastPlayDate", R.string.scores_sort_last_play_date);

    companion object {
        fun fromValue(value: String): IIDXSortMode =
            entries.firstOrNull { it.value == value } ?: LAST_PLAY_DATE
    }
}

data class IIDXScoreEntry(
    val record: IIDXSongRecord,
    val level: IIDXLevel,
    val score: IIDXLevelScore
)

@Composable
fun <T> rememberSetting(key: Preferences.Key<T>, default: T): State<T> {
    val context = LocalContext.current
    val flow = remember(key) { context.settingFlow(key, default) }
    return flow.collectAsState(initial = default)
}

fun IIDXSong.noteCount(playType: IIDXPlayType, level: IIDXLevel): Int? =
    when (playType) {
        IIDXPlayType.SINGLE -> when (level) {
            IIDXLevel.BEGINNER -> spBeginnerNoteCount
            IIDXLevel.NORMAL -> spNormalNoteCount
            IIDXLevel.HYPER -> spHyperNoteCount
            IIDXLevel.ANOTHER -> spAnotherNoteCount
            IIDXLevel.LEGGENDARIA -> spLeggendariaNoteCount
        }
        IIDXPlayType.DOUBLE -> when (level) {
            IIDXLevel.BEGINNER -> dpBeginnerNoteCount
            IIDXLevel.NORMAL -> dpNormalNoteCount
            IIDXLevel.HYPER -> dpHyperNoteCount
            IIDXLevel.ANOTHER -> dpAnotherNoteCount
            IIDXLevel.LEGGENDARIA -> dpLeggendariaNoteCount
        }
    }

fun scoreRate(score: Int, noteCount: Int?): Float? =
    if (noteCount != null && noteCount > 0) score.toFloat() / (noteCount * 2).toFloat() else null

fun filterAndSortEntries(
    records: List<IIDXSongRecord>,
    songs: Map<String, IIDXSong>,
    playType: IIDXPlayType,
    searchTerm: String,
    levelFilters: Set<String>,
    difficultyFilters: Set<String>,
    clearTypeFilters: Set<String>,
    djLevelFilters: Set<String>,
    versionFilters: Set<String>,
    scoreAvailableOnly: Boolean,
    beginnerHidden: Boolean,
    sortMode: IIDXSortMode,
    sortDescending: Boolean
): List<IIDXScoreEntry> {
    val searchCompact = searchTerm.trim().compact
    val versioned = if (versionFilters.isEmpty()) records else records.filter { it.version in versionFilters }
    val searched = if (searchCompact.isEmpty()) {
        versioned
    } else {
        versioned.filter {
            it.title.compact.contains(searchCompact) || it.artist.compact.contains(searchCompact)
        }
    }

    val entries = searched.flatMap { record ->
        record.playedLevels().mapNotNull { (level, score) ->
            if (level == IIDXLevel.BEGINNER && beginnerHidden) return@mapNotNull null
            if (scoreAvailableOnly && score.score == 0) return@mapNotNull null
            if (levelFilters.isNotEmpty() && level.code !in levelFilters) return@mapNotNull null
            if (difficultyFilters.isNotEmpty() &&
                score.difficulty.toString() !in difficultyFilters
            ) return@mapNotNull null
            if (clearTypeFilters.isNotEmpty() && score.clearType !in clearTypeFilters) return@mapNotNull null
            if (djLevelFilters.isNotEmpty() && score.djLevel !in djLevelFilters) return@mapNotNull null
            IIDXScoreEntry(record, level, score)
        }
    }

    val songsByMatchKey = songs.values.associateBy { SongTitleMatcher.key(it.title) }

    fun rate(entry: IIDXScoreEntry): Float {
        val song = songs[entry.record.title.compact]
            ?: songsByMatchKey[SongTitleMatcher.key(entry.record.title)]
        return scoreRate(
            entry.score.score,
            song?.noteCount(playType, entry.level)
        ) ?: 0f
    }

    val titleComparator = compareBy<IIDXScoreEntry> { it.record.title.compact }
    val comparator = when (sortMode) {
        IIDXSortMode.TITLE -> {
            val base = compareBy<IIDXScoreEntry> { it.record.title.compact }
            if (sortDescending) base.reversed() else base
        }
        IIDXSortMode.CLEAR_TYPE -> compareBy<IIDXScoreEntry> {
            IIDXClearType.clearedIndex(it.score.clearType) == null
        }.then(
            directional(
                compareBy { IIDXClearType.clearedIndex(it.score.clearType) ?: 0 },
                sortDescending,
                titleComparator
            )
        )
        IIDXSortMode.DJ_LEVEL -> directional(
            compareBy { IIDXDJLevel.sortIndex(it.score.djLevel) },
            sortDescending,
            titleComparator
        )
        IIDXSortMode.SCORE_RATE -> directional(compareBy { rate(it) }, sortDescending, titleComparator)
        IIDXSortMode.SCORE -> directional(compareBy { it.score.score }, sortDescending, titleComparator)
        IIDXSortMode.MISS_COUNT -> directional(
            compareBy { it.score.missCount },
            sortDescending,
            titleComparator
        )
        IIDXSortMode.DIFFICULTY -> directional(
            compareBy { it.score.difficulty },
            sortDescending,
            titleComparator
        )
        IIDXSortMode.LAST_PLAY_DATE -> directional(
            compareBy { it.record.lastPlayDate },
            sortDescending,
            titleComparator
        )
    }
    return entries.sortedWith(comparator)
}

private fun directional(
    primary: Comparator<IIDXScoreEntry>,
    descending: Boolean,
    tieBreaker: Comparator<IIDXScoreEntry>
): Comparator<IIDXScoreEntry> =
    (if (descending) primary.reversed() else primary).thenComparing(tieBreaker)

fun unplayedIIDXCatalogRecords(
    playType: IIDXPlayType,
    playedRecords: List<IIDXSongRecord>,
    wikiSongs: List<IIDXSong>,
    chartViewerCharts: List<TextageChartViewerChart>,
    textageCharts: List<TextageChart>
): List<IIDXSongRecord> {
    val playedIndex = SongTitleIndex()
    for (record in playedRecords) {
        val fp = SongTitleMatcher.LevelFingerprint(
            normal = record.normal.difficulty,
            hyper = record.hyper.difficulty,
            another = record.another.difficulty,
            leggendaria = record.leggendaria.difficulty
        )
        playedIndex.insert(record.title, fp)
    }

    fun versionName(raw: Int): String = when (raw) {
        35 -> IIDXVersion.IIDX1ST_STYLE.marketingName
        else -> IIDXVersion.entries.firstOrNull { it.number == raw }?.marketingName ?: ""
    }

    val versionByKey = HashMap<String, String>()
    for (chart in textageCharts) {
        val name = versionName(chart.version)
        val key = SongTitleMatcher.key(chart.title)
        if (name.isNotEmpty() && key.isNotEmpty()) versionByKey[key] = name
    }
    for (chart in chartViewerCharts) {
        val name = versionName(chart.version)
        val key = SongTitleMatcher.key(chart.title)
        if (name.isNotEmpty() && key.isNotEmpty()) versionByKey[key] = name
    }

    fun slot(level: IIDXLevel, difficulty: Int): IIDXLevelScore =
        if (difficulty > 0) {
            IIDXLevelScore(level = level.code, difficulty = difficulty)
        } else {
            IIDXLevelScore()
        }

    fun buildRecord(
        title: String,
        version: String,
        b: Int,
        n: Int,
        h: Int,
        a: Int,
        l: Int
    ): IIDXSongRecord = IIDXSongRecord(
        importGroupID = "",
        version = version,
        title = title,
        playType = playType.value,
        lastPlayDate = 0,
        beginner = slot(IIDXLevel.BEGINNER, b),
        normal = slot(IIDXLevel.NORMAL, n),
        hyper = slot(IIDXLevel.HYPER, h),
        another = slot(IIDXLevel.ANOTHER, a),
        leggendaria = slot(IIDXLevel.LEGGENDARIA, l)
    )

    val seenKeys = HashSet<String>()
    val result = mutableListOf<IIDXSongRecord>()

    if (wikiSongs.isNotEmpty()) {
        for (song in wikiSongs) {
            val b = if (playType == IIDXPlayType.SINGLE) song.spBeginnerLevel ?: 0 else 0
            val n = (if (playType == IIDXPlayType.SINGLE) song.spNormalLevel else song.dpNormalLevel) ?: 0
            val h = (if (playType == IIDXPlayType.SINGLE) song.spHyperLevel else song.dpHyperLevel) ?: 0
            val a = (if (playType == IIDXPlayType.SINGLE) song.spAnotherLevel else song.dpAnotherLevel) ?: 0
            val l = (if (playType == IIDXPlayType.SINGLE) song.spLeggendariaLevel else song.dpLeggendariaLevel) ?: 0
            if (b <= 0 && n <= 0 && h <= 0 && a <= 0 && l <= 0) continue
            val fp = SongTitleMatcher.LevelFingerprint(n, h, a, l)
            val key = SongTitleMatcher.key(song.title)
            if (key.isEmpty() || !seenKeys.add(key) || playedIndex.contains(song.title, fp)) continue
            result.add(buildRecord(song.title, versionByKey[key] ?: "", b, n, h, a, l))
        }
        return result
    }

    if (chartViewerCharts.isNotEmpty()) {
        for (chart in chartViewerCharts) {
            val b = if (playType == IIDXPlayType.SINGLE) chart.spBeginner else chart.dpBeginner
            val n = if (playType == IIDXPlayType.SINGLE) chart.spNormal else chart.dpNormal
            val h = if (playType == IIDXPlayType.SINGLE) chart.spHyper else chart.dpHyper
            val a = if (playType == IIDXPlayType.SINGLE) chart.spAnother else chart.dpAnother
            val l = if (playType == IIDXPlayType.SINGLE) chart.spLeggendaria else chart.dpLeggendaria
            if (b <= 0 && n <= 0 && h <= 0 && a <= 0 && l <= 0) continue
            val fp = SongTitleMatcher.LevelFingerprint(n, h, a, l)
            val key = SongTitleMatcher.key(chart.title)
            if (key.isEmpty() || !seenKeys.add(key) || playedIndex.contains(chart.title, fp)) continue
            result.add(buildRecord(chart.title, versionName(chart.version), b, n, h, a, l))
        }
        return result
    }

    for (chart in textageCharts) {
        val n = if (playType == IIDXPlayType.SINGLE) chart.spNormal else chart.dpNormal
        val h = if (playType == IIDXPlayType.SINGLE) chart.spHyper else chart.dpHyper
        val a = if (playType == IIDXPlayType.SINGLE) chart.spAnother else chart.dpAnother
        val l = if (playType == IIDXPlayType.SINGLE) chart.spLeggendaria else chart.dpLeggendaria
        if (n <= 0 && h <= 0 && a <= 0 && l <= 0) continue
        val fp = SongTitleMatcher.LevelFingerprint(n, h, a, l)
        val key = SongTitleMatcher.key(chart.title)
        if (key.isEmpty() || !seenKeys.add(key) || playedIndex.contains(chart.title, fp)) continue
        result.add(buildRecord(chart.title, versionName(chart.version), 0, n, h, a, l))
    }
    return result
}
