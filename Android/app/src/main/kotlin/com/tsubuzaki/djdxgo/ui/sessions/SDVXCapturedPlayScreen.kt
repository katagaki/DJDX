package com.tsubuzaki.djdxgo.ui.sessions

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.sdvx.SDVXClearType
import com.tsubuzaki.djdxgo.data.sessions.PlaySessionStore
import com.tsubuzaki.djdxgo.ui.Routes
import com.tsubuzaki.djdxgo.ui.common.DetailScaffold
import com.tsubuzaki.djdxgo.ui.common.LevelBadge
import com.tsubuzaki.djdxgo.ui.common.LevelBadgeLayout
import com.tsubuzaki.djdxgo.ui.common.RailCard
import com.tsubuzaki.djdxgo.ui.games.CountCell
import com.tsubuzaki.djdxgo.ui.games.DetailCard
import com.tsubuzaki.djdxgo.ui.games.DetailRow
import com.tsubuzaki.djdxgo.ui.games.SDVXGradeText
import com.tsubuzaki.djdxgo.ui.games.SDVXScoreText
import com.tsubuzaki.djdxgo.ui.games.ViewerTitle
import com.tsubuzaki.djdxgo.ui.theme.Palette
import com.tsubuzaki.djdxgo.ui.theme.SDVXColors
import java.time.Instant
import java.time.ZoneId

internal enum class SDVXJudgment(val label: String, val color: Color) {
    S_CRITICAL("S-CRITICAL", Palette.orange),
    CRITICAL("CRITICAL", Palette.yellow),
    NEAR("NEAR", Palette.pink),
    ERROR("ERROR", Palette.gray)
}

@Composable
fun SDVXCapturedPlayScreen(
    store: PlaySessionStore,
    playID: String,
    onBack: () -> Unit,
    onNavigate: (String) -> Unit
) {
    val play by remember(playID) { store.sdvxPlay(playID) }.collectAsState(initial = null)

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
            ViewerTitle(current.songTitle ?: stringResource(R.string.sessions_unknown_song))
            current.difficulty?.let {
                LevelBadge(
                    it.value, current.level, SDVXColors.difficultyColor(it.value),
                    layout = LevelBadgeLayout.HORIZONTAL
                )
            }
            Text(
                Instant.ofEpochMilli(current.captureDate).atZone(ZoneId.systemDefault())
                    .format(localizedFormatter("yMMMdjmm")),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                SDVXGradeText(current.grade.value, 28.sp)
                Spacer(modifier = Modifier.weight(1f))
                SDVXScoreText(current.score, 28.sp)
            }
            RailCard(modifier = Modifier.fillMaxWidth()) {
                Row(modifier = Modifier.padding(horizontal = 6.dp, vertical = 8.dp)) {
                    listOf(
                        SDVXJudgment.S_CRITICAL to current.sCritical,
                        SDVXJudgment.CRITICAL to current.critical,
                        SDVXJudgment.NEAR to current.near,
                        SDVXJudgment.ERROR to current.error
                    ).forEach { (judgment, count) -> CountCell(judgment.label, count.toString(), judgment.color) }
                }
            }
            DetailCard {
                DetailRow(
                    label = stringResource(R.string.sdvx_clear_type),
                    value = SDVXClearType.fromValue(current.clearType)?.abbreviation ?: current.clearType,
                    color = SDVXColors.clearTypeColor(current.clearType)
                )
                DetailRow(label = "MAX CHAIN", value = current.maxChain.toString())
                if (current.exScore > 0) {
                    DetailRow(label = stringResource(R.string.sdvx_ex_score), value = current.exScore.toString())
                }
            }
        }
    }
}
