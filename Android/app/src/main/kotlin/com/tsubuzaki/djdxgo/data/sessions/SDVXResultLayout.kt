package com.tsubuzaki.djdxgo.data.sessions

internal class PanelPoint(val x: Double, val y: Double)

// Top-left origin, in layout units or image pixels.
internal data class PanelRect(val x: Double, val y: Double, val width: Double, val height: Double) {
    val maxX: Double get() = x + width
    val maxY: Double get() = y + height
    val center: PanelPoint get() = PanelPoint(x + width / 2, y + height / 2)

    fun union(other: PanelRect): PanelRect {
        val left = minOf(x, other.x)
        val top = minOf(y, other.y)
        return PanelRect(left, top, maxOf(maxX, other.maxX) - left, maxOf(maxY, other.maxY) - top)
    }
}

internal class SDVXResultLayout private constructor(noteRows: List<String?>, timingRows: List<String?>) {
    val numberFields: Map<String, PanelRect> = buildMap {
        put("score_now", PanelRect(364.0, -112.0, 290.0, 54.0))
        if ("scritical" in noteRows) put("ex_score", PanelRect(452.0, -44.0, 100.0, 29.0))
        put("max_chain", PanelRect(262.0, 146.0, 98.0, 24.0))
        noteRows.zip(listOf(41.0, 70.0, 100.0, 129.0)).forEach { (name, center) ->
            if (name == null) return@forEach
            put("chip_$name", PanelRect(180.0, center - 13, 100.0, 26.0))
            if (center != 41.0 && name != "error") return@forEach
            put("long_$name", PanelRect(291.0, center - 13, 98.0, 26.0))
            put("tsumami_$name", PanelRect(400.0, center - 13, 96.0, 26.0))
        }
        timingRows.zip(listOf(29.0, 57.0, 87.0, 116.0, 145.0, 174.0, 204.0)).forEach { (name, center) ->
            if (name != null) put(name, PanelRect(686.0, center - 13, 92.0, 26.0))
        }
    }

    val fields: Map<String, PanelRect> get() = numberFields + textFields

    companion object {
        // Units are 1/1080 of the screen width, with y = 0 at the top edge of the judgment table.
        val panel = PanelRect(30.0, -300.0, 1010.0, 520.0)

        val textFields = mapOf(
            "difficulty_label" to PanelRect(30.0, -300.0, 190.0, 58.0),
            "clear_type" to PanelRect(420.0, -243.0, 360.0, 38.0),
            "song_title" to PanelRect(324.0, -206.0, 476.0, 41.0),
            "song_artist" to PanelRect(384.0, -166.0, 416.0, 41.0),
            "rate_type" to PanelRect(746.0, -13.0, 190.0, 24.0),
            "rate_value" to PanelRect(938.0, -12.0, 72.0, 23.0)
        )

        val standard = SDVXResultLayout(
            listOf("scritical", "critical", "near", "error"),
            listOf(
                "early_error", "early_near", "early_critical", "total_scritical",
                "late_critical", "late_near", "late_error"
            )
        )

        val withoutSCritical = SDVXResultLayout(
            listOf("critical", "near", "error", null),
            listOf(null, "early_error", "early_near", "total_critical", "late_near", "late_error", null)
        )
    }
}
