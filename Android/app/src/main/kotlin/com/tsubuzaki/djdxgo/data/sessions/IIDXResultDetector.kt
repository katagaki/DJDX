package com.tsubuzaki.djdxgo.data.sessions

import android.content.Context
import android.graphics.Bitmap
import kotlin.math.abs
import kotlin.math.ceil

internal class IIDXResultDetection(val label: String, val confidence: Float, val box: RegionBox)

internal class IIDXResultDetector(context: Context) : AutoCloseable {
    private val detector = BoxDetector(context, "IIDXResultDetector", 1280, 4)

    override fun close() = detector.close()

    fun detect(image: Bitmap): List<IIDXResultDetection> {
        val best = run(image, fills = true)
        fun box(label: String) = best[label]?.box
        fun infer(label: String, box: RegionBox) {
            best[label] = IIDXResultDetection(label, 0f, box)
        }

        if (("score_now" !in best || "notes_count" !in best || "song_title" !in best) &&
            "judge_pgreat" in best && ("judge_great" in best || "judge_poor" in best)
        ) {
            run(image, fills = false).forEach { (key, value) -> best.putIfAbsent(key, value) }
        }
        val bottom = box("judge_poor")
        val score = box("score_now")
        if (("song_title" !in best || "difficulty_label" !in best || "notes_count" !in best) &&
            bottom != null && score != null
        ) {
            readLowerHalf(image, best, bottom, score)
        }
        val artist = box("song_artist")
        val title = box("song_title")
        if ("difficulty_label" !in best && "notes_count" !in best && artist != null && title != null &&
            artist.midX > 0.8 && artist.midY < 0.15 && image.width <= image.height * 5 / 4
        ) {
            val height = title.midY - artist.midY
            if (height in 0.015..0.06) {
                infer(
                    "difficulty_label",
                    RegionBox(artist.midX - 4.5 * height, artist.minY - 1.5 * height, 5 * height, 1.4 * height)
                )
            }
        }
        box("difficulty_label")?.let { difficulty ->
            if ("notes_count" in best || difficulty.width <= 2.5 * difficulty.height) return@let
            box("song_title")?.let {
                if (abs(it.midX - difficulty.maxX) > difficulty.width * 2) best.remove("song_title")
            }
            infer(
                "notes_count",
                RegionBox(
                    difficulty.maxX + difficulty.width * 0.6, difficulty.midY - difficulty.height / 2,
                    difficulty.width, difficulty.height
                )
            )
        }
        val notes = best["notes_count"] ?: return best.values.toList()
        if ("difficulty_label" !in best && notes.box.minX > notes.box.width * 1.4) {
            infer("difficulty_label", notes.box.copy(minX = notes.box.minX - notes.box.width * 1.25))
        }
        val height = notes.box.height
        box("difficulty_label")?.let { difficulty ->
            if ("song_artist" in best) return@let
            val center = (notes.box.minX + difficulty.maxX) / 2
            infer(
                "song_artist",
                RegionBox(center - notes.box.width, notes.box.maxY - 0.08 * height, 2 * notes.box.width, height)
            )
        }
        box("song_artist")?.let {
            if ("song_title" in best || abs(it.midY - notes.box.midY) >= 2 * height) return@let
            val inset = if (notes.confidence == 0f && notes.box.midX > 1) 0.15 else -0.2
            infer("song_title", RegionBox(it.midX - 3 * height, it.maxY + inset * height, 6 * height, 1.4 * height))
        }
        return best.values.toList()
    }

    private fun readLowerHalf(
        image: Bitmap,
        best: MutableMap<String, IIDXResultDetection>,
        bottom: RegionBox,
        score: RegionBox
    ) {
        val inset = maxOf(0.0, bottom.minY - 0.12)
        if (inset <= 0.05) return
        val cropHeight = ceil(image.height * (1 - inset)).toInt().coerceIn(1, image.height)
        val retry = run(Bitmap.createBitmap(image, 0, 0, image.width, cropHeight), fills = true)
        val other = retry["score_now"]?.box ?: return
        if (abs(other.midX - score.midX) >= 0.08) return
        val ratio = cropHeight.toDouble() / image.height
        for (key in listOf("song_title", "song_artist", "difficulty_label", "notes_count")) {
            val found = retry[key] ?: continue
            if (found.confidence <= (best[key]?.confidence ?: 0f)) continue
            val box = found.box.copy(minY = 1 - ratio + found.box.minY * ratio, height = found.box.height * ratio)
            val notes = best["notes_count"]?.box
            if (key == "song_title" && notes != null &&
                (box.midY < notes.midY || box.midY > notes.midY + 5 * notes.height)
            ) {
                continue
            }
            best[key] = IIDXResultDetection(key, found.confidence, box)
        }
    }

    private fun run(image: Bitmap, fills: Boolean): MutableMap<String, IIDXResultDetection> {
        val grouped = detector.detect(image, fills)
            .map { IIDXResultDetection(classNames[it.classIndex], it.confidence, it.box) }
            .groupBy { it.label }
        val best = grouped.mapValuesTo(mutableMapOf()) { (_, values) -> values.maxBy { it.confidence } }
        best["notes_count"]?.box?.let { notes ->
            for (name in listOf("song_title", "song_artist")) {
                grouped[name]?.filter { abs(it.box.midY - notes.midY) < 5 * notes.height }
                    ?.maxByOrNull { it.confidence }?.let { best[name] = it }
            }
        }
        val top = best["judge_pgreat"]?.box
        val bottom = best["judge_poor"]?.box
        if (top != null && bottom != null && top.midY > bottom.midY) {
            val step = (top.midY - bottom.midY) / 4
            listOf("judge_great", "judge_good", "judge_bad").forEachIndexed { index, name ->
                val center = top.midY - (index + 1) * step
                grouped[name]?.filter { abs(it.box.midY - center) < step * 0.45 }
                    ?.maxByOrNull { it.confidence }?.let { best[name] = it }
            }
        }
        return best
    }

    private companion object {
        val classNames = listOf(
            "dj_level_now", "dj_level_prev", "clear_type_now", "clear_type_prev",
            "score_now", "score_prev", "score_delta", "miss_count_now", "miss_count_prev",
            "miss_count_delta", "pacemaker_aa", "judge_pgreat", "judge_great", "judge_good",
            "judge_bad", "judge_poor", "song_title", "song_artist", "difficulty_label",
            "notes_count", "stage_label", "combo_break"
        )
    }
}
