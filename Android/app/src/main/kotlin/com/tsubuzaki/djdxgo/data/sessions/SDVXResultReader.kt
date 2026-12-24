package com.tsubuzaki.djdxgo.data.sessions

import android.content.Context
import android.graphics.Bitmap
import kotlin.math.abs
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope

class SDVXResultReader(context: Context) : AutoCloseable {
    private val locator = SDVXPanelLocator(context)
    private val numbers = SDVXNumberRecognizer(context)
    private val recognizer = SessionTextRecognizer()

    override fun close() = listOf(locator, numbers, recognizer).forEach(AutoCloseable::close)

    suspend fun detect(image: Bitmap): List<DetectedRegion> = coroutineScope {
        val alignment = locator.align(image) ?: return@coroutineScope emptyList()
        val rectifier = SDVXResultRectifier.create(image, alignment.projection) ?: return@coroutineScope emptyList()
        val regions = mutableListOf<DetectedRegion>()

        fun add(label: String, text: String, field: PanelRect, confidence: Float = 0.9f) {
            if (text.isEmpty()) return
            val bounds = alignment.projection.bounds(field)
            regions += DetectedRegion(
                label, text,
                RegionBox(
                    bounds.x / image.width, 1 - bounds.maxY / image.height,
                    bounds.width / image.width, bounds.height / image.height
                ),
                confidence
            )
        }

        val readingsTask = async { numbers.read(alignment.layout.numberFields, rectifier) }
        val titleTask = async { read(rectifier.crop(field(TITLE)), isTitle = true) }
        val stackedTask = async { readStacked(rectifier) }
        val readings = readingsTask.await().filterValues { it.confidence >= MINIMUM_DIGIT_CONFIDENCE }
        val level = numbers.readLevel(rectifier, MINIMUM_DIGIT_CONFIDENCE)
        val stacked = stackedTask.await()

        readings.forEach { (label, reading) -> add(label, reading.value.toString(), reading.box, reading.confidence) }
        level?.let { add("level", it.text, it.box, it.confidence) }

        val titles = listOf(titleTask.await(), joined(stacked[TITLE])).filter { it.isNotEmpty() }.distinct()
        add(TITLE, titles.joinToString("\n"), field(TITLE))

        var clear = joined(stacked[CLEAR_TYPE])
        if (!SDVXResultParser.hasBanner(clear)) {
            read(rectifier.crop(field(CLEAR_TYPE))).takeIf { it.isNotEmpty() }?.let { clear = it }
        }
        add(CLEAR_TYPE, clear, field(CLEAR_TYPE))

        var gauge = joined(stacked[RATE_TYPE])
        if (SDVXResultParser.needsGauge(clear) && !SDVXResultParser.isGauge(gauge)) {
            gauge = readSmallText(field(RATE_TYPE), rectifier, gauge, SDVXResultParser::isGauge)
        }
        add(RATE_TYPE, gauge, field(RATE_TYPE))
        if (!SDVXResultParser.hasBanner(clear)) {
            add(RATE_VALUE, readSmallText(field(RATE_VALUE), rectifier, "") { it.isNotEmpty() }, field(RATE_VALUE))
        }

        readChart(rectifier, stacked[CHART].orEmpty())?.let { (text, area) -> add(CHART, text, area) }

        val hasNoError = readings["early_error"]?.value == 0 && readings["late_error"]?.value == 0
        alignment.layout.numberFields.filter { (label, _) ->
            label !in readings && !(label == "max_chain" && hasNoError) &&
                !(label == "ex_score" && readings["total_scritical"]?.value == 0)
        }.map { (label, field) ->
            async { Triple(label, read(rectifier.crop(field)), field) }
        }.awaitAll().forEach { (label, text, field) -> add(label, text, field, 0.6f) }
        regions
    }

    private fun field(label: String): PanelRect = SDVXResultLayout.textFields.getValue(label)

    private suspend fun read(crop: Bitmap?, isTitle: Boolean = false): String =
        joined(crop?.let { recognizer.lines(it, isTitle, corrects = false) })

    private fun joined(lines: List<OCRLine>?): String =
        lines.orEmpty().sortedBy { it.box.minX }.joinToString(" ") { it.text.trim() }.trim()

