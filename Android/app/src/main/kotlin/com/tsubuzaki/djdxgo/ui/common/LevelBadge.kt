package com.tsubuzaki.djdxgo.ui.common

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.tsubuzaki.djdxgo.ui.theme.fixedSp
import com.tsubuzaki.djdxgo.ui.theme.hitlineFamily

enum class LevelBadgeLayout { VERTICAL, HORIZONTAL, COMPACT }

private val neutralLevelTint = Color(0xFF9AA3B2)

@Composable
fun LevelBadge(
    name: String,
    level: String,
    tint: Color,
    modifier: Modifier = Modifier,
    layout: LevelBadgeLayout = LevelBadgeLayout.VERTICAL
) {
    val radius = if (layout == LevelBadgeLayout.COMPACT) 4.dp else 6.dp
    val shape = RoundedCornerShape(radius)
    val slash = Brush.linearGradient(listOf(lerp(tint, Color.White, 0.35f), tint))
    val frame = modifier
        .clip(shape)
        .background(badgeGradient)
        .border(1.dp, tint.copy(alpha = 0.6f), shape)
        .clearAndSetSemantics { contentDescription = "$name $level" }
    when (layout) {
        LevelBadgeLayout.VERTICAL -> Column(
            modifier = frame
                .width(78.dp)
                .drawBehind {
                    val split = 14.5.dp.toPx()
                    val lean = 4.5.dp.toPx()
                    drawPath(
                        Path().apply {
                            moveTo(0f, 0f)
                            lineTo(size.width, 0f)
                            lineTo(size.width, split - lean)
                            lineTo(0f, split + lean)
                            close()
                        },
                        slash
                    )
                }
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(14.dp)
                    .padding(start = 6.dp),
                contentAlignment = Alignment.CenterStart
            ) {
                LevelBadgeName(name, 7.5.dp, tint)
            }
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(30.dp)
                    .padding(end = 7.dp),
                contentAlignment = Alignment.CenterEnd
            ) {
                LevelNumber(level = level, size = 21.dp, tint = tint, glow = true)
            }
        }
        LevelBadgeLayout.HORIZONTAL -> SlashRow(
            frame.height(32.dp), slash, 5.dp, name, 10.dp, 9.dp, 9.dp, level, 20.dp, 9.dp, 10.dp, tint
        )
        LevelBadgeLayout.COMPACT -> SlashRow(
            frame.height(20.dp), slash, 3.dp, name, 7.5.dp, 5.dp, 5.5.dp, level, 13.dp, 5.5.dp, 6.dp, tint
        )
    }
}

@Composable
private fun SlashRow(
    modifier: Modifier,
    slash: Brush,
    lean: Dp,
    name: String,
    nameSize: Dp,
    nameStart: Dp,
    nameEnd: Dp,
    level: String,
    numberSize: Dp,
    numberStart: Dp,
    numberEnd: Dp,
    tint: Color
) {
    Row(modifier = modifier, verticalAlignment = Alignment.CenterVertically) {
        Box(
            modifier = Modifier
                .fillMaxHeight()
                .drawBehind {
                    val leanPx = lean.toPx()
                    drawPath(
                        Path().apply {
                            moveTo(0f, 0f)
                            lineTo(size.width + leanPx, 0f)
                            lineTo(size.width - leanPx, size.height)
                            lineTo(0f, size.height)
                            close()
                        },
                        slash
                    )
                }
                .padding(start = nameStart, end = nameEnd),
            contentAlignment = Alignment.Center
        ) {
            LevelBadgeName(name, nameSize, tint)
        }
        Box(modifier = Modifier.padding(start = numberStart, end = numberEnd)) {
            LevelNumber(level = level, size = numberSize, tint = tint, glow = true)
        }
    }
}

@Composable
private fun LevelBadgeName(name: String, size: Dp, tint: Color) {
    OutlinedText(
        text = name,
        style = TextStyle(fontSize = size.fixedSp(), fontWeight = FontWeight.Black),
        fill = Color.White,
        outline = lerp(tint, Color.Black, 0.55f),
        outlineWidth = size * 0.05f
    )
}

@Composable
fun LevelNumber(
    level: String,
    size: Dp,
    modifier: Modifier = Modifier,
    tint: Color = neutralLevelTint,
    isColored: Boolean = false,
    glow: Boolean = false
) {
    val isPlus = level.endsWith("+")
    val digits = if (isPlus) level.dropLast(1) else level
    val top = if (isColored) lerp(tint, Color.White, 0.3f) else Color.White
    val middle = if (isColored) tint else lerp(tint, Color.White, 0.7f)
    val bottom = if (isColored) lerp(tint, Color.Black, 0.2f) else lerp(tint, Color.White, 0.35f)
    val sizePx = with(LocalDensity.current) { size.toPx() }
    val fill = Brush.verticalGradient(
        0f to top, 0.52f to top, 0.56f to middle, 1f to bottom,
        startY = 0f, endY = sizePx
    )
    Row(modifier = modifier, horizontalArrangement = Arrangement.spacedBy(1.dp)) {
        Text(
            text = digits,
            style = TextStyle(
                fontFamily = hitlineFamily,
                fontWeight = FontWeight.Black,
                fontSize = size.fixedSp(),
                lineHeight = size.fixedSp(),
                brush = fill,
                shadow = if (glow) {
                    Shadow(color = tint.copy(alpha = 0.8f), offset = Offset.Zero, blurRadius = sizePx * 0.18f)
                } else {
                    null
                },
                lineHeightStyle = LineHeightStyle(
                    alignment = LineHeightStyle.Alignment.Center,
                    trim = LineHeightStyle.Trim.Both
                )
            ),
            maxLines = 1,
            softWrap = false
        )
        if (isPlus) {
            Canvas(modifier = Modifier.size(size * 0.4f)) {
                val bar = sizePx * 0.12f
                val brush = SolidColor(top)
                drawRect(brush, Offset(this.size.width / 2f - bar / 2f, 0f), Size(bar, this.size.height))
                drawRect(brush, Offset(0f, this.size.height / 2f - bar / 2f), Size(this.size.width, bar))
            }
        }
    }
}

@Composable
fun LevelNumberBadge(level: String, modifier: Modifier = Modifier, isCompact: Boolean = true) {
    val radius = if (isCompact) 4.dp else 6.dp
    val shape = RoundedCornerShape(radius)
    Row(
        modifier = modifier
            .clip(shape)
            .background(badgeGradient)
            .border(1.dp, Color.White.copy(alpha = 0.25f), shape)
            .height(if (isCompact) 20.dp else 32.dp)
            .padding(horizontal = if (isCompact) 6.dp else 9.dp)
            .clearAndSetSemantics { contentDescription = "LEVEL $level" },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (isCompact) 5.dp else 7.dp)
    ) {
        Text(
            text = "LEVEL",
            style = TextStyle(
                fontSize = (if (isCompact) 7.5.dp else 10.dp).fixedSp(),
                fontWeight = FontWeight.Black
            ),
            color = Color.White.copy(alpha = 0.7f),
            maxLines = 1
        )
        LevelNumber(level = level, size = if (isCompact) 13.dp else 20.dp)
    }
}
