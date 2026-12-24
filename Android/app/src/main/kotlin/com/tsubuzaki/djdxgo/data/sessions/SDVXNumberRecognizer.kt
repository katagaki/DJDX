package com.tsubuzaki.djdxgo.data.sessions

import android.content.Context
import android.graphics.Bitmap
import kotlin.math.ceil
import kotlin.math.floor

internal class SDVXNumberRecognizer(context: Context) : AutoCloseable {
    class Reading(val value: Int, val digits: Int, val confidence: Float, val box: PanelRect)

    class Level(val text: String, val confidence: Float, val box: PanelRect)

    // Digits are right-aligned: x and y are the centre of the last digit in layout units.
    private class Slots(val x: Double, val y: Double, val pitch: Double, val count: Int) {
        val area get() = PanelRect(x - pitch * 5, y - pitch * 0.75, pitch * 6, pitch * 1.5)

        fun box(digits: Int) = PanelRect(x - pitch * (digits - 0.5), y - pitch * 0.55, pitch * digits, pitch * 1.1)
    }

    private val model = SessionModel(context, "SDVXDigitsClassifier", threads = 2)

    override fun close() = model.close()

    fun read(fields: Map<String, PanelRect>, rectifier: SDVXResultRectifier): Map<String, Reading> {
        val requests = fields.flatMap { (label, field) -> slots(label, field) }
        val results = predict(requests.map { it.second }, rectifier)
        val readings = mutableMapOf<String, Reading>()
        requests.forEachIndexed { index, (label, _) -> results[index]?.let { readings[label] = it } }
        val high = readings.remove("score_high")
        val low = readings.remove("score_low")
        if (high != null && low?.digits == 4) {
            readings["score_now"] = Reading(
                high.value * 10_000 + low.value, high.digits + 4,
                minOf(high.confidence, low.confidence), high.box.union(low.box)
            )
        }
        return readings
    }

    fun readLevel(rectifier: SDVXResultRectifier, minimumConfidence: Float): Level? {
        val slots = listOf(
            Slots(146.5, -278.3, 14.0, 2), Slots(164.7, -277.2, 12.0, 1), Slots(155.0, -278.8, 14.0, 2)
        )
        val (whole, tenth, integer) = predict(slots, rectifier)
            .map { reading -> reading?.takeIf { it.confidence >= minimumConfidence } }
        // The game has no decimals below 17, and only 17.5 at 17.
        if (whole != null && tenth != null &&
            (whole.value in 18..20 || (whole.value == 17 && tenth.value == 5))
        ) {
            return Level(
                "${whole.value}.${tenth.value}", minOf(whole.confidence, tenth.confidence), whole.box.union(tenth.box)
            )
        }
        if (integer == null || integer.digits != 2 || integer.value !in 1..17) return null
        return Level(integer.value.toString(), integer.confidence, integer.box)
    }

    private fun slots(label: String, field: PanelRect): List<Pair<String, Slots>> {
        fun slots(x: Double, y: Double, pitch: Double, count: Int) = Slots(field.x + x, field.y + y, pitch, count)
        return when (label) {
            "score_now" -> listOf(
                "score_high" to slots(151.0, 23.0, 41.0, 4), "score_low" to slots(276.0, 30.5, 29.4, 4)
            )
            "ex_score" -> listOf(label to slots(86.5, 14.5, 17.6, 5))
            else -> listOf(label to slots(76.0, 12.5, 17.5, 5))
        }
    }

    private fun predict(slots: List<Slots>, rectifier: SDVXResultRectifier): List<Reading?> {
        val input = FloatArray(slots.size * WIDTH * HEIGHT)
        slots.forEachIndexed { index, item ->
            sample(rectifier.panel, rectifier.rect(item.area), input, index * WIDTH * HEIGHT)
        }
        val output = model.run(input, slots.size.toLong(), 1, HEIGHT.toLong(), WIDTH.toLong())
        return slots.mapIndexed { index, item -> decode(output, index * SLOTS * CLASSES, item) }
    }

    private fun decode(output: FloatArray, offset: Int, slots: Slots): Reading? {
        var value = 0
        var scale = 1
        var digits = 0
        var confidence = 1f
        for (slot in 0 until slots.count) {
            val start = offset + slot * CLASSES
            val best = (0 until CLASSES).maxBy { output[start + it] }
            confidence = minOf(confidence, output[start + best])
            if (best == BLANK) continue
            if (digits != slot) return null
            value += best * scale
            scale *= 10
            digits++
        }
        return if (digits > 0) Reading(value, digits, confidence, slots.box(digits)) else null
    }

    private fun sample(image: Bitmap, area: PanelRect, output: FloatArray, offset: Int) {
        val left = floor(area.x).toInt().coerceIn(0, image.width - 1)
        val top = floor(area.y).toInt().coerceIn(0, image.height - 1)
        val width = ceil(area.maxX).toInt().coerceIn(left + 1, image.width) - left
        val height = ceil(area.maxY).toInt().coerceIn(top + 1, image.height) - top
        val pixels = IntArray(width * height)
        image.getPixels(pixels, 0, width, left, top, width, height)
        val columns = coverage(area.x - left, area.width / WIDTH, WIDTH, width)
        val rows = coverage(area.y - top, area.height / HEIGHT, HEIGHT, height)
        for (y in 0 until HEIGHT) {
            for (x in 0 until WIDTH) {
                var sum = 0f
                for ((row, rowWeight) in rows[y]) {
                    for ((column, columnWeight) in columns[x]) {
                        val pixel = pixels[row * width + column]
                        val gray = 0.299f * (pixel shr 16 and 0xFF) + 0.587f * (pixel shr 8 and 0xFF) +
                            0.114f * (pixel and 0xFF)
                        sum += gray * rowWeight * columnWeight
                    }
                }
                output[offset + y * WIDTH + x] = sum / 255f
            }
        }
    }

    private fun coverage(start: Double, step: Double, count: Int, limit: Int): List<List<Pair<Int, Float>>> =
        List(count) { index ->
            val from = start + index * step
            val to = from + step
            (floor(from).toInt()..floor(to).toInt()).mapNotNull { pixel ->
                val weight = (minOf(to, pixel + 1.0) - maxOf(from, pixel.toDouble())) / step
                if (weight > 0 && pixel in 0 until limit) pixel to weight.toFloat() else null
            }
        }

    private companion object {
        const val WIDTH = 192
        const val HEIGHT = 48
        const val SLOTS = 5
        const val CLASSES = 11
        const val BLANK = 10
    }
}
