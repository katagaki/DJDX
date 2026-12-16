package com.tsubuzaki.djdxgo.ui.games

import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.ui.share.ShareCardSheet
import com.tsubuzaki.djdxgo.ui.share.toShareCardEntry
import com.tsubuzaki.djdxgo.ui.share.toShareCardProfile
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.datastore.preferences.core.Preferences
import com.tsubuzaki.djdxgo.AppContainer
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.ui.analytics.SuggestionCards
import com.tsubuzaki.djdxgo.data.SettingsKeys
import com.tsubuzaki.djdxgo.data.SongTitleMatcher
import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.sdvx.SDVXClearType
import com.tsubuzaki.djdxgo.data.sdvx.SDVXDifficulty
import com.tsubuzaki.djdxgo.data.sdvx.SDVXGrade
import com.tsubuzaki.djdxgo.data.sdvx.SDVXSongRecord
import com.tsubuzaki.djdxgo.data.setSetting
import com.tsubuzaki.djdxgo.data.settingFlow
import com.tsubuzaki.djdxgo.ui.theme.SDVXColors
import java.text.NumberFormat
import java.time.Instant
import com.tsubuzaki.djdxgo.data.analytics.sdvxLevelBucket
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val SORT_TITLE = "Title"
private const val SORT_CLEAR_TYPE = "ClearType"
private const val SORT_SCORE = "Score"
private const val SORT_LEVEL = "Level"

private val SDVX_SCORE_THRESHOLDS = listOf(
    9_000_000, 9_500_000, 9_700_000, 9_800_000, 9_900_000, 9_950_000, 9_980_000, 10_000_000
)

