package com.tsubuzaki.djdxgo.ui.onboarding

import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.layout.layout
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.analytics.AnalyticsGoal
import com.tsubuzaki.djdxgo.data.analytics.AnalyticsGoalKind
import com.tsubuzaki.djdxgo.data.analytics.AnalyticsGoalPoint
import com.tsubuzaki.djdxgo.data.analytics.AnalyticsGoalProgress
import com.tsubuzaki.djdxgo.data.external.ExternalDataPrefetchStatus
import com.tsubuzaki.djdxgo.data.external.ExternalDataPrefetcher
import com.tsubuzaki.djdxgo.data.external.ExternalDataSource
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevelScore
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.data.iidx.IIDXSongRecord
import com.tsubuzaki.djdxgo.data.importsummary.ImportSummaryChange
import com.tsubuzaki.djdxgo.data.importsummary.ImportSummaryEntry
import com.tsubuzaki.djdxgo.ui.analytics.AnalyticsGoalCard
import com.tsubuzaki.djdxgo.ui.analytics.SuggestionTarget
import com.tsubuzaki.djdxgo.ui.common.IIDXDJLevelText
import com.tsubuzaki.djdxgo.ui.common.hairlineColor
import com.tsubuzaki.djdxgo.ui.gameIconRes
import com.tsubuzaki.djdxgo.ui.iidx.IIDXScoreRow
import com.tsubuzaki.djdxgo.ui.importer.ImportSummaryEntryRow
import com.tsubuzaki.djdxgo.ui.share.ShareCard
import com.tsubuzaki.djdxgo.ui.share.ShareCardBackground
import com.tsubuzaki.djdxgo.ui.share.ShareCardGradient
import com.tsubuzaki.djdxgo.ui.share.ShareCardWidth
import com.tsubuzaki.djdxgo.ui.share.iidxShareCardEntry
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.playline
import java.text.NumberFormat
import java.util.Locale
import kotlinx.coroutines.launch

private enum class OnboardingPage(val titleRes: Int, val blurbRes: Int, val games: List<Game>) {
    BEFORE(
        R.string.onboarding_before_title, R.string.onboarding_before_blurb,
        listOf(Game.IIDX_ARCADE, Game.SOUND_VOLTEX, Game.DANCE_DANCE_REVOLUTION)
    ),
    AFTER(R.string.onboarding_after_title, R.string.onboarding_after_blurb, Game.entries),
    SHARE(R.string.onboarding_share_title, R.string.onboarding_share_blurb, Game.entries),
    DATA(
        R.string.onboarding_data_title, R.string.onboarding_data_blurb,
        listOf(Game.IIDX_ARCADE, Game.SOUND_VOLTEX, Game.DANCE_DANCE_REVOLUTION)
    )
}

private class SampleChart(
    title: String,
    artist: String,
    version: String,
    score: Int,
    val scoreRate: Float,
    clearType: IIDXClearType,
    djLevel: String,
    val target: String = "",
    val delta: Int = 0
) {
    val level = IIDXLevel.ANOTHER
    val record = IIDXSongRecord(
        importGroupID = "",
        version = version,
        title = title,
        artist = artist,
        lastPlayDate = System.currentTimeMillis() / 1000L,
        another = IIDXLevelScore(
            level = "ANOTHER", difficulty = 12, score = score, clearType = clearType.value, djLevel = djLevel
        )
    )
    val score: IIDXLevelScore get() = record.another
}

private val sampleSuggestions = listOf(
    SampleChart("禊", "Nhato", "CastHour", 2893, 0.887f, IIDXClearType.HARD_CLEAR, "AA", "AAA", 7),
    SampleChart(
        "灼熱Beach Side Bunny", "DJ Mass MAD Izm*", "Resort Anthem", 2662, 0.774f,
        IIDXClearType.CLEAR, "A", "AA", 12
    )
)

private val sampleResults = listOf(
    SampleChart(
        "灼熱Beach Side Bunny", "DJ Mass MAD Izm*", "Resort Anthem", 2718, 0.791f,
        IIDXClearType.HARD_CLEAR, "AA"
    ),
    SampleChart("禊", "Nhato", "CastHour", 2924, 0.896f, IIDXClearType.EX_HARD_CLEAR, "AAA"),
    SampleChart("BEAT PRISONER", "AJURIKA", "HEROIC VERSE", 3194, 0.866f, IIDXClearType.CLEAR, "AA")
)

private fun sampleEntry(sample: SampleChart, previousScore: Int? = null, lamp: Boolean = false, grade: Boolean = false) =
    ImportSummaryEntry(
        title = sample.record.title,
        chart = "SPA 12",
        difficulty = sample.level.code,
        levelValue = 12.0,
        previousScore = previousScore,
        score = if (previousScore == null) null else sample.score.score,
        lamp = if (lamp) ImportSummaryChange(null, sample.score.clearType) else null,
        grade = if (grade) ImportSummaryChange(null, sample.score.djLevel) else null
    )

