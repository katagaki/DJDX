package com.tsubuzaki.djdxgo.ui.sessions

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.lamp.LampSnapshotStore
import com.tsubuzaki.djdxgo.data.sessions.PlaySessionStore
import com.tsubuzaki.djdxgo.ui.Routes
import com.tsubuzaki.djdxgo.ui.common.CardLabel
import com.tsubuzaki.djdxgo.ui.common.DetailScaffold
import com.tsubuzaki.djdxgo.ui.common.LevelBadgeLayout
import com.tsubuzaki.djdxgo.ui.common.PlaylineBadge
import com.tsubuzaki.djdxgo.ui.iidx.IIDXJudgment
import com.tsubuzaki.djdxgo.ui.iidx.IIDXJudgmentBreakdown
import com.tsubuzaki.djdxgo.ui.iidx.IIDXLevelBadge
import com.tsubuzaki.djdxgo.ui.iidx.IIDXResultSummary
import com.tsubuzaki.djdxgo.ui.iidx.LampCommunitySections
import com.tsubuzaki.djdxgo.ui.iidx.ViewerHeader
import com.tsubuzaki.djdxgo.ui.iidx.noteCount
import com.tsubuzaki.djdxgo.ui.theme.scoreline

@Composable
fun CapturedPlayScreen(
    store: PlaySessionStore,
    snapshotStore: LampSnapshotStore,
    playID: String,
    onBack: () -> Unit,
    onNavigate: (String) -> Unit
) {
    val play by remember(playID) { store.play(playID) }.collectAsState(initial = null)
    val info by remember { store.songInfo(Game.IIDX_ARCADE) }.collectAsState(initial = null)

    DetailScaffold(
        title = stringResource(R.string.sessions_play_title),
        onBack = onBack,
        actions = {
            TextButton(onClick = { play?.let { onNavigate(Routes.capturedPlayEditor(it)) } }) {
                Text(stringResource(R.string.shared_edit))
            }
        }
    ) { padding ->
        val current = play ?: return@DetailScaffold
        val songInfo = info ?: return@DetailScaffold
        val level = current.level
        val song = songInfo.song(current.songTitle)
        val noteCount = level?.let { song?.noteCount(current.playType, it) }
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp)
                .padding(bottom = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            ViewerHeader(current.songRecord(stringResource(R.string.sessions_unknown_song), songInfo.records))
            Row(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                if (level != null && current.difficulty > 0) {
                    IIDXLevelBadge(level, current.difficulty, layout = LevelBadgeLayout.HORIZONTAL)
                }
                PlaylineBadge(current.playType.displayName, size = 13.dp)
            }
            IIDXResultSummary(current.levelScore, noteCount)
            IIDXJudgmentBreakdown(
                listOf(
                    IIDXJudgment.PERFECT_GREAT to current.perfectGreat,
                    IIDXJudgment.GREAT to current.great,
                    IIDXJudgment.GOOD to current.good,
                    IIDXJudgment.BAD to current.bad,
                    IIDXJudgment.POOR to current.poor
                )
            )
            noteCount?.let { ValueRow("NOTES", it.toString()) }
            song?.time?.takeIf { it.isNotEmpty() }?.let { ValueRow("LENGTH", it) }
            if (level != null && song != null) {
                LampCommunitySections(
                    store = snapshotStore,
                    title = song.title,
                    level = level,
                    playType = current.playType,
                    noteCount = noteCount,
                    clearType = current.clearType,
                    score = current.exScore
                )
            }
        }
    }
}

@Composable
private fun ValueRow(label: String, value: String) {
    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        CardLabel(label, modifier = Modifier.weight(1f))
        Text(value, style = scoreline(), color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
