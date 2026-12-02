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
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import com.tsubuzaki.djdxgo.AppContainer
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.SettingsKeys
import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordClearType
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordDifficulty
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordGrade
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordSongRecord
import com.tsubuzaki.djdxgo.data.setSetting
import com.tsubuzaki.djdxgo.data.settingFlow
import com.tsubuzaki.djdxgo.ui.theme.PolarisChordColors
import java.time.Instant
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val SORT_TITLE = "Title"
private const val SORT_RATE = "Rate"
private const val SORT_LEVEL = "Level"
private const val SORT_CLEAR_TYPE = "ClearType"

@Composable
fun PolarisChordScoresScreen(
    container: AppContainer,
    contentPadding: PaddingValues,
    analyticsContent: (@Composable () -> Unit)? = null,
    onOpenSong: (title: String, dateEpoch: Long, difficulty: String) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var selectedDateEpoch by rememberSaveable { mutableLongStateOf(Instant.now().epochSecond) }
    var records by remember { mutableStateOf(listOf<PolarisChordSongRecord>()) }
    var isLoaded by remember { mutableStateOf(false) }
    val dataVersion by container.dataVersion.collectAsState()
    LaunchedEffect(selectedDateEpoch, dataVersion) {
        records = withContext(Dispatchers.IO) {
            container.polarisChordRepository.songRecords(selectedDateEpoch)
        }
        isLoaded = true
    }

    val sortMode by context.settingFlow(SettingsKeys.polarisChordSortMode, SORT_TITLE)
        .collectAsState(SORT_TITLE)
    val sortDescending by context.settingFlow(SettingsKeys.polarisChordSortDescending, false)
        .collectAsState(false)
    val difficultyFilters by context
        .settingFlow(SettingsKeys.polarisChordDifficultyFilters, emptySet())
        .collectAsState(emptySet())
    val levelFilters by context.settingFlow(SettingsKeys.polarisChordLevelFilters, emptySet())
        .collectAsState(emptySet())
    val clearTypeFilters by context
        .settingFlow(SettingsKeys.polarisChordClearTypeFilters, emptySet())
        .collectAsState(emptySet())
    val gradeFilters by context.settingFlow(SettingsKeys.polarisChordGradeFilters, emptySet())
        .collectAsState(emptySet())

    val scoreDataVisible by context.settingFlow(SettingsKeys.sectionScoreDataVisible, true)
        .collectAsState(true)

    var query by rememberSaveable { mutableStateOf("") }
    var showFilterSheet by remember { mutableStateOf(false) }
    var showShareSheet by remember { mutableStateOf(false) }

    val displayed = remember(
        records, sortMode, sortDescending,
        difficultyFilters, levelFilters, clearTypeFilters, gradeFilters
    ) {
        polarisChordDisplayRecords(
            records, "", sortMode, sortDescending,
            difficultyFilters, levelFilters, clearTypeFilters, gradeFilters
        )
    }
    val searchResults = remember(
        records, query, sortMode, sortDescending,
        difficultyFilters, levelFilters, clearTypeFilters, gradeFilters
    ) {
        if (query.isEmpty()) {
            emptyList()
        } else {
            polarisChordDisplayRecords(
                records, query, sortMode, sortDescending,
            difficultyFilters, levelFilters, clearTypeFilters, gradeFilters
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
                    PolarisChordScoreRow(record = record, onClick = { onOpenSong(record.title, selectedDateEpoch, record.difficulty) })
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
                PolarisChordScoreRow(record = record, onClick = { onOpenSong(record.title, selectedDateEpoch, record.difficulty) })
            },
            sortOptions = listOf(
                SortOption(SORT_TITLE, stringResource(R.string.games_sort_title)),
                SortOption(SORT_RATE, stringResource(R.string.polaris_sort_rate)),
                SortOption(SORT_LEVEL, stringResource(R.string.games_sort_level)),
                SortOption(SORT_CLEAR_TYPE, stringResource(R.string.games_sort_clear_type))
            ),
            sortMode = sortMode,
            sortDescending = sortDescending,
            onSortChange = { mode, descending ->
                scope.launch {
                    context.setSetting(SettingsKeys.polarisChordSortMode, mode)
                    context.setSetting(SettingsKeys.polarisChordSortDescending, descending)
                }
            },
            onFilterClick = { showFilterSheet = true },
            onShareClick = { showShareSheet = true }
        )
    }

    if (showShareSheet) {
        val profile by container.profileRepository.polarisChord.collectAsState()
        ShareCardSheet(
            game = Game.POLARIS_CHORD,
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
                    context.setSetting(SettingsKeys.polarisChordDifficultyFilters, emptySet())
                    context.setSetting(SettingsKeys.polarisChordLevelFilters, emptySet())
                    context.setSetting(SettingsKeys.polarisChordClearTypeFilters, emptySet())
                    context.setSetting(SettingsKeys.polarisChordGradeFilters, emptySet())
                }
            }
        ) {
            SheetSectionHeader(stringResource(R.string.games_filter))
            DifficultyFilterChipGroup(
                title = stringResource(R.string.games_filter_difficulty),
                options = PolarisChordDifficulty.entries.map { it.value to it.value },
                selected = difficultyFilters,
                onToggle = {
                    toggleFilter(SettingsKeys.polarisChordDifficultyFilters, difficultyFilters, it)
                },
                tint = { PolarisChordColors.difficultyColor(it) }
            )
            LevelFilterChipGroup(
                title = stringResource(R.string.games_filter_level),
                levels = (1..15).map { it.toString() },
                selected = levelFilters,
                onToggle = { toggleFilter(SettingsKeys.polarisChordLevelFilters, levelFilters, it) }
            )
            FilterChipGroup(
                title = stringResource(R.string.games_filter_clear_type),
                options = PolarisChordClearType.entries.map { it.value to it.abbreviation },
                selected = clearTypeFilters,
                onToggle = {
                    toggleFilter(SettingsKeys.polarisChordClearTypeFilters, clearTypeFilters, it)
                },
                chipColor = { PolarisChordColors.clearTypeColor(it) }
            )
            FilterChipGroup(
                title = stringResource(R.string.games_filter_grade),
                options = PolarisChordGrade.entries.map { it.value to it.value },
                selected = gradeFilters,
                onToggle = { toggleFilter(SettingsKeys.polarisChordGradeFilters, gradeFilters, it) },
                label = { _, text -> PolarisChordGradeText(text, 13.sp) }
            )
            SheetSectionHeader(stringResource(R.string.scores_display_header))
            SectionVisibilityChips(showsGoals = false)
        }
    }
}

