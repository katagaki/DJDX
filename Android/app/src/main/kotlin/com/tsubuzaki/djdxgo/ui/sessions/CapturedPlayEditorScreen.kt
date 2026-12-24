package com.tsubuzaki.djdxgo.ui.sessions

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXDJLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.data.sessions.CapturedPlay
import com.tsubuzaki.djdxgo.data.sessions.CapturedPlayState
import com.tsubuzaki.djdxgo.data.sessions.IIDXSongCandidate
import com.tsubuzaki.djdxgo.data.sessions.PlaySessionStore
import com.tsubuzaki.djdxgo.ui.common.BadgeFilterChip
import com.tsubuzaki.djdxgo.ui.common.CardLabel
import com.tsubuzaki.djdxgo.ui.common.IIDXClearTypeText
import com.tsubuzaki.djdxgo.ui.common.IIDXDJLevelText
import com.tsubuzaki.djdxgo.ui.common.LevelNumber
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import com.tsubuzaki.djdxgo.ui.common.TextFilterChip
import com.tsubuzaki.djdxgo.ui.iidx.IIDXJudgment
import com.tsubuzaki.djdxgo.ui.iidx.IIDXJudgmentLabel
import com.tsubuzaki.djdxgo.ui.iidx.IIDXScoreText
import com.tsubuzaki.djdxgo.ui.theme.GameFontWidth
import com.tsubuzaki.djdxgo.ui.theme.IIDXColors
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.gameFont
import com.tsubuzaki.djdxgo.ui.theme.playline

@Composable
fun CapturedPlayEditorScreen(store: PlaySessionStore, playID: String, onBack: () -> Unit) {
    val stored by remember(playID) { store.play(playID) }.collectAsState(initial = null)
    val info by remember { store.songInfo(Game.IIDX_ARCADE) }.collectAsState(initial = null)
    var draft by rememberDraft(playID, stored)

    fun update(play: CapturedPlay) {
        draft = play.copy(state = CapturedPlayState.DONE, miss = play.bad + play.poor)
            .also(store::save)
    }

    CapturedPlayEditorLayout(
        store = store,
        play = draft,
        onAccept = { draft?.let(::update) },
        onBack = onBack
    ) {
        draft?.let { EditorForm(it, info?.candidates.orEmpty(), ::update) }
    }
}

@Composable
private fun EditorForm(play: CapturedPlay, candidates: List<IIDXSongCandidate>, onUpdate: (CapturedPlay) -> Unit) {
    val needsReview = play.state == CapturedPlayState.NEEDS_REVIEW || play.state == CapturedPlayState.FAILED
    val isEnabled = !play.isInProgress
    val update: (CapturedPlay) -> Unit = { if (isEnabled) onUpdate(it) }
    SectionHeader(title = stringResource(R.string.sessions_section_chart), inset = 0.dp)
    SongField(
        title = play.songTitle.orEmpty(),
        candidates = candidates,
        isEnabled = isEnabled,
        needsAttention = needsReview && play.matchedSongID == null,
        style = MaterialTheme.typography.bodyLarge.gameFont(GameFontWidth.COMPRESSED)
            .copy(fontWeight = FontWeight.Black, color = LocalContentColor.current),
        isPreferred = { it.playType == play.playType },
        onChange = { update(play.copy(songTitle = it.ifEmpty { null })) }
    )
    AttentionGroup(R.string.scores_filter_level, needsReview && play.level == null) {
        IIDXLevel.entries.forEach { level ->
            BadgeFilterChip(
                isOn = play.level == level,
                isDimmed = play.level != null && play.level != level,
                fill = IIDXColors.levelColor(level),
                onClick = { update(play.copy(level = level)) }
            ) {
                Text(level.name, fontSize = 11.sp, fontWeight = FontWeight.Black, color = Color.White)
            }
        }
    }
    AttentionGroup(R.string.scores_filter_difficulty, needsReview && play.difficulty <= 0) {
        (1..12).forEach { difficulty ->
            BadgeFilterChip(
                isOn = play.difficulty == difficulty,
                isDimmed = play.difficulty > 0 && play.difficulty != difficulty,
                onClick = { update(play.copy(difficulty = difficulty)) }
            ) {
                LevelNumber(level = difficulty.toString(), size = 16.dp)
            }
        }
    }
    AttentionGroup(R.string.sessions_play_type, false) {
        IIDXPlayType.entries.forEach { type ->
            TextFilterChip(
                text = type.displayName,
                isOn = play.playType == type,
                onClick = { update(play.copy(playType = type)) }
            )
        }
    }
    SectionHeader(title = stringResource(R.string.sessions_section_result), inset = 0.dp)
    AttentionGroup(
        R.string.scores_filter_clear_type,
        needsReview && play.clearType == IIDXClearType.NO_PLAY.value
    ) {
        IIDXClearType.ascending.reversed().forEach { type ->
            BadgeFilterChip(
                isOn = play.clearType == type.value,
                isDimmed = play.clearType != type.value,
                onClick = { update(play.copy(clearType = type.value)) }
            ) {
                IIDXClearTypeText(clearType = type.value, style = playline(12.sp))
            }
        }
    }
    AttentionGroup(R.string.scores_filter_dj_level, needsReview && play.djLevel == IIDXDJLevel.NONE.value) {
        IIDXDJLevel.sorted.reversed().forEach { level ->
            BadgeFilterChip(
                isOn = play.djLevel == level.value,
                isDimmed = play.djLevel != IIDXDJLevel.NONE.value && play.djLevel != level.value,
                onClick = { update(play.copy(djLevel = level.value)) }
            ) {
                IIDXDJLevelText(djLevel = level.value, style = playline(14.sp))
            }
        }
    }
    Column {
        HorizontalDivider()
        EditorRow(
            label = { CardLabel(stringResource(R.string.sessions_score)) },
            needsAttention = needsReview && play.exScore <= 0
        ) {
            NumberField(play.exScore, isEnabled, { update(play.copy(exScore = it)) }) {
                IIDXScoreText(it, size = LineSize.title3)
            }
        }
        val isMissingJudgments = needsReview && play.perfectGreat + play.great <= 0
        JudgmentRow(IIDXJudgment.PERFECT_GREAT, play.perfectGreat, isEnabled, isMissingJudgments) {
            update(play.copy(perfectGreat = it))
        }
        JudgmentRow(IIDXJudgment.GREAT, play.great, isEnabled, isMissingJudgments) {
            update(play.copy(great = it))
        }
        JudgmentRow(IIDXJudgment.GOOD, play.good, isEnabled) { update(play.copy(good = it)) }
        JudgmentRow(IIDXJudgment.BAD, play.bad, isEnabled) { update(play.copy(bad = it)) }
        JudgmentRow(IIDXJudgment.POOR, play.poor, isEnabled) { update(play.copy(poor = it)) }
    }
}

@Composable
private fun JudgmentRow(
    judgment: IIDXJudgment,
    value: Int,
    isEnabled: Boolean,
    needsAttention: Boolean = false,
    onChange: (Int) -> Unit
) {
    EditorRow(label = { IIDXJudgmentLabel(judgment, 20.dp) }, needsAttention = needsAttention) {
        NumberField(value, isEnabled, onChange) { IIDXJudgmentLabel(judgment, 22.dp, text = it.toString()) }
    }
}
