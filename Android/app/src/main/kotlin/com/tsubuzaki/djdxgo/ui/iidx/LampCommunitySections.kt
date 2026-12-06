package com.tsubuzaki.djdxgo.ui.iidx

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Group
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.data.lamp.LampChartSnapshot
import com.tsubuzaki.djdxgo.data.lamp.LampSnapshotStore
import com.tsubuzaki.djdxgo.ui.common.CardLabel
import com.tsubuzaki.djdxgo.ui.common.DesignMetrics
import com.tsubuzaki.djdxgo.ui.common.IIDXClearTypeText
import com.tsubuzaki.djdxgo.ui.common.RailCard
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import com.tsubuzaki.djdxgo.ui.common.hairlineColor
import com.tsubuzaki.djdxgo.ui.common.rememberFullComboPhase
import com.tsubuzaki.djdxgo.ui.theme.IIDXColors
import com.tsubuzaki.djdxgo.ui.theme.LineWeight
import com.tsubuzaki.djdxgo.ui.theme.Palette
import com.tsubuzaki.djdxgo.ui.theme.playline
import com.tsubuzaki.djdxgo.ui.theme.scoreline
import java.text.NumberFormat
import java.util.Locale

@Composable
fun LampCommunitySections(
    store: LampSnapshotStore,
    title: String,
    level: IIDXLevel,
    playType: IIDXPlayType,
    noteCount: Int?,
    clearType: String,
    score: Int
) {
    val snapshot by produceState<LampChartSnapshot?>(null, title, level, playType, noteCount) {
        value = null
        value = store.snapshot(title, level, playType, noteCount)
    }
    val current = snapshot ?: return
    ClearRateSection(current, clearType)
    if (current.scores.size >= 2) ScoreDistributionSection(current, score)
}

