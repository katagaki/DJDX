package com.tsubuzaki.djdxgo.data.sessions

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Matrix
import android.graphics.Paint
import android.media.ExifInterface
import java.io.ByteArrayInputStream
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt

internal object SessionBitmaps {
    const val MAX_DIMENSION = 2048
    private const val TEXT_HEIGHT = 96
    private const val STACK_PADDING = 16

    fun decodeUpright(data: ByteArray, maxDimension: Int = MAX_DIMENSION): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(data, 0, data.size, bounds)
        val longest = maxOf(bounds.outWidth, bounds.outHeight)
        if (longest <= 0) return null
        var sample = 1
        while (longest / (sample * 2) >= maxDimension) sample *= 2
        val options = BitmapFactory.Options().apply { inSampleSize = sample }
        val decoded = BitmapFactory.decodeByteArray(data, 0, data.size, options) ?: return null
        val scale = minOf(1f, maxDimension.toFloat() / maxOf(decoded.width, decoded.height))
        val orientation = runCatching {
            ExifInterface(ByteArrayInputStream(data))
                .getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        }.getOrDefault(ExifInterface.ORIENTATION_NORMAL)
        val matrix = Matrix().apply {
            postScale(scale, scale)
            when (orientation) {
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> postScale(-1f, 1f)
                ExifInterface.ORIENTATION_ROTATE_180 -> postRotate(180f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> postScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> { postRotate(90f); postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_ROTATE_90 -> postRotate(90f)
                ExifInterface.ORIENTATION_TRANSVERSE -> { postRotate(270f); postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_ROTATE_270 -> postRotate(270f)
            }
        }
        return Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
    }

    fun crop(image: Bitmap, left: Double, top: Double, right: Double, bottom: Double): Bitmap? {
        val x = floor(left).toInt().coerceIn(0, image.width)
        val y = floor(top).toInt().coerceIn(0, image.height)
        val width = ceil(right).toInt().coerceIn(0, image.width) - x
        val height = ceil(bottom).toInt().coerceIn(0, image.height) - y
        if (width < 1 || height < 1) return null
        return Bitmap.createBitmap(image, x, y, width, height)
    }

    fun crop(image: Bitmap, box: RegionBox, tight: Boolean): Bitmap? {
        val padX = if (tight) 0.0 else box.width * 0.06
        val padY = if (tight) 0.0 else box.height * 0.10
        return crop(
            image,
            (box.minX - padX) * image.width, (1 - box.maxY - padY) * image.height,
            (box.maxX + padX) * image.width, (1 - box.minY + padY) * image.height
        )
    }

    fun resized(image: Bitmap, width: Int, height: Int): Bitmap {
        var current = image
        while (current.width >= width * 2 || current.height >= height * 2) {
            current = Bitmap.createScaledBitmap(
                current,
                if (current.width >= width * 2) current.width / 2 else current.width,
                if (current.height >= height * 2) current.height / 2 else current.height,
                true
            )
        }
        return Bitmap.createScaledBitmap(current, width, height, true)
    }

    fun enlarged(crop: Bitmap): Bitmap {
        val width = minOf(2048, crop.width * TEXT_HEIGHT / crop.height)
        if (crop.height >= TEXT_HEIGHT || width <= 0) return crop
        return Bitmap.createScaledBitmap(crop, width, TEXT_HEIGHT, true)
    }

    fun letterboxed(image: Bitmap, size: Int): Letterbox {
        val scale = minOf(size.toDouble() / image.width, size.toDouble() / image.height)
        val width = (image.width * scale).roundToInt().coerceAtLeast(1)
        val height = (image.height * scale).roundToInt().coerceAtLeast(1)
        val left = (size - width) / 2
        val top = (size - height) / 2
        val output = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        Canvas(output).apply {
            drawColor(Color.BLACK)
            drawBitmap(resized(image, width, height), left.toFloat(), top.toFloat(), null)
        }
        return Letterbox(output, left, top, width, height)
    }

    fun stacked(top: Bitmap, bottom: Bitmap): Pair<Bitmap, Double> {
        val pad = STACK_PADDING
        val height = top.height + bottom.height + pad * 3
        val output = Bitmap.createBitmap(maxOf(top.width, bottom.width) + pad * 2, height, Bitmap.Config.ARGB_8888)
        Canvas(output).apply {
            drawColor(Color.BLACK)
            drawBitmap(top, pad.toFloat(), pad.toFloat(), null)
            drawBitmap(bottom, pad.toFloat(), (pad * 2 + top.height).toFloat(), null)
        }
        return output to (bottom.height + 1.5 * pad) / height
    }

    fun stacked(images: List<Bitmap>): Pair<Bitmap, List<RegionBox>> {
        val pad = STACK_PADDING
        val width = images.maxOf { it.width } + pad * 2
        val height = images.sumOf { it.height + pad } + pad
        val output = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output).apply { drawColor(Color.BLACK) }
        var top = pad
        val bands = images.map { image ->
            canvas.drawBitmap(image, pad.toFloat(), top.toFloat(), null)
            RegionBox(
                pad.toDouble() / width, 1 - (top + image.height).toDouble() / height,
                image.width.toDouble() / width, image.height.toDouble() / height
            ).also { top += image.height + pad }
        }
        return output to bands
    }

    fun transformed(image: Bitmap, scale: Float, shear: Float, contrast: Float): Bitmap {
        val width = ceil(image.width + shear * image.height).toInt()
        val output = Bitmap.createBitmap(width, ceil(image.height * scale).toInt(), Bitmap.Config.ARGB_8888)
        val matrix = Matrix().apply { setValues(floatArrayOf(1f, shear, 0f, 0f, scale, 0f, 0f, 0f, 1f)) }
        Canvas(output).apply {
            drawColor(Color.BLACK)
            drawBitmap(image, matrix, filterPaint(contrast, 127.5f * (1 - contrast)))
        }
        return output
    }

    fun greenContrast(image: Bitmap): Bitmap {
        val row = floatArrayOf(0f, 2f, 0f, 0f, -256f)
        val matrix = ColorMatrix(row + row + row + floatArrayOf(0f, 0f, 0f, 1f, 0f))
        val output = Bitmap.createBitmap(image.width, image.height, Bitmap.Config.ARGB_8888)
        Canvas(output).drawBitmap(image, 0f, 0f, Paint().apply { colorFilter = ColorMatrixColorFilter(matrix) })
        return output
    }

    private fun filterPaint(contrast: Float, offset: Float) = Paint(Paint.FILTER_BITMAP_FLAG).apply {
        colorFilter = ColorMatrixColorFilter(
            ColorMatrix(
                floatArrayOf(
                    contrast, 0f, 0f, 0f, offset,
                    0f, contrast, 0f, 0f, offset,
                    0f, 0f, contrast, 0f, offset,
                    0f, 0f, 0f, 1f, 0f
                )
            )
        )
    }

    class Letterbox(val bitmap: Bitmap, val left: Int, val top: Int, val width: Int, val height: Int)
}
