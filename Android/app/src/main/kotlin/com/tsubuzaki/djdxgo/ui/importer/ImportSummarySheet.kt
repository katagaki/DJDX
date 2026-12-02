package com.tsubuzaki.djdxgo.ui.importer

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.ui.common.IIDXClearTypeText
import com.tsubuzaki.djdxgo.ui.common.IIDXDJLevelText
import com.tsubuzaki.djdxgo.ui.common.LevelBadge
import com.tsubuzaki.djdxgo.ui.common.LevelBadgeLayout
import com.tsubuzaki.djdxgo.ui.common.MetaDivider
import com.tsubuzaki.djdxgo.ui.common.OutlinedText
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import com.tsubuzaki.djdxgo.ui.common.cardFillColor
import com.tsubuzaki.djdxgo.ui.games.ClearTypeLabel
import com.tsubuzaki.djdxgo.ui.games.GradientScoreText
import com.tsubuzaki.djdxgo.ui.games.PolarisChordGradeText
import com.tsubuzaki.djdxgo.ui.games.SDVXGradeText
import com.tsubuzaki.djdxgo.ui.theme.GameFontWidth
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.gameFont
import com.tsubuzaki.djdxgo.ui.theme.playline
import com.tsubuzaki.djdxgo.ui.theme.scoreline
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.ddr.DDRClearLamp
import com.tsubuzaki.djdxgo.data.ddr.DDRRank
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.importsummary.ImportSummary
import com.tsubuzaki.djdxgo.data.importsummary.ImportSummaryEntry
import com.tsubuzaki.djdxgo.data.importsummary.ImportSummaryRating
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordClearType
import com.tsubuzaki.djdxgo.data.popn.PopnClearType
import com.tsubuzaki.djdxgo.data.sdvx.SDVXClearType
import com.tsubuzaki.djdxgo.ui.theme.DDRColors
import com.tsubuzaki.djdxgo.ui.theme.IIDXColors
import com.tsubuzaki.djdxgo.ui.theme.Palette
import com.tsubuzaki.djdxgo.ui.theme.PolarisChordColors
import com.tsubuzaki.djdxgo.ui.theme.PopnColors
import com.tsubuzaki.djdxgo.ui.theme.SDVXColors
import java.util.Locale

private data class ChangeStyle(val text: String, val color: Color)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ImportSummarySheet(
    formatDate: (Long) -> String,
    onDismiss: () -> Unit,
    load: suspend () -> ImportSummary?
) {
    var summary by remember { mutableStateOf<ImportSummary?>(null) }
    var isLoading by remember { mutableStateOf(true) }
    LaunchedEffect(Unit) {
        summary = load()
        isLoading = false
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ) {
        val loaded = summary
        Text(
            text = loaded?.let { formatDate(it.importDate) } ?: stringResource(R.string.import_summary_title),
            style = MaterialTheme.typography.titleLarge,
            modifier = Modifier.padding(horizontal = 16.dp)
        )
        when {
            isLoading -> Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(32.dp),
                contentAlignment = Alignment.Center
            ) {
                CircularProgressIndicator()
            }
            loaded == null -> SummaryMessage(stringResource(R.string.import_summary_unavailable), null)
            loaded.previousImportDate == null && loaded.ratings.isEmpty() -> SummaryMessage(
                stringResource(R.string.import_summary_first_import),
                stringResource(R.string.import_summary_first_import_description)
            )
            else -> ImportSummaryContent(loaded)
        }
    }
}

@Composable
private fun SummaryMessage(title: String, description: String?) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 24.dp, vertical = 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(text = title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
        description?.let {
            Text(
                text = it,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.Center
            )
        }
    }
}