@Composable
fun SDVXScoresScreen(
    container: AppContainer,
    contentPadding: PaddingValues,
    analyticsContent: (@Composable () -> Unit)? = null,
    onOpenSong: (title: String, dateEpoch: Long, difficulty: String) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    val scoreAvailableOnly by context.settingFlow(SettingsKeys.sdvxScoreAvailableOnly, true)
        .collectAsState(true)

    var selectedDateEpoch by rememberSaveable { mutableLongStateOf(Instant.now().epochSecond) }
    var records by remember { mutableStateOf(listOf<SDVXSongRecord>()) }
    var isLoaded by remember { mutableStateOf(false) }
    val dataVersion by container.dataVersion.collectAsState()
    LaunchedEffect(selectedDateEpoch, dataVersion, scoreAvailableOnly) {
        records = withContext(Dispatchers.IO) {
            val played = container.sdvxRepository.songRecords(selectedDateEpoch)
            if (scoreAvailableOnly || played.isEmpty()) {
                played
            } else {
                played + unplayedSDVXCatalogRecords(
                    charts = container.externalDataDao.allSDVXInCharts(),
                    playedRecords = played
                )
            }
        }
        isLoaded = true
    }

    val sortMode by context.settingFlow(SettingsKeys.sdvxSortMode, SORT_TITLE)
        .collectAsState(SORT_TITLE)
    val sortDescending by context.settingFlow(SettingsKeys.sdvxSortDescending, false)
        .collectAsState(false)
    val difficultyFilters by context.settingFlow(SettingsKeys.sdvxDifficultyFilters, emptySet())
        .collectAsState(emptySet())
    val levelFilters by context.settingFlow(SettingsKeys.sdvxLevelFilters, emptySet())
        .collectAsState(emptySet())
    val clearTypeFilters by context.settingFlow(SettingsKeys.sdvxClearTypeFilters, emptySet())
        .collectAsState(emptySet())
    val gradeFilters by context.settingFlow(SettingsKeys.sdvxGradeFilters, emptySet())
        .collectAsState(emptySet())
    val scoreBelow by context.settingFlow(SettingsKeys.sdvxScoreBelowFilter, 0)
        .collectAsState(0)

    val scoreDataVisible by context.settingFlow(SettingsKeys.sectionScoreDataVisible, true)
        .collectAsState(true)

    var query by rememberSaveable { mutableStateOf("") }
    var showFilterSheet by remember { mutableStateOf(false) }
    var showShareSheet by remember { mutableStateOf(false) }

    val displayed = remember(
        records, sortMode, sortDescending,
        difficultyFilters, levelFilters, clearTypeFilters, gradeFilters, scoreBelow, scoreAvailableOnly
    ) {
        sdvxDisplayRecords(
            records, "", sortMode, sortDescending,
            difficultyFilters, levelFilters, clearTypeFilters, gradeFilters, scoreBelow, scoreAvailableOnly
        )
    }
    val searchResults = remember(
        records, query, sortMode, sortDescending,
        difficultyFilters, levelFilters, clearTypeFilters, gradeFilters, scoreBelow, scoreAvailableOnly
    ) {
        if (query.isEmpty()) {
            emptyList()
        } else {
            sdvxDisplayRecords(
                records, query, sortMode, sortDescending,
                difficultyFilters, levelFilters, clearTypeFilters, gradeFilters, scoreBelow, scoreAvailableOnly
            )
        }
    }

    fun toggleFilter(key: Preferences.Key<Set<String>>, current: Set<String>, value: String) {
        scope.launch {
            context.setSetting(key, if (value in current) current - value else current + value)
        }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .padding(contentPadding)
    ) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(bottom = 112.dp)
        ) {
            analyticsContent?.let { content ->
                item(key = "analytics") { content() }
            }
            if (scoreDataVisible) {
                item(key = "header") { ScoreDataHeader() }
                if (isLoaded && displayed.isEmpty()) {
                    item(key = "empty") { EmptyStateCard() }
                }
                if (records.isNotEmpty()) {
                    item(key = "count") {
                        ScoreCountRow(count = displayed.size)
                        HorizontalDivider()
                    }
                }
                items(displayed, key = { it.id }) { record ->
                    SDVXScoreRow(record = record) {
                        onOpenSong(record.title, selectedDateEpoch, record.difficulty)
                    }
                    HorizontalDivider()
                }
            }
        }
        ScoresToolbar(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .navigationBarsPadding()
                .padding(bottom = 12.dp),
            query = query,
            onQueryChange = { query = it },
            searchResults = searchResults,
            searchResultContent = { record ->
                SDVXScoreRow(record = record) {
                    onOpenSong(record.title, selectedDateEpoch, record.difficulty)
                }
            },
            sortOptions = listOf(
                SortOption(SORT_TITLE, stringResource(R.string.games_sort_title)),
                SortOption(SORT_CLEAR_TYPE, stringResource(R.string.games_sort_clear_type)),
                SortOption(SORT_SCORE, stringResource(R.string.games_sort_score)),
                SortOption(SORT_LEVEL, stringResource(R.string.games_sort_level))
            ),
            sortMode = sortMode,
            sortDescending = sortDescending,
            onSortChange = { mode, descending ->
                scope.launch {
                    context.setSetting(SettingsKeys.sdvxSortMode, mode)
                    context.setSetting(SettingsKeys.sdvxSortDescending, descending)
                }
            },
            onFilterClick = { showFilterSheet = true },
            onShareClick = { showShareSheet = true }
        )
    }

    if (showShareSheet) {
        val profile by container.profileRepository.sdvx.collectAsState()
        ShareCardSheet(
            game = Game.SOUND_VOLTEX,
            profile = profile.toShareCardProfile(),
            entries = (if (query.isEmpty()) displayed else searchResults).map { it.toShareCardEntry() },
            onDismiss = { showShareSheet = false }
        )
    }

    if (showFilterSheet) {
        FilterSheet(
            onDismiss = { showFilterSheet = false },
            onReset = {
                scope.launch {
                    context.setSetting(SettingsKeys.sdvxDifficultyFilters, emptySet())
                    context.setSetting(SettingsKeys.sdvxLevelFilters, emptySet())
                    context.setSetting(SettingsKeys.sdvxClearTypeFilters, emptySet())
                    context.setSetting(SettingsKeys.sdvxGradeFilters, emptySet())
                    context.setSetting(SettingsKeys.sdvxScoreBelowFilter, 0)
                    context.setSetting(SettingsKeys.sdvxScoreAvailableOnly, true)
                }
            }
        ) {
            SheetSectionHeader(stringResource(R.string.games_filter))
            DifficultyFilterChipGroup(
                title = stringResource(R.string.games_filter_difficulty),
                options = SDVXDifficulty.entries.map { it.value to it.abbreviation },
                selected = difficultyFilters,
                onToggle = { toggleFilter(SettingsKeys.sdvxDifficultyFilters, difficultyFilters, it) },
                tint = { SDVXColors.difficultyColor(it) }
            )
            LevelFilterChipGroup(
                title = stringResource(R.string.games_filter_level),
                levels = records.map { sdvxLevelBucket(it.level) }
                    .distinct()
                    .sortedBy { it.toDoubleOrNull() ?: 0.0 },
                selected = levelFilters,
                onToggle = { toggleFilter(SettingsKeys.sdvxLevelFilters, levelFilters, it) }
            )
            FilterChipGroup(
                title = stringResource(R.string.games_filter_clear_type),
                options = SDVXClearType.entries.map { it.value to it.abbreviation },
                selected = clearTypeFilters,
                onToggle = { toggleFilter(SettingsKeys.sdvxClearTypeFilters, clearTypeFilters, it) },
                chipColor = { SDVXColors.clearTypeColor(it) }
            )
            FilterChipGroup(
                title = stringResource(R.string.games_filter_grade),
                options = SDVXGrade.entries.map { it.value to it.value },
                selected = gradeFilters,
                onToggle = { toggleFilter(SettingsKeys.sdvxGradeFilters, gradeFilters, it) },
                label = { _, text -> SDVXGradeText(text, 13.sp) }
            )
            val numberFormat = remember { NumberFormat.getIntegerInstance() }
            ToggleChipGroup(
                title = stringResource(R.string.games_filter_score),
                chips = (listOf(0) + SDVX_SCORE_THRESHOLDS).map { threshold ->
                    ToggleChip(
                        label = if (threshold == 0) {
                            stringResource(R.string.games_filter_all)
                        } else {
                            stringResource(R.string.games_filter_score_below, numberFormat.format(threshold))
                        },
                        isOn = scoreBelow == threshold
                    ) {
                        scope.launch { context.setSetting(SettingsKeys.sdvxScoreBelowFilter, threshold) }
                    }
                }
            )
            SheetSectionHeader(stringResource(R.string.scores_display_header))
            ToggleChipGroup(
                title = stringResource(R.string.games_filter),
                chips = listOf(
                    ToggleChip(stringResource(R.string.ddr_only_played), scoreAvailableOnly) {
                        scope.launch {
                            context.setSetting(SettingsKeys.sdvxScoreAvailableOnly, !scoreAvailableOnly)
                        }
                    }
                )
            )
            SectionVisibilityChips(suggestions = listOf(SuggestionCards.SDVX_VOLFORCE to "VOLFORCE"))
        }
    }
}