@Composable
private fun ClearRateSection(snapshot: LampChartSnapshot, yourLamp: String) {
    val tiles = LampChartSnapshot.lampOrder.drop(1).reversed()
    Column(verticalArrangement = Arrangement.spacedBy(DesignMetrics.gap)) {
        SectionHeader(
            title = stringResource(R.string.scores_viewer_community),
            inset = 0.dp,
            actions = {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    Icon(
                        Icons.Default.Group,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.size(12.dp)
                    )
                    Text(
                        text = NumberFormat.getIntegerInstance().format(snapshot.players),
                        style = scoreline(11.sp, LineWeight.bold),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
        )
        RailCard(modifier = Modifier.fillMaxWidth(), railColor = Color.Gray) {
            Row(
                modifier = Modifier.padding(DesignMetrics.cardPadding),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                CardLabel(stringResource(R.string.scores_viewer_community_clear_lamps))
                LampDistributionBar(snapshot, yourLamp, Modifier.weight(1f))
            }
        }
        tiles.chunked(3).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(DesignMetrics.gap)) {
                row.forEach { lamp ->
                    val isDimmed = yourLamp in tiles && lamp != yourLamp
                    RailCard(
                        modifier = Modifier
                            .weight(1f)
                            .alpha(if (isDimmed) 0.35f else 1f),
                        railColor = IIDXColors.clearTypeColor(lamp),
                        railBrush = if (lamp == IIDXClearType.FULL_COMBO_CLEAR.value) {
                            IIDXColors.fullComboLampBrush
                        } else {
                            null
                        }
                    ) {
                        Column(
                            modifier = Modifier.padding(horizontal = DesignMetrics.cardPadding, vertical = 4.dp),
                            verticalArrangement = Arrangement.spacedBy(2.dp)
                        ) {
                            Text(
                                text = String.format(
                                    Locale.ROOT, "%.1f%%", (snapshot.rateOrBetter(lamp) ?: 0.0) * 100.0
                                ),
                                style = scoreline(20.sp),
                                color = MaterialTheme.colorScheme.onSurface,
                                maxLines = 1
                            )
                            IIDXClearTypeText(
                                clearType = lamp,
                                label = IIDXClearType.fromValue(lamp)?.abbreviation ?: lamp,
                                style = playline(10.sp)
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun LampDistributionBar(snapshot: LampChartSnapshot, highlight: String, modifier: Modifier = Modifier) {
    val shown = LampChartSnapshot.lampOrder.filter { snapshot.share(it) > 0 }
    val phase = rememberFullComboPhase(IIDXClearType.FULL_COMBO_CLEAR.value in shown)
    Canvas(modifier = modifier.height(DesignMetrics.barHeight)) {
        val gap = DesignMetrics.barSegmentGap.toPx()
        val available = size.width - gap * (shown.size - 1).coerceAtLeast(0)
        var x = 0f
        shown.forEach { lamp ->
            val width = (available * snapshot.share(lamp)).toFloat()
            val color = if (lamp == IIDXClearType.FULL_COMBO_CLEAR.value) {
                IIDXColors.fullComboRainbowColor(phase)
            } else {
                IIDXColors.clearTypeColor(lamp)
            }
            drawRect(color, Offset(x, 0f), Size(width, size.height))
            if (lamp == highlight) {
                val stroke = 1.5.dp.toPx()
                drawRect(
                    Color.White,
                    Offset(x + stroke / 2f, stroke / 2f),
                    Size((width - stroke).coerceAtLeast(0f), size.height - stroke),
                    style = Stroke(stroke)
                )
            }
            x += width + gap
        }
    }
}

private const val MINIMUM_HISTOGRAM_BUCKETS = 5

@Composable
private fun ScoreDistributionSection(snapshot: LampChartSnapshot, yourScore: Int) {
    val textMeasurer = rememberTextMeasurer()
    val ink = MaterialTheme.colorScheme.onSurface
    val hairline = hairlineColor()
    val axisStyle = scoreline(9.sp, LineWeight.bold).copy(color = MaterialTheme.colorScheme.onSurfaceVariant)
    val youLabel = stringResource(R.string.scores_viewer_community_you)
    val youStyle = scoreline(10.sp).copy(color = IIDXColors.scoreColor)
    val showsHistogram = snapshot.scores.size >= MINIMUM_HISTOGRAM_BUCKETS
    Column(verticalArrangement = Arrangement.spacedBy(DesignMetrics.gap)) {
        SectionHeader(title = stringResource(R.string.scores_viewer_community_ex_score), inset = 0.dp)
        RailCard(modifier = Modifier.fillMaxWidth(), railColor = IIDXColors.scoreColor) {
            Canvas(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(DesignMetrics.cardPadding)
                    .padding(top = 12.dp)
                    .height(if (showsHistogram) 110.dp else 72.dp)
            ) {
                val maxScore = snapshot.maxScore.toFloat().coerceAtLeast(1f)
                val lowerSource = minOf(
                    snapshot.quantileScore(0.02),
                    if (yourScore > 0) yourScore else Int.MAX_VALUE
                )
                val lower = (lowerSource - maxScore * 0.02f).coerceAtLeast(0f)
                val span = (maxScore - lower).coerceAtLeast(1f)
                val topArea = 22.dp.toPx()
                val axisArea = 14.dp.toPx()
                val chartHeight = size.height - topArea - axisArea
                fun xFor(value: Float): Float = ((value - lower) / span * size.width).coerceIn(0f, size.width)

                val ranges = snapshot.scores.mapIndexed { index, bucket ->
                    val end = minOf(snapshot.scores.getOrNull(index + 1)?.start ?: snapshot.maxScore, snapshot.maxScore)
                    Triple(bucket.start, end, bucket.count)
                }

                (0..3).forEach { step ->
                    val value = lower + span * step / 3f
                    val x = xFor(value)
                    drawLine(hairline, Offset(x, topArea), Offset(x, topArea + chartHeight), 1f)
                    val layout = textMeasurer.measure(value.toInt().toString(), axisStyle)
                    drawText(
                        layout,
                        topLeft = Offset(
                            (x - layout.size.width / 2f).coerceIn(0f, size.width - layout.size.width),
                            topArea + chartHeight + 2.dp.toPx()
                        )
                    )
                }

                if (showsHistogram) {
                    val maxDensity = ranges.maxOfOrNull { (start, end, count) ->
                        count.toFloat() / (end - start).coerceAtLeast(1)
                    }?.coerceAtLeast(1e-6f) ?: 1f
                    ranges.forEach { (start, end, count) ->
                        val width = (end - start).coerceAtLeast(1)
                        val inset = minOf(0.5f, width * 0.1f)
                        val left = xFor(maxOf(start.toFloat(), lower) + inset)
                        val right = xFor(end - inset)
                        if (right <= left) return@forEach
                        val density = count.toFloat() / width
                        val height = density / maxDensity * chartHeight
                        val isYours = yourScore > 0 && yourScore >= start &&
                            (yourScore < end || end == snapshot.maxScore) &&
                            width <= span * 0.2f
                        val base = if (isYours) IIDXColors.scoreColor else ink
                        val top = topArea + chartHeight - height
                        drawRect(
                            brush = Brush.verticalGradient(
                                colors = listOf(
                                    base.copy(alpha = if (isYours) 0.60f else 0.32f),
                                    base.copy(alpha = if (isYours) 0.16f else 0.08f)
                                ),
                                startY = top,
                                endY = topArea + chartHeight
                            ),
                            topLeft = Offset(left, top),
                            size = Size(right - left, height)
                        )
                    }
                } else if (ranges.isNotEmpty()) {
                    val total = ranges.sumOf { it.third }.toFloat().coerceAtLeast(1f)
                    fun quantile(q: Float): Float {
                        val target = total * q
                        var seen = 0f
                        for ((start, end, count) in ranges) {
                            if (seen + count >= target) {
                                val fraction = if (count > 0) (target - seen) / count else 0f
                                return start + (end - start) * fraction
                            }
                            seen += count
                        }
                        return ranges.last().second.toFloat()
                    }
                    val midY = topArea + chartHeight / 2f
                    val rangeLeft = xFor(maxOf(ranges.first().first.toFloat(), lower))
                    val rangeRight = xFor(ranges.last().second.toFloat())
                    val trackHeight = 3.dp.toPx()
                    val capHeight = 12.dp.toPx()
                    val bandHeight = 14.dp.toPx()
                    drawRect(
                        ink.copy(alpha = 0.22f),
                        Offset(rangeLeft, midY - trackHeight / 2f),
                        Size((rangeRight - rangeLeft).coerceAtLeast(1f), trackHeight)
                    )
                    drawLine(ink.copy(alpha = 0.35f), Offset(rangeLeft, midY - capHeight / 2f), Offset(rangeLeft, midY + capHeight / 2f), 1.5.dp.toPx())
                    drawLine(ink.copy(alpha = 0.35f), Offset(rangeRight, midY - capHeight / 2f), Offset(rangeRight, midY + capHeight / 2f), 1.5.dp.toPx())
                    val q25X = xFor(quantile(0.25f))
                    val q75X = xFor(quantile(0.75f))
                    drawRect(
                        ink.copy(alpha = 0.30f),
                        Offset(q25X, midY - bandHeight / 2f),
                        Size((q75X - q25X).coerceAtLeast(2.dp.toPx()), bandHeight)
                    )
                }

                listOf(
                    Triple("A", maxScore * 6f / 9f, Palette.teal),
                    Triple("AA", maxScore * 7f / 9f, Palette.gray),
                    Triple("AAA", maxScore * 8f / 9f, Palette.orange)
                ).forEach { (label, value, color) ->
                    if (value < lower || (yourScore > 0 && kotlin.math.abs(value - yourScore) <= span * 0.12f)) {
                        return@forEach
                    }
                    val x = xFor(value)
                    drawLine(
                        color.copy(alpha = 0.7f), Offset(x, topArea), Offset(x, topArea + chartHeight), 1.dp.toPx(),
                        pathEffect = PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 2.dp.toPx()))
                    )
                    val layout = textMeasurer.measure(label, playline(9.sp).copy(color = color))
                    drawText(
                        layout,
                        topLeft = Offset(
                            (x - layout.size.width / 2f).coerceIn(0f, size.width - layout.size.width),
                            topArea - layout.size.height - 2.dp.toPx()
                        )
                    )
                }
                if (yourScore > 0) {
                    val x = xFor(yourScore.toFloat())
                    drawLine(IIDXColors.scoreColor, Offset(x, topArea), Offset(x, topArea + chartHeight), 1.5.dp.toPx())
                    if (!showsHistogram) {
                        drawCircle(IIDXColors.scoreColor, radius = 3.5.dp.toPx(), center = Offset(x, topArea + chartHeight / 2f))
                    }
                    val layout = textMeasurer.measure("$youLabel $yourScore", youStyle)
                    drawText(
                        layout,
                        topLeft = Offset(
                            (x - layout.size.width / 2f).coerceIn(0f, size.width - layout.size.width),
                            topArea - layout.size.height - 2.dp.toPx()
                        )
                    )
                }
            }
        }
    }
}