@Composable
private fun ImportSummaryContent(summary: ImportSummary) {
    val darkTheme = isSystemInDarkTheme()
    LazyColumn(contentPadding = PaddingValues(top = 16.dp, bottom = 24.dp)) {
        if (summary.ratings.isNotEmpty()) {
            item {
                Column(
                    modifier = Modifier
                        .padding(horizontal = 16.dp)
                        .padding(bottom = 24.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    summary.ratings.forEach { RatingCard(it, summary.game) }
                }
            }
        }
        if (summary.previousImportDate != null) {
            item {
                SectionHeader(title = stringResource(R.string.import_summary_personal_bests))
                Row(
                    modifier = Modifier
                        .padding(horizontal = 16.dp)
                        .padding(top = 6.dp, bottom = 24.dp)
                        .fillMaxWidth()
                        .background(cardFillColor())
                        .padding(vertical = 12.dp)
                ) {
                    CountColumn("SCORE", summary.personalBests.count { it.score != null }, Palette.cyan)
                    CountColumn("CLEAR TYPE", summary.personalBests.count { it.lamp != null }, Palette.green)
                    CountColumn(gradeTitle(summary.game), summary.personalBests.count { it.grade != null }, Palette.yellow)
                }
                SectionHeader(title = stringResource(R.string.import_summary_play_data))
                HorizontalDivider(modifier = Modifier.padding(top = 6.dp))
            }
            if (summary.personalBests.isEmpty()) {
                item {
                    Text(
                        text = stringResource(R.string.import_summary_no_personal_bests),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(16.dp)
                    )
                }
            } else {
                items(summary.personalBests) { entry ->
                    ImportSummaryEntryRow(summary.game, entry, darkTheme)
                    HorizontalDivider()
                }
            }
        }
    }
}

private fun gradeTitle(game: Game): String = when (game) {
    Game.IIDX_ARCADE -> "DJ LEVEL"
    Game.DANCE_DANCE_REVOLUTION, Game.POPN -> "RANK"
    else -> "GRADE"
}

@Composable
private fun RowScope.CountColumn(title: String, count: Int, color: Color) {
    Column(
        modifier = Modifier.weight(1f),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(text = title, fontSize = 11.sp, fontWeight = FontWeight.Black, color = color, maxLines = 1)
        Text(text = count.toString(), style = scoreline(LineSize.title2), maxLines = 1)
    }
}

@Composable
private fun RatingCard(rating: ImportSummaryRating, game: Game) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(cardFillColor())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = rating.name,
                fontSize = 12.sp,
                fontWeight = FontWeight.Black,
                modifier = Modifier.weight(1f)
            )
            rating.delta?.let { delta ->
                Text(
                    text = (if (delta >= 0) "+" else "") + format(delta, rating.fractionDigits),
                    style = scoreline(LineSize.caption),
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
        Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.CenterEnd) {
            val value = format(rating.value, rating.fractionDigits)
            if (game == Game.SOUND_VOLTEX) {
                OutlinedText(
                    text = value,
                    style = scoreline(LineSize.largeTitle),
                    fill = SDVXColors.gradeBrush,
                    outline = SDVXColors.gradeOutlineColor,
                    outlineWidth = 0.6.dp
                )
            } else {
                Text(
                    text = value,
                    style = scoreline(LineSize.largeTitle).merge(
                        TextStyle(brush = Brush.verticalGradient(listOf(Palette.cyan, Palette.blue)))
                    ),
                    maxLines = 1
                )
            }
        }
    }
}

@Composable
internal fun ImportSummaryEntryRow(game: Game, entry: ImportSummaryEntry, darkTheme: Boolean) {
    val tint = difficultyColor(game, entry.difficulty)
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
                .background(entry.lamp?.let { lampColor(game, it.current, darkTheme) } ?: Color.Transparent)
        )
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            if (game == Game.IIDX_ARCADE) {
                OutlinedText(
                    text = entry.title,
                    style = MaterialTheme.typography.bodyLarge.gameFont(GameFontWidth.COMPRESSED),
                    fontWeight = FontWeight.Black,
                    fill = SolidColor(MaterialTheme.colorScheme.onSurface),
                    outline = Color.Transparent,
                    outlineWidth = 0.dp,
                    squashed = true
                )
            } else {
                Text(
                    text = entry.title,
                    style = MaterialTheme.typography.bodyLarge,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                entry.grade?.let { GradeValue(game, it.current, darkTheme) }
                entry.score?.let { score ->
                    if (entry.grade != null) MetaDivider()
                    ScoreValue(game, score)
                    entry.previousScore?.let { previous ->
                        Text(
                            text = "(+${scoreString(game, score - previous)})",
                            style = scoreline(LineSize.caption),
                            color = Palette.orange,
                            maxLines = 1
                        )
                    }
                }
                entry.lamp?.let { lamp ->
                    if (entry.grade != null || entry.score != null) MetaDivider()
                    LampValue(game, lamp.current, darkTheme)
                }
            }
        }
        LevelBadge(
            name = if (game == Game.IIDX_ARCADE) {
                IIDXLevel.fromCode(entry.difficulty)?.name ?: entry.difficulty
            } else {
                entry.difficulty
            },
            level = entry.chart.substringAfterLast(' '),
            tint = tint,
            layout = LevelBadgeLayout.HORIZONTAL,
            modifier = Modifier.padding(vertical = 8.dp)
        )
    }
}