private fun polarisChordDisplayRecords(
    records: List<PolarisChordSongRecord>,
    query: String,
    sortMode: String,
    sortDescending: Boolean,
    difficulties: Set<String>,
    levels: Set<String>,
    clearTypes: Set<String>,
    grades: Set<String>
): List<PolarisChordSongRecord> {
    val queryCompact = query.compact
    val filtered = records.filter { record ->
        (queryCompact.isEmpty() || record.title.compact.contains(queryCompact)) &&
            (difficulties.isEmpty() || record.difficulty in difficulties) &&
            (levels.isEmpty() || record.level in levels) &&
            (clearTypes.isEmpty() || record.clearType in clearTypes) &&
            (grades.isEmpty() || record.grade in grades)
    }
    val primary: Comparator<PolarisChordSongRecord> = when (sortMode) {
        SORT_RATE -> compareBy { it.achievementRate.toDoubleOrNull() ?: 0.0 }
        SORT_LEVEL -> compareBy { it.level.toIntOrNull() ?: 0 }
        SORT_CLEAR_TYPE -> compareByDescending { PolarisChordClearType.sortIndex(it.clearType) }
        else -> compareBy { it.title.compact }
    }
    val directed = if (sortDescending) primary.reversed() else primary
    val sorted = filtered.sortedWith(
        directed
            .thenBy { it.title.compact }
            .thenBy { it.level.toIntOrNull() ?: 0 }
    )
    if (sortMode != SORT_CLEAR_TYPE) return sorted
    val (cleared, uncleared) = sorted.partition { PolarisChordClearType.sortIndex(it.clearType) < PolarisChordClearType.sorted.size - 1 }
    return cleared + uncleared
}
