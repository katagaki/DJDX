package com.tsubuzaki.djdxgo.ui.games

import android.content.Intent
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.SmartDisplay
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.core.net.toUri
import com.tsubuzaki.djdxgo.AppContainer
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordClearType
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordDifficulty
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordGrade
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordSongRecord
import com.tsubuzaki.djdxgo.ui.common.ChartCard
import com.tsubuzaki.djdxgo.ui.common.ChartNotesCard
import com.tsubuzaki.djdxgo.ui.common.HistoryGuide
import com.tsubuzaki.djdxgo.ui.common.ScoreHistoryCard
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import com.tsubuzaki.djdxgo.ui.common.zoomedHistoryMinimum
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.Palette
import com.tsubuzaki.djdxgo.ui.theme.PolarisChordColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private const val POLARIS_MAX_RATE = 10_000

@Composable
fun PolarisChordScoreViewerScreen(
    container: AppContainer,
    title: String,
    dateEpoch: Long,
    initialDifficulty: String,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    var records by remember { mutableStateOf(listOf<PolarisChordSongRecord>()) }
    LaunchedEffect(title, dateEpoch) {
        records = withContext(Dispatchers.IO) {
            container.polarisChordRepository.importGroupFor(dateEpoch)?.let { group ->
                container.database.polarisChordDao().songRecordsForTitle(group.id, title)
                    .sortedBy { PolarisChordDifficulty.fromValue(it.difficulty)?.ordinal ?: Int.MAX_VALUE }
            } ?: emptyList()
        }
    }

    var selectedIndex by rememberSaveable { mutableIntStateOf(-1) }
    LaunchedEffect(records) {
        if (selectedIndex < 0 && records.isNotEmpty()) {
            selectedIndex = records.indexOfFirst { it.difficulty == initialDifficulty }.coerceAtLeast(0)
        }
    }
    val record = records.getOrNull(selectedIndex.coerceIn(0, (records.size - 1).coerceAtLeast(0)))

    var history by remember { mutableStateOf(listOf<Int>()) }
    LaunchedEffect(record?.id) {
        history = record?.let { current ->
            withContext(Dispatchers.IO) {
                container.database.polarisChordDao()
                    .achievementRateHistory(current.title, current.difficulty)
                    .mapNotNull { point -> point.achievementRate.toDoubleOrNull()?.let { (it * 100).toInt() } }
            }
        }.orEmpty()
    }

    ViewerWithSelector(
        onBack = onBack,
        selector = if (records.size > 1) {
            {
                ExpressiveLevelSelector(
                    items = records,
                    selectedIndex = selectedIndex.coerceIn(0, records.size - 1),
                    onSelect = { selectedIndex = it }
                ) { segment ->
                    SelectorLabel(
                        level = segment.level.ifEmpty { "-" },
                        name = segment.difficulty,
                        color = PolarisChordColors.difficultyColor(segment.difficulty)
                    )
                }
            }
        } else {
            null
        }
    ) {
        ViewerTitle(title = title)
        record?.let { current ->
            val clearType = PolarisChordClearType.fromValue(current.clearType)
            val grade = PolarisChordGrade.fromValue(current.grade)
            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                if (grade != null && grade != PolarisChordGrade.NONE) {
                    PolarisChordGradeText(current.grade, LineSize.title)
                }
                Spacer(modifier = Modifier.weight(1f))
                if (current.achievementRate.isNotEmpty()) {
                    GradientScoreText("${current.achievementRate}%", LineSize.title)
                }
            }
            Column(verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
                DetailRow(
                    label = stringResource(R.string.polaris_clear_type),
                    value = clearType?.value?.ifEmpty { "-" } ?: current.clearType,
                    color = PolarisChordColors.clearTypeColor(current.clearType),
                    valueStyle = com.tsubuzaki.djdxgo.ui.theme.playline(LineSize.caption)
                )
                DetailRow(
                    label = stringResource(R.string.polaris_score),
                    value = current.score.toString(),
                    color = MaterialTheme.colorScheme.onSurface
                )
            }
            SectionHeader(title = stringResource(R.string.scores_viewer_section_chart), inset = 0.dp)
            ScoreHistoryCard(
                scores = history,
                minScore = zoomedHistoryMinimum(history, 100, POLARIS_MAX_RATE),
                maxScore = POLARIS_MAX_RATE,
                guides = listOf(
                    10_000f to Palette.pink,
                    9_951f to Palette.pink,
                    9_901f to Palette.cyan,
                    9_851f to Palette.orange,
                    9_801f to Palette.orange,
                    9_501f to Palette.blue
                ).mapIndexed { index, (value, color) -> HistoryGuide(value, color, 0.7f - index * 0.07f) }
            )
            ChartCard(title = stringResource(R.string.scores_viewer_section_reference)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 2.dp)
                ) {
                    ChartActionButton(
                        icon = Icons.Outlined.SmartDisplay,
                        label = stringResource(R.string.games_youtube)
                    ) {
                        context.startActivity(
                            Intent(
                                Intent.ACTION_VIEW,
                                youTubeSearchURL("ポラリスコード ${current.title} ${current.difficulty}").toUri()
                            )
                        )
                    }
                }
            }
            ChartNotesCard(
                repository = container.chartNotesRepository,
                game = Game.POLARIS_CHORD,
                title = title,
                chart = current.difficulty
            )
        }
    }
}
