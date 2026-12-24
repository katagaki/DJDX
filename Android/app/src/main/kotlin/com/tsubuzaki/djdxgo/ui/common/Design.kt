package com.tsubuzaki.djdxgo.ui.common

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.ui.theme.fixedSp
import com.tsubuzaki.djdxgo.ui.theme.playline
import com.tsubuzaki.djdxgo.ui.theme.scoreline
import java.util.Locale

object DesignMetrics {
    val gap = 4.dp
    val sectionGap = 10.dp
    val cardPadding = 6.dp
    val railWidth = 3.dp
    val perLevelHeight = 48.dp
    val barHeight = 12.dp
    val barSegmentGap = 1.dp
    val profileHeight = 64.dp
    val emptyCardHeight = 56.dp
    val sectionHeaderIconSize = 32.dp
    val horizontalInset = 16.dp
}

internal val badgeGradient = Brush.verticalGradient(listOf(Color(0xFF2A2D33), Color(0xFF111215)))

@Composable
fun hairlineColor(): Color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.14f)

@Composable
fun cardFillColor(): Color =
    if (isSystemInDarkTheme()) {
        MaterialTheme.colorScheme.surfaceContainerHigh
    } else {
        MaterialTheme.colorScheme.surfaceContainerLowest
    }

@Composable
fun Modifier.railCard(railColor: Color? = null, railBrush: Brush? = null): Modifier {
    val rail = railBrush ?: SolidColor(railColor ?: MaterialTheme.colorScheme.onSurface.copy(alpha = 0.45f))
    val railWidth = DesignMetrics.railWidth
    return this
        .clip(RectangleShape)
        .background(cardFillColor())
        .drawBehind { drawRect(rail, size = Size(railWidth.toPx(), size.height)) }
        .padding(start = railWidth)
}

@Composable
fun RailCard(
    modifier: Modifier = Modifier,
    railColor: Color? = null,
    railBrush: Brush? = null,
    onClick: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit
) {
    Column(
        modifier = modifier
            .railCard(railColor, railBrush)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier),
        content = content
    )
}

@Composable
fun ChartCard(
    title: String,
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit
) {
    RailCard(modifier = modifier.fillMaxWidth(), railColor = Color.Gray, onClick = onClick) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(DesignMetrics.cardPadding),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            CardLabel(title)
            content()
        }
    }
}

@Composable
fun CardLabel(
    text: String,
    modifier: Modifier = Modifier,
    color: Color = MaterialTheme.colorScheme.onSurfaceVariant
) {
    Text(
        text = text.uppercase(Locale.getDefault()),
        style = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Bold),
        color = color,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        modifier = modifier
    )
}

@Composable
fun EmptyLabel(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text.uppercase(Locale.getDefault()),
        style = TextStyle(fontSize = 10.sp, fontWeight = FontWeight.Bold),
        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.3f),
        maxLines = 1,
        modifier = modifier
    )
}

