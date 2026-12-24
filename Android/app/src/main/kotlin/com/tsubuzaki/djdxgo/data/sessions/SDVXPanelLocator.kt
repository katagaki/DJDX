package com.tsubuzaki.djdxgo.data.sessions

import android.content.Context
import android.graphics.Bitmap
import kotlin.math.ceil
import kotlin.math.floor

internal class SDVXPanelLocator(context: Context) : AutoCloseable {
    private val detector = BoxDetector(context, "SDVXResultDetector", 640, threads = 4)

    override fun close() = detector.close()

    fun align(image: Bitmap): SDVXResultAlignment? {
        val first = align(image, 0, 0, image.width, image.height) ?: return null
        val panel = first.projection.bounds(SDVXResultLayout.panel)
        val left = floor(panel.x - panel.width * 0.08).toInt().coerceIn(0, image.width)
        val top = floor(panel.y - panel.height * 0.12).toInt().coerceIn(0, image.height)
        val right = ceil(panel.maxX + panel.width * 0.08).toInt().coerceIn(0, image.width)
        val bottom = ceil(panel.maxY + panel.height * 0.12).toInt().coerceIn(0, image.height)
        val width = right - left
        val height = bottom - top
        if (width < 1 || height < 1 || (width >= image.width * 0.95 && height >= image.height * 0.95)) return first
        val second = align(image, left, top, width, height)
        return if (second?.layout === first.layout && second.matchCount >= first.matchCount - 2) second else first
    }

    private fun align(image: Bitmap, left: Int, top: Int, width: Int, height: Int): SDVXResultAlignment? {
        val crop = Bitmap.createBitmap(image, left, top, width, height)
        val centers = detector.detect(crop, fills = false).groupBy { it.classIndex }.map { (index, boxes) ->
            val box = boxes.maxBy { it.confidence }.box
            LABELS[index] to PanelPoint(left + box.midX * width, top + (1 - box.midY) * height)
        }
        return SDVXResultAligner.align(centers.toMap(), image.width, image.height)
    }

    private companion object {
        val LABELS = listOf(
            "difficulty_label", "clear_type", "song_title", "song_artist", "score_now", "ex_score", "max_chain",
            "rate_type", "rate_value", "chip_scritical", "chip_critical", "chip_near", "chip_error",
            "long_scritical", "long_critical", "long_error", "tsumami_scritical", "tsumami_critical", "tsumami_error",
            "early_error", "early_near", "early_critical", "total_scritical", "total_critical",
            "late_critical", "late_near", "late_error"
        )
    }
}
