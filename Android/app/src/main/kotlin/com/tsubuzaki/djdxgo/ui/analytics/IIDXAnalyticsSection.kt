package com.tsubuzaki.djdxgo.ui.analytics

import com.tsubuzaki.djdxgo.data.analytics.IIDXProgressKind
import com.tsubuzaki.djdxgo.ui.common.IIDXDJLevelText
import com.tsubuzaki.djdxgo.ui.common.IIDXClearTypeText
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.horizontalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.analytics.IIDXClearLampSuggestion
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXSongRecord
import com.tsubuzaki.djdxgo.ui.common.CardLabel
import com.tsubuzaki.djdxgo.ui.common.DesignMetrics
import com.tsubuzaki.djdxgo.ui.common.EmptyLabel
import com.tsubuzaki.djdxgo.ui.common.LevelNumber
import com.tsubuzaki.djdxgo.ui.common.LevelNumberBadge
import com.tsubuzaki.djdxgo.ui.common.RailCard
import com.tsubuzaki.djdxgo.ui.common.SquashedHorizontally
import com.tsubuzaki.djdxgo.ui.iidx.IIDXScoreRow
import com.tsubuzaki.djdxgo.ui.share.ShareCardEntry
import com.tsubuzaki.djdxgo.ui.share.ShareCardSheet
import com.tsubuzaki.djdxgo.ui.share.iidxShareCardEntry
import com.tsubuzaki.djdxgo.ui.share.toShareCardProfile
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.LineWeight
import com.tsubuzaki.djdxgo.ui.theme.LineWidth
import com.tsubuzaki.djdxgo.ui.theme.playline
import com.tsubuzaki.djdxgo.ui.theme.scoreline
import com.tsubuzaki.djdxgo.AppContainer
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.SettingsKeys
import com.tsubuzaki.djdxgo.data.analytics.IIDXAnalyticsData
import com.tsubuzaki.djdxgo.data.analytics.IIDXFilterOptions
import com.tsubuzaki.djdxgo.data.analytics.IIDXNewEntryKind
import com.tsubuzaki.djdxgo.data.analytics.IIDXSuggestions
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXDJLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.ui.Routes
import com.tsubuzaki.djdxgo.ui.iidx.rememberSetting
import com.tsubuzaki.djdxgo.ui.theme.IIDXColors
import com.tsubuzaki.djdxgo.ui.theme.Palette

private const val SECTION_OVERVIEW = "overview"
private const val SECTION_LAST_PLAY = "lastPlay"
private const val SECTION_PER_LEVEL = "perLevel"

private const val CARD_CLEAR_TYPE_OVERALL = "clearTypeOverall"
private const val CARD_GRADE_BREAKDOWN = "gradeBreakdown"
private const val CARD_PROGRESS = "progressTrend"
private const val CARD_SCORE_PROGRESS = "scoreProgressTrend"
private const val CARD_TOWER_RECENT = "towerRecent"
private const val CARD_TOWER_TOTALS = "towerTotals"

private val overviewCards = listOf(
    CARD_CLEAR_TYPE_OVERALL, CARD_GRADE_BREAKDOWN, CARD_PROGRESS, CARD_SCORE_PROGRESS,
    CARD_TOWER_TOTALS, CARD_TOWER_RECENT
)
private val summaryCards = listOf(
    IIDXNewEntryKind.HIGH_SCORES, IIDXNewEntryKind.CLEAR_LAMPS, IIDXNewEntryKind.SCORE_UPDATES,
    IIDXNewEntryKind.AAA, IIDXNewEntryKind.AA, IIDXNewEntryKind.A,
    IIDXNewEntryKind.FULL_COMBO_CLEAR, IIDXNewEntryKind.CLEAR, IIDXNewEntryKind.EASY_CLEAR,
    IIDXNewEntryKind.ASSIST_CLEAR, IIDXNewEntryKind.HARD_CLEAR, IIDXNewEntryKind.EX_HARD_CLEAR,
    IIDXNewEntryKind.FAILED
)
private val defaultCardOrder = overviewCards + summaryCards.map { it.key }
private val defaultVisibleCards = setOf(
    CARD_GRADE_BREAKDOWN, CARD_PROGRESS, CARD_SCORE_PROGRESS, CARD_TOWER_TOTALS,
    IIDXNewEntryKind.HIGH_SCORES.key, IIDXNewEntryKind.CLEAR_LAMPS.key, IIDXNewEntryKind.SCORE_UPDATES.key,
    IIDXNewEntryKind.CLEAR.key, IIDXNewEntryKind.ASSIST_CLEAR.key
)

