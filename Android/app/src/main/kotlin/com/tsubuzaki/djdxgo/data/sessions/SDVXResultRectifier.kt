package com.tsubuzaki.djdxgo.data.sessions

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import kotlin.math.roundToInt

internal class SDVXResultRectifier private constructor(val panel: Bitmap) {

    fun rect(field: PanelRect) = PanelRect(
        (field.x - SDVXResultLayout.panel.x) * SCALE, (field.y - SDVXResultLayout.panel.y) * SCALE,
        field.width * SCALE, field.height * SCALE
    )

    fun crop(field: PanelRect, scale: Double = SCALE): Bitmap? {
        val area = rect(field)
        val crop = SessionBitmaps.crop(panel, area.x, area.y, area.maxX, area.maxY) ?: return null
        if (scale == SCALE) return crop
        return SessionBitmaps.resized(
            crop, (crop.width * scale / SCALE).roundToInt(), (crop.height * scale / SCALE).roundToInt()
        )
    }

    companion object {
        const val SCALE = 3.0

        fun create(image: Bitmap, projection: SDVXProjection): SDVXResultRectifier? {
            val bounds = SDVXResultLayout.panel
            val width = (bounds.width * SCALE).toInt()
            val height = (bounds.height * SCALE).toInt()
            val corners = listOf(
                projection.apply(bounds.x, bounds.y), projection.apply(bounds.maxX, bounds.y),
                projection.apply(bounds.maxX, bounds.maxY), projection.apply(bounds.x, bounds.maxY)
            ).flatMap { listOf(it.x.toFloat(), it.y.toFloat()) }.toFloatArray()
            val target = floatArrayOf(
                0f, 0f, width.toFloat(), 0f, width.toFloat(), height.toFloat(), 0f, height.toFloat()
            )
            val matrix = Matrix()
            if (!matrix.setPolyToPoly(corners, 0, target, 0, 4)) return null
            val panel = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            panel.eraseColor(Color.BLACK)
            Canvas(panel).drawBitmap(image, matrix, Paint(Paint.FILTER_BITMAP_FLAG))
            return SDVXResultRectifier(panel)
        }
    }
}
