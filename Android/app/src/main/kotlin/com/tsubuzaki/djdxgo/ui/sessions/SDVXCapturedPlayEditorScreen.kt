package com.tsubuzaki.djdxgo.ui.sessions

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.width
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.SongTitleMatcher
import com.tsubuzaki.djdxgo.data.sdvx.SDVXClearType
import com.tsubuzaki.djdxgo.data.sdvx.SDVXDifficulty
import com.tsubuzaki.djdxgo.data.sdvx.SDVXGrade
import com.tsubuzaki.djdxgo.data.sessions.CapturedPlayState
import com.tsubuzaki.djdxgo.data.sessions.PlaySessionStore
import com.tsubuzaki.djdxgo.data.sessions.SDVXCapturedPlay
import com.tsubuzaki.djdxgo.data.sessions.SDVXSongCandidate
import com.tsubuzaki.djdxgo.ui.common.BadgeFilterChip
import com.tsubuzaki.djdxgo.ui.common.CardLabel
import com.tsubuzaki.djdxgo.ui.common.LevelBadge
import com.tsubuzaki.djdxgo.ui.common.LevelBadgeLayout
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import com.tsubuzaki.djdxgo.ui.games.ClearTypeLabel
import com.tsubuzaki.djdxgo.ui.games.SDVXGradeText
import com.tsubuzaki.djdxgo.ui.games.SDVXScoreText
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.SDVXColors
import com.tsubuzaki.djdxgo.ui.theme.playline
import com.tsubuzaki.djdxgo.ui.theme.scoreline

private val levelPattern = Regex("[0-9]{0,2}([.][0-9]?)?")

@Composable
fun SDVXCapturedPlayEditorScreen(store: PlaySessionStore, playID: String, onBack: () -> Unit) {
    val stored by remember(playID) { store.sdvxPlay(playID) }.collectAsState(initial = null)
    val info by remember { store.songInfo(Game.SOUND_VOLTEX) }.collectAsState(initial = null)
    var draft by rememberDraft(playID, stored)

    fun update(play: SDVXCapturedPlay) {
        draft = play.copy(state = CapturedPlayState.DONE).also(store::save)
    }

    CapturedPlayEditorLayout(
        store = store,
        play = draft,
        onAccept = { draft?.let(::update) },
        onBack = onBack
    ) {
        draft?.let { EditorForm(it, info?.sdvxCandidates.orEmpty(), ::update) }
    }
}

private fun SDVXCapturedPlay.withKnownLevel(candidates: List<SDVXSongCandidate>): SDVXCapturedPlay {
    val key = SongTitleMatcher.key(songTitle.orEmpty())
    val known = difficulty?.let { chart -> candidates.firstOrNull { it.key == key }?.levels?.get(chart.sdvxInSlot) }
    if (known == null || known.toDoubleOrNull()?.toInt() == level.toDoubleOrNull()?.toInt()) return this
    return copy(level = known)
}