enum class PerLevelCategory(val key: String) {
    CLEAR_RATE("clearRate"),
    CLEAR_RATE_TREND("clearRateTrend"),
    DJ_LEVEL("djLevel"),
    DJ_LEVEL_TREND("djLevelTrend");

    val isClearType: Boolean
        get() = this == CLEAR_RATE || this == CLEAR_RATE_TREND

    val showsBar: Boolean
        get() = this == CLEAR_RATE || this == DJ_LEVEL
}

private fun perLevelCardID(difficulty: Int, category: PerLevelCategory) = "${difficulty}_${category.key}"

private val defaultPerLevelOrder = (1..12).flatMap { difficulty ->
    PerLevelCategory.entries.map { perLevelCardID(difficulty, it) }
}
private val defaultVisiblePerLevelCards = listOf(1, 12).flatMap { difficulty ->
    listOf(PerLevelCategory.CLEAR_RATE, PerLevelCategory.CLEAR_RATE_TREND)
        .map { perLevelCardID(difficulty, it) }
}.toSet()

@Composable
fun rememberIIDXFilterOptions(): IIDXFilterOptions {
    val onlyScores by rememberSetting(SettingsKeys.iidxScoreAvailableOnly, true)
    val levels by rememberSetting(SettingsKeys.iidxLevelFilters, emptySet())
    val difficulties by rememberSetting(SettingsKeys.iidxDifficultyFilters, emptySet())
    val clearTypes by rememberSetting(SettingsKeys.iidxClearTypeFilters, emptySet())
    val djLevels by rememberSetting(SettingsKeys.iidxDJLevelFilters, emptySet())
    val versions by rememberSetting(SettingsKeys.iidxVersionFilters, emptySet())
    return IIDXFilterOptions(onlyScores, levels, difficulties, clearTypes, djLevels, versions)
}

