package com.tsubuzaki.djdxgo.data.sessions

import android.graphics.Bitmap
import kotlin.math.abs

internal class IIDXJudgementReader(private val digits: IIDXDigitRecognizer) {

    fun correctedScore(regions: List<DetectedRegion>, crop: Bitmap): Int? {
        val previous = regions.number("score_prev")
        val delta = regions.number("score_delta")
        val perfect = regions.number("judge_pgreat")
        val great = regions.number("judge_great")
        val judged = if (perfect != null && great != null) 2 * perfect + great else null

        fun matchesPrevious(score: Int) = previous != null && delta != null && abs(previous - score) == delta
        fun isConfirmed(score: Int) = judged == score || matchesPrevious(score)

        if (regions.number("score_now")?.let(::isConfirmed) == true) return null
        if (judged != null && judged <= 9999 && matchesPrevious(judged)) return judged
        if (judged == null && (previous == null || delta == null)) return null
        return digits.recognize(SessionBitmaps.greenContrast(crop))?.takeIf { it <= 9999 && isConfirmed(it) }
    }

    fun refine(regions: List<DetectedRegion>, image: Bitmap): List<DetectedRegion> {
        val output = regions.toMutableList()
        fun number(name: String) = regions.number(name)
        fun update(name: String, value: Int) {
            val index = output.indexOfFirst { it.label == name }
            if (index >= 0) output[index] = output[index].copy(text = value.toString(), recognitionFailed = false)
        }
        val cache = mutableMapOf<String, List<Int>>()
        fun alternatives(name: String) = cache.getOrPut(name) { alternatives(regions, name, image) }
        fun notes() = regions.region("notes_count")?.text?.split(" ")?.firstOrNull { it.isNotEmpty() }?.toIntOrNull()

        val score = number("score_now")
        val perfect = number("judge_pgreat")
        val great = number("judge_great")
        val good = number("judge_good")
        val bad = number("judge_bad")
        val poor = number("judge_poor")
        val miss = number("miss_count_now")

        if (score != null && score > 0 && perfect != null && great != null && 2 * perfect + great != score) {
            val greats = alternatives("judge_great")
            val pairs = alternatives("judge_pgreat").filter { score - 2 * it in greats }.toSet()
            val stable = consensus(greats)
            val previous = number("score_prev")
            val delta = number("score_delta")
            if (pairs.size == 1) {
                update("judge_pgreat", pairs.first())
                update("judge_great", score - 2 * pairs.first())
            } else if (pairs.isEmpty() && stable != null && stable <= score && (score - stable) % 2 == 0 &&
                previous != null && delta != null && abs(score - previous) == delta
            ) {
                update("judge_pgreat", (score - stable) / 2)
                update("judge_great", stable)
            } else if (pairs.isEmpty() && great > score) {
                var candidates = greats.filter { it <= score && (score - it) % 2 == 0 }.toSet()
                val count = notes()
                if (count != null && good != null && miss != null) {
                    candidates = candidates.filter {
                        val judged = (score + it) / 2 + good
                        count in judged..judged + miss
                    }.toSet()
                }
                candidates.singleOrNull()?.let {
                    update("judge_pgreat", (score - it) / 2)
                    update("judge_great", it)
                }
            }
        }

        if (good != null && score != null && good > score && perfect != null && great != null &&
            bad != null && poor != null
        ) {
            val count = notes()
            if (count != null && perfect + great + good > count) {
                val reduced = alternatives("judge_good").lastOrNull()
                if (reduced != null && reduced < good && good.toString().endsWith(reduced.toString()) &&
                    perfect + great + bad + reduced <= count + poor
                ) {
                    update("judge_good", reduced)
                }
            }
        }

        if ((miss == null || poor == null) && bad != null) {
            val misses = alternatives("miss_count_now")
            alternatives("judge_poor").filter { it + bad in misses }.toSet().singleOrNull()?.let {
                update("judge_poor", it)
                update("miss_count_now", bad + it)
            }
        }

        if (miss != null && bad != null && poor != null && miss != bad + poor) {
            val misses = alternatives("miss_count_now")
            val bads = alternatives("judge_bad")
            val poors = alternatives("judge_poor")
            val pairs = bads.flatMap { b -> poors.filter { b + it in misses }.map { b to it } }.toSet()
            val total = consensus(misses)
            val stableBad = consensus(bads)
            val stablePoor = consensus(poors)
            if (miss < minOf(bad, poor) && stableBad != null && stablePoor != null) {
                update("miss_count_now", stableBad + stablePoor)
            } else if (pairs.size == 1) {
                val (first, second) = pairs.first()
                update("miss_count_now", first + second)
                update("judge_bad", first)
                update("judge_poor", second)
            } else if (pairs.isEmpty() && total != null && stableBad != null && total >= stableBad) {
                val previous = number("miss_count_prev")
                val delta = number("miss_count_delta")
                if (stablePoor == null || (total - stableBad).toString().startsWith(poor.toString()) ||
                    (previous != null && delta != null && abs(total - previous) == delta)
                ) {
                    update("judge_poor", total - stableBad)
                }
            }
        }
        return output
    }

    private fun alternatives(regions: List<DetectedRegion>, name: String, image: Bitmap): List<Int> {
        val box = regions.region(name)?.box ?: return emptyList()
        val left = box.minX * image.width
        val top = (1 - box.maxY) * image.height
        val width = box.width * image.width
        val height = box.height * image.height
        fun read(dx: Double, dy: Double): Int? =
            SessionBitmaps.crop(image, left - dx, top - dy, left + width + dx, top + height + dy)
                ?.let(digits::recognize)?.takeIf { it <= 9999 }

        val values = listOfNotNull(regions.number(name)) +
            offsets.mapNotNull { (x, y) -> read(x * width, y * height) }
        return values.ifEmpty { listOf(0.25, 0.5, 0.8).mapNotNull { read(it * height, 0.1 * height) } }
    }

    private fun consensus(values: List<Int>): Int? = values.firstOrNull { value -> values.count { it == value } >= 3 }

    private companion object {
        val offsets = listOf(0.06 to 0.1, 0.12 to 0.0, -0.05 to 0.0, 0.0 to -0.14)
    }
}
