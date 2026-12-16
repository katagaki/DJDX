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
import com.tsubuzaki.djdxgo.data.gitadora.GITADORAClearType
import com.tsubuzaki.djdxgo.data.gitadora.GITADORADifficulty
import com.tsubuzaki.djdxgo.data.gitadora.GITADORARank
import com.tsubuzaki.djdxgo.data.gitadora.GITADORASongRecord
import com.tsubuzaki.djdxgo.ui.common.ChartCard
import com.tsubuzaki.djdxgo.ui.common.ChartNotesCard
import com.tsubuzaki.djdxgo.ui.common.HistoryGuide
import com.tsubuzaki.djdxgo.ui.common.ScoreHistoryCard
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import com.tsubuzaki.djdxgo.ui.common.zoomedHistoryMinimum
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.GITADORAColors
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private const val GITADORA_MAX_RATE = 10_000

@Composable
fun GITADORAScoreViewerScreen(
    container: AppContainer,
    title: String,
    dateEpoch: Long,
    instrument: String,
    initialDifficulty: String,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    var records by remember { mutableStateOf(listOf<GITADORASongRecord>()) }
    LaunchedEffect(title, instrument, dateEpoch) {
        records = withContext(Dispatchers.IO) {
            container.gitadoraRepository.importGroupFor(dateEpoch)?.let { group ->
                container.database.gitadoraDao().songRecordsForTitle(group.id, title, instrument)
                    .sortedBy { GITADORADifficulty.fromValue(it.difficulty)?.ordinal ?: Int.MAX_VALUE }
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
                container.database.gitadoraDao()
                    .achievementRateHistory(current.title, current.instrument, current.difficulty)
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
                        color = GITADORAColors.difficultyColor(segment.difficulty)
                    )
                }
            }
        } else {
            null
        }
    ) {
        ViewerTitle(title = title)
        record?.let { current ->
            val clearType = GITADORAClearType.fromValue(current.clearType)
            val rank = GITADORARank.fromValue(current.rank)
            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                if (rank != null && rank != GITADORARank.NONE) {
                    GITADORARankText(current.rank, LineSize.title)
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
                    color = GITADORAColors.clearTypeColor(current.clearType),
                    valueStyle = com.tsubuzaki.djdxgo.ui.theme.playline(LineSize.caption)
                )
                if (current.skillValue > 0) {
                    DetailRow(
                        label = stringResource(R.string.gitadora_skill),
                        value = String.format(Locale.US, "%.2f", current.skillValue),
                        color = MaterialTheme.colorScheme.onSurface
                    )
                }
                DetailRow(
                    label = stringResource(R.string.polaris_score),
                    value = current.score.toString(),
                    color = MaterialTheme.colorScheme.onSurface
                )
            }
            SectionHeader(title = stringResource(R.string.scores_viewer_section_chart), inset = 0.dp)
            ScoreHistoryCard(
                scores = history,
                minScore = zoomedHistoryMinimum(history, 100, GITADORA_MAX_RATE),
                maxScore = GITADORA_MAX_RATE,
                guides = listOf("SS" to 9_500f, "S" to 8_000f, "A" to 7_300f, "B" to 6_300f, "C" to 5_300f)
                    .mapIndexed { index, (rank, value) ->
                        HistoryGuide(value, GITADORAColors.rankColor(rank), 0.6f - index * 0.07f)
                    }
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
                                youTubeSearchURL("GITADORA ${current.title} ${current.instrument} ${current.difficulty}").toUri()
                            )
                        )
                    }
                }
            }
            ChartNotesCard(
                repository = container.chartNotesRepository,
                game = Game.GITADORA,
                title = title,
                chart = "${current.instrument}-${current.difficulty}"
            )
        }
    }
}
