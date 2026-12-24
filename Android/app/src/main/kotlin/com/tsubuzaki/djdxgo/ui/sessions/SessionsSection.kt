package com.tsubuzaki.djdxgo.ui.sessions

import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CameraAlt
import androidx.compose.material.icons.filled.Error
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.SettingsKeys
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.sdvx.SDVXClearType
import com.tsubuzaki.djdxgo.data.sessions.PlaySession
import com.tsubuzaki.djdxgo.data.sessions.PlaySessionStore
import com.tsubuzaki.djdxgo.data.sessions.PlaySessionSummary
import com.tsubuzaki.djdxgo.data.setSetting
import com.tsubuzaki.djdxgo.ui.Routes
import com.tsubuzaki.djdxgo.ui.common.CardLabel
import com.tsubuzaki.djdxgo.ui.common.DesignMetrics
import com.tsubuzaki.djdxgo.ui.common.FullComboRainbowFill
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import com.tsubuzaki.djdxgo.ui.common.hairlineColor
import com.tsubuzaki.djdxgo.ui.common.railCard
import com.tsubuzaki.djdxgo.ui.iidx.rememberSetting
import com.tsubuzaki.djdxgo.ui.theme.IIDXColors
import com.tsubuzaki.djdxgo.ui.theme.Palette
import com.tsubuzaki.djdxgo.ui.theme.SDVXColors
import com.tsubuzaki.djdxgo.ui.theme.playline
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
fun SessionsSection(store: PlaySessionStore, game: Game, onNavigate: (String) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val isExpanded by rememberSetting(SettingsKeys.sessionsExpanded, true)
    val sessions by store.sessions.collectAsState()
    val summaries by store.summaries.collectAsState(initial = emptyMap())
    val loaded = sessions ?: return
    val active = loaded.firstOrNull { it.isActive }
    val shown = listOfNotNull(active) + loaded.filter { !it.isActive && it.game == game }

    Column(
        modifier = Modifier.padding(top = DesignMetrics.sectionGap),
        verticalArrangement = Arrangement.spacedBy(DesignMetrics.gap)
    ) {
        SectionHeader(
            title = stringResource(R.string.sessions_title),
            isCollapsible = true,
            isExpanded = isExpanded,
            onToggle = { scope.launch { context.setSetting(SettingsKeys.sessionsExpanded, !isExpanded) } },
            actions = {
                IconButton(
                    onClick = {
                        scope.launch {
                            store.startSession(game)
                            onNavigate(Routes.activeSession(isCapturing = active != null))
                        }
                    },
                    modifier = Modifier.size(DesignMetrics.sectionHeaderIconSize)
                ) {
                    Icon(
                        if (active == null) Icons.Default.PlayArrow else Icons.Default.CameraAlt,
                        contentDescription = stringResource(
                            if (active == null) R.string.sessions_start else R.string.sessions_capture
                        )
                    )
                }
            }
        )
        if (isExpanded) {
            if (shown.isEmpty()) {
                Text(
                    stringResource(R.string.sessions_history_empty),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodyMedium,
                    modifier = Modifier.padding(horizontal = DesignMetrics.horizontalInset)
                )
            } else {
                LazyRow(
                    contentPadding = PaddingValues(horizontal = DesignMetrics.horizontalInset),
                    horizontalArrangement = Arrangement.spacedBy(DesignMetrics.gap)
                ) {
                    items(shown, key = { it.id }) { session ->
                        SessionCard(
                            session = session,
                            summary = summaries[session.id] ?: PlaySessionSummary(),
                            onClick = {
                                onNavigate(
                                    if (session.isActive) Routes.activeSession() else Routes.sessionDetail(session.id)
                                )
                            },
                            onDelete = { scope.launch { store.deleteSession(session.id) } }
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SessionCard(
    session: PlaySession,
    summary: PlaySessionSummary,
    onClick: () -> Unit,
    onDelete: () -> Unit
) {
    var isDeleting by remember { mutableStateOf(false) }
    Column(
        modifier = Modifier
            .width(180.dp)
            .railCard(if (session.isActive) MaterialTheme.colorScheme.primary else null)
            .combinedClickable(
                onClick = onClick,
                onLongClick = { if (!session.isActive) isDeleting = true }
            )
            .padding(DesignMetrics.cardPadding),
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            CardLabel(
                if (session.isActive) stringResource(R.string.sessions_in_progress) else shortDate(session.startDate),
                modifier = Modifier.weight(1f)
            )
            if (summary.reviewCount > 0) {
                Icon(
                    Icons.Default.Error,
                    contentDescription = stringResource(R.string.sessions_state_needs_review),
                    tint = Palette.orange,
                    modifier = Modifier.size(13.dp)
                )
                CardLabel(summary.reviewCount.toString(), color = Palette.orange)
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(
                summary.playCount.toString(),
                style = playline(22.sp),
                modifier = Modifier.alignByBaseline()
            )
            CardLabel(
                stringResource(R.string.sessions_plays),
                modifier = Modifier
                    .weight(1f)
                    .alignByBaseline()
            )
            CardLabel(
                if (session.isActive) elapsedText(session.startDate) else durationText(session.duration),
                modifier = Modifier.alignByBaseline()
            )
        }
        ClearBar(session.game, summary)
    }
    if (isDeleting) {
        ConfirmDeleteDialog(
            title = stringResource(R.string.sessions_delete_confirm),
            message = stringResource(R.string.sessions_delete_message),
            onDismiss = { isDeleting = false },
            onConfirm = onDelete
        )
    }
}

@Composable
private fun ClearBar(game: Game, summary: PlaySessionSummary) {
    val order = if (game == Game.SOUND_VOLTEX) {
        SDVXClearType.sorted.filter { it != SDVXClearType.NO_PLAY }.map { it.value }
    } else {
        IIDXClearType.sortedWithoutNoPlay.map { it.value }
    }
    val clearTypes = order.mapNotNull { type -> summary.clearCounts[type]?.let { type to it } }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(DesignMetrics.barHeight)
            .background(if (clearTypes.isEmpty()) hairlineColor() else Color.Transparent),
        horizontalArrangement = Arrangement.spacedBy(DesignMetrics.barSegmentGap)
    ) {
        clearTypes.forEach { (clearType, count) ->
            val segment = Modifier
                .weight(count.toFloat())
                .height(DesignMetrics.barHeight)
            if (clearType == IIDXClearType.FULL_COMBO_CLEAR.value) {
                FullComboRainbowFill(segment)
            } else {
                val color = if (game == Game.SOUND_VOLTEX) {
                    SDVXColors.clearTypeColor(clearType)
                } else {
                    IIDXColors.clearTypeColor(clearType)
                }
                Box(segment.background(color))
            }
        }
    }
}

@Composable
internal fun elapsedText(startDate: Long): String {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(startDate) {
        while (true) {
            now = System.currentTimeMillis()
            delay(1000L - (now - startDate).mod(1000L))
        }
    }
    val seconds = ((now - startDate) / 1000L).coerceAtLeast(0L)
    return if (seconds >= 3600) {
        String.format(Locale.ROOT, "%d:%02d:%02d", seconds / 3600, seconds % 3600 / 60, seconds % 60)
    } else {
        String.format(Locale.ROOT, "%02d:%02d", seconds / 60, seconds % 60)
    }
}

private fun shortDate(date: Long): String {
    val day = Instant.ofEpochMilli(date).atZone(ZoneId.systemDefault()).toLocalDate()
    val skeleton = if (day.year == LocalDate.now().year) "MMMdEEE" else "yMMMdEEE"
    return day.format(localizedFormatter(skeleton))
}

internal fun localizedFormatter(skeleton: String): DateTimeFormatter {
    val locale = Locale.getDefault()
    return DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(locale, skeleton), locale)
}
