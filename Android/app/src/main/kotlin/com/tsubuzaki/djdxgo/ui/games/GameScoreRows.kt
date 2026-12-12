package com.tsubuzaki.djdxgo.ui.games

import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.SubdirectoryArrowRight
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import com.tsubuzaki.djdxgo.data.ddr.DDRClearLamp
import com.tsubuzaki.djdxgo.data.ddr.DDRRank
import com.tsubuzaki.djdxgo.data.ddr.DDRSongRecord
import com.tsubuzaki.djdxgo.data.gitadora.GITADORAClearType
import com.tsubuzaki.djdxgo.data.gitadora.GITADORARank
import com.tsubuzaki.djdxgo.data.gitadora.GITADORASongRecord
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordClearType
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordGrade
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordSongRecord
import com.tsubuzaki.djdxgo.data.sdvx.SDVXClearType
import com.tsubuzaki.djdxgo.data.sdvx.SDVXGrade
import com.tsubuzaki.djdxgo.data.sdvx.SDVXSongRecord
import com.tsubuzaki.djdxgo.ui.common.LevelBadge
import com.tsubuzaki.djdxgo.ui.common.LevelBadgeLayout
import com.tsubuzaki.djdxgo.ui.common.MetaDivider
import com.tsubuzaki.djdxgo.ui.common.OutlinedText
import com.tsubuzaki.djdxgo.ui.theme.DDRColors
import com.tsubuzaki.djdxgo.ui.theme.GITADORAColors
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.LineWeight
import com.tsubuzaki.djdxgo.ui.theme.PolarisChordColors
import com.tsubuzaki.djdxgo.ui.theme.SDVXColors
import com.tsubuzaki.djdxgo.ui.theme.playline
import com.tsubuzaki.djdxgo.ui.theme.scoreline
import java.util.Locale

@Composable
private fun GameScoreRow(
    title: String,
    lampColor: Color,
    badgeName: String,
    badgeLevel: String,
    badgeTint: Color,
    verticalPadding: Dp,
    onClick: (() -> Unit)?,
    metadata: (@Composable RowScope.() -> Unit)?,
    accessory: (@Composable ColumnScope.() -> Unit)?
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .height(IntrinsicSize.Min)
            .padding(end = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        ScoreLamp(color = lampColor)
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(vertical = verticalPadding),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            Text(
                text = title,
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            if (metadata != null) {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    content = metadata
                )
            }
            accessory?.invoke(this)
        }
        LevelBadge(
            name = badgeName,
            level = badgeLevel,
            tint = badgeTint,
            layout = LevelBadgeLayout.HORIZONTAL,
            modifier = Modifier.padding(vertical = verticalPadding)
        )
    }
}

@Composable
internal fun SDVXGradeText(grade: String, size: TextUnit = LineSize.caption) {
    OutlinedText(
        text = grade,
        style = playline(size),
        fill = SDVXColors.gradeBrush,
        outline = SDVXColors.gradeOutlineColor,
        outlineWidth = 0.3.dp
    )
}

@Composable
internal fun SDVXScoreText(score: Int, size: TextUnit = LineSize.caption) {
    OutlinedText(
        text = score.toString(),
        style = scoreline(size),
        fill = SDVXColors.scoreBrush,
        outline = SDVXColors.scoreOutlineColor,
        outlineWidth = 0.3.dp
    )
}

@Composable
internal fun ClearTypeLabel(text: String, color: Color, size: TextUnit = LineSize.caption) {
    Text(text = text, style = playline(size, LineWeight.regular), color = color, maxLines = 1)
}

@Composable
internal fun GradientScoreText(text: String, size: TextUnit = LineSize.caption) {
    Text(
        text = text,
        style = scoreline(size).merge(TextStyle(brush = scoreGradientBrush)),
        maxLines = 1
    )
}

@Composable
internal fun SDVXScoreRow(
    record: SDVXSongRecord,
    verticalPadding: Dp = 8.dp,
    accessory: (@Composable RowScope.() -> Unit)? = null,
    onClick: (() -> Unit)?
) {
    val clearType = SDVXClearType.fromValue(record.clearType)
    val grade = SDVXGrade.fromValue(record.grade)
    val hasGrade = grade != null && grade != SDVXGrade.NONE
    GameScoreRow(
        title = record.title,
        lampColor = if (clearType == null || clearType == SDVXClearType.NO_PLAY) {
            Color.Transparent
        } else {
            SDVXColors.clearTypeColor(record.clearType)
        },
        badgeName = record.difficulty,
        badgeLevel = record.level,
        badgeTint = SDVXColors.difficultyColor(record.difficulty),
        verticalPadding = verticalPadding,
        onClick = onClick,
        metadata = if (record.highScore != 0) {
            {
                if (hasGrade) SDVXGradeText(record.grade)
                if (record.highScore > 0) {
                    if (hasGrade) MetaDivider()
                    SDVXScoreText(record.highScore)
                    MetaDivider()
                    ClearTypeLabel(
                        clearType?.abbreviation ?: record.clearType,
                        SDVXColors.clearTypeColor(record.clearType)
                    )
                }
            }
        } else {
            null
        },
        accessory = accessory?.let { content -> { AccessoryRow(content) } }
    )
}