    private suspend fun readStacked(rectifier: SDVXResultRectifier): Map<String, List<OCRLine>> {
        val crops = listOf(CHART, CLEAR_TYPE, RATE_TYPE, TITLE).mapNotNull { label ->
            rectifier.crop(field(label), STACKED_SCALE)?.let { label to it }
        }
        val (image, bands) = SessionBitmaps.stacked(crops.map { it.second })
        val grouped = mutableMapOf<String, MutableList<OCRLine>>()
        for (line in recognizer.lines(image, isTitle = false, corrects = false).orEmpty()) {
            val index = bands.indices.minBy { abs(bands[it].midY - line.box.midY) / bands[it].height }
            val band = bands[index]
            grouped.getOrPut(crops[index].first) { mutableListOf() } += OCRLine(
                line.text,
                RegionBox(
                    maxOf(0.0, (line.box.minX - band.minX) / band.width),
                    maxOf(0.0, (line.box.minY - band.minY) / band.height),
                    minOf(1.0, line.box.width / band.width), minOf(1.0, line.box.height / band.height)
                )
            )
        }
        return grouped
    }

    private fun stretched(field: PanelRect, rectifier: SDVXResultRectifier, isContrasted: Boolean): Bitmap? {
        val tall = SessionBitmaps.transformed(rectifier.crop(field) ?: return null, 1.6f, 0f, 1f)
        return SessionBitmaps.stacked(listOf(if (isContrasted) SessionBitmaps.greenContrast(tall) else tall)).first
    }

    private suspend fun readSmallText(
        field: PanelRect,
        rectifier: SDVXResultRectifier,
        initial: String,
        accepts: (String) -> Boolean
    ): String {
        var first = initial
        for (scale in smallTextScales) {
            val text = read(rectifier.crop(field, scale))
            if (accepts(text)) return text
            if (first.isEmpty()) first = text
        }
        for (isContrasted in listOf(false, true)) {
            read(stretched(field, rectifier, isContrasted)).takeIf(accepts)?.let { return it }
        }
        return first
    }

    private suspend fun readChart(rectifier: SDVXResultRectifier, initial: List<OCRLine>): Pair<String, PanelRect>? {
        val field = field(CHART)
        chartMatch(initial, field)?.let { return it }
        var levelOnly = bareLevel(initial, field)
        for (scale in smallTextScales) {
            val lines = rectifier.crop(field, scale)?.let { recognizer.lines(it, isTitle = false, corrects = false) }
                ?: continue
            chartMatch(lines, field)?.let { return it }
            levelOnly = levelOnly ?: bareLevel(lines, field)
        }
        for (isContrasted in listOf(true, false)) {
            val lines = stretched(chartTextField, rectifier, isContrasted)
                ?.let { recognizer.lines(it, isTitle = false, corrects = false) } ?: continue
            chartMatch(lines, chartTextField)?.let { return it }
            levelOnly = levelOnly ?: bareLevel(lines, chartTextField)
        }
        return levelOnly
    }

    private fun chartMatch(lines: List<OCRLine>, field: PanelRect): Pair<String, PanelRect>? =
        chartRows(lines, field).map { it to SDVXResultParser.difficulty(it.first).ratio }
            .minByOrNull { it.second }?.takeIf { it.second < 0.5 }?.first

    private fun bareLevel(lines: List<OCRLine>, field: PanelRect): Pair<String, PanelRect>? =
        chartRows(lines, field).firstOrNull { SDVXResultParser.bareLevel(it.first) != null }

    private fun chartRows(lines: List<OCRLine>, field: PanelRect): List<Pair<String, PanelRect>> = lines.map { line ->
        val row = lines.filter {
            abs(it.box.midY - line.box.midY) < line.box.height * 0.5 && it.box.minX >= line.box.minX
        }.sortedBy { it.box.minX }
        val box = row.map { it.box }.fold(line.box, RegionBox::union)
        row.joinToString(" ") { it.text } to PanelRect(
            field.x + box.minX * field.width, field.y + (1 - box.maxY) * field.height,
            box.width * field.width, box.height * field.height
        )
    }

    private companion object {
        const val CHART = "difficulty_label"
        const val CLEAR_TYPE = "clear_type"
        const val RATE_TYPE = "rate_type"
        const val RATE_VALUE = "rate_value"
        const val TITLE = "song_title"
        const val MINIMUM_DIGIT_CONFIDENCE = 0.8f
        const val STACKED_SCALE = 1.5
        val chartTextField = PanelRect(48.0, -291.0, 140.0, 26.0)
        val smallTextScales = listOf(2.0, 1.0, SDVXResultRectifier.SCALE)
    }
}
