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
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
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
import com.tsubuzaki.djdxgo.ui.analytics.SuggestionCards
import com.tsubuzaki.djdxgo.ui.theme.playline
import com.tsubuzaki.djdxgo.data.SettingsKeys
import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.ddr.DDRClearLamp
import com.tsubuzaki.djdxgo.data.ddr.DDRDifficulty
import com.tsubuzaki.djdxgo.data.ddr.DDRPlayStyle
import com.tsubuzaki.djdxgo.data.ddr.DDRRank
import com.tsubuzaki.djdxgo.data.ddr.DDRSongRecord
import com.tsubuzaki.djdxgo.data.setSetting
import com.tsubuzaki.djdxgo.data.settingFlow
import com.tsubuzaki.djdxgo.ui.theme.DDRColors
import java.time.Instant
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val SORT_TITLE = "Title"
private const val SORT_SCORE = "Score"
private const val SORT_CLEAR_LAMP = "ClearLamp"
private const val SORT_LEVEL = "Level"

@Composable
fun DDRScoresScreen(
    container: AppContainer,
    contentPadding: PaddingValues,
    analyticsContent: (@Composable () -> Unit)? = null,
    onOpenSong: (songIndex: String, dateEpoch: Long, style: String, difficulty: String) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    val playStyleValue by context
        .settingFlow(SettingsKeys.ddrPlayStyle, DDRPlayStyle.SINGLE.value)
        .collectAsState(DDRPlayStyle.SINGLE.value)
    val playStyle = DDRPlayStyle.fromValue(playStyleValue)

    val scoreAvailableOnly by context.settingFlow(SettingsKeys.ddrScoreAvailableOnly, true)
        .collectAsState(true)

    var records by remember { mutableStateOf(listOf<DDRSongRecord>()) }
    var isLoaded by remember { mutableStateOf(false) }
    val dataVersion by container.dataVersion.collectAsState()
    val selectedDateEpoch = remember(dataVersion) { Instant.now().epochSecond }
    LaunchedEffect(selectedDateEpoch, playStyle, dataVersion, scoreAvailableOnly) {
        records = withContext(Dispatchers.IO) {
            container.ddrRepository.songRecords(
                selectedDateEpoch,
                playStyle,
                includeUnplayedCatalog = !scoreAvailableOnly
            )
        }
        isLoaded = true
    }

    val sortMode by context.settingFlow(SettingsKeys.ddrSortMode, SORT_TITLE)
        .collectAsState(SORT_TITLE)
    val sortDescending by context.settingFlow(SettingsKeys.ddrSortDescending, false)
        .collectAsState(false)
    val difficultyFilters by context.settingFlow(SettingsKeys.ddrDifficultyFilters, emptySet())
        .collectAsState(emptySet())
    val levelFilters by context.settingFlow(SettingsKeys.ddrLevelFilters, emptySet())
        .collectAsState(emptySet())
    val clearLampFilters by context.settingFlow(SettingsKeys.ddrClearLampFilters, emptySet())
        .collectAsState(emptySet())
    val rankFilters by context.settingFlow(SettingsKeys.ddrRankFilters, emptySet())
        .collectAsState(emptySet())

    val scoreDataVisible by context.settingFlow(SettingsKeys.sectionScoreDataVisible, true)
        .collectAsState(true)

    var query by rememberSaveable { mutableStateOf("") }
    var showFilterSheet by remember { mutableStateOf(false) }
    var showShareSheet by remember { mutableStateOf(false) }

    val displayed = remember(
        records, sortMode, sortDescending,
        difficultyFilters, levelFilters, clearLampFilters, rankFilters, scoreAvailableOnly
    ) {
        ddrDisplayRecords(
            records, "", sortMode, sortDescending,
            difficultyFilters, levelFilters, clearLampFilters, rankFilters, scoreAvailableOnly
        )
    }
    val searchResults = remember(
        records, query, sortMode, sortDescending,
        difficultyFilters, levelFilters, clearLampFilters, rankFilters, scoreAvailableOnly
    ) {
        if (query.isEmpty()) {
            emptyList()
        } else {
            ddrDisplayRecords(
                records, query, sortMode, sortDescending,
            difficultyFilters, levelFilters, clearLampFilters, rankFilters, scoreAvailableOnly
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
                items(displayed, key = { if (it.id != 0L) it.id else "${it.title}|${it.difficulty}" }) { record ->
                    DDRScoreRow(record = record) {
                        onOpenSong(record.songIndex.ifEmpty { record.title }, selectedDateEpoch, record.style, record.difficulty)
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
                DDRScoreRow(record = record) {
                    onOpenSong(record.songIndex.ifEmpty { record.title }, selectedDateEpoch, record.style, record.difficulty)
                }
            },
            sortOptions = listOf(
                SortOption(SORT_TITLE, stringResource(R.string.games_sort_title)),
                SortOption(SORT_SCORE, stringResource(R.string.games_sort_score)),
                SortOption(SORT_CLEAR_LAMP, stringResource(R.string.ddr_clear_lamp)),
                SortOption(SORT_LEVEL, stringResource(R.string.games_sort_level))
            ),
            sortMode = sortMode,
            sortDescending = sortDescending,
            onSortChange = { mode, descending ->
                scope.launch {
                    context.setSetting(SettingsKeys.ddrSortMode, mode)
                    context.setSetting(SettingsKeys.ddrSortDescending, descending)
                }
            },
            onFilterClick = { showFilterSheet = true },
            onShareClick = { showShareSheet = true }
        )
    }

    if (showShareSheet) {
        val profile by container.profileRepository.ddr.collectAsState()
        ShareCardSheet(
            game = Game.DANCE_DANCE_REVOLUTION,
            profile = profile.toShareCardProfile(playStyle),
            playStyle = playStyle.displayName,
            entries = (if (query.isEmpty()) displayed else searchResults).map { it.toShareCardEntry() },
            onDismiss = { showShareSheet = false }
        )
    }

    if (showFilterSheet) {
        FilterSheet(
            onDismiss = { showFilterSheet = false },
            onReset = {
                scope.launch {
                    context.setSetting(SettingsKeys.ddrDifficultyFilters, emptySet())
                    context.setSetting(SettingsKeys.ddrLevelFilters, emptySet())
                    context.setSetting(SettingsKeys.ddrClearLampFilters, emptySet())
                    context.setSetting(SettingsKeys.ddrRankFilters, emptySet())
                    context.setSetting(SettingsKeys.ddrScoreAvailableOnly, true)
                }
            }
        ) {
            SheetSectionHeader(stringResource(R.string.games_filter))
            DifficultyFilterChipGroup(
                title = stringResource(R.string.games_filter_difficulty),
                options = DDRDifficulty.entries.map { it.value to it.value },
                selected = difficultyFilters,
                onToggle = { toggleFilter(SettingsKeys.ddrDifficultyFilters, difficultyFilters, it) },
                tint = { DDRColors.difficultyColor(it) }
            )
            LevelFilterChipGroup(
                title = stringResource(R.string.games_filter_level),
                levels = (1..19).map { it.toString() },
                selected = levelFilters,
                onToggle = { toggleFilter(SettingsKeys.ddrLevelFilters, levelFilters, it) }
            )
            FilterChipGroup(
                title = stringResource(R.string.ddr_clear_lamp),
                options = DDRClearLamp.order.map { it to DDRClearLamp.display(it) },
                selected = clearLampFilters,
                onToggle = { toggleFilter(SettingsKeys.ddrClearLampFilters, clearLampFilters, it) },
                chipColor = { DDRColors.clearColor(it, true) }
            )
            FilterChipGroup(
                title = stringResource(R.string.ddr_rank),
                options = DDRRank.order.map { it to DDRRank.display(it) },
                selected = rankFilters,
                onToggle = { toggleFilter(SettingsKeys.ddrRankFilters, rankFilters, it) },
                label = { value, text ->
                    Text(text = text, style = playline(13.sp), color = DDRColors.rankColor(value, true), maxLines = 1)
                }
            )
            SheetSectionHeader(stringResource(R.string.scores_display_header))
            ToggleChipGroup(
                title = stringResource(R.string.games_filter),
                chips = listOf(
                    ToggleChip(stringResource(R.string.ddr_only_played), scoreAvailableOnly) {
                        scope.launch {
                            context.setSetting(SettingsKeys.ddrScoreAvailableOnly, !scoreAvailableOnly)
                        }
                    }
                )
            )
            SectionVisibilityChips(
                showsLastPlay = false,
                suggestions = listOf(SuggestionCards.DDR_FLARE_SKILL to "FLARE SKILL")
            )
        }
    }
}

private fun ddrDisplayRecords(
    records: List<DDRSongRecord>,
    query: String,
    sortMode: String,
    sortDescending: Boolean,
    difficulties: Set<String>,
    levels: Set<String>,
    clearLamps: Set<String>,
    ranks: Set<String>,
    scoreAvailableOnly: Boolean
): List<DDRSongRecord> {
    val queryCompact = query.compact
    val filtered = records.filter { record ->
        (queryCompact.isEmpty() || record.title.compact.contains(queryCompact)) &&
            (!scoreAvailableOnly || record.score != 0) &&
            (difficulties.isEmpty() || record.difficulty in difficulties) &&
            (levels.isEmpty() || record.level.toString() in levels) &&
            (clearLamps.isEmpty() || record.clearKind in clearLamps) &&
            (ranks.isEmpty() || record.rank in ranks)
    }
    val primary: Comparator<DDRSongRecord> = when (sortMode) {
        SORT_SCORE -> compareBy { it.score }
        SORT_CLEAR_LAMP -> compareByDescending { DDRClearLamp.sortIndex(it.clearKind) }
        SORT_LEVEL -> compareBy { it.level }
        else -> compareBy { it.title.compact }
    }
    val directed = if (sortDescending) primary.reversed() else primary
    val sorted = filtered.sortedWith(
        directed
            .thenBy { it.title.compact }
            .thenBy { it.level }
    )
    if (sortMode != SORT_CLEAR_LAMP) return sorted
    val (cleared, uncleared) = sorted.partition { DDRClearLamp.sortIndex(it.clearKind) < DDRClearLamp.order.size }
    return cleared + uncleared
}

