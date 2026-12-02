package com.tsubuzaki.djdxgo.ui.tierlist

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.text.TextPaint
import android.text.TextUtils
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import com.tsubuzaki.djdxgo.data.tierlist.TierListTier
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max

object TierListImage {
    private const val SCALE = 3f
    private const val LABEL_WIDTH = 80f
    private const val TILE_WIDTH = 156f
    private const val TILE_HEIGHT = 44f
    private const val TILE_SPACING = 6f
    private const val ROW_PADDING = 6f
    private const val OUTER_PADDING = 16f
    private const val HEADER_HEIGHT = 28f
    private const val HEADER_SPACING = 12f
    private const val ROW_SPACING = 2f
    private const val MIN_ROW_HEIGHT = 60f
    private const val TARGET_ASPECT_RATIO = 4f / 3f

    private val background = Color(0xFF1C1C1E).toArgb()
    private val tileFill = Color(0xFF2C2C2E).toArgb()

    private fun width(columns: Int): Float =
        LABEL_WIDTH + columns * TILE_WIDTH + max(columns - 1, 0) * TILE_SPACING +
            ROW_PADDING * 2f + OUTER_PADDING * 2f

    private fun rowHeight(count: Int, columns: Int): Float {
        val rows = max(ceil(count / columns.toFloat()).toInt(), 1)
        return max(rows * TILE_HEIGHT + (rows - 1) * TILE_SPACING + ROW_PADDING * 2f, MIN_ROW_HEIGHT)
    }

    private fun height(tiers: List<Pair<TierListTier, List<TierListChart>>>, columns: Int): Float =
        OUTER_PADDING * 2f + HEADER_HEIGHT + HEADER_SPACING + ROW_SPACING * (tiers.size + 1) +
            tiers.sumOf { rowHeight(it.second.size, columns).toDouble() }.toFloat()

    fun render(
        heading: String,
        title: String,
        tiers: List<Pair<TierListTier, List<TierListChart>>>,
        tierColor: (TierListTier) -> Color
    ): Bitmap {
        var columns = 4
        var bestDifference = Float.MAX_VALUE
        for (candidate in 4..24) {
            val aspectRatio = width(candidate) / height(tiers, candidate)
            val difference = abs(aspectRatio - TARGET_ASPECT_RATIO)
            if (difference < bestDifference) {
                bestDifference = difference
                columns = candidate
            }
            if (aspectRatio >= TARGET_ASPECT_RATIO) break
        }
        val width = width(columns)
        val height = height(tiers, columns)
        val bitmap = Bitmap.createBitmap((width * SCALE).toInt(), (height * SCALE).toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.scale(SCALE, SCALE)
        canvas.drawColor(background)

        val fill = Paint(Paint.ANTI_ALIAS_FLAG)
        val text = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }

        text.textSize = 20f
        text.color = android.graphics.Color.WHITE
        val headerBaseline = OUTER_PADDING + 21f
        canvas.drawText(heading, OUTER_PADDING + 4f, headerBaseline, text)
        text.color = Color.White.copy(alpha = 0.6f).toArgb()
        canvas.drawText(title, width - OUTER_PADDING - 4f - text.measureText(title), headerBaseline, text)

        var y = OUTER_PADDING + HEADER_HEIGHT + HEADER_SPACING
        fill.color = android.graphics.Color.BLACK
        canvas.drawRect(OUTER_PADDING, y, width - OUTER_PADDING, height - OUTER_PADDING, fill)
        y += ROW_SPACING
        tiers.forEach { (tier, charts) ->
            val rowHeight = rowHeight(charts.size, columns)
            fill.color = tierColor(tier).toArgb()
            canvas.drawRect(OUTER_PADDING, y, OUTER_PADDING + LABEL_WIDTH, y + rowHeight, fill)
            text.textSize = 28f
            text.color = Color.Black.copy(alpha = 0.85f).toArgb()
            canvas.drawText(
                tier.code,
                OUTER_PADDING + (LABEL_WIDTH - text.measureText(tier.code)) / 2f,
                y + rowHeight / 2f + 10f,
                text
            )
            fill.color = background
            canvas.drawRect(OUTER_PADDING + LABEL_WIDTH, y, width - OUTER_PADDING, y + rowHeight, fill)
            charts.forEachIndexed { index, chart ->
                val left = OUTER_PADDING + LABEL_WIDTH + ROW_PADDING + (index % columns) * (TILE_WIDTH + TILE_SPACING)
                val top = y + ROW_PADDING + (index / columns) * (TILE_HEIGHT + TILE_SPACING)
                drawTile(canvas, chart, left, top, fill, text)
            }
            y += rowHeight + ROW_SPACING
        }
        return bitmap
    }

    private fun drawTile(canvas: Canvas, chart: TierListChart, left: Float, top: Float, fill: Paint, text: TextPaint) {
        val rect = RectF(left, top, left + TILE_WIDTH, top + TILE_HEIGHT)
        canvas.save()
        canvas.clipRect(rect)
        fill.color = tileFill
        canvas.drawRoundRect(rect, 6f, 6f, fill)
        fill.color = chart.lampColor.toArgb()
        canvas.drawRect(left, top, left + 5f, top + TILE_HEIGHT, fill)

        text.textSize = 13f
        text.color = android.graphics.Color.WHITE
        val title = TextUtils.ellipsize(chart.title, text, TILE_WIDTH - 17f, TextUtils.TruncateAt.END).toString()
        canvas.drawText(title, left + 11f, top + 18f, text)

        val tint = chart.iidxLevel?.let { com.tsubuzaki.djdxgo.ui.theme.IIDXColors.levelColor(it) }
            ?: chart.difficultyColor
        text.color = androidx.compose.ui.graphics.lerp(Color.White, tint, 0.35f).toArgb()
        text.textSize = 14f
        canvas.drawText(chart.level, left + 11f, top + 37f, text)
        val levelWidth = text.measureText(chart.level)
        text.textSize = 10f
        canvas.drawText(chart.iidxLevel?.name ?: chart.difficultyLabel, left + 17f + levelWidth, top + 36f, text)
        if (chart.grade.isNotEmpty()) {
            text.textSize = 12f
            text.color = chart.gradeColor.toArgb()
            canvas.drawText(chart.grade, left + TILE_WIDTH - 6f - text.measureText(chart.grade), top + 37f, text)
        }
        canvas.restore()
    }
}
