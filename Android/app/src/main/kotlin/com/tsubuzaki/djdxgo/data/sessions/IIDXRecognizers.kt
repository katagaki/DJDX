package com.tsubuzaki.djdxgo.data.sessions

import android.content.Context
import android.graphics.Bitmap

internal class IIDXDigitRecognizer(context: Context) : AutoCloseable {
    private val detector = BoxDetector(context, "IIDXDigitsDetector", 320, 2)

    override fun close() = detector.close()

    fun recognize(image: Bitmap): Int? {
        val selected = mutableListOf<ModelBox>()
        for (candidate in detector.detect(image, fills = false)) {
            if (candidate.classIndex > 9) continue
            val overlaps = selected.any {
                val shared = minOf(it.box.maxX, candidate.box.maxX) - maxOf(it.box.minX, candidate.box.minX)
                val isTouching = minOf(it.box.maxY, candidate.box.maxY) > maxOf(it.box.minY, candidate.box.minY)
                isTouching && shared > minOf(it.box.width, candidate.box.width) * 0.55
            }
            if (!overlaps) selected += candidate
        }
        return selected.sortedBy { it.box.midX }.joinToString("") { it.classIndex.toString() }.toIntOrNull()
    }

    companion object {
        val tightLabels = setOf(
            "score_now", "score_prev", "score_delta", "miss_count_now", "notes_count",
            "judge_pgreat", "judge_great", "judge_good", "judge_bad", "judge_poor"
        )
    }
}

internal class IIDXRankRecognizer(context: Context) : AutoCloseable {
    private val model = SessionModel(context, "IIDXRankClassifier", 2)

    override fun close() = model.close()

    fun classify(image: Bitmap, aspectRatio: Double): String? {
        val side = minOf(image.width, image.height)
        val square = Bitmap.createBitmap(image, (image.width - side) / 2, (image.height - side) / 2, side, side)
        val output = model.run(SessionBitmaps.resized(square, SIZE, SIZE))
        val best = output.indices.maxBy { output[it] }
        if (output[best] < 0.5f) return null
        val grade = classes[best]
        return when {
            !grade.startsWith("A") -> grade
            aspectRatio < 2.0 -> "A"
            aspectRatio < 3.1 -> "AA"
            else -> "AAA"
        }
    }

    private companion object {
        const val SIZE = 128
        val classes = listOf("A", "AA", "AAA", "B", "C", "D", "F")
    }
}

internal class IIDXPlayStyleRecognizer(context: Context) : AutoCloseable {
    private val model = SessionModel(context, "IIDXPlayStyleClassifier", 1)

    override fun close() = model.close()

    fun recognize(image: Bitmap, notes: RegionBox, score: RegionBox?, difficulty: RegionBox?): DetectedRegion? {
        val width = image.width.toDouble()
        val height = image.height.toDouble()
        if (notes.height * height < 6) return null
        for (scale in scales) {
            val unit = notes.height * height * scale
            val center = notes.midY + ((difficulty?.midY ?: notes.midY) - notes.midY) * 0.4
            val left = notes.minX * width - 1.4 * unit
            val top = (1 - center) * height - 0.9 * unit
            val crop = SessionBitmaps.crop(image, left, top, left + 1.8 * unit, top + 1.8 * unit) ?: continue
            if (crop.height < 1.2 * unit || crop.width < 1.6 * unit) continue
            val output = model.run(SessionBitmaps.resized(crop, SIZE, SIZE), isGrayscale = true)
            val best = output.indices.maxBy { output[it] }
            if (best > 1 || output[best] < 0.9f) continue
            val style = when {
                best == 1 -> "DP"
                score == null -> "SP"
                score.midX < notes.minX -> "SP 1P"
                else -> "SP 2P"
            }
            val box = RegionBox(
                left / width, 1 - (top + crop.height) / height, crop.width / width, crop.height / height
            )
            return DetectedRegion("play_style", style, box, output[best])
        }
        return null
    }

    private companion object {
        const val SIZE = 40
        val scales = listOf(1.0, 0.72, 1.25, 0.9, 1.5, 0.6)
    }
}
