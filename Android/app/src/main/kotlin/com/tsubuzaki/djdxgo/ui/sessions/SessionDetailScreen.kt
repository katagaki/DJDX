package com.tsubuzaki.djdxgo.ui.sessions

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXDJLevel
import com.tsubuzaki.djdxgo.data.sdvx.SDVXClearType
import com.tsubuzaki.djdxgo.data.sdvx.SDVXGrade
import com.tsubuzaki.djdxgo.data.sessions.CapturedPlay
import com.tsubuzaki.djdxgo.data.sessions.PlaySession
import com.tsubuzaki.djdxgo.data.sessions.PlaySessionStore
import com.tsubuzaki.djdxgo.data.sessions.SDVXCapturedPlay
import com.tsubuzaki.djdxgo.data.sessions.SessionPlay
import com.tsubuzaki.djdxgo.ui.Routes
import com.tsubuzaki.djdxgo.ui.common.CardLabel
import com.tsubuzaki.djdxgo.ui.common.ChartCard
import com.tsubuzaki.djdxgo.ui.common.DesignMetrics
import com.tsubuzaki.djdxgo.ui.common.DetailScaffold
import com.tsubuzaki.djdxgo.ui.common.IIDXClearTypeText
import com.tsubuzaki.djdxgo.ui.common.IIDXDJLevelText
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import com.tsubuzaki.djdxgo.ui.common.StackedBreakdownBar
import com.tsubuzaki.djdxgo.ui.common.StackedBreakdownItem
import com.tsubuzaki.djdxgo.ui.games.ClearTypeLabel
import com.tsubuzaki.djdxgo.ui.games.SDVXGradeText
import com.tsubuzaki.djdxgo.ui.theme.IIDXColors
import com.tsubuzaki.djdxgo.ui.theme.SDVXColors
import com.tsubuzaki.djdxgo.ui.theme.playline
import java.time.Instant
import java.time.ZoneId
import kotlin.math.abs
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.launch

@Composable
fun SessionDetailScreen(
    store: PlaySessionStore,
    sessionID: String,
    onBack: () -> Unit,
    onNavigate: (String) -> Unit
) {
    val scope = rememberCoroutineScope()
    val sessions by store.sessions.collectAsState()
    val session = sessions?.firstOrNull { it.id == sessionID }
    val info by remember(session?.id) { session?.let { store.songInfo(it.game) } ?: emptyFlow() }
        .collectAsState(initial = null)
    val plays by remember(session?.id) { session?.let(store::plays) ?: emptyFlow() }.collectAsState(initial = null)
    var isSummaryExpanded by rememberSaveable { mutableStateOf(true) }
    var isPlaysExpanded by rememberSaveable { mutableStateOf(true) }
    var isDeleting by remember { mutableStateOf(false) }

    DetailScaffold(
        title = session?.let { zoned(it.startDate).format(localizedFormatter("yMMMd")) }.orEmpty(),
        onBack = onBack,
        actions = {
            IconButton(onClick = { isDeleting = true }) {
                Icon(Icons.Outlined.Delete, contentDescription = stringResource(R.string.shared_delete))
            }
        }
    ) { padding ->
        val loadedPlays = plays
        val songInfo = info
        if (session == null || loadedPlays == null || songInfo == null) return@DetailScaffold
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
            contentPadding = PaddingValues(bottom = 24.dp)
        ) {
            item {
                SectionHeader(
                    title = stringResource(R.string.sessions_summary),
                    isCollapsible = true,
                    isExpanded = isSummaryExpanded,
                    onToggle = { isSummaryExpanded = !isSummaryExpanded }
                )
            }
            if (isSummaryExpanded) {
                item { SummaryCards(session, loadedPlays, sessions.orEmpty()) }
            }
            item {
                SectionHeader(
                    title = stringResource(R.string.sessions_plays),
                    isCollapsible = true,
                    isExpanded = isPlaysExpanded,
                    onToggle = { isPlaysExpanded = !isPlaysExpanded },
                    modifier = Modifier.padding(top = DesignMetrics.sectionGap)
                )
            }
            if (!isPlaysExpanded) return@LazyColumn
            if (loadedPlays.isEmpty()) {
                item {
                    Text(
                        stringResource(R.string.sessions_empty_title),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 24.dp)
                    )
                }
                return@LazyColumn
            }
            if (!songInfo.hasSongNames) {
                item {
                    SongDataWarning(
                        game = session.game,
                        onClick = { onNavigate(Routes.EXTERNAL_DATA) },
                        modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 8.dp)
                    )
                }
            }
            item { HorizontalDivider() }
            items(loadedPlays, key = { it.id }) { play ->
                CapturedPlayRow(
                    play = play,
                    info = songInfo,
                    onClick = {
                        onNavigate(
                            if (play.hasConfidentResult) {
                                Routes.capturedPlay(play)
                            } else {
                                Routes.capturedPlayEditor(play)
                            }
                        )
                    },
                    onDelete = { scope.launch { store.deletePlay(play.id) } }
                )
            }
        }
    }

    if (isDeleting) {
        ConfirmDeleteDialog(
            title = stringResource(R.string.sessions_delete_confirm),
            message = stringResource(R.string.sessions_delete_message),
            onDismiss = { isDeleting = false },
            onConfirm = {
                scope.launch {
                    store.deleteSession(sessionID)
                    onBack()
                }
            }
        )
    }
}

private fun zoned(date: Long) = Instant.ofEpochMilli(date).atZone(ZoneId.systemDefault())