@Composable
internal fun DDRScoreRow(
    record: DDRSongRecord,
    verticalPadding: Dp = 8.dp,
    accessory: (@Composable RowScope.() -> Unit)? = null,
    onClick: (() -> Unit)?
) {
    val darkTheme = isSystemInDarkTheme()
    GameScoreRow(
        title = record.title,
        lampColor = if (record.clearKind.isEmpty()) {
            Color.Transparent
        } else {
            DDRColors.clearColor(record.clearKind, darkTheme)
        },
        badgeName = record.difficulty,
        badgeLevel = if (record.level > 0) record.level.toString() else "-",
        badgeTint = DDRColors.difficultyColor(record.difficulty),
        verticalPadding = verticalPadding,
        onClick = onClick,
        metadata = if (record.score != 0) {
            {
                if (record.score != 0) {
                    GradientScoreText(record.score.toString())
                    if (record.rank.isNotEmpty()) {
                        MetaDivider()
                        Text(
                            text = DDRRank.display(record.rank),
                            style = playline(LineSize.caption),
                            color = DDRColors.rankColor(record.rank, darkTheme),
                            maxLines = 1
                        )
                    }
                    if (record.clearKind.isNotEmpty()) {
                        MetaDivider()
                        ClearTypeLabel(
                            DDRClearLamp.display(record.clearKind),
                            DDRColors.clearColor(record.clearKind, darkTheme)
                        )
                    }
                }
            }
        } else {
            null
        },
        accessory = accessory?.let { content -> { AccessoryRow(content) } }
    )
}

@Composable
internal fun PolarisChordGradeText(grade: String, size: TextUnit = LineSize.caption) {
    Text(
        text = grade,
        style = playline(size).merge(
            TextStyle(brush = PolarisChordColors.gradeBrush(grade, isSystemInDarkTheme()))
        ),
        maxLines = 1
    )
}

@Composable
internal fun PolarisChordScoreRow(
    record: PolarisChordSongRecord,
    verticalPadding: Dp = 8.dp,
    onClick: (() -> Unit)?
) {
    val clearType = PolarisChordClearType.fromValue(record.clearType)
    GameScoreRow(
        title = record.title,
        lampColor = if (clearType == null || clearType == PolarisChordClearType.NO_PLAY) {
            Color.Transparent
        } else {
            PolarisChordColors.clearTypeColor(record.clearType)
        },
        badgeName = record.difficulty,
        badgeLevel = record.level,
        badgeTint = PolarisChordColors.difficultyColor(record.difficulty),
        verticalPadding = verticalPadding,
        onClick = onClick,
        metadata = if (record.score != 0) {
            {
                if (record.achievementRate.isNotEmpty()) {
                    GradientScoreText("${record.achievementRate}%")
                    MetaDivider()
                }
                val grade = PolarisChordGrade.fromValue(record.grade)
                if (grade != null && grade != PolarisChordGrade.NONE) {
                    PolarisChordGradeText(record.grade)
                    MetaDivider()
                }
                ClearTypeLabel(
                    clearType?.abbreviation ?: record.clearType,
                    PolarisChordColors.clearTypeColor(record.clearType)
                )
                MetaDivider()
                Text(
                    text = record.score.toString(),
                    style = scoreline(LineSize.caption, LineWeight.medium),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1
                )
            }
        } else {
            null
        },
        accessory = null
    )
}

@Composable
internal fun GITADORARankText(rank: String, size: TextUnit = LineSize.caption) {
    Text(
        text = rank,
        style = playline(size).merge(
            TextStyle(brush = GITADORAColors.rankBrush(rank, isSystemInDarkTheme()))
        ),
        maxLines = 1
    )
}

@Composable
internal fun GITADORAScoreRow(
    record: GITADORASongRecord,
    verticalPadding: Dp = 8.dp,
    onClick: (() -> Unit)?
) {
    val clearType = GITADORAClearType.fromValue(record.clearType)
    val isPlayed = clearType != null && clearType != GITADORAClearType.NO_PLAY
    GameScoreRow(
        title = record.title,
        lampColor = if (isPlayed) GITADORAColors.clearTypeColor(record.clearType) else Color.Transparent,
        badgeName = record.difficulty,
        badgeLevel = record.level,
        badgeTint = GITADORAColors.difficultyColor(record.difficulty),
        verticalPadding = verticalPadding,
        onClick = onClick,
        metadata = if (isPlayed) {
            {
                if (record.achievementRate.isNotEmpty()) {
                    GradientScoreText("${record.achievementRate}%")
                    MetaDivider()
                }
                val rank = GITADORARank.fromValue(record.rank)
                if (rank != null && rank != GITADORARank.NONE) {
                    GITADORARankText(record.rank)
                    MetaDivider()
                }
                ClearTypeLabel(
                    clearType?.abbreviation ?: record.clearType,
                    GITADORAColors.clearTypeColor(record.clearType)
                )
                if (record.skillValue > 0) {
                    MetaDivider()
                    Text(
                        text = String.format(Locale.US, "%.2f", record.skillValue),
                        style = scoreline(LineSize.caption, LineWeight.medium),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1
                    )
                }
                if (record.score > 0) {
                    MetaDivider()
                    Text(
                        text = record.score.toString(),
                        style = scoreline(LineSize.caption, LineWeight.medium),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1
                    )
                }
            }
        } else {
            null
        },
        accessory = null
    )
}

@Composable
private fun AccessoryRow(content: @Composable RowScope.() -> Unit) {
    Row(
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(
            Icons.Default.SubdirectoryArrowRight,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.size(12.dp)
        )
        content()
    }
}