private fun unplayedSDVXCatalogRecords(
    charts: List<com.tsubuzaki.djdxgo.data.external.SDVXInChart>,
    playedRecords: List<SDVXSongRecord>
): List<SDVXSongRecord> {
    if (charts.isEmpty()) return emptyList()
    val existingKeys = HashSet<Pair<String, String>>(playedRecords.size)
    for (record in playedRecords) {
        val key = SongTitleMatcher.key(record.title)
        val slot = SDVXDifficulty.fromValue(record.difficulty)?.sdvxInSlot ?: continue
        if (key.isNotEmpty()) existingKeys.add(key to slot)
    }
    val unplayed = mutableListOf<SDVXSongRecord>()
    for (chart in charts) {
        if (chart.level <= 0) continue
        val difficulty = when (chart.slot) {
            "n" -> SDVXDifficulty.NOVICE
            "a" -> SDVXDifficulty.ADVANCED
            "e" -> SDVXDifficulty.EXHAUST
            "m" -> SDVXDifficulty.MAXIMUM
            "u" -> SDVXDifficulty.ULTIMATE
            else -> null
        } ?: continue
        val titleKey = SongTitleMatcher.key(chart.title)
        if (titleKey.isEmpty()) continue
        if (!existingKeys.add(titleKey to chart.slot)) continue
        unplayed.add(
            SDVXSongRecord(
                importGroupID = "",
                title = chart.title,
                difficulty = difficulty.value,
                level = chart.level.toString(),
                clearType = SDVXClearType.NO_PLAY.value,
                grade = "---"
            )
        )
    }
    return unplayed
}

private fun sdvxDisplayRecords(
    records: List<SDVXSongRecord>,
    query: String,
    sortMode: String,
    sortDescending: Boolean,
    difficulties: Set<String>,
    levels: Set<String>,
    clearTypes: Set<String>,
    grades: Set<String>,
    scoreBelow: Int,
    scoreAvailableOnly: Boolean
): List<SDVXSongRecord> {
    val queryCompact = query.compact
    val filtered = records.filter { record ->
        (!scoreAvailableOnly || record.highScore > 0 || record.clearType != SDVXClearType.NO_PLAY.value) &&
            (queryCompact.isEmpty() || record.title.compact.contains(queryCompact)) &&
            (difficulties.isEmpty() || record.difficulty in difficulties) &&
            (levels.isEmpty() || sdvxLevelBucket(record.level) in levels) &&
            (clearTypes.isEmpty() || record.clearType in clearTypes) &&
            (grades.isEmpty() || record.grade in grades) &&
            (scoreBelow <= 0 || record.highScore in 1 until scoreBelow)
    }
    val primary: Comparator<SDVXSongRecord> = when (sortMode) {
        SORT_CLEAR_TYPE -> compareByDescending { SDVXClearType.sortIndex(it.clearType) }
        SORT_SCORE -> compareBy { it.highScore }
        SORT_LEVEL -> compareBy { it.level.toDoubleOrNull() ?: 0.0 }
        else -> compareBy { it.title.compact }
    }
    val directed = if (sortDescending) primary.reversed() else primary
    val sorted = filtered.sortedWith(
        directed
            .thenBy { it.title.compact }
            .thenBy { it.level.toDoubleOrNull() ?: 0.0 }
    )
    if (sortMode != SORT_CLEAR_TYPE) return sorted
    val (cleared, uncleared) = sorted.partition { SDVXClearType.sortIndex(it.clearType) < SDVXClearType.sorted.size - 1 }
    return cleared + uncleared
}
