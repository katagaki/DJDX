package com.tsubuzaki.djdxgo.ui.analytics

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.dp
import androidx.datastore.preferences.core.Preferences
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Text
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.data.ddr.DDRSongRecord
import com.tsubuzaki.djdxgo.data.sdvx.SDVXSongRecord
import com.tsubuzaki.djdxgo.ui.common.DesignMetrics
import com.tsubuzaki.djdxgo.ui.common.StackedBreakdownBar
import com.tsubuzaki.djdxgo.ui.common.StackedBreakdownItem
import com.tsubuzaki.djdxgo.ui.games.ClearTypeLabel
import com.tsubuzaki.djdxgo.ui.games.DDRScoreRow
import com.tsubuzaki.djdxgo.ui.games.PolarisChordGradeText
import com.tsubuzaki.djdxgo.ui.games.SDVXGradeText
import com.tsubuzaki.djdxgo.ui.games.SDVXScoreRow
import com.tsubuzaki.djdxgo.ui.share.ShareCardSheet
import com.tsubuzaki.djdxgo.ui.share.toShareCardEntry
import com.tsubuzaki.djdxgo.ui.share.toShareCardProfile
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.playline
import com.tsubuzaki.djdxgo.AppContainer
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.SettingsKeys
import com.tsubuzaki.djdxgo.data.analytics.ChartAnalytics
import com.tsubuzaki.djdxgo.data.analytics.ChartAnalyticsData
import com.tsubuzaki.djdxgo.data.analytics.DDRFilterOptions
import com.tsubuzaki.djdxgo.data.analytics.PolarisChordFilterOptions
import com.tsubuzaki.djdxgo.data.analytics.PopnFilterOptions
import com.tsubuzaki.djdxgo.data.analytics.SDVXFilterOptions
import com.tsubuzaki.djdxgo.data.ddr.DDRClearLamp
import com.tsubuzaki.djdxgo.data.ddr.DDRPlayStyle
import com.tsubuzaki.djdxgo.data.ddr.DDRRank
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordClearType
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordDifficulty
import com.tsubuzaki.djdxgo.data.popn.PopnClass
import com.tsubuzaki.djdxgo.data.popn.PopnClearType
import com.tsubuzaki.djdxgo.data.popn.PopnDifficulty
import com.tsubuzaki.djdxgo.data.sdvx.SDVXClearType
import com.tsubuzaki.djdxgo.data.sdvx.SDVXDifficulty
import com.tsubuzaki.djdxgo.ui.Routes
import com.tsubuzaki.djdxgo.ui.iidx.rememberSetting
import com.tsubuzaki.djdxgo.ui.theme.DDRColors
import com.tsubuzaki.djdxgo.ui.theme.Palette
import com.tsubuzaki.djdxgo.ui.theme.PolarisChordColors
import com.tsubuzaki.djdxgo.ui.theme.PopnColors
import com.tsubuzaki.djdxgo.ui.theme.gameFont
import com.tsubuzaki.djdxgo.ui.theme.SDVXColors
import java.text.NumberFormat
import java.util.Locale

internal const val CHART_CARD_CLEAR_BREAKDOWN = "clearBreakdown"
internal const val CHART_CARD_GRADE_BREAKDOWN = "gradeBreakdown"
internal const val CHART_CARD_TREND = "trend"
internal const val CHART_CARD_NEW_HIGH_SCORES = "newHighScores"
internal const val CHART_CARD_CLASS = "class"
private const val CHART_CARD_NEW_CLEAR_PREFIX = "newClear:"
private const val CHART_CARD_NEW_GRADE_PREFIX = "newGrade:"
private const val SECTION_OVERVIEW = "overview"
private const val SECTION_LAST_PLAY = "lastPlay"