@Composable
private fun SummaryCards(session: PlaySession, plays: List<SessionPlay>, sessions: List<PlaySession>) {
    Column(
        modifier = Modifier.padding(horizontal = DesignMetrics.horizontalInset),
        verticalArrangement = Arrangement.spacedBy(DesignMetrics.gap)
    ) {
        CardRow {
            val card = Modifier
                .weight(1f)
                .fillMaxHeight()
            ChartCard(stringResource(R.string.sessions_date), card) {
                val start = zoned(session.startDate)
                val time = localizedFormatter("jmm")
                Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    Text(
                        start.format(localizedFormatter("Md")),
                        style = playline(21.sp),
                        modifier = Modifier.alignByBaseline()
                    )
                    CardLabel(start.format(localizedFormatter("EEEE")), modifier = Modifier.alignByBaseline())
                }
                Text(
                    listOfNotNull(session.startDate, session.endDate).joinToString(" – ") { zoned(it).format(time) },
                    style = playline(14.sp),
                    autoSize = TextAutoSize.StepBased(minFontSize = 8.sp, maxFontSize = 14.sp),
                    maxLines = 1
                )
            }
            ChartCard(stringResource(R.string.sessions_elapsed), card) {
                Text(durationText(session.duration), style = playline(21.sp), maxLines = 1)
                CardLabel(comparisonText(session, plays.size, sessions))
            }
        }
        if (plays.isNotEmpty()) {
            val isSDVX = session.game == Game.SOUND_VOLTEX
            CardRow {
                val card = Modifier
                    .weight(1f)
                    .fillMaxHeight()
                ChartCard(
                    stringResource(
                        if (isSDVX) R.string.analytics_grade_breakdown else R.string.sessions_dj_level_breakdown
                    ),
                    card
                ) {
                    StackedBreakdownBar(
                        if (isSDVX) {
                            sdvxGradeItems(plays.filterIsInstance<SDVXCapturedPlay>(), isSystemInDarkTheme())
                        } else {
                            djLevelItems(plays.filterIsInstance<CapturedPlay>())
                        },
                        emptyText = "--"
                    )
                }
                ChartCard(
                    stringResource(
                        if (isSDVX) R.string.analytics_clear_breakdown else R.string.sessions_clear_type_breakdown
                    ),
                    card
                ) {
                    StackedBreakdownBar(
                        if (isSDVX) {
                            sdvxClearTypeItems(plays.filterIsInstance<SDVXCapturedPlay>())
                        } else {
                            clearTypeItems(plays.filterIsInstance<CapturedPlay>())
                        },
                        emptyText = "--"
                    )
                }
            }
        }
    }
}

private fun djLevelItems(plays: List<CapturedPlay>) = IIDXDJLevel.sorted.reversed().mapNotNull { level ->
    val count = plays.count { it.djLevel == level.value }
    if (count == 0) return@mapNotNull null
    StackedBreakdownItem(level.value, count, IIDXColors.djLevelColor(level.value)) {
        IIDXDJLevelText(djLevel = level.value, style = playline(10.sp))
    }
}

private fun clearTypeItems(plays: List<CapturedPlay>) = IIDXClearType.sortedWithoutNoPlay.mapNotNull { type ->
    val count = plays.count { it.clearType == type.value }
    if (count == 0) return@mapNotNull null
    val label: @Composable () -> Unit = {
        IIDXClearTypeText(clearType = type.value, label = type.abbreviation, style = playline(7.5.sp))
    }
    if (type == IIDXClearType.FULL_COMBO_CLEAR) {
        StackedBreakdownItem(type.value, count, IIDXColors.fullComboLampBrush, label)
    } else {
        StackedBreakdownItem(type.value, count, IIDXColors.clearTypeColor(type.value), label)
    }
}

private fun sdvxGradeItems(plays: List<SDVXCapturedPlay>, darkTheme: Boolean) = SDVXGrade.sorted.mapNotNull { grade ->
    val count = plays.count { it.grade == grade }
    if (count == 0) return@mapNotNull null
    StackedBreakdownItem(grade.value, count, SDVXColors.gradeColor(grade.value, darkTheme)) {
        SDVXGradeText(grade.value, 10.sp)
    }
}

private fun sdvxClearTypeItems(plays: List<SDVXCapturedPlay>) = SDVXClearType.sorted.mapNotNull { type ->
    val count = plays.count { it.clearType == type.value }
    if (count == 0 || type == SDVXClearType.NO_PLAY) return@mapNotNull null
    val color = SDVXColors.clearTypeColor(type.value)
    StackedBreakdownItem(type.value, count, color) { ClearTypeLabel(type.abbreviation, color, 10.sp) }
}

@Composable
private fun CardRow(content: @Composable RowScope.() -> Unit) {
    Row(
        modifier = Modifier.height(IntrinsicSize.Min),
        horizontalArrangement = Arrangement.spacedBy(DesignMetrics.gap),
        content = content
    )
}

@Composable
private fun comparisonText(session: PlaySession, playCount: Int, sessions: List<PlaySession>): String {
    val others = sessions.filter { !it.isActive && it.id != session.id && it.game == session.game }
    if (session.isActive || others.isEmpty()) return "$playCount " + stringResource(R.string.sessions_plays)
    val average = others.map { it.duration }.average().toLong()
    val difference = session.duration / 60_000L - (average + 30_000L) / 60_000L
    if (difference == 0L) return stringResource(R.string.sessions_elapsed_same)
    return stringResource(
        if (difference > 0) R.string.sessions_elapsed_longer else R.string.sessions_elapsed_shorter,
        durationText(abs(difference) * 60_000L)
    )
}
