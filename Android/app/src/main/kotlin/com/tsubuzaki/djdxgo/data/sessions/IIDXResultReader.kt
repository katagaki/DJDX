package com.tsubuzaki.djdxgo.data.sessions

import android.content.Context
import android.graphics.Bitmap
import kotlin.math.abs
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope

class IIDXResultReader(context: Context) : AutoCloseable {
    private val detector = IIDXResultDetector(context)
    private val digits = IIDXDigitRecognizer(context)
    private val ranks = IIDXRankRecognizer(context)
    private val playStyles = IIDXPlayStyleRecognizer(context)
    private val recognizer = SessionTextRecognizer()
    private val judgements = IIDXJudgementReader(digits)

    override fun close() {
        listOf(detector, digits, ranks, playStyles, recognizer).forEach(AutoCloseable::close)
    }

    suspend fun detect(image: Bitmap): List<DetectedRegion> {
        val original = readRegions(image)
        fun List<DetectedRegion>.value(key: String) = region(key)?.text?.toIntOrNull()
        val score = original.value("score_now") ?: return original
        val perfect = original.value("judge_pgreat") ?: return original
        val isSkewed = image.width > image.height * 2 && score == 0 && perfect == 0
        val isTruncated = score > 0 && score < 2 * perfect && image.width < 900
        if (!isSkewed && !isTruncated) return original

        suspend fun retry(scale: Float = 1f, shear: Float = 0f, contrast: Float = 1f) =
            readRegions(SessionBitmaps.transformed(image, scale, shear, contrast), retryLabels)

        val result = original.toMutableList()
        fun assign(key: String, number: Int) {
            val box = original.region(key)?.box ?: RegionBox(0.0, 0.0, 0.0, 0.0)
            result.removeAll { it.label == key }
            result += DetectedRegion(key, number.toString(), box, 0f)
        }
        val enhanced = retry(contrast = 2.5f)
        if (isTruncated) {
            val ex = enhanced.value("score_now") ?: return original
            val pg = enhanced.value("judge_pgreat") ?: return original
            val great = original.value("judge_great") ?: return original
            if (ex != 2 * pg + great || pg <= perfect || pg % 1000 != perfect) return original
            assign("score_now", ex)
            assign("judge_pgreat", pg)
            val missing = listOf("judge_good", "judge_bad", "judge_poor").filter { original.value(it) == null }
            if (missing.isNotEmpty()) {
                val shifted = retry(scale = 1.5f, shear = 0.25f, contrast = 2.5f)
                missing.forEach { key -> shifted.value(key)?.let { assign(key, it) } }
            }
            return result
        }
        val stretched = retry(scale = 1.5f)
        val aligned = retry(scale = 1.5f, shear = 0.25f)
        val tall = retry(scale = 2f, shear = 0.25f)
        val ex = tall.value("score_now") ?: return original
        val great = aligned.value("judge_great") ?: return original
        val good = aligned.value("judge_good") ?: return original
        val bad = aligned.value("judge_bad") ?: return original
        val poor = enhanced.value("judge_poor") ?: return original
        val style = stretched.region("play_style") ?: return original
        if (ex <= great || (ex - great) % 2 != 0 || ex > 10000 || great <= 0 ||
            good != stretched.value("judge_good") || bad != stretched.value("judge_bad") ||
            original.any { it.label == "play_style" && it.text != style.text }
        ) {
            return original
        }
        assign("score_now", ex)
        assign("judge_pgreat", (ex - great) / 2)
        assign("judge_great", great)
        assign("judge_good", good)
        assign("judge_bad", bad)
        assign("judge_poor", poor)
        assign("miss_count_now", bad + poor)
        result.removeAll { it.label == "play_style" || it.label == "dj_level_now" }
        result += style.copy(confidence = 0f)
        return result
    }