@Composable
fun OnboardingScreen(prefetcher: ExternalDataPrefetcher, onContinue: () -> Unit) {
    val pages = OnboardingPage.entries
    val pagerState = rememberPagerState { pages.size }
    val scope = rememberCoroutineScope()
    val isLastPage = pagerState.currentPage == pages.lastIndex
    val accent = MaterialTheme.colorScheme.primary
    LaunchedEffect(Unit) {
        prefetcher.startIfNeeded()
    }
    Surface(Modifier.fillMaxSize()) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(Brush.verticalGradient(0f to accent.copy(alpha = 0.12f), 0.5f to Color.Transparent))
                .systemBarsPadding()
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 6.dp, vertical = 4.dp),
                horizontalArrangement = Arrangement.End
            ) {
                TextButton(
                    onClick = onContinue,
                    enabled = !isLastPage,
                    modifier = Modifier.alpha(if (isLastPage) 0f else 1f)
                ) {
                    Text(
                        stringResource(R.string.onboarding_skip),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }
            HorizontalPager(state = pagerState, modifier = Modifier.weight(1f)) { index ->
                OnboardingPageContent(pages[index], prefetcher)
            }
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(16.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(16.dp)
            ) {
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    pages.indices.forEach { index ->
                        val isCurrent = index == pagerState.currentPage
                        val width by animateDpAsState(if (isCurrent) 24.dp else 10.dp, label = "indicator")
                        Box(
                            modifier = Modifier
                                .size(width = width, height = 3.dp)
                                .background(if (isCurrent) accent else hairlineColor())
                        )
                    }
                }
                Button(
                    onClick = {
                        if (isLastPage) {
                            onContinue()
                        } else {
                            scope.launch { pagerState.animateScrollToPage(pagerState.currentPage + 1) }
                        }
                    },
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text(
                        stringResource(if (isLastPage) R.string.onboarding_continue else R.string.onboarding_next),
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier.padding(vertical = 6.dp)
                    )
                }
            }
        }
    }
}

@Composable
private fun OnboardingPageContent(page: OnboardingPage, prefetcher: ExternalDataPrefetcher) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 18.dp)
            .padding(bottom = 12.dp)
    ) {
        Text(
            text = stringResource(page.titleRes),
            style = MaterialTheme.typography.headlineLarge,
            fontWeight = FontWeight.Black,
            modifier = Modifier.padding(top = 12.dp)
        )
        Text(
            text = stringResource(page.blurbRes),
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(top = 8.dp)
        )
        Row(
            modifier = Modifier.padding(top = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            page.games.forEach { game ->
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Icon(
                        painter = painterResource(gameIconRes(game)),
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.size(16.dp)
                    )
                    Text(
                        text = game.shortName,
                        style = playline(11.sp),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
        }
        Box(modifier = Modifier.padding(top = 28.dp)) {
            when (page) {
                OnboardingPage.BEFORE -> BeforePreview()
                OnboardingPage.AFTER -> AfterPreview()
                OnboardingPage.SHARE -> SharePreview()
                OnboardingPage.DATA -> DataPreview(prefetcher)
            }
        }
    }
}

@Composable
private fun PreviewHeader(title: String) {
    Text(
        text = title.uppercase(Locale.getDefault()),
        style = playline(12.sp),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        maxLines = 1
    )
}

@Composable
private fun BeforePreview() {
    val goal = remember {
        val day = 86_400L
        val now = System.currentTimeMillis() / 1000L
        val start = now - 30 * day
        AnalyticsGoalProgress(
            goal = AnalyticsGoal(
                game = Game.IIDX_ARCADE.id,
                kind = AnalyticsGoalKind.CLEAR_COUNT,
                playStyle = IIDXPlayType.SINGLE.value,
                level = 12,
                threshold = IIDXClearType.HARD_CLEAR.value,
                target = 120.0,
                startDate = start,
                startValue = 96.0,
                deadline = now + 24 * day + day / 2
            ),
            history = listOf(AnalyticsGoalPoint(start, 96.0), AnalyticsGoalPoint(now - 2 * day, 111.0))
        )
    }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        PreviewHeader(stringResource(R.string.goals_title))
        AnalyticsGoalCard(goal, onClick = null)
        PreviewHeader(stringResource(R.string.analytics_suggestions_next_dj_level))
        Column {
            HorizontalDivider()
            sampleSuggestions.forEach { sample ->
                IIDXScoreRow(
                    record = sample.record,
                    level = sample.level,
                    score = sample.score,
                    scoreRate = sample.scoreRate,
                    genreVisible = false,
                    artistVisible = true,
                    levelVisible = true,
                    djLevelVisible = true,
                    scoreRateVisible = true,
                    scoreVisible = false,
                    lastPlayDateVisible = false,
                    inlineAccessory = {
                        SuggestionTarget(gain = "-${sample.delta}") {
                            IIDXDJLevelText(sample.target, playline(LineSize.caption))
                        }
                    },
                    onClick = null
                )
                HorizontalDivider()
            }
        }
    }
}

@Composable
private fun AfterPreview() {
    val darkTheme = isSystemInDarkTheme()
    val entries = remember {
        listOf(
            sampleEntry(sampleResults[0], lamp = true),
            sampleEntry(sampleResults[1], previousScore = 2893, grade = true),
            sampleEntry(sampleResults[2], previousScore = 3148)
        )
    }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        PreviewHeader(stringResource(R.string.import_summary_personal_bests))
        Column {
            HorizontalDivider()
            entries.forEach { entry ->
                ImportSummaryEntryRow(Game.IIDX_ARCADE, entry, darkTheme)
                HorizontalDivider()
            }
        }
    }
}