internal class ChartGameSpec(
    val game: Game,
    val orderKey: Preferences.Key<String>,
    val visibleKey: Preferences.Key<Set<String>>,
    val collapsedKey: Preferences.Key<Set<String>>,
    val clearKeys: List<String>,
    val gradeKeys: List<String>,
    val trackedClearTypes: List<String>,
    val trackedGrades: List<String>,
    val difficultyOrder: List<String>,
    val defaultVisible: (List<String>) -> Set<String>,
    val clearLabel: (String) -> String,
    val gradeLabel: (String) -> String,
    val clearColor: (String, Boolean) -> Color,
    val gradeColor: (String, Boolean) -> Color,
    val difficultyLabel: (String) -> String,
    val difficultyColor: (String) -> Color,
    val clearCaptionRes: Int,
    val gradeCaptionRes: Int,
    val classCaptionRes: Int? = null,
    val gradeBreakdownPerLevel: Boolean = false,
    val trendCaptionRes: Int? = null,
    val trendColor: Color = Palette.blue,
    val trendFormat: (Double) -> String = { it.toString() }
) {
    val lastPlayCards: List<String> =
        if (trackedClearTypes.isEmpty() && trackedGrades.isEmpty()) {
            emptyList()
        } else {
            listOf(CHART_CARD_NEW_HIGH_SCORES) +
                trackedClearTypes.map { CHART_CARD_NEW_CLEAR_PREFIX + it } +
                trackedGrades.map { CHART_CARD_NEW_GRADE_PREFIX + it }
        }

    val overviewCards: List<String> = listOfNotNull(
        CHART_CARD_CLASS.takeIf { classCaptionRes != null },
        CHART_CARD_CLEAR_BREAKDOWN,
        CHART_CARD_GRADE_BREAKDOWN,
        CHART_CARD_TREND.takeIf { trendCaptionRes != null }
    )

    val defaultOrder: List<String> = overviewCards + lastPlayCards
}

internal val sdvxSpec = ChartGameSpec(
    game = Game.SOUND_VOLTEX,
    orderKey = SettingsKeys.sdvxCardOrder,
    visibleKey = SettingsKeys.sdvxVisibleCards,
    collapsedKey = SettingsKeys.sdvxCollapsedSections,
    clearKeys = ChartAnalytics.sdvxClearKeys,
    gradeKeys = ChartAnalytics.sdvxGradeKeys,
    trackedClearTypes = ChartAnalytics.sdvxTrackedClearTypes,
    trackedGrades = ChartAnalytics.sdvxTrackedGrades,
    difficultyOrder = ChartAnalytics.sdvxDifficultyOrder,
    defaultVisible = { order ->
        order.toSet() - listOf("AA+", "AA", "A+", "A").map { CHART_CARD_NEW_GRADE_PREFIX + it }.toSet()
    },
    clearLabel = { SDVXClearType.fromValue(it)?.abbreviation ?: it },
    gradeLabel = { it },
    clearColor = { value, _ -> SDVXColors.clearTypeColor(value) },
    gradeColor = { value, dark -> SDVXColors.gradeColor(value, dark) },
    difficultyLabel = { SDVXDifficulty.fromValue(it)?.abbreviation ?: it },
    difficultyColor = { SDVXColors.difficultyColor(it) },
    clearCaptionRes = R.string.analytics_clear_breakdown,
    gradeCaptionRes = R.string.analytics_grade_breakdown,
    trendCaptionRes = R.string.analytics_volforce_trend,
    trendColor = Palette.purple,
    trendFormat = { String.format(Locale.ROOT, "%.3f", it) }
)

