package com.tsubuzaki.djdxgo.ui.games

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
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
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.SettingsKeys
import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.gitadora.GITADORAClearType
import com.tsubuzaki.djdxgo.data.gitadora.GITADORADifficulty
import com.tsubuzaki.djdxgo.data.gitadora.GITADORAInstrument
import com.tsubuzaki.djdxgo.data.gitadora.GITADORARank
import com.tsubuzaki.djdxgo.data.gitadora.GITADORASongRecord
import com.tsubuzaki.djdxgo.data.notes.ChartNotesRepository
import com.tsubuzaki.djdxgo.data.setSetting
import com.tsubuzaki.djdxgo.data.settingFlow
import com.tsubuzaki.djdxgo.ui.common.ChartNotesCard
import com.tsubuzaki.djdxgo.ui.share.ShareCardSheet
import com.tsubuzaki.djdxgo.ui.share.toShareCardEntry
import com.tsubuzaki.djdxgo.ui.share.toShareCardProfile
import com.tsubuzaki.djdxgo.ui.theme.GITADORAColors
import java.time.Instant
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val SORT_TITLE = "Title"
private const val SORT_RATE = "Rate"
private const val SORT_LEVEL = "Level"
private const val SORT_CLEAR_TYPE = "ClearType"
private const val SORT_SKILL = "Skill"

@Composable
fun GITADORAScoresScreen(
    container: AppContainer,
    contentPadding: PaddingValues,
    instrument: GITADORAInstrument,
    analyticsContent: (@Composable () -> Unit)? = null
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var selectedDateEpoch by rememberSaveable { mutableLongStateOf(Instant.now().epochSecond) }
    var allRecords by remember { mutableStateOf(listOf<GITADORASongRecord>()) }
    var isLoaded by remember { mutableStateOf(false) }
    val dataVersion by container.dataVersion.collectAsState()
    LaunchedEffect(selectedDateEpoch, dataVersion) {
        allRecords = withContext(Dispatchers.IO) {
            container.gitadoraRepository.songRecords(selectedDateEpoch)
        }
        isLoaded = true
    }
    val records = remember(allRecords, instrument) { allRecords.filter { it.instrument == instrument.value } }

    val sortMode by context.settingFlow(SettingsKeys.gitadoraSortMode, SORT_TITLE)
        .collectAsState(SORT_TITLE)
    val sortDescending by context.settingFlow(SettingsKeys.gitadoraSortDescending, false)
        .collectAsState(false)
    val difficultyFilters by context
        .settingFlow(SettingsKeys.gitadoraDifficultyFilters, emptySet())
        .collectAsState(emptySet())
    val levelFilters by context.settingFlow(SettingsKeys.gitadoraLevelFilters, emptySet())
        .collectAsState(emptySet())
    val clearTypeFilters by context
        .settingFlow(SettingsKeys.gitadoraClearTypeFilters, emptySet())
        .collectAsState(emptySet())
    val rankFilters by context.settingFlow(SettingsKeys.gitadoraRankFilters, emptySet())
        .collectAsState(emptySet())

    val scoreDataVisible by context.settingFlow(SettingsKeys.sectionScoreDataVisible, true)
        .collectAsState(true)

    var query by rememberSaveable { mutableStateOf("") }
    var showFilterSheet by remember { mutableStateOf(false) }
    var showShareSheet by remember { mutableStateOf(false) }
    var noteTarget by remember { mutableStateOf<GITADORASongRecord?>(null) }

    val displayed = remember(
        records, sortMode, sortDescending,
        difficultyFilters, levelFilters, clearTypeFilters, rankFilters
    ) {
        gitadoraDisplayRecords(
            records, "", sortMode, sortDescending,
            difficultyFilters, levelFilters, clearTypeFilters, rankFilters
        )
    }
    val searchResults = remember(
        records, query, sortMode, sortDescending,
        difficultyFilters, levelFilters, clearTypeFilters, rankFilters
    ) {
        if (query.isEmpty()) {
            emptyList()
        } else {
            gitadoraDisplayRecords(
                records, query, sortMode, sortDescending,
            difficultyFilters, levelFilters, clearTypeFilters, rankFilters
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
                    GITADORAScoreRow(record = record, onClick = { noteTarget = record })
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
                GITADORAScoreRow(record = record, onClick = { noteTarget = record })
            },
            sortOptions = listOf(
                SortOption(SORT_TITLE, stringResource(R.string.games_sort_title)),
                SortOption(SORT_RATE, stringResource(R.string.polaris_sort_rate)),
                SortOption(SORT_SKILL, stringResource(R.string.gitadora_skill)),
                SortOption(SORT_LEVEL, stringResource(R.string.games_sort_level)),
                SortOption(SORT_CLEAR_TYPE, stringResource(R.string.games_sort_clear_type))
            ),
            sortMode = sortMode,
            sortDescending = sortDescending,
            onSortChange = { mode, descending ->
                scope.launch {
                    context.setSetting(SettingsKeys.gitadoraSortMode, mode)
                    context.setSetting(SettingsKeys.gitadoraSortDescending, descending)
                }
            },
            onFilterClick = { showFilterSheet = true },
            onShareClick = { showShareSheet = true }
        )
    }

    if (showShareSheet) {
        val profile by container.profileRepository.gitadora.collectAsState()
        ShareCardSheet(
            game = Game.GITADORA,
            profile = profile.toShareCardProfile(instrument),
            entries = (if (query.isEmpty()) displayed else searchResults).map { it.toShareCardEntry() },
            onDismiss = { showShareSheet = false }
        )
    }

    noteTarget?.let { target ->
        GITADORAChartNotesSheet(
            repository = container.chartNotesRepository,
            target = target,
            onDismiss = { noteTarget = null }
        )
    }

    if (showFilterSheet) {
        FilterSheet(
            onDismiss = { showFilterSheet = false },
            onReset = {
                scope.launch {
                    context.setSetting(SettingsKeys.gitadoraDifficultyFilters, emptySet())
                    context.setSetting(SettingsKeys.gitadoraLevelFilters, emptySet())
                    context.setSetting(SettingsKeys.gitadoraClearTypeFilters, emptySet())
                    context.setSetting(SettingsKeys.gitadoraRankFilters, emptySet())
                }
            }
        ) {
            SheetSectionHeader(stringResource(R.string.games_filter))
            DifficultyFilterChipGroup(
                title = stringResource(R.string.games_filter_difficulty),
                options = GITADORADifficulty.entries.map { it.value to it.value },
                selected = difficultyFilters,
                onToggle = {
                    toggleFilter(SettingsKeys.gitadoraDifficultyFilters, difficultyFilters, it)
                },
                tint = { GITADORAColors.difficultyColor(it) }
            )
            LevelFilterChipGroup(
                title = stringResource(R.string.games_filter_level),
                levels = (1..9).map { it.toString() },
                selected = levelFilters,
                onToggle = { toggleFilter(SettingsKeys.gitadoraLevelFilters, levelFilters, it) }
            )
            FilterChipGroup(
                title = stringResource(R.string.games_filter_clear_type),
                options = GITADORAClearType.entries.map { it.value to it.abbreviation },
                selected = clearTypeFilters,
                onToggle = {
                    toggleFilter(SettingsKeys.gitadoraClearTypeFilters, clearTypeFilters, it)
                },
                chipColor = { GITADORAColors.clearTypeColor(it) }
            )
            FilterChipGroup(
                title = stringResource(R.string.gitadora_rank),
                options = GITADORARank.sorted.map { it.value to it.value },
                selected = rankFilters,
                onToggle = { toggleFilter(SettingsKeys.gitadoraRankFilters, rankFilters, it) },
                label = { _, text -> GITADORARankText(text, 13.sp) }
            )
            SheetSectionHeader(stringResource(R.string.scores_display_header))
            SectionVisibilityChips(showsGoals = false)
        }
    }
}