    private suspend fun readRegions(image: Bitmap, labels: Set<String>? = null): List<DetectedRegion> {
        val detections = detector.detect(image)
        fun detection(label: String) = detections.firstOrNull { it.label == label }
        fun isWanted(label: String) = labels == null || label in labels

        val title = detection("song_title")
        val artist = detection("song_artist")
        val mergesTitle = isWanted("song_title") && isWanted("song_artist") &&
            title != null && artist != null && isStacked(title.box, artist.box)
        val difficulty = detection("difficulty_label")
        val clearType = detection("clear_type_now")
        val mergesChart = isWanted("difficulty_label") && isWanted("clear_type_now") &&
            difficulty != null && clearType != null
        val notes = detection("notes_count")
        val stage = detection("stage_label")

        fun region(detection: IIDXResultDetection, text: OCRText = OCRText("")) = DetectedRegion(
            detection.label, text.text, detection.box, detection.confidence, text.failed
        )

        val regions = coroutineScope {
            val tasks = mutableListOf(
                async {
                    val batch = mutableListOf<DetectedRegion>()
                    val style = notes?.let {
                        playStyles.recognize(image, it.box, detection("score_now")?.box, difficulty?.box)
                    }
                    if (style != null) batch += style
                    if (notes != null) {
                        batch += if (isWanted("notes_count")) {
                            region(notes, read(notes, image, style != null))
                        } else {
                            region(notes)
                        }
                    }
                    if (stage != null) {
                        val isRead = style == null && isWanted("stage_label")
                        batch += if (isRead) region(stage, read(stage, image)) else region(stage)
                    }
                    batch.toList()
                }
            )
            if (mergesTitle) {
                tasks += async {
                    val (titleText, artistText) = readTitleAndArtist(title.box, artist.box, image)
                    listOf(region(title, titleText), region(artist, artistText))
                }
            }
            if (mergesChart) {
                tasks += async {
                    val (chartText, clearText) = readDifficultyAndClearType(difficulty.box, clearType.box, image)
                    listOf(region(difficulty, chartText), region(clearType, clearText))
                }
            }
            for (item in detections) {
                if (item.label == "notes_count" || item.label == "stage_label") continue
                if (mergesTitle && item.label in titleLabels) continue
                if (mergesChart && (item.label == "difficulty_label" || item.label == "clear_type_now")) continue
                tasks += async {
                    val isSkipped = item.label in unusedTextLabels || item.label in auxiliaryDigitLabels ||
                        !isWanted(item.label)
                    listOf(if (isSkipped) region(item) else region(item, read(item, image)))
                }
            }
            tasks.awaitAll().flatten().toMutableList()
        }

        fun replace(label: String, transform: (DetectedRegion) -> DetectedRegion) {
            val index = regions.indexOfFirst { it.label == label }
            if (index >= 0) regions[index] = transform(regions[index])
        }

        if (notes != null && isWanted("notes_count") && regions.region("play_style") != null &&
            !hasPlausibleNotes(regions)
        ) {
            val text = read(notes, image)
            replace("notes_count") { region(notes, text) }
        }
        if (regions.region("play_style") == null) inferPlayStyle(regions, image)
        recheckNotes(regions, image)

        suspend fun populate(targets: List<String>) {
            for (label in targets) {
                val item = detection(label)?.takeIf { isWanted(label) } ?: continue
                if (regions.region(label)?.text?.isEmpty() != true) continue
                val text = read(item, image)
                replace(label) { it.copy(text = text.text, recognitionFailed = text.failed) }
            }
        }

        val score = regions.number("score_now")
        val perfect = regions.number("judge_pgreat")
        val great = regions.number("judge_great")
        if (score == null || perfect == null || great == null || 2 * perfect + great != score) {
            populate(listOf("score_prev", "score_delta"))
        }
        regions.region("score_now")?.let { SessionBitmaps.crop(image, it.box, tight = true) }
            ?.let { judgements.correctedScore(regions, it) }
            ?.let { corrected ->
                replace("score_now") { it.copy(text = corrected.toString(), recognitionFailed = false) }
            }
        recheckClearType(regions, image)

        val miss = regions.number("miss_count_now")
        val bad = regions.number("judge_bad")
        val poor = regions.number("judge_poor")
        if (miss != null && bad != null && poor != null && miss != bad + poor) {
            populate(listOf("miss_count_prev", "miss_count_delta"))
        }
        return judgements.refine(regions, image)
    }

