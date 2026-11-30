package com.tsubuzaki.djdxgo.ui.iidx

import com.tsubuzaki.djdxgo.ui.theme.GameFontWidth
import com.tsubuzaki.djdxgo.ui.theme.gameFont
import com.tsubuzaki.djdxgo.ui.common.IIDXDJLevelText
import android.text.format.DateUtils
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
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
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import com.tsubuzaki.djdxgo.ui.common.LevelBadge
import com.tsubuzaki.djdxgo.ui.common.LevelBadgeLayout
import com.tsubuzaki.djdxgo.ui.common.MetaDivider
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.playline
import com.tsubuzaki.djdxgo.ui.theme.scoreline
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevelScore
import com.tsubuzaki.djdxgo.data.iidx.IIDXSongRecord
import androidx.compose.ui.res.stringResource
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.ui.common.OutlinedText
import com.tsubuzaki.djdxgo.ui.theme.IIDXColors
import com.tsubuzaki.djdxgo.ui.theme.Palette
import java.util.Locale

@Composable
fun IIDXScoreRow(
    record: IIDXSongRecord,
    level: IIDXLevel,
    score: IIDXLevelScore,
    scoreRate: Float?,
    genreVisible: Boolean,
    artistVisible: Boolean,
    levelVisible: Boolean,
    djLevelVisible: Boolean,
    scoreRateVisible: Boolean,
    scoreVisible: Boolean,
    lastPlayDateVisible: Boolean,
    scoreDelta: Int? = null,
    showsMetadata: Boolean = true,
    verticalPadding: Dp = 8.dp,
    inlineAccessory: (@Composable RowScope.() -> Unit)? = null,
    onClick: (() -> Unit)?
) {
    val darkTheme = isSystemInDarkTheme()
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .height(IntrinsicSize.Min)
            .padding(end = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        ClearLamp(clearType = score.clearType, darkTheme = darkTheme)
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(vertical = verticalPadding),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            if (genreVisible && record.genre.isNotEmpty()) {
                OutlinedText(
                    text = record.genre,
                    style = MaterialTheme.typography.labelSmall,
                    fontWeight = FontWeight.Black,
                    fill = Color.White,
                    outline = Color.Black.copy(alpha = 0.7f),
                    outlineWidth = 0.35.dp,
                    squashed = true
                )
            }
            OutlinedText(
                text = record.title,
                style = MaterialTheme.typography.bodyLarge.gameFont(GameFontWidth.COMPRESSED),
                fontWeight = FontWeight.Black,
                fill = IIDXColors.rowTitleBrush(record.version, level, darkTheme),
                outline = IIDXColors.rowTitleStrokeColor(record.version, level, darkTheme),
                outlineWidth = if (darkTheme) 0.35.dp else 0.5.dp,
                squashed = true
            )
            if (artistVisible && record.artist.isNotEmpty()) {
                OutlinedText(
                    text = record.artist,
                    style = MaterialTheme.typography.bodySmall,
                    fontWeight = FontWeight.Black,
                    fill = Color.White,
                    outline = Color.Black.copy(alpha = 0.7f),
                    outlineWidth = 0.35.dp,
                    squashed = true
                )
            }
            val showsAnyScoreField = djLevelVisible || scoreRateVisible || scoreVisible || lastPlayDateVisible
            if (showsMetadata && ((score.score != 0 && showsAnyScoreField) || inlineAccessory != null)) {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    if (score.score != 0) {
                        if (djLevelVisible) {
                            IIDXDJLevelText(djLevel = score.djLevel, style = playline(LineSize.caption))
                        }
                        if (scoreRateVisible && scoreRate != null) {
                            if (djLevelVisible) MetaDivider()
                            val ink = MaterialTheme.colorScheme.onSurface
                            Text(
                                text = String.format(Locale.ROOT, "%.1f%%", scoreRate * 100f),
                                style = scoreline(LineSize.caption).copy(
                                    brush = Brush.verticalGradient(
                                        listOf(ink.copy(alpha = 0.55f), ink.copy(alpha = 0.3f))
                                    )
                                ),
                                maxLines = 1
                            )
                        }
                        if (scoreVisible) {
                            if (djLevelVisible || scoreRateVisible) MetaDivider()
                            IIDXScoreText(score.score)
                            if (scoreDelta != null && scoreDelta > 0) {
                                Text(
                                    text = stringResource(R.string.analytics_new_high_score_delta, scoreDelta),
                                    style = scoreline(LineSize.caption),
                                    color = Palette.orange,
                                    maxLines = 1
                                )
                            }
                        }
                        if (lastPlayDateVisible && record.lastPlayDate != 0L) {
                            if (djLevelVisible || scoreRateVisible || scoreVisible) MetaDivider()
                            Text(
                                text = DateUtils.getRelativeTimeSpanString(
                                    record.lastPlayDate * 1000L
                                ).toString(),
                                style = MaterialTheme.typography.labelMedium.gameFont(GameFontWidth.CONDENSED),
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                    inlineAccessory?.invoke(this)
                }
            }
        }
        if (levelVisible) {
            IIDXLevelBadge(
                level = level,
                difficulty = score.difficulty,
                layout = LevelBadgeLayout.HORIZONTAL,
                modifier = Modifier.padding(vertical = verticalPadding)
            )
        }
    }
}

@Composable
fun IIDXScoreText(score: Int, modifier: Modifier = Modifier, size: TextUnit = LineSize.caption) {
    OutlinedText(
        text = score.toString(),
        style = scoreline(size),
        fill = IIDXColors.scoreColor,
        outline = IIDXColors.scoreOutlineColor,
        outlineWidth = 0.3.dp,
        modifier = modifier
    )
}

@Composable
private fun ClearLamp(clearType: String, darkTheme: Boolean) {
    val modifier = Modifier
        .width(10.dp)
        .fillMaxHeight()
    if (IIDXClearType.fromValue(clearType) == IIDXClearType.FULL_COMBO_CLEAR) {
        Box(modifier = modifier.background(IIDXColors.fullComboLampBrush))
    } else {
        Box(modifier = modifier.background(IIDXColors.lampColor(clearType, darkTheme)))
    }
}

@Composable
fun IIDXLevelBadge(
    level: IIDXLevel,
    difficulty: Int,
    modifier: Modifier = Modifier,
    layout: LevelBadgeLayout = LevelBadgeLayout.VERTICAL
) {
    LevelBadge(
        name = if (layout == LevelBadgeLayout.COMPACT) level.name.take(1) else level.name,
        level = difficulty.toString(),
        tint = IIDXColors.levelColor(level),
        modifier = modifier,
        layout = layout
    )
}