internal val polarisChordSpec = ChartGameSpec(
    game = Game.POLARIS_CHORD,
    orderKey = SettingsKeys.polarisChordCardOrder,
    visibleKey = SettingsKeys.polarisChordVisibleCards,
    collapsedKey = SettingsKeys.polarisChordCollapsedSections,
    clearKeys = ChartAnalytics.polarisChordClearKeys,
    gradeKeys = ChartAnalytics.polarisChordGradeKeys,
    trackedClearTypes = ChartAnalytics.polarisChordTrackedClearTypes,
    trackedGrades = ChartAnalytics.polarisChordTrackedGrades,
    difficultyOrder = ChartAnalytics.polarisChordDifficultyOrder,
    defaultVisible = { it.toSet() },
    clearLabel = { PolarisChordClearType.fromValue(it)?.abbreviation ?: it },
    gradeLabel = { it },
    clearColor = { value, _ -> PolarisChordColors.clearTypeColor(value) },
    gradeColor = { value, _ -> PolarisChordColors.gradeColor(value) },
    difficultyLabel = { PolarisChordDifficulty.fromValue(it)?.abbreviation ?: it },
    difficultyColor = { PolarisChordColors.difficultyColor(it) },
    clearCaptionRes = R.string.analytics_clear_breakdown,
    gradeCaptionRes = R.string.analytics_grade_breakdown
)

internal val popnSpec = ChartGameSpec(
    game = Game.POPN,
    orderKey = SettingsKeys.popnCardOrder,
    visibleKey = SettingsKeys.popnVisibleCards,
    collapsedKey = SettingsKeys.popnCollapsedSections,
    clearKeys = ChartAnalytics.popnClearKeys,
    gradeKeys = ChartAnalytics.popnRankKeys,
    trackedClearTypes = ChartAnalytics.popnTrackedClearTypes,
    trackedGrades = ChartAnalytics.popnTrackedRanks,
    difficultyOrder = ChartAnalytics.popnDifficultyOrder,
    defaultVisible = { it.toSet() },
    clearLabel = { PopnClearType.fromValue(it)?.abbreviation ?: it },
    gradeLabel = { it },
    clearColor = { value, _ -> PopnColors.clearTypeColor(value) },
    gradeColor = { value, _ -> PopnColors.rankColor(value) },
    difficultyLabel = { PopnDifficulty.fromValue(it)?.value ?: it },
    difficultyColor = { PopnColors.difficultyColor(it) },
    clearCaptionRes = R.string.popn_medal_breakdown,
    gradeCaptionRes = R.string.analytics_rank_breakdown,
    classCaptionRes = R.string.popn_class,
    gradeBreakdownPerLevel = true
)

internal val ddrSpec = ChartGameSpec(
    game = Game.DANCE_DANCE_REVOLUTION,
    orderKey = SettingsKeys.ddrCardOrder,
    visibleKey = SettingsKeys.ddrVisibleCards,
    collapsedKey = SettingsKeys.ddrCollapsedSections,
    clearKeys = ChartAnalytics.ddrClearKeys,
    gradeKeys = ChartAnalytics.ddrRankKeys,
    trackedClearTypes = emptyList(),
    trackedGrades = emptyList(),
    difficultyOrder = ChartAnalytics.ddrDifficultyOrder,
    defaultVisible = { it.toSet() },
    clearLabel = { DDRClearLamp.display(it) },
    gradeLabel = { DDRRank.display(it) },
    clearColor = { value, dark -> DDRColors.clearLampColor(value, dark) },
    gradeColor = { value, dark -> DDRColors.rankColor(value, dark) },
    difficultyLabel = { it },
    difficultyColor = { DDRColors.difficultyColor(it) },
    clearCaptionRes = R.string.analytics_clear_breakdown,
    gradeCaptionRes = R.string.analytics_rank_breakdown,
    trendCaptionRes = R.string.analytics_flare_skill_trend,
    trendColor = Palette.orange,
    trendFormat = { NumberFormat.getIntegerInstance().format(it.toLong()) }
)

internal fun chartGameSpec(game: Game): ChartGameSpec = when (game) {
    Game.SOUND_VOLTEX -> sdvxSpec
    Game.POLARIS_CHORD -> polarisChordSpec
    Game.POPN -> popnSpec
    else -> ddrSpec
}