    private fun isStacked(title: RegionBox, artist: RegionBox): Boolean {
        if (title.midY <= artist.midY) return false
        return maxOf(title.minX, artist.minX) <=
            minOf(title.maxX, artist.maxX) + maxOf(title.width, artist.width) * 0.25 &&
            title.union(artist).height <= (title.height + artist.height) * 2.5
    }

    private fun hasPlausibleNotes(regions: List<DetectedRegion>): Boolean {
        fun value(label: String) = regions.region(label)?.text?.toIntOrNull()
        val count = value("notes_count") ?: return false
        if (count !in 100..5000 || (value("score_now") ?: 0) > count * 2) return false
        val judges = listOf("judge_pgreat", "judge_great", "judge_good", "judge_bad").map { value(it) ?: return true }
        val judged = judges.sum()
        val poor = value("judge_poor")
        return count >= judged && (poor == null || count <= judged + poor)
    }

    private suspend fun enlargedText(box: RegionBox, image: Bitmap, tight: Boolean): OCRText? =
        SessionBitmaps.crop(image, box, tight)?.let { recognizer.text(SessionBitmaps.enlarged(it), isTitle = false) }

    private suspend fun inferPlayStyle(regions: MutableList<DetectedRegion>, image: Bitmap) {
        val score = regions.region("score_now")?.box ?: return
        val difficulty = regions.region("difficulty_label")
        if (difficulty == null) {
            val title = regions.region("song_title")?.box ?: return
            if (regions.region("notes_count") == null && title.midY < 0.15 && title.midX < 0.45 && score.midX > 0.6) {
                regions += DetectedRegion("play_style", "SP 2P", title, 0f)
            }
            return
        }
        val notes = regions.region("notes_count")
        var badge = notes?.text?.uppercase()?.takeWhile(Char::isLetter).orEmpty()
        if (notes != null && notes.confidence > 0 && difficulty.confidence > 0 &&
            score.midX > notes.box.maxX &&
            notes.box.minX - difficulty.box.maxX > 1.15 * notes.box.width &&
            abs(notes.box.midY - difficulty.box.midY) < notes.box.height
        ) {
            val box = notes.box.offset(-notes.box.width, 0.0)
            val text = enlargedText(box, image, tight = true)
            if (text != null && listOf("NORMAL", "HYPER", "ANOTHER", "LEGGENDARIA").any(text::contains)) {
                val index = regions.indexOf(difficulty)
                regions[index] = DetectedRegion(difficulty.label, text.text, box, 0f)
                badge = "SP"
            }
        } else if (notes != null && notes.box.maxX < difficulty.box.minX && score.midX > difficulty.box.maxX) {
            badge = "SP"
        } else if (difficulty.text.uppercase() == "DP" || badge.startsWith("DP")) {
            badge = "DP"
        } else if (badge != "SP" && notes?.confidence == 0f) {
            val width = difficulty.box.width * 0.7
            enlargedText(difficulty.box.copy(minX = difficulty.box.minX - width, width = width), image, tight = true)
                ?.let { badge = it.text.uppercase().takeWhile(Char::isLetter) }
        }
        if (badge != "SP" && badge != "DP") return
        val style = when {
            badge == "DP" -> "DP"
            score.midX < difficulty.box.midX -> "SP 1P"
            else -> "SP 2P"
        }
        regions += DetectedRegion("play_style", style, difficulty.box, 0f)
    }

    private fun recheckNotes(regions: MutableList<DetectedRegion>, image: Bitmap) {
        val index = regions.indexOfFirst { it.label == "notes_count" }
        val title = regions.region("song_title")?.text ?: return
        if (index < 0 || (title.isNotEmpty() && title.uppercase() != "FAILED")) return
        val crop = SessionBitmaps.crop(image, regions[index].box, tight = true) ?: return
        val count = digits.recognize(SessionBitmaps.enlarged(crop)) ?: return
        val score = regions.region("score_now")?.text?.toIntOrNull() ?: return
        val old = regions[index].text.takeWhile(Char::isDigit).toIntOrNull() ?: return
        if (count in 100..5000 && score <= count * 2 && old < score / 2) {
            regions[index] = regions[index].copy(text = count.toString(), recognitionFailed = false)
        }
    }

