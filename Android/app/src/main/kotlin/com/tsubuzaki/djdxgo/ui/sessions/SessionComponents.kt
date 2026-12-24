package com.tsubuzaki.djdxgo.ui.sessions

import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.Error
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.sessions.CapturedPlay
import com.tsubuzaki.djdxgo.data.sessions.CapturedPlayState
import com.tsubuzaki.djdxgo.data.sessions.SDVXCapturedPlay
import com.tsubuzaki.djdxgo.data.sessions.SessionPlay
import com.tsubuzaki.djdxgo.data.sessions.SessionSongInfo
import com.tsubuzaki.djdxgo.ui.common.RailCard
import com.tsubuzaki.djdxgo.ui.games.SDVXScoreRow
import com.tsubuzaki.djdxgo.ui.iidx.IIDXScoreRow
import com.tsubuzaki.djdxgo.ui.iidx.noteCount
import com.tsubuzaki.djdxgo.ui.iidx.scoreRate
import com.tsubuzaki.djdxgo.ui.theme.GameFontWidth
import com.tsubuzaki.djdxgo.ui.theme.Palette
import com.tsubuzaki.djdxgo.ui.theme.gameFont
import com.tsubuzaki.djdxgo.ui.theme.playline

@Composable
internal fun durationText(milliseconds: Long): String {
    val minutes = (milliseconds / 60_000L).toInt()
    return if (minutes >= 60) {
        stringResource(R.string.sessions_hours_minutes, minutes / 60, minutes % 60)
    } else {
        stringResource(R.string.sessions_minutes, minutes)
    }
}

@Composable
internal fun CapturedPlayRow(play: SessionPlay, info: SessionSongInfo, onClick: () -> Unit, onDelete: () -> Unit) {
    var isDeleting by remember { mutableStateOf(false) }
    Column(
        modifier = Modifier.combinedClickable(
            onClick = { if (!play.isInProgress) onClick() },
            onLongClick = { if (!play.isInProgress) isDeleting = true }
        )
    ) {
        val reviewMark: (@Composable RowScope.() -> Unit)? = if (play.state == CapturedPlayState.NEEDS_REVIEW) {
            {
                Icon(
                    Icons.Default.Error,
                    contentDescription = stringResource(R.string.sessions_state_needs_review),
                    tint = Palette.orange,
                    modifier = Modifier.size(16.dp)
                )
            }
        } else {
            null
        }
        val unknownTitle = stringResource(R.string.sessions_unknown_song)
        when {
            !play.hasResult -> StatusRow(play)
            play is SDVXCapturedPlay -> SDVXScoreRow(
                record = play.songRecord(unknownTitle),
                inlineAccessory = reviewMark,
                onClick = null
            )
            play is CapturedPlay -> {
                val level = play.level ?: IIDXLevel.ANOTHER
                IIDXScoreRow(
                    record = play.songRecord(unknownTitle, info.records),
                    level = level,
                    score = play.levelScore,
                    scoreRate = scoreRate(play.exScore, info.song(play.songTitle)?.noteCount(play.playType, level)),
                    genreVisible = false,
                    artistVisible = true,
                    levelVisible = play.difficulty > 0,
                    djLevelVisible = true,
                    scoreRateVisible = true,
                    scoreVisible = true,
                    lastPlayDateVisible = false,
                    inlineAccessory = reviewMark,
                    onClick = null
                )
            }
        }
        HorizontalDivider()
    }
    if (isDeleting) {
        ConfirmDeleteDialog(
            title = stringResource(R.string.sessions_delete_play_confirm),
            message = null,
            onDismiss = { isDeleting = false },
            onConfirm = onDelete
        )
    }
}

@Composable
private fun StatusRow(play: SessionPlay) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(IntrinsicSize.Min)
            .padding(end = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .width(10.dp)
                .fillMaxHeight()
                .background(Palette.gray.copy(alpha = 0.3f))
        )
        Text(
            text = play.songTitle ?: stringResource(R.string.sessions_unknown_song),
            style = MaterialTheme.typography.bodyLarge.gameFont(GameFontWidth.COMPRESSED),
            fontWeight = FontWeight.Black,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier
                .weight(1f)
                .padding(vertical = 16.dp)
        )
        when (play.state) {
            CapturedPlayState.PENDING -> Icon(
                Icons.Default.Schedule,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(18.dp)
            )
            CapturedPlayState.PROCESSING -> CircularProgressIndicator(
                modifier = Modifier.size(18.dp),
                strokeWidth = 2.dp
            )
            else -> Icon(
                Icons.Default.Cancel,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.error,
                modifier = Modifier.size(18.dp)
            )
        }
        Text(
            text = stringResource(
                when (play.state) {
                    CapturedPlayState.PENDING -> R.string.sessions_state_pending
                    CapturedPlayState.PROCESSING -> R.string.sessions_state_processing
                    else -> R.string.sessions_state_failed
                }
            ),
            style = playline(),
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

@Composable
internal fun SongDataWarning(game: Game, onClick: () -> Unit, modifier: Modifier = Modifier) {
    RailCard(modifier = modifier.fillMaxWidth(), railColor = Palette.orange, onClick = onClick) {
        Row(
            modifier = Modifier.padding(12.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Icon(Icons.Default.Warning, contentDescription = null, tint = Palette.orange)
            Column {
                Text(
                    stringResource(R.string.sessions_data_warning_title),
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.Bold
                )
                Text(
                    stringResource(
                        if (game == Game.SOUND_VOLTEX) {
                            R.string.sessions_data_warning_message_sdvx
                        } else {
                            R.string.sessions_data_warning_message
                        }
                    ),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}

@Composable
internal fun ConfirmDeleteDialog(title: String, message: String?, onDismiss: () -> Unit, onConfirm: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = message?.let { { Text(it) } },
        confirmButton = {
            TextButton(onClick = {
                onDismiss()
                onConfirm()
            }) {
                Text(stringResource(R.string.shared_delete), color = MaterialTheme.colorScheme.error)
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.shared_cancel)) } }
    )
}