@Composable
fun SDVXAnalyticsSection(container: AppContainer, isEditing: Boolean, onNavigate: (String) -> Unit) {
    val difficulties by rememberSetting(SettingsKeys.sdvxDifficultyFilters, emptySet())
    val levels by rememberSetting(SettingsKeys.sdvxLevelFilters, emptySet())
    val clearTypes by rememberSetting(SettingsKeys.sdvxClearTypeFilters, emptySet())
    val grades by rememberSetting(SettingsKeys.sdvxGradeFilters, emptySet())
    val dataVersion by container.dataVersion.collectAsState()
    val filters = SDVXFilterOptions(difficulties, levels, clearTypes, grades)
    LaunchedEffect(filters, dataVersion) { container.analyticsStore.reloadSDVX(filters) }
    val data by container.analyticsStore.sdvx.collectAsState()
    ChartAnalyticsSection(sdvxSpec, data ?: ChartAnalyticsData(), isEditing, onNavigate)
}

@Composable
fun PolarisChordAnalyticsSection(container: AppContainer, isEditing: Boolean, onNavigate: (String) -> Unit) {
    val difficulties by rememberSetting(SettingsKeys.polarisChordDifficultyFilters, emptySet())
    val levels by rememberSetting(SettingsKeys.polarisChordLevelFilters, emptySet())
    val clearTypes by rememberSetting(SettingsKeys.polarisChordClearTypeFilters, emptySet())
    val grades by rememberSetting(SettingsKeys.polarisChordGradeFilters, emptySet())
    val dataVersion by container.dataVersion.collectAsState()
    val filters = PolarisChordFilterOptions(difficulties, levels, clearTypes, grades)
    LaunchedEffect(filters, dataVersion) { container.analyticsStore.reloadPolarisChord(filters) }
    val data by container.analyticsStore.polarisChord.collectAsState()
    ChartAnalyticsSection(polarisChordSpec, data ?: ChartAnalyticsData(), isEditing, onNavigate)
}

@Composable
fun PopnAnalyticsSection(container: AppContainer, isEditing: Boolean, onNavigate: (String) -> Unit) {
    val difficulties by rememberSetting(SettingsKeys.popnDifficultyFilters, emptySet())
    val levels by rememberSetting(SettingsKeys.popnLevelFilters, emptySet())
    val clearTypes by rememberSetting(SettingsKeys.popnClearTypeFilters, emptySet())
    val ranks by rememberSetting(SettingsKeys.popnRankFilters, emptySet())
    val dataVersion by container.dataVersion.collectAsState()
    val filters = PopnFilterOptions(difficulties, levels, clearTypes, ranks)
    LaunchedEffect(filters, dataVersion) { container.analyticsStore.reloadPopn(filters) }
    val data by container.analyticsStore.popn.collectAsState()
    val profile by container.profileRepository.popn.collectAsState()
    ChartAnalyticsSection(popnSpec, data ?: ChartAnalyticsData(), isEditing, onNavigate, profile.popnClass)
}

@Composable
fun DDRAnalyticsSection(
    container: AppContainer,
    playStyle: DDRPlayStyle,
    isEditing: Boolean,
    onNavigate: (String) -> Unit
) {
    val onlyPlayed by rememberSetting(SettingsKeys.ddrScoreAvailableOnly, true)
    val difficulties by rememberSetting(SettingsKeys.ddrDifficultyFilters, emptySet())
    val levels by rememberSetting(SettingsKeys.ddrLevelFilters, emptySet())
    val clearLamps by rememberSetting(SettingsKeys.ddrClearLampFilters, emptySet())
    val ranks by rememberSetting(SettingsKeys.ddrRankFilters, emptySet())
    val dataVersion by container.dataVersion.collectAsState()
    val filters = DDRFilterOptions(onlyPlayed, difficulties, levels, clearLamps, ranks)
    LaunchedEffect(playStyle, filters, dataVersion) { container.analyticsStore.reloadDDR(playStyle, filters) }
    val data by container.analyticsStore.ddr.collectAsState()
    ChartAnalyticsSection(ddrSpec, data ?: ChartAnalyticsData(), isEditing, onNavigate)
}