    private suspend fun recheckClearType(regions: MutableList<DetectedRegion>, image: Bitmap) {
        val score = regions.region("score_now")?.box ?: return
        val best = regions.region("score_prev")?.box ?: return
        if (score.midX <= best.midX) return
        val dx = score.midX - best.midX
        val dy = score.midY - best.midY
        val previous = regions.region("clear_type_prev")?.box
        if (regions.region("clear_type_now")?.text.isNullOrEmpty() && previous != null) {
            val box = previous.offset(dx, dy)
            enlargedText(box, image, tight = false)?.takeIf { it.text.isNotEmpty() }?.let { text ->
                regions.removeAll { it.label == "clear_type_now" }
                regions += DetectedRegion("clear_type_now", text.text, box, 0f)
            }
        }
        val index = regions.indexOfFirst { it.label == "clear_type_now" }
        if (index < 0) return
        val current = regions[index].box
        val reference = previous ?: current
        val overlaps = reference.contains(current.midX, current.midY)
        if (dx <= reference.width * 0.75 ||
            !(current.maxX < score.minX || (overlaps && reference.midX < score.minX))
        ) {
            return
        }
        val box = reference.offset(dx, dy).inset(-reference.width * 0.16, -reference.height * 0.25)
        enlargedText(box, image, tight = true)?.takeIf { it.text.isNotEmpty() }?.let {
            regions[index] = DetectedRegion("clear_type_now", it.text, box, 0f)
        }
    }

    private suspend fun readTitleAndArtist(
        title: RegionBox,
        artist: RegionBox,
        image: Bitmap
    ): Pair<OCRText, OCRText> {
        val union = title.union(artist)
        val crop = SessionBitmaps.crop(image, union, tight = false) ?: return OCRText("") to OCRText("")
        val minY = maxOf(0.0, union.minY - union.height * 0.10)
        val height = maxOf(1e-6, minOf(1.0, union.maxY + union.height * 0.10) - minY)
        val split = (title.minY + artist.maxY) / 2
        val lines = recognizer.lines(crop, isTitle = true)
        val hasFailed = lines == null
        val (titleLines, artistLines) = lines.orEmpty().partition { minY + it.box.midY * height >= split }

        suspend fun resolve(lines: List<OCRLine>, box: RegionBox, minimum: Int): OCRText {
            val text = OCRText(recognizer.joined(lines), failed = hasFailed)
            if (text.text.length >= minimum) return text
            val retry = SessionBitmaps.crop(image, box, tight = true)
                ?.let { recognizer.text(SessionBitmaps.enlarged(it), isTitle = true) }
            return if (retry != null && retry.text.length > text.text.length) retry else text
        }
        return resolve(titleLines, title, 2) to resolve(artistLines, artist, 1)
    }

    private suspend fun readDifficultyAndClearType(
        difficulty: RegionBox,
        clearType: RegionBox,
        image: Bitmap
    ): Pair<OCRText, OCRText> {
        val chartCrop = SessionBitmaps.crop(image, difficulty, tight = false)
        val clearCrop = SessionBitmaps.crop(image, clearType, tight = false)
        if (chartCrop == null || clearCrop == null) {
            suspend fun read(crop: Bitmap?) = crop?.let { recognizer.text(it, isTitle = false) } ?: OCRText("")
            return read(chartCrop) to read(clearCrop)
        }
        val (stacked, bands) = SessionBitmaps.stacked(listOf(chartCrop, clearCrop))
        val split = (bands[0].minY + bands[1].maxY) / 2
        val lines = recognizer.lines(stacked, isTitle = false)
        val (chartLines, clearLines) = lines.orEmpty().partition { it.box.midY >= split }

        var chart = OCRText(recognizer.joined(chartLines), failed = lines == null)
        if (!chart.hasDigits) {
            val retry = recognizer.text(chartCrop, isTitle = false)
            if (retry.hasDigits || retry.text.length > chart.text.length) chart = retry
        }
        if (chart.text.isEmpty()) {
            enlargedText(difficulty, image, tight = true)?.takeIf { it.text.isNotEmpty() }?.let { chart = it }
        }
        var clear = OCRText(recognizer.joined(clearLines), failed = lines == null)
        if (listOf("CLEAR", "FAIL", "COMBO", "PLAY").none(clear::contains)) {
            recognizer.text(clearCrop, isTitle = false).takeIf { it.text.isNotEmpty() }?.let { clear = it }
        }
        return chart to verifiedClearType(clear, clearType, image)
    }