@Composable
fun SectionHeader(
    title: String,
    modifier: Modifier = Modifier,
    isCollapsible: Boolean = false,
    isExpanded: Boolean = true,
    onToggle: (() -> Unit)? = null,
    inset: Dp = DesignMetrics.horizontalInset,
    actions: @Composable RowScope.() -> Unit = {}
) {
    val rotation by animateFloatAsState(if (isExpanded) 0f else -90f, label = "sectionChevron")
    Row(
        modifier = modifier
            .fillMaxWidth()
            .then(
                if (isCollapsible && onToggle != null) Modifier.clickable(onClick = onToggle) else Modifier
            )
            .padding(horizontal = inset)
            .padding(top = 8.dp, bottom = 6.dp)
            .defaultMinSize(minHeight = DesignMetrics.sectionHeaderIconSize),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Text(
            text = title.uppercase(Locale.getDefault()),
            style = playline(14.sp),
            color = MaterialTheme.colorScheme.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        Box(
            modifier = Modifier
                .weight(1f)
                .height(1.dp)
                .background(hairlineColor())
        )
        CompositionLocalProvider(LocalContentColor provides MaterialTheme.colorScheme.primary) {
            actions()
        }
        if (isCollapsible) {
            Icon(
                imageVector = Icons.Default.KeyboardArrowDown,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier
                    .size(24.dp)
                    .rotate(rotation)
            )
        }
    }
}

fun Modifier.badgeSurface(cornerRadius: Dp, fill: Color? = null): Modifier {
    val shape = RoundedCornerShape(cornerRadius)
    return this
        .clip(shape)
        .then(if (fill != null) Modifier.background(fill) else Modifier.background(badgeGradient))
        .border(1.dp, Color.White.copy(alpha = 0.25f), shape)
}

@Composable
fun PlaylineBadge(
    text: String,
    modifier: Modifier = Modifier,
    color: Color = Color.White,
    size: Dp = 11.dp
) {
    Box(
        modifier = modifier
            .badgeSurface(if (size >= 13.dp) 6.dp else 4.dp)
            .defaultMinSize(minHeight = size * 2.5f)
            .padding(horizontal = size * 0.8f),
        contentAlignment = Alignment.Center
    ) {
        Text(text = text, style = playline(size.fixedSp()), color = color, maxLines = 1)
    }
}

@Composable
fun CountTile(
    count: Int,
    title: String,
    railColor: Color?,
    modifier: Modifier = Modifier,
    railBrush: Brush? = null,
    onClick: (() -> Unit)? = null,
    titleContent: (@Composable () -> Unit)? = null
) {
    RailCard(modifier = modifier, railColor = railColor, railBrush = railBrush, onClick = onClick) {
        Column(
            modifier = Modifier.padding(horizontal = DesignMetrics.cardPadding, vertical = 4.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            Text(
                text = count.toString(),
                style = scoreline(20.sp),
                color = if (count > 0) {
                    MaterialTheme.colorScheme.onSurface
                } else {
                    MaterialTheme.colorScheme.onSurfaceVariant
                },
                maxLines = 1,
                softWrap = false
            )
            if (titleContent != null) titleContent() else CardLabel(title)
        }
    }
}

class StackedBreakdownItem(
    val label: String,
    val value: Int,
    val brush: Brush,
    val labelContent: (@Composable () -> Unit)? = null
) {
    constructor(label: String, value: Int, color: Color, labelContent: (@Composable () -> Unit)? = null) :
        this(label, value, SolidColor(color), labelContent)
}

@Composable
fun StackedBreakdownBar(items: List<StackedBreakdownItem>, modifier: Modifier = Modifier, emptyText: String) {
    val total = items.sumOf { it.value }
    if (total == 0) {
        Box(modifier = modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
            EmptyLabel(emptyText)
        }
        return
    }
    val top = items.sortedByDescending { it.value }.take(4).map { it.label }.toSet()
    val legend = items.filter { it.label in top }
    Column(modifier = modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(14.dp)
        ) {
            items.filter { it.value > 0 }.forEach { item ->
                Box(
                    modifier = Modifier
                        .weight(item.value.toFloat())
                        .height(14.dp)
                        .background(item.brush)
                )
            }
        }
        legend.chunked(2).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                row.forEach { item ->
                    Row(
                        modifier = Modifier
                            .weight(1f)
                            .height(14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(3.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(6.dp)
                                .background(item.brush)
                        )
                        Box(modifier = Modifier.weight(1f)) {
                            if (item.labelContent != null) {
                                item.labelContent.invoke()
                            } else {
                                Text(
                                    text = item.label,
                                    style = TextStyle(fontSize = 10.sp, fontWeight = FontWeight.Bold),
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                        }
                        Text(
                            text = item.value.toString(),
                            style = scoreline(8.sp),
                            color = MaterialTheme.colorScheme.onSurface,
                            maxLines = 1,
                            softWrap = false
                        )
                    }
                }
                if (row.size == 1) Spacer(modifier = Modifier.weight(1f))
            }
        }
    }
}

@Composable
fun BadgeFilterChip(
    isOn: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    isDimmed: Boolean = false,
    fill: Color? = null,
    content: @Composable () -> Unit
) {
    val shape = RoundedCornerShape(6.dp)
    val ink = if (isSystemInDarkTheme()) Color.White else Color.Black
    Box(
        modifier = modifier
            .alpha(if (isDimmed) 0.35f else 1f)
            .badgeSurface(6.dp, fill)
            .then(if (isOn) Modifier.border(1.5.dp, ink, shape) else Modifier)
            .clickable(onClick = onClick)
            .defaultMinSize(minWidth = 32.dp, minHeight = 30.dp)
            .padding(horizontal = 9.dp, vertical = 4.dp),
        contentAlignment = Alignment.Center
    ) {
        CompositionLocalProvider(LocalContentColor provides Color.White) {
            content()
        }
    }
}

@Composable
fun TextFilterChip(text: String, isOn: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val dark = isSystemInDarkTheme()
    val ink = if (dark) Color.White else Color.Black
    val paper = if (dark) Color.Black else Color.White
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(6.dp))
            .background(if (isOn) ink else ink.copy(alpha = 0.08f))
            .clickable(onClick = onClick)
            .defaultMinSize(minWidth = 32.dp, minHeight = 30.dp)
            .padding(horizontal = 9.dp, vertical = 4.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = text,
            style = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.Bold),
            color = if (isOn) paper else ink,
            maxLines = 1
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ChipGroup(title: String, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Column(modifier = modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        CardLabel(title)
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
            itemVerticalAlignment = Alignment.CenterVertically
        ) {
            content()
        }
    }
}

@Composable
fun MetaDivider(modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .width(1.dp)
            .height(14.dp)
            .background(hairlineColor())
    )
}