@Composable
private fun ChartAnalyticsSection(
    spec: ChartGameSpec,
    data: ChartAnalyticsData,
    isEditing: Boolean,
    onNavigate: (String) -> Unit,
    officialClass: String? = null
) {
    val darkTheme = isSystemInDarkTheme()
    val layout = rememberCardLayout(
        spec.orderKey, spec.visibleKey, spec.collapsedKey,
        spec.defaultOrder, spec.defaultVisible(spec.defaultOrder)
    )
    val isOverviewVisible by rememberSetting(SettingsKeys.sectionOverviewVisible, true)
    val isLastPlayVisible by rememberSetting(SettingsKeys.sectionLastPlayVisible, true)
    Column(
        modifier = Modifier.padding(top = 8.dp),
        verticalArrangement = Arrangement.spacedBy(DesignMetrics.sectionGap)
    ) {
        val shownOverview = if (isOverviewVisible) layout.shown(spec.overviewCards, isEditing) else emptyList()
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
                        canMoveBackward = layout.canMove(id, -1) { it in spec.overviewCards },
                        canMoveForward = layout.canMove(id, 1) { it in spec.overviewCards },
                        onMoveBackward = { layout.move(id, -1) { it in spec.overviewCards } },
                        onMoveForward = { layout.move(id, 1) { it in spec.overviewCards } }
                    ) {
                        if (id == CHART_CARD_CLASS) {
                            ClassCard(spec, data, officialClass)
                            return@EditableCard
                        }
                        if (id == CHART_CARD_TREND) {
                            OverviewCard(
                                caption = spec.trendCaptionRes?.let { stringResource(it) }.orEmpty(),
                                onClick = if (isEditing) {
                                    null
                                } else {
                                    { onNavigate(Routes.chartAnalytics(spec.game, Routes.CHART_DETAIL_TREND)) }
                                }
                            ) {
                                TrendCardContent(data.trend, spec.trendColor, spec.trendFormat)
                            }
                            return@EditableCard
                        }
                        val isClear = id == CHART_CARD_CLEAR_BREAKDOWN
                        val totals = if (isClear) {
                            data.totalClearCounts(spec.clearKeys)
                        } else {
                            data.totalGradeCounts(spec.gradeKeys)
                        }.filter { it.second > 0 }
                        OverviewCard(
                            caption = stringResource(if (isClear) spec.clearCaptionRes else spec.gradeCaptionRes),
                            onClick = if (isEditing) {
                                null
                            } else {
                                {
                                    onNavigate(
                                        Routes.chartAnalytics(
                                            spec.game,
                                            if (isClear) {
                                                Routes.CHART_DETAIL_CLEAR_BREAKDOWN
                                            } else {
                                                Routes.CHART_DETAIL_GRADE_BREAKDOWN
                                            }
                                        )
                                    )
                                }
                            }
                        ) {
                            StackedBreakdownBar(
                                items = totals.map { (key, count) ->
                                    StackedBreakdownItem(
                                        label = if (isClear) spec.clearLabel(key) else spec.gradeLabel(key),
                                        value = count,
                                        color = if (isClear) {
                                            spec.clearColor(key, darkTheme)
                                        } else {
                                            spec.gradeColor(key, darkTheme)
                                        }
                                    ) {
                                        if (isClear) spec.ClearLabel(key, 10.sp) else spec.GradeLabel(key, 10.sp)
                                    }
                                },
                                modifier = Modifier.fillMaxSize(),
                                emptyText = stringResource(R.string.analytics_no_data)
                            )
                        }
                    }
                }
            }
        }

        fun lastPlayCount(id: String): Int {
            val clearType = id.removePrefix(CHART_CARD_NEW_CLEAR_PREFIX)
                .takeIf { id.startsWith(CHART_CARD_NEW_CLEAR_PREFIX) }
            val grade = id.removePrefix(CHART_CARD_NEW_GRADE_PREFIX)
                .takeIf { id.startsWith(CHART_CARD_NEW_GRADE_PREFIX) }
            return when {
                clearType != null -> data.newClears[clearType]?.size ?: 0
                grade != null -> data.newGrades[grade]?.size ?: 0
                else -> data.newHighScores.size
            }
        }
        val shownLastPlay = if (isLastPlayVisible) {
            layout.shown(spec.lastPlayCards, isEditing).filter { isEditing || lastPlayCount(it) > 0 }
        } else {
            emptyList()
        }
        if (shownLastPlay.isNotEmpty()) {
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
                    shownLastPlay.forEach { id ->
                        val clearType = id.removePrefix(CHART_CARD_NEW_CLEAR_PREFIX)
                            .takeIf { id.startsWith(CHART_CARD_NEW_CLEAR_PREFIX) }
                        val grade = id.removePrefix(CHART_CARD_NEW_GRADE_PREFIX)
                            .takeIf { id.startsWith(CHART_CARD_NEW_GRADE_PREFIX) }
                        val route = when {
                            clearType != null -> Routes.chartAnalytics(spec.game, Routes.CHART_DETAIL_NEW_CLEARS, clearType)
                            grade != null -> Routes.chartAnalytics(spec.game, Routes.CHART_DETAIL_NEW_GRADES, grade)
                            else -> Routes.chartAnalytics(spec.game, Routes.CHART_DETAIL_NEW_HIGH_SCORES)
                        }
                        EditableCard(
                            isEditing = isEditing,
                            isVisible = layout.isVisible(id),
                            onToggle = { layout.toggleVisible(id) },
                            canMoveBackward = layout.canMove(id, -1) { it in spec.lastPlayCards },
                            canMoveForward = layout.canMove(id, 1) { it in spec.lastPlayCards },
                            onMoveBackward = { layout.move(id, -1) { it in spec.lastPlayCards } },
                            onMoveForward = { layout.move(id, 1) { it in spec.lastPlayCards } },
                            modifier = Modifier
                                .then(if (isEditing) Modifier.widthIn(min = 96.dp) else Modifier)
                                .fillMaxHeight()
                        ) {
                            CountCard(
                                count = lastPlayCount(id),
                                title = when {
                                    clearType != null -> spec.clearLabel(clearType)
                                    grade != null -> grade
                                    else -> stringResource(R.string.analytics_new_record)
                                },
                                railColor = when {
                                    clearType != null -> spec.clearColor(clearType, darkTheme)
                                    grade != null -> spec.gradeColor(grade, darkTheme)
                                    else -> MaterialTheme.colorScheme.onSurface
                                },
                                modifier = Modifier.fillMaxHeight(),
                                onClick = if (isEditing) null else { { onNavigate(route) } }
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun SDVXSuggestionsSection(container: AppContainer, onNavigate: (String) -> Unit) {
    val data by container.analyticsStore.sdvx.collectAsState()
    val suggestions = data?.suggestions.orEmpty()
    var isSharing by remember { mutableStateOf(false) }
    val nowEpoch = System.currentTimeMillis() / 1000L
    SuggestionSections(
        listOf(
            SuggestionSectionSpec(
                id = SuggestionCards.SDVX_VOLFORCE,
                title = "VOLFORCE",
                canShare = suggestions.isNotEmpty(),
                onShare = { isSharing = true }
            ) {
                SuggestionRows(suggestions) { suggestion ->
                    val record = suggestion.record as? SDVXSongRecord ?: return@SuggestionRows
                    SDVXScoreRow(
                        record = record,
                        verticalPadding = 5.dp,
                        accessory = {
                            SuggestionTarget(gain = suggestion.gainText, isInline = false) {
                                SDVXGradeText(suggestion.target)
                            }
                        },
                        onClick = { onNavigate(Routes.sdvxViewer(record.title, nowEpoch, record.difficulty)) }
                    )
                }
            }
        )
    )
    if (isSharing) {
        val profile by container.profileRepository.sdvx.collectAsState()
        ShareCardSheet(
            game = Game.SOUND_VOLTEX,
            profile = profile.toShareCardProfile(),
            entries = suggestions.take(SuggestionCards.SECTION_LIMIT)
                .mapNotNull { (it.record as? SDVXSongRecord)?.toShareCardEntry() },
            onDismiss = { isSharing = false }
        )
    }
}

@Composable
fun DDRSuggestionsSection(container: AppContainer, playStyle: DDRPlayStyle, onNavigate: (String) -> Unit) {
    val data by container.analyticsStore.ddr.collectAsState()
    val suggestions = data?.suggestions.orEmpty()
    var isSharing by remember { mutableStateOf(false) }
    val nowEpoch = System.currentTimeMillis() / 1000L
    SuggestionSections(
        listOf(
            SuggestionSectionSpec(
                id = SuggestionCards.DDR_FLARE_SKILL,
                title = "FLARE SKILL",
                canShare = suggestions.isNotEmpty(),
                onShare = { isSharing = true }
            ) {
                SuggestionRows(suggestions) { suggestion ->
                    val record = suggestion.record as? DDRSongRecord ?: return@SuggestionRows
                    DDRScoreRow(
                        record = record,
                        verticalPadding = 5.dp,
                        accessory = {
                            SuggestionTarget(gain = suggestion.gainText, isInline = false) {
                                Text(
                                    text = "FLARE ${suggestion.target}",
                                    style = playline(LineSize.caption),
                                    color = Palette.orange,
                                    maxLines = 1
                                )
                            }
                        },
                        onClick = {
                            onNavigate(Routes.ddrViewer(record.songIndex, nowEpoch, record.style, record.difficulty))
                        }
                    )
                }
            }
        )
    )
    if (isSharing) {
        val profile by container.profileRepository.ddr.collectAsState()
        ShareCardSheet(
            game = Game.DANCE_DANCE_REVOLUTION,
            profile = profile.toShareCardProfile(playStyle),
            playStyle = playStyle.displayName,
            entries = suggestions.take(SuggestionCards.SECTION_LIMIT)
                .mapNotNull { (it.record as? DDRSongRecord)?.toShareCardEntry() },
            onDismiss = { isSharing = false }
        )
    }
}

@Composable
internal fun ChartGameSpec.ClearLabel(key: String, size: TextUnit) {
    ClearTypeLabel(clearLabel(key), clearColor(key, isSystemInDarkTheme()), size)
}

@Composable
internal fun ChartGameSpec.GradeLabel(key: String, size: TextUnit) {
    when (game) {
        Game.SOUND_VOLTEX -> SDVXGradeText(key, size)
        Game.POLARIS_CHORD -> PolarisChordGradeText(key, size)
        else -> Text(
            text = gradeLabel(key),
            style = playline(size),
            color = gradeColor(key, isSystemInDarkTheme()),
            maxLines = 1
        )
    }
}

@Composable
private fun ClassCard(spec: ChartGameSpec, data: ChartAnalyticsData, officialClass: String?) {
    val value = officialClass?.toDoubleOrNull() ?: data.classValue ?: 0.0
    val text = officialClass ?: String.format(java.util.Locale.ROOT, "%.2f", value)
    val tier = PopnClass.tier(value)
    OverviewCard(
        caption = stringResource(spec.classCaptionRes ?: R.string.popn_class),
        contentHeight = 160.dp,
        onClick = null
    ) {
        Column(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.Bottom
        ) {
            Text(
                text = tier.name,
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold,
                color = PopnColors.classTierColor(value)
            )
            Text(
                text = text,
                style = MaterialTheme.typography.headlineLarge.gameFont(),
                fontWeight = FontWeight.Black,
                fontSize = 32.sp,
                maxLines = 1
            )
        }
    }
}