    private suspend fun verifiedClearType(text: OCRText, box: RegionBox, image: Bitmap): OCRText {
        if (!text.contains("M-CLEAR")) return text
        val crop = SessionBitmaps.crop(image, box, tight = true) ?: return text
        return recognizer.text(crop, isTitle = false).takeIf { it.contains("H-CLEAR") } ?: text
    }

    private suspend fun read(
        detection: IIDXResultDetection,
        image: Bitmap,
        hasPlayStyle: Boolean = false
    ): OCRText {
        val label = detection.label
        val box = detection.box
        val crop = SessionBitmaps.crop(image, box, label in IIDXDigitRecognizer.tightLabels) ?: return OCRText("")
        if (label == "dj_level_now") {
            val aspectRatio = box.width * image.width / maxOf(1.0, box.height * image.height)
            return OCRText(ranks.classify(crop, aspectRatio).orEmpty())
        }
        if (label == "notes_count") return readNotes(crop, hasPlayStyle)
        if (label in titleLabels || label == "difficulty_label") {
            val isTitle = label in titleLabels
            val result = recognizer.text(crop, isTitle)
            if (result.text.isEmpty() || (label == "song_title" && result.text.length == 1)) {
                val retry = SessionBitmaps.crop(image, box, tight = true)
                    ?.let { recognizer.text(SessionBitmaps.enlarged(it), isTitle) }
                if (retry != null && retry.text.length > result.text.length) return retry
            }
            return result
        }
        if (label.startsWith("judge_") && image.width <= 640) {
            if (label == "judge_good") {
                SessionBitmaps.crop(image, box.inset(-0.1 * box.width, 0.1 * box.height), tight = true)
                    ?.let { digits.recognize(SessionBitmaps.enlarged(it)) }
                    ?.let { return OCRText(it.toString()) }
            }
            val large = SessionBitmaps.enlarged(crop)
            val text = recognizer.text(large, isTitle = false)
            if (text.text.toIntOrNull() in 0..9999) return text
            digits.recognize(large)?.let { return OCRText(it.toString()) }
        }
        if (label in digitLabels) {
            digits.recognize(crop)?.let { return OCRText(it.toString()) }
            if (label in auxiliaryDigitLabels) return OCRText("")
        }
        val result = recognizer.text(crop, isTitle = false)
        return if (label == "clear_type_now") verifiedClearType(result, box, image) else result
    }

    private suspend fun readNotes(crop: Bitmap, hasPlayStyle: Boolean): OCRText {
        if (hasPlayStyle) {
            digits.recognize(crop)?.takeIf { it in 100..5000 }?.let { return OCRText(it.toString()) }
        }
        val text = recognizer.text(SessionBitmaps.enlarged(crop), isTitle = false)
        if (noteCount.containsMatchIn(text.text) || crop.width < 2) return text
        val half = Bitmap.createBitmap(crop, 0, 0, crop.width / 2, crop.height)
        val value = digits.recognize(half) ?: return text
        if (value >= 100) return OCRText(value.toString())
        return recognizer.text(SessionBitmaps.enlarged(half), isTitle = false)
    }

    private companion object {
        val titleLabels = setOf("song_title", "song_artist")
        val unusedTextLabels = setOf("dj_level_prev", "pacemaker_aa", "clear_type_prev")
        val auxiliaryDigitLabels = setOf("score_prev", "score_delta", "miss_count_prev", "miss_count_delta")
        val digitLabels = setOf(
            "score_now", "score_prev", "score_delta", "miss_count_now", "miss_count_prev", "miss_count_delta",
            "judge_pgreat", "judge_great", "judge_good", "judge_bad", "judge_poor", "notes_count", "combo_break"
        )
        val retryLabels = digitLabels - "combo_break" + setOf("difficulty_label", "play_style")
        val noteCount = Regex("[0-9]{3,4}")
    }
}