private fun gitadoraDisplayRecords(
    records: List<GITADORASongRecord>,
    query: String,
    sortMode: String,
    sortDescending: Boolean,
    difficulties: Set<String>,
    levels: Set<String>,
    clearTypes: Set<String>,
    ranks: Set<String>
): List<GITADORASongRecord> {
    val queryCompact = query.compact
    val filtered = records.filter { record ->
        (queryCompact.isEmpty() || record.title.compact.contains(queryCompact)) &&
            (difficulties.isEmpty() || record.difficulty in difficulties) &&
            (levels.isEmpty() || record.levelBucket in levels) &&
            (clearTypes.isEmpty() || record.clearType in clearTypes) &&
            (ranks.isEmpty() || record.rank in ranks)
    }
    val primary: Comparator<GITADORASongRecord> = when (sortMode) {
        SORT_RATE -> compareBy { it.achievementRate.toDoubleOrNull() ?: 0.0 }
        SORT_LEVEL -> compareBy { it.levelValue }
        SORT_SKILL -> compareBy { it.skillValue }
        SORT_CLEAR_TYPE -> compareByDescending { GITADORAClearType.sortIndex(it.clearType) }
        else -> compareBy { it.title.compact }
    }
    val directed = if (sortDescending) primary.reversed() else primary
    val sorted = filtered.sortedWith(
        directed
            .thenBy { it.title.compact }
            .thenBy { it.levelValue }
    )
    if (sortMode != SORT_CLEAR_TYPE) return sorted
    val (cleared, uncleared) = sorted.partition { GITADORAClearType.sortIndex(it.clearType) < GITADORAClearType.sorted.size - 1 }
    return cleared + uncleared
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun GITADORAChartNotesSheet(
    repository: ChartNotesRepository,
    target: GITADORASongRecord,
    onDismiss: () -> Unit
) {
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .padding(bottom = 16.dp)
                .navigationBarsPadding(),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            GITADORAScoreRow(record = target, onClick = null)
            ChartNotesCard(
                repository = repository,
                game = Game.GITADORA,
                title = target.title,
                chart = "${target.instrument}-${target.difficulty}"
            )
        }
    }
}
