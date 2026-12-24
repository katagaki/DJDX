package com.tsubuzaki.djdxgo.data.sessions

// Normalized to the image with a bottom-left origin, matching the iOS reader.
data class RegionBox(val minX: Double, val minY: Double, val width: Double, val height: Double) {
    val maxX: Double get() = minX + width
    val maxY: Double get() = minY + height
    val midX: Double get() = minX + width / 2
    val midY: Double get() = minY + height / 2

    fun offset(dx: Double, dy: Double) = copy(minX = minX + dx, minY = minY + dy)

    fun inset(dx: Double, dy: Double) = RegionBox(minX + dx, minY + dy, width - 2 * dx, height - 2 * dy)

    fun contains(x: Double, y: Double) = x >= minX && x < maxX && y >= minY && y < maxY

    fun union(other: RegionBox): RegionBox {
        val left = minOf(minX, other.minX)
        val bottom = minOf(minY, other.minY)
        return RegionBox(left, bottom, maxOf(maxX, other.maxX) - left, maxOf(maxY, other.maxY) - bottom)
    }
}

data class DetectedRegion(
    val label: String,
    val text: String,
    val box: RegionBox,
    val confidence: Float,
    val recognitionFailed: Boolean = false
)

internal fun List<DetectedRegion>.region(label: String): DetectedRegion? = firstOrNull { it.label == label }

internal fun List<DetectedRegion>.number(label: String): Int? =
    region(label)?.text?.toIntOrNull()?.takeIf { it in 0..9999 }