private fun scoreString(game: Game, value: Int): String = when (game) {
    Game.SOUND_VOLTEX, Game.POLARIS_CHORD -> String.format(Locale.getDefault(), "%,d", value)
    else -> value.toString()
}

@Composable
private fun ScoreValue(game: Game, score: Int) {
    val text = scoreString(game, score)
    when (game) {
        Game.IIDX_ARCADE -> OutlinedText(
            text = text,
            style = scoreline(LineSize.caption),
            fill = IIDXColors.scoreColor,
            outline = IIDXColors.scoreOutlineColor,
            outlineWidth = 0.3.dp
        )
        Game.SOUND_VOLTEX -> OutlinedText(
            text = text,
            style = scoreline(LineSize.caption),
            fill = SDVXColors.scoreBrush,
            outline = SDVXColors.scoreOutlineColor,
            outlineWidth = 0.3.dp
        )
        Game.POLARIS_CHORD -> Text(
            text = text,
            style = scoreline(LineSize.caption),
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
        Game.DANCE_DANCE_REVOLUTION, Game.POPN -> GradientScoreText(text)
    }
}

@Composable
private fun GradeValue(game: Game, value: String, darkTheme: Boolean) {
    when (game) {
        Game.IIDX_ARCADE -> IIDXDJLevelText(value, playline(LineSize.caption))
        Game.SOUND_VOLTEX -> SDVXGradeText(value)
        Game.POLARIS_CHORD -> PolarisChordGradeText(value)
        Game.DANCE_DANCE_REVOLUTION -> Text(
            text = DDRRank.display(value),
            style = playline(LineSize.caption),
            color = DDRColors.rankColor(value, darkTheme)
        )
        Game.POPN -> Text(
            text = value,
            style = playline(LineSize.caption).merge(TextStyle(brush = PopnColors.rankBrush(value, darkTheme))),
            maxLines = 1
        )
    }
}

@Composable
private fun LampValue(game: Game, value: String, darkTheme: Boolean) {
    if (game == Game.IIDX_ARCADE) {
        IIDXClearTypeText(
            clearType = value,
            label = IIDXClearType.fromValue(value)?.abbreviation ?: value,
            style = playline(LineSize.caption)
        )
    } else {
        val style = lampStyle(game, value, darkTheme)
        ClearTypeLabel(style.text, style.color)
    }
}

private fun lampColor(game: Game, value: String, darkTheme: Boolean): Color = when (game) {
    Game.IIDX_ARCADE -> IIDXColors.lampColor(value, darkTheme)
    else -> lampStyle(game, value, darkTheme).color
}

private fun format(value: Double, fractionDigits: Int): String =
    String.format(Locale.getDefault(), "%,.${fractionDigits}f", value)

private fun difficultyColor(game: Game, difficulty: String): Color = when (game) {
    Game.IIDX_ARCADE -> IIDXLevel.fromCode(difficulty)?.let(IIDXColors::levelColor) ?: Palette.gray
    Game.SOUND_VOLTEX -> SDVXColors.difficultyColor(difficulty)
    Game.POLARIS_CHORD -> PolarisChordColors.difficultyColor(difficulty)
    Game.DANCE_DANCE_REVOLUTION -> DDRColors.difficultyColor(difficulty)
    Game.POPN -> PopnColors.difficultyColor(difficulty)
}

private fun lampStyle(game: Game, value: String, darkTheme: Boolean): ChangeStyle = when (game) {
    Game.IIDX_ARCADE -> ChangeStyle(
        IIDXClearType.fromValue(value)?.abbreviation ?: value,
        IIDXColors.clearTypeColor(value)
    )
    Game.SOUND_VOLTEX -> ChangeStyle(
        SDVXClearType.fromValue(value)?.abbreviation ?: value,
        SDVXColors.clearTypeColor(value)
    )
    Game.POLARIS_CHORD -> ChangeStyle(
        PolarisChordClearType.fromValue(value)?.abbreviation ?: value,
        PolarisChordColors.clearTypeColor(value)
    )
    Game.DANCE_DANCE_REVOLUTION -> ChangeStyle(
        DDRClearLamp.display(value),
        DDRColors.clearColor(value, darkTheme)
    )
    Game.POPN -> ChangeStyle(
        PopnClearType.fromValue(value)?.abbreviation ?: value,
        PopnColors.clearTypeColor(value)
    )
}