@Composable
private fun SharePreview() {
    val accent = MaterialTheme.colorScheme.primary
    val entries = remember {
        sampleResults.map { iidxShareCardEntry(it.record, it.level, it.score, it.scoreRate) }
    }
    BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
        val scale = (maxWidth / ShareCardWidth).coerceAtMost(1f)
        ShareCard(
            title = Game.IIDX_ARCADE.displayName,
            iconRes = gameIconRes(Game.IIDX_ARCADE),
            profile = null,
            entries = entries,
            playStyle = IIDXPlayType.SINGLE.displayName,
            background = ShareCardBackground.Gradient(ShareCardGradient.ACCENT),
            photo = null,
            accentColor = accent,
            customColor = accent,
            modifier = Modifier
                .layout { measurable, constraints ->
                    val placeable = measurable.measure(constraints.copy(minWidth = 0, maxWidth = ShareCardWidth.roundToPx()))
                    layout((placeable.width * scale).toInt(), (placeable.height * scale).toInt()) {
                        placeable.placeWithLayer(0, 0) {
                            scaleX = scale
                            scaleY = scale
                            transformOrigin = TransformOrigin(0f, 0f)
                        }
                    }
                }
                .clip(RoundedCornerShape(16.dp))
        )
    }
}

@Composable
private fun DataPreview(prefetcher: ExternalDataPrefetcher) {
    val statuses by prefetcher.statuses.collectAsState()
    val numberFormat = remember { NumberFormat.getIntegerInstance() }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        PreviewHeader(stringResource(R.string.external_title))
        Column {
            HorizontalDivider()
            ExternalDataPrefetcher.orderedSources.forEach { source ->
                val status = statuses[source] ?: ExternalDataPrefetchStatus.Idle
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = externalSourceName(source),
                            style = MaterialTheme.typography.titleSmall,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1
                        )
                        Text(
                            text = externalSourceDetail(source),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1
                        )
                    }
                    when (status) {
                        ExternalDataPrefetchStatus.Idle -> {
                            CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp)
                        }
                        is ExternalDataPrefetchStatus.Downloading -> {
                            if (status.progress > 0f && status.progress < 1f) {
                                CircularProgressIndicator(
                                    progress = { status.progress },
                                    modifier = Modifier.size(20.dp),
                                    strokeWidth = 2.dp
                                )
                            } else {
                                CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp)
                            }
                        }
                        is ExternalDataPrefetchStatus.Completed -> {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Text(
                                    text = numberFormat.format(status.count),
                                    style = MaterialTheme.typography.labelMedium,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                                Icon(
                                    imageVector = Icons.Rounded.CheckCircle,
                                    contentDescription = null,
                                    tint = Color(0xFF34C759),
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                        }
                        ExternalDataPrefetchStatus.Failed -> {
                            IconButton(
                                onClick = { prefetcher.retry(source) },
                                modifier = Modifier.size(28.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.Refresh,
                                    contentDescription = stringResource(R.string.external_update_data),
                                    modifier = Modifier.size(18.dp)
                                )
                            }
                        }
                    }
                }
                HorizontalDivider()
            }
        }
    }
}

@Composable
private fun externalSourceName(source: ExternalDataSource): String = when (source) {
    ExternalDataSource.TEXTAGE_CHART_VIEWER -> stringResource(R.string.external_textage_chart_viewer_name)
    ExternalDataSource.TEXTAGE -> stringResource(R.string.external_textage_name)
    ExternalDataSource.SDVX_IN -> stringResource(R.string.external_sdvxin_name)
    ExternalDataSource.WIKI_IIDX, ExternalDataSource.WIKI_DDR -> stringResource(R.string.external_bemaniwiki_name)
    ExternalDataSource.BM2DX -> stringResource(R.string.external_bm2dx_name)
}

@Composable
private fun externalSourceDetail(source: ExternalDataSource): String = when (source) {
    ExternalDataSource.TEXTAGE_CHART_VIEWER, ExternalDataSource.TEXTAGE, ExternalDataSource.SDVX_IN ->
        stringResource(R.string.external_chart_index)
    ExternalDataSource.WIKI_IIDX -> "beatmania IIDX"
    ExternalDataSource.WIKI_DDR -> "DanceDanceRevolution"
    ExternalDataSource.BM2DX -> stringResource(R.string.external_bm2dx_description)
}