@Composable
private fun EditorForm(
    play: SDVXCapturedPlay,
    candidates: List<SDVXSongCandidate>,
    onUpdate: (SDVXCapturedPlay) -> Unit
) {
    val needsReview = play.state == CapturedPlayState.NEEDS_REVIEW || play.state == CapturedPlayState.FAILED
    val isEnabled = !play.isInProgress
    val hasClearType = play.clearType != SDVXClearType.NO_PLAY.value
    val update: (SDVXCapturedPlay) -> Unit = { if (isEnabled) onUpdate(it) }

    SectionHeader(title = stringResource(R.string.sessions_section_chart), inset = 0.dp)
    SongField(
        title = play.songTitle.orEmpty(),
        candidates = candidates,
        isEnabled = isEnabled,
        needsAttention = needsReview && !play.isSongMatched,
        style = MaterialTheme.typography.bodyLarge
            .copy(fontWeight = FontWeight.Bold, color = LocalContentColor.current),
        onChange = { update(play.copy(songTitle = it.ifEmpty { null }).withKnownLevel(candidates)) }
    )
    AttentionGroup(R.string.scores_filter_level, needsReview && play.difficulty == null) {
        SDVXDifficulty.sorted.forEach { difficulty ->
            BadgeFilterChip(
                isOn = play.difficulty == difficulty,
                isDimmed = play.difficulty != null && play.difficulty != difficulty,
                fill = SDVXColors.difficultyColor(difficulty.value),
                onClick = { update(play.copy(difficulty = difficulty).withKnownLevel(candidates)) }
            ) {
                Text(difficulty.abbreviation, fontSize = 11.sp, fontWeight = FontWeight.Black, color = Color.White)
            }
        }
    }
    Column {
        HorizontalDivider()
        EditorRow(
            label = { CardLabel(stringResource(R.string.scores_filter_difficulty)) },
            needsAttention = needsReview && play.level.isEmpty()
        ) {
            ValueField(
                value = play.level,
                isEnabled = isEnabled,
                width = 72.dp,
                keyboardType = KeyboardType.Decimal,
                accepts = levelPattern::matches,
                normalized = { it.trimEnd('.') },
                onChange = { update(play.copy(level = it)) }
            ) {
                if (play.level.isEmpty()) {
                    Text("--", style = scoreline(LineSize.title3), color = MaterialTheme.colorScheme.onSurfaceVariant)
                } else {
                    val difficulty = play.difficulty?.value.orEmpty()
                    LevelBadge(
                        difficulty, play.level, SDVXColors.difficultyColor(difficulty),
                        layout = LevelBadgeLayout.HORIZONTAL
                    )
                }
            }
        }
    }
    SectionHeader(title = stringResource(R.string.sessions_section_result), inset = 0.dp)
    AttentionGroup(R.string.scores_filter_clear_type, needsReview && !hasClearType) {
        SDVXClearType.sorted.filter { it != SDVXClearType.NO_PLAY }.forEach { type ->
            BadgeFilterChip(
                isOn = play.clearType == type.value,
                isDimmed = hasClearType && play.clearType != type.value,
                onClick = { update(play.copy(clearType = type.value)) }
            ) {
                ClearTypeLabel(type.abbreviation, SDVXColors.clearTypeColor(type.value), 12.sp)
            }
        }
    }
    Column {
        HorizontalDivider()
        EditorRow(
            label = { CardLabel(stringResource(R.string.sessions_score)) },
            needsAttention = needsReview && play.score <= 0
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                if (play.grade != SDVXGrade.NONE) SDVXGradeText(play.grade.value, LineSize.title3)
                NumberField(play.score, isEnabled, { update(play.copy(score = it)) }, maximumDigits = 8) {
                    SDVXScoreText(it, LineSize.title3)
                }
            }
        }
        val isMissingJudgments = needsReview && play.sCritical + play.critical <= 0
        val secondary = MaterialTheme.colorScheme.onSurfaceVariant
        CountRow(SDVXJudgment.S_CRITICAL, play.sCritical, isEnabled, isMissingJudgments) {
            update(play.copy(sCritical = it))
        }
        CountRow(SDVXJudgment.CRITICAL, play.critical, isEnabled, isMissingJudgments) {
            update(play.copy(critical = it))
        }
        CountRow(SDVXJudgment.NEAR, play.near, isEnabled) { update(play.copy(near = it)) }
        CountRow(SDVXJudgment.ERROR, play.error, isEnabled) { update(play.copy(error = it)) }
        CountRow("MAX CHAIN", secondary, play.maxChain, isEnabled) { update(play.copy(maxChain = it)) }
        CountRow("EX SCORE", secondary, play.exScore, isEnabled) { update(play.copy(exScore = it)) }
    }
}

@Composable
private fun CountRow(
    judgment: SDVXJudgment,
    value: Int,
    isEnabled: Boolean,
    needsAttention: Boolean = false,
    onChange: (Int) -> Unit
) = CountRow(judgment.label, judgment.color, value, isEnabled, needsAttention, onChange)

@Composable
private fun CountRow(
    title: String,
    color: Color,
    value: Int,
    isEnabled: Boolean,
    needsAttention: Boolean = false,
    onChange: (Int) -> Unit
) {
    EditorRow(label = { Text(title, style = playline(), color = color) }, needsAttention = needsAttention) {
        NumberField(value, isEnabled, onChange, maximumDigits = 5) {
            Text(it.toString(), style = scoreline(LineSize.title3))
        }
    }
}