@Composable
fun IIDXAnalyticsSection(
    container: AppContainer,
    playType: IIDXPlayType,
    isEditing: Boolean,
    onNavigate: (String) -> Unit
) {
    val filters = rememberIIDXFilterOptions()
    val dataVersion by container.dataVersion.collectAsState()
    LaunchedEffect(playType, filters, dataVersion) {
        container.analyticsStore.reloadIIDX(playType, filters)
    }
    val data by container.analyticsStore.iidx.collectAsState()
    val analytics = data ?: IIDXAnalyticsData()
    val layout = rememberCardLayout(
        SettingsKeys.iidxCardOrder, SettingsKeys.iidxVisibleCards, SettingsKeys.iidxCollapsedSections,
        defaultCardOrder, defaultVisibleCards
    )
    val perLevelLayout = rememberCardLayout(
        SettingsKeys.iidxPerLevelCardOrder, SettingsKeys.iidxVisiblePerLevelCards,
        SettingsKeys.iidxCollapsedSections, defaultPerLevelOrder, defaultVisiblePerLevelCards
    )
    val isOverviewVisible by rememberSetting(SettingsKeys.sectionOverviewVisible, true)
    val isLastPlayVisible by rememberSetting(SettingsKeys.sectionLastPlayVisible, true)
    val isPerLevelVisible by rememberSetting(SettingsKeys.sectionPerLevelVisible, true)

    Column(
        modifier = Modifier.padding(top = 8.dp),
        verticalArrangement = Arrangement.spacedBy(DesignMetrics.sectionGap)
    ) {
        val shownOverview = if (isOverviewVisible) layout.shown(overviewCards, isEditing) else emptyList()
        if (shownOverview.isNotEmpty()) {
            AnalyticsSection(
                title = stringResource(R.string.analytics_section_overview),
                section = SECTION_OVERVIEW,
                layout = layout,
                isEditing = isEditing
            ) {
                CardGrid(shownOverview) { id ->
                    EditableCard(
                        isEditing = isEditing,
                        isVisible = layout.isVisible(id),
                        onToggle = { layout.toggleVisible(id) },
                        canMoveBackward = layout.canMove(id, -1) { it in overviewCards },
                        canMoveForward = layout.canMove(id, 1) { it in overviewCards },
                        onMoveBackward = { layout.move(id, -1) { it in overviewCards } },
                        onMoveForward = { layout.move(id, 1) { it in overviewCards } }
                    ) {
                        OverviewCardContent(id, analytics, isEditing, onNavigate)
                    }
                }
            }
        }

        val summaryIDs = summaryCards.map { it.key }
        val shownSummary = if (isLastPlayVisible) {
            layout.shown(summaryIDs, isEditing).filter { id ->
                isEditing || IIDXNewEntryKind.fromKey(id)?.let { analytics.newEntries(it).isNotEmpty() } == true
            }
        } else {
            emptyList()
        }
        if (shownSummary.isNotEmpty()) {
            AnalyticsSection(
                title = stringResource(R.string.analytics_section_last_play),
                section = SECTION_LAST_PLAY,
                layout = layout,
                isEditing = isEditing
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState())
                        .padding(horizontal = DesignMetrics.horizontalInset)
                        .height(IntrinsicSize.Min),
                    horizontalArrangement = Arrangement.spacedBy(DesignMetrics.gap)
                ) {
                    shownSummary.forEach { id ->
                        val kind = IIDXNewEntryKind.fromKey(id) ?: return@forEach
                        EditableCard(
                            isEditing = isEditing,
                            isVisible = layout.isVisible(id),
                            onToggle = { layout.toggleVisible(id) },
                            canMoveBackward = layout.canMove(id, -1) { it in summaryIDs },
                            canMoveForward = layout.canMove(id, 1) { it in summaryIDs },
                            onMoveBackward = { layout.move(id, -1) { it in summaryIDs } },
                            onMoveForward = { layout.move(id, 1) { it in summaryIDs } },
                            modifier = Modifier
                                .then(if (isEditing) Modifier.widthIn(min = 96.dp) else Modifier)
                                .fillMaxHeight()
                        ) {
                            CountCard(
                                count = analytics.newEntries(kind).size,
                                title = newEntryTitle(kind),
                                railColor = newEntryColor(kind),
                                railBrush = if (kind == IIDXNewEntryKind.FULL_COMBO_CLEAR) {
                                    IIDXColors.fullComboLampBrush
                                } else {
                                    null
                                },
                                modifier = Modifier.fillMaxHeight(),
                                onClick = if (isEditing) {
                                    null
                                } else {
                                    { onNavigate(Routes.iidxAnalytics(Routes.IIDX_DETAIL_NEW_ENTRIES, kind.key)) }
                                }
                            )
                        }
                    }
                }
            }
        }

        val shownPerLevel = if (isPerLevelVisible) {
            perLevelLayout.shown(defaultPerLevelOrder, isEditing)
        } else {
            emptyList()
        }
        if (shownPerLevel.isNotEmpty()) {
            AnalyticsSection(
                title = stringResource(R.string.analytics_section_per_level),
                section = SECTION_PER_LEVEL,
                layout = perLevelLayout,
                isEditing = isEditing
            ) {
                Column(
                    modifier = Modifier.padding(horizontal = DesignMetrics.horizontalInset),
                    verticalArrangement = Arrangement.spacedBy(DesignMetrics.gap)
                ) {
                    shownPerLevel.forEach { id ->
                        val difficulty = id.substringBefore("_").toIntOrNull() ?: return@forEach
                        val category = PerLevelCategory.entries
                            .firstOrNull { it.key == id.substringAfter("_") } ?: return@forEach
                        EditableCard(
                            isEditing = isEditing,
                            isVisible = perLevelLayout.isVisible(id),
                            onToggle = { perLevelLayout.toggleVisible(id) },
                            canMoveBackward = perLevelLayout.canMove(id, -1) { true },
                            canMoveForward = perLevelLayout.canMove(id, 1) { true },
                            onMoveBackward = { perLevelLayout.move(id, -1) { true } },
                            onMoveForward = { perLevelLayout.move(id, 1) { true } }
                        ) {
                            PerLevelCard(
                                difficulty = difficulty,
                                category = category,
                                analytics = analytics,
                                onClick = if (isEditing) {
                                    null
                                } else {
                                    {
                                        onNavigate(
                                            Routes.iidxAnalytics(
                                                if (category.isClearType) {
                                                    Routes.IIDX_DETAIL_CLEAR_TYPE_LEVEL
                                                } else {
                                                    Routes.IIDX_DETAIL_DJ_LEVEL_LEVEL
                                                },
                                                difficulty.toString()
                                            )
                                        )
                                    }
                                }
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun IIDXSuggestionsSection(container: AppContainer, playType: IIDXPlayType, onNavigate: (String) -> Unit) {
    val data by container.analyticsStore.iidx.collectAsState()
    val analytics = data ?: IIDXAnalyticsData()
    val artistVisible by rememberSetting(SettingsKeys.iidxArtistVisible, true)
    val levelVisible by rememberSetting(SettingsKeys.iidxLevelVisible, true)
    val djLevelVisible by rememberSetting(SettingsKeys.iidxDJLevelVisible, true)
    val scoreRateVisible by rememberSetting(SettingsKeys.iidxScoreRateVisible, true)
    var shareEntries by remember { mutableStateOf<List<ShareCardEntry>?>(null) }
    val nowEpoch = System.currentTimeMillis() / 1000L

    fun open(record: IIDXSongRecord, level: IIDXLevel) {
        onNavigate(Routes.iidxViewer(record.title, record.playType, level.code, nowEpoch))
    }

    fun shareClearLamps(items: List<IIDXClearLampSuggestion>) {
        shareEntries = items.take(SuggestionCards.SECTION_LIMIT).map {
            iidxShareCardEntry(it.record, it.level, it.record.slot(it.level), it.scoreRate)
        }
    }

    val sections = buildList {
        add(
            SuggestionSectionSpec(
                id = SuggestionCards.IIDX_DJ_LEVEL,
                title = stringResource(R.string.analytics_suggestions_next_dj_level),
                canShare = analytics.djLevelSuggestions.isNotEmpty(),
                onShare = {
                    shareEntries = analytics.djLevelSuggestions.take(SuggestionCards.SECTION_LIMIT).map {
                        iidxShareCardEntry(it.record, it.level, it.record.slot(it.level), it.scoreRate)
                    }
                }
            ) {
                SuggestionRows(analytics.djLevelSuggestions) { suggestion ->
                    IIDXScoreRow(
                        record = suggestion.record,
                        level = suggestion.level,
                        score = suggestion.record.slot(suggestion.level),
                        scoreRate = suggestion.scoreRate,
                        genreVisible = false,
                        artistVisible = artistVisible,
                        levelVisible = levelVisible,
                        djLevelVisible = djLevelVisible,
                        scoreRateVisible = scoreRateVisible,
                        scoreVisible = false,
                        lastPlayDateVisible = false,
                        verticalPadding = 5.dp,
                        inlineAccessory = {
                            SuggestionTarget(gain = "-${suggestion.pointsNeeded}") {
                                IIDXDJLevelText(suggestion.targetDJLevel, playline(LineSize.caption))
                            }
                        },
                        onClick = { open(suggestion.record, suggestion.level) }
                    )
                }
            }
        )
        SuggestionCards.iidxClearLampCards.forEach { (id, target) ->
            val suggestions = IIDXSuggestions.clearLampSuggestions(analytics.clearLampSuggestionCandidates, target)
            add(
                SuggestionSectionSpec(
                    id = id,
                    title = stringResource(R.string.analytics_suggestions_next_clear_lamp_target, target.value),
                    canShare = suggestions.isNotEmpty(),
                    onShare = { shareClearLamps(suggestions) }
                ) {
                    SuggestionRows(suggestions) { suggestion ->
                        IIDXScoreRow(
                            record = suggestion.record,
                            level = suggestion.level,
                            score = suggestion.record.slot(suggestion.level),
                            scoreRate = suggestion.scoreRate,
                            genreVisible = false,
                            artistVisible = artistVisible,
                            levelVisible = levelVisible,
                            djLevelVisible = false,
                            scoreRateVisible = false,
                            scoreVisible = false,
                            lastPlayDateVisible = false,
                            showsMetadata = false,
                            verticalPadding = 5.dp,
                            onClick = { open(suggestion.record, suggestion.level) }
                        )
                    }
                }
            )
        }
        add(
            SuggestionSectionSpec(
                id = SuggestionCards.IIDX_NOT_PLAYED_RECENTLY,
                title = stringResource(R.string.analytics_suggestions_not_played_recently),
                canShare = analytics.longUnplayedSuggestions.isNotEmpty(),
                onShare = { shareClearLamps(analytics.longUnplayedSuggestions) }
            ) {
                SuggestionRows(analytics.longUnplayedSuggestions) { suggestion ->
                    IIDXScoreRow(
                        record = suggestion.record,
                        level = suggestion.level,
                        score = suggestion.record.slot(suggestion.level),
                        scoreRate = suggestion.scoreRate,
                        genreVisible = false,
                        artistVisible = artistVisible,
                        levelVisible = levelVisible,
                        djLevelVisible = djLevelVisible,
                        scoreRateVisible = scoreRateVisible,
                        scoreVisible = false,
                        lastPlayDateVisible = false,
                        verticalPadding = 5.dp,
                        onClick = { open(suggestion.record, suggestion.level) }
                    )
                }
            }
        )
    }
    SuggestionSections(sections)

    shareEntries?.let { entries ->
        val profile by container.profileRepository.iidx.collectAsState()
        ShareCardSheet(
            game = Game.IIDX_ARCADE,
            profile = profile.toShareCardProfile(playType),
            playStyle = playType.displayName,
            entries = entries,
            onDismiss = { shareEntries = null }
        )
    }
}

@Composable
internal fun AnalyticsSection(
    title: String,
    section: String,
    layout: CardLayoutController,
    isEditing: Boolean,
    content: @Composable () -> Unit
) {
    val isExpanded = layout.isExpanded(section, isEditing)
    Column(verticalArrangement = Arrangement.spacedBy(DesignMetrics.gap)) {
        AnalyticsSectionHeader(
            title = title,
            isCollapsible = !isEditing,
            isExpanded = isExpanded,
            onToggle = { layout.toggleSection(section) }
        )
        if (isExpanded) content()
    }
}

@Composable
internal fun CardGrid(ids: List<String>, card: @Composable (String) -> Unit) {
    Column(
        modifier = Modifier.padding(horizontal = DesignMetrics.horizontalInset),
        verticalArrangement = Arrangement.spacedBy(DesignMetrics.gap)
    ) {
        ids.chunked(2).forEach { row ->
            Row(
                modifier = Modifier.height(IntrinsicSize.Min),
                horizontalArrangement = Arrangement.spacedBy(DesignMetrics.gap)
            ) {
                row.forEach { id ->
                    Box(modifier = Modifier.weight(1f).fillMaxHeight()) { card(id) }
                }
                if (row.size == 1) Spacer(modifier = Modifier.weight(1f))
            }
        }
    }
}

@Composable
internal fun NoDataOverlay() {
    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        EmptyLabel(stringResource(R.string.analytics_no_data))
    }
}

@Composable
private fun LabeledBarRows(
    rows: List<Pair<@Composable () -> Unit, List<ChartSegment>>>,
    proportionalToMax: Boolean
) {
    if (rows.isEmpty()) {
        NoDataOverlay()
        return
    }
    val maxTotal = rows.maxOf { row -> row.second.sumOf { it.count } }.coerceAtLeast(1)
    Column(modifier = Modifier.fillMaxSize()) {
        rows.forEach { (label, segments) ->
            val total = segments.sumOf { it.count }
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Box(modifier = Modifier.width(30.dp), contentAlignment = Alignment.CenterEnd) { label() }
                Row(modifier = Modifier.weight(1f)) {
                    val fraction = if (proportionalToMax) total.toFloat() / maxTotal else 1f
                    if (fraction > 0f) {
                        SegmentedBar(
                            segments = segments,
                            modifier = Modifier.weight(fraction),
                            height = DesignMetrics.barHeight,
                            cornerRadius = 0.dp
                        )
                    }
                    if (fraction < 1f) Spacer(modifier = Modifier.weight(1f - fraction))
                }
            }
        }
    }
}

@Composable
private fun OverviewCardContent(
    id: String,
    analytics: IIDXAnalyticsData,
    isEditing: Boolean,
    onNavigate: (String) -> Unit
) {
    val nowEpoch = System.currentTimeMillis() / 1000L
    val clearTypeCardLevels by rememberSetting(SettingsKeys.iidxClearTypeCardLevels, emptySet())
    val djLevelCardLevels by rememberSetting(SettingsKeys.iidxDJLevelCardLevels, emptySet())
    when (id) {
        CARD_CLEAR_TYPE_OVERALL -> OverviewCard(
            caption = stringResource(R.string.analytics_clear_type_overall),
            onClick = if (isEditing || analytics.clearTypePerDifficulty.isEmpty()) {
                null
            } else {
                { onNavigate(Routes.iidxAnalytics(Routes.IIDX_DETAIL_CLEAR_TYPE_OVERVIEW)) }
            }
        ) {
            val populated = if (clearTypeCardLevels.isNotEmpty()) {
                clearTypeCardLevels.mapNotNull { it.toIntOrNull() }
                    .filter { it in analytics.clearTypePerDifficulty }
                    .sorted()
            } else {
                analytics.clearTypePerDifficulty
                    .filter { (_, counts) -> counts.values.any { it > 0 } }
                    .keys.sorted().takeLast(3)
            }
            LabeledBarRows(
                rows = populated.map { difficulty ->
                    val label: @Composable () -> Unit = {
                        LevelNumber(level = difficulty.toString(), size = 11.dp)
                    }
                    label to IIDXClearType.sortedWithoutNoPlay.map { clearType ->
                        ChartSegment(
                            clearType.value,
                            analytics.clearTypePerDifficulty[difficulty]?.get(clearType.value) ?: 0,
                            IIDXColors.clearTypeColor(clearType.value),
                            isFullCombo = clearType == IIDXClearType.FULL_COMBO_CLEAR
                        )
                    }
                },
                proportionalToMax = true
            )
        }
        CARD_GRADE_BREAKDOWN -> OverviewCard(
            caption = stringResource(R.string.analytics_dj_level_overall),
            onClick = if (isEditing || analytics.djLevelPerDifficulty.isEmpty()) {
                null
            } else {
                { onNavigate(Routes.iidxAnalytics(Routes.IIDX_DETAIL_GRADE_BREAKDOWN)) }
            }
        ) {
            val counts = if (djLevelCardLevels.isEmpty()) {
                analytics.totalDJLevelCounts.filter { it.second > 0 }.take(3)
            } else {
                analytics.totalDJLevelCounts.filter { it.first in djLevelCardLevels }
            }
            LabeledBarRows(
                rows = counts.map { (djLevel, count) ->
                    val label: @Composable () -> Unit = {
                        IIDXDJLevelText(djLevel, playline(LineSize.caption2))
                    }
                    label to listOf(ChartSegment(djLevel, count, IIDXColors.djLevelColor(djLevel)))
                },
                proportionalToMax = true
            )
        }
        CARD_PROGRESS, CARD_SCORE_PROGRESS -> {
            val kind = if (id == CARD_PROGRESS) IIDXProgressKind.CLEARS else IIDXProgressKind.HIGH_SCORES
            OverviewCard(
                caption = stringResource(kind.titleRes),
                onClick = if (isEditing || analytics.progress.isEmpty()) {
                    null
                } else {
                    { onNavigate(Routes.iidxAnalytics(Routes.IIDX_DETAIL_PROGRESS, kind.key)) }
                }
            ) {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    IIDXProgressGraph(
                        points = analytics.progress,
                        kind = kind,
                        modifier = Modifier
                            .fillMaxSize()
                            .alpha(if (analytics.progress.isEmpty()) 0.25f else 1f)
                    )
                    if (analytics.progress.isEmpty()) NoDataOverlay()
                }
            }
        }
        CARD_TOWER_TOTALS, CARD_TOWER_RECENT -> {
            val isRecent = id == CARD_TOWER_RECENT
            OverviewCard(
                caption = stringResource(
                    if (isRecent) R.string.tower_mode_recent else R.string.tower_iidx_tower
                ),
                onClick = if (isEditing) {
                    null
                } else {
                    { onNavigate(Routes.tower(if (isRecent) Routes.TOWER_RECENT else Routes.TOWER_TOTALS)) }
                }
            ) {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    val chartModifier = Modifier
                        .fillMaxSize()
                        .alpha(if (analytics.towerEntries.isEmpty()) 0.25f else 1f)
                    if (isRecent) {
                        GroupedBarChart(
                            entries = analytics.towerChartEntries(nowEpoch)
                                .map { Triple("", it.keyCount, it.scratchCount) },
                            firstColor = Palette.blue,
                            secondColor = Palette.red,
                            modifier = chartModifier,
                            showLabels = false
                        )
                    } else {
                        val heightFormat = stringResource(R.string.tower_height_cm)
                        BigTotalsBarChart(
                            bars = listOf(
                                Triple(stringResource(R.string.tower_keys), analytics.towerTotalKeyCount / 7, Palette.blue),
                                Triple(stringResource(R.string.tower_scratch), analytics.towerTotalScratchCount, Palette.red)
                            ),
                            annotationFor = {
                                if (analytics.towerEntries.isEmpty()) "" else String.format(heightFormat, it)
                            },
                            modifier = chartModifier,
                            showLabels = false
                        )
                    }
                    if (analytics.towerEntries.isEmpty()) NoDataOverlay()
                }
            }
        }
    }
}

@Composable
private fun PerLevelCard(
    difficulty: Int,
    category: PerLevelCategory,
    analytics: IIDXAnalyticsData,
    onClick: (() -> Unit)?
) {
    val segments = if (category.isClearType) {
        IIDXClearType.sortedWithoutNoPlay.map { clearType ->
            ChartSegment(
                clearType.abbreviation,
                analytics.clearTypePerDifficulty[difficulty]?.get(clearType.value) ?: 0,
                IIDXColors.clearTypeColor(clearType.value),
                key = clearType.value,
                isFullCombo = clearType == IIDXClearType.FULL_COMBO_CLEAR
            )
        }
    } else {
        IIDXDJLevel.sorted.reversed().map { djLevel ->
            ChartSegment(
                djLevel.value,
                analytics.djLevelPerDifficulty[difficulty]?.get(djLevel.value) ?: 0,
                IIDXColors.djLevelColor(djLevel.value)
            )
        }
    }
    RailCard(modifier = Modifier.fillMaxWidth(), onClick = onClick) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .defaultMinSize(minHeight = DesignMetrics.perLevelHeight)
        ) {
            if (!category.showsBar) {
                val trend = if (category.isClearType) {
                    trendPoints(analytics.clearTypeTrends.map { it.date to it.counts[difficulty].orEmpty() }) {
                        IIDXColors.clearTypeColor(it)
                    }
                } else {
                    trendPoints(analytics.djLevelTrends.map { it.date to it.counts[difficulty].orEmpty() }) {
                        IIDXColors.djLevelColor(it)
                    }
                }
                StackedAreaChart(
                    points = trend,
                    showAxes = false,
                    modifier = Modifier
                        .matchParentSize()
                        .padding(start = 120.dp)
                )
            }
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(DesignMetrics.cardPadding),
                verticalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    LevelNumberBadge(level = difficulty.toString())
                    CardLabel(
                        stringResource(
                            if (category.isClearType) R.string.analytics_clear_type else R.string.analytics_dj_level
                        )
                    )
                    if (category.showsBar) {
                        SegmentedBar(
                            segments = segments,
                            modifier = Modifier.weight(1f),
                            height = DesignMetrics.barHeight,
                            cornerRadius = 0.dp,
                            gap = DesignMetrics.barSegmentGap
                        )
                    }
                }
                if (category.showsBar) {
                    SquashedHorizontally(modifier = Modifier.fillMaxWidth()) {
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            segments.filter { it.count > 0 }.take(4).forEach { segment ->
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(2.dp)
                                ) {
                                    if (category.isClearType) {
                                        IIDXClearTypeText(
                                            clearType = segment.key,
                                            label = segment.label,
                                            style = playline(LineSize.caption2)
                                        )
                                    } else {
                                        IIDXDJLevelText(djLevel = segment.key, style = playline(LineSize.caption2))
                                    }
                                    Text(
                                        text = segment.count.toString(),
                                        style = scoreline(10.sp, LineWeight.bold, LineWidth.CONDENSED),
                                        color = MaterialTheme.colorScheme.onSurface,
                                        maxLines = 1
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

internal fun trendPoints(
    points: List<Pair<Long, Map<String, Int>>>,
    colorFor: (String) -> Color
): List<AreaSeriesPoint> = points.map { (date, counts) ->
    AreaSeriesPoint(date, counts.map { (key, count) -> ChartSegment(key, count, colorFor(key)) })
}

@Composable
internal fun newEntryTitle(kind: IIDXNewEntryKind): String = when (kind) {
    IIDXNewEntryKind.HIGH_SCORES -> stringResource(R.string.analytics_new_record)
    IIDXNewEntryKind.CLEAR_LAMPS -> "NEW CLEAR"
    IIDXNewEntryKind.SCORE_UPDATES -> "NEW HIGH SCORE"
    IIDXNewEntryKind.AAA -> "AAA"
    IIDXNewEntryKind.AA -> "AA"
    IIDXNewEntryKind.A -> "A"
    IIDXNewEntryKind.FULL_COMBO_CLEAR -> IIDXClearType.FULL_COMBO_CLEAR.value
    IIDXNewEntryKind.CLEAR -> IIDXClearType.CLEAR.value
    IIDXNewEntryKind.EASY_CLEAR -> IIDXClearType.EASY_CLEAR.value
    IIDXNewEntryKind.ASSIST_CLEAR -> IIDXClearType.ASSIST_CLEAR.value
    IIDXNewEntryKind.HARD_CLEAR -> IIDXClearType.HARD_CLEAR.value
    IIDXNewEntryKind.EX_HARD_CLEAR -> IIDXClearType.EX_HARD_CLEAR.value
    IIDXNewEntryKind.FAILED -> IIDXClearType.FAILED.value
}

@Composable
private fun newEntryColor(kind: IIDXNewEntryKind): Color = when (kind) {
    IIDXNewEntryKind.HIGH_SCORES -> MaterialTheme.colorScheme.onSurface
    IIDXNewEntryKind.CLEAR_LAMPS -> Palette.teal
    IIDXNewEntryKind.SCORE_UPDATES -> Palette.green
    IIDXNewEntryKind.AAA, IIDXNewEntryKind.AA, IIDXNewEntryKind.A -> Palette.orange
    IIDXNewEntryKind.FULL_COMBO_CLEAR -> Palette.blue
    IIDXNewEntryKind.CLEAR -> Palette.cyan
    IIDXNewEntryKind.EASY_CLEAR -> Palette.green
    IIDXNewEntryKind.ASSIST_CLEAR -> Palette.purple
    IIDXNewEntryKind.HARD_CLEAR -> Palette.pink
    IIDXNewEntryKind.EX_HARD_CLEAR -> Palette.yellow
    IIDXNewEntryKind.FAILED -> Palette.red
}
