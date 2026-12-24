package com.tsubuzaki.djdxgo.data.sessions

import kotlin.math.abs
import kotlin.math.hypot

internal class SDVXProjection(private val values: DoubleArray) {
    fun apply(x: Double, y: Double): PanelPoint {
        val scale = values[6] * x + values[7] * y + 1
        return PanelPoint(
            (values[0] * x + values[1] * y + values[2]) / scale,
            (values[3] * x + values[4] * y + values[5]) / scale
        )
    }

    fun bounds(field: PanelRect): PanelRect {
        val corners = listOf(
            apply(field.x, field.y), apply(field.maxX, field.y),
            apply(field.x, field.maxY), apply(field.maxX, field.maxY)
        )
        val left = corners.minOf { it.x }
        val top = corners.minOf { it.y }
        return PanelRect(left, top, corners.maxOf { it.x } - left, corners.maxOf { it.y } - top)
    }
}

internal class SDVXResultAlignment(
    val layout: SDVXResultLayout,
    val projection: SDVXProjection,
    val matchCount: Int,
    val error: Double
)

internal object SDVXResultAligner {
    private class Match(val source: PanelPoint, val target: PanelPoint, val error: Double = 0.0)

    private const val MINIMUM_MATCHES = 8

    fun align(fields: Map<String, PanelPoint>, width: Int, height: Int): SDVXResultAlignment? =
        listOf(SDVXResultLayout.standard, SDVXResultLayout.withoutSCritical)
            .mapNotNull { align(fields, width, height, it) }
            .maxWithOrNull(compareBy({ it.matchCount }, { -it.error }))

    private fun align(
        fields: Map<String, PanelPoint>,
        width: Int,
        height: Int,
        layout: SDVXResultLayout
    ): SDVXResultAlignment? {
        val pairs = layout.fields.mapNotNull { (label, field) -> fields[label]?.let { Match(field.center, it) } }
        if (pairs.size < MINIMUM_MATCHES) return null

        var best: SDVXProjection? = null
        var bestCount = 0
        var bestError = Double.POSITIVE_INFINITY
        for ((index, first) in pairs.withIndex()) {
            for (second in pairs.drop(index + 1)) {
                val projection = similarity(first, second, minOf(width, height)) ?: continue
                val matches = matches(projection, pairs, 40.0)
                val error = matches.sumOf { it.error }
                if (matches.size > bestCount || (matches.size == bestCount && error < bestError)) {
                    best = projection
                    bestCount = matches.size
                    bestError = error
                }
            }
        }
        var projection = best ?: return null
        for (tolerance in listOf(40.0, 24.0, 16.0, 12.0)) {
            val matches = matches(projection, pairs, tolerance)
            if (matches.size < MINIMUM_MATCHES) return null
            projection = homography(matches, maxOf(width, height)) ?: return null
        }
        val final = matches(projection, pairs, 12.0)
        if (final.size < MINIMUM_MATCHES || !spansTable(final)) return null
        return SDVXResultAlignment(layout, projection, final.size, final.sumOf { it.error } / final.size)
    }

    private fun spansTable(matches: List<Match>): Boolean {
        val points = matches.map { it.source }
        return points.maxOf { it.x } - points.minOf { it.x } > 300 && points.maxOf { it.y } - points.minOf { it.y } > 80
    }

    private fun similarity(first: Match, second: Match, shortSide: Int): SDVXProjection? {
        val sourceX = second.source.x - first.source.x
        val sourceY = second.source.y - first.source.y
        val targetX = second.target.x - first.target.x
        val targetY = second.target.y - first.target.y
        val length = sourceX * sourceX + sourceY * sourceY
        if (length <= 22_500) return null
        val cosine = (sourceX * targetX + sourceY * targetY) / length
        val sine = (sourceX * targetY - sourceY * targetX) / length
        if (cosine <= 0 || abs(sine) >= cosine * 0.5) return null
        if (hypot(cosine, sine) * 1080 / shortSide !in 0.2..3.0) return null
        return SDVXProjection(
            doubleArrayOf(
                cosine, -sine, first.target.x - cosine * first.source.x + sine * first.source.y,
                sine, cosine, first.target.y - sine * first.source.x - cosine * first.source.y,
                0.0, 0.0
            )
        )
    }

    private fun matches(projection: SDVXProjection, pairs: List<Match>, tolerance: Double): List<Match> {
        val origin = projection.apply(0.0, 0.0)
        val unit = projection.apply(100.0, 0.0)
        val scale = hypot(unit.x - origin.x, unit.y - origin.y) / 100
        if (scale <= 0 || !scale.isFinite()) return emptyList()
        return pairs.mapNotNull { pair ->
            val expected = projection.apply(pair.source.x, pair.source.y)
            val error = hypot(pair.target.x - expected.x, pair.target.y - expected.y) / scale
            if (error <= tolerance) Match(pair.source, pair.target, error) else null
        }
    }

    private fun homography(matches: List<Match>, longSide: Int): SDVXProjection? {
        val unit = longSide.toDouble()
        val span = 1000.0
        val normal = Array(8) { DoubleArray(9) }
        fun accumulate(row: DoubleArray, value: Double) {
            for (left in 0 until 8) {
                for (right in 0 until 8) normal[left][right] += row[left] * row[right]
                normal[left][8] += row[left] * value
            }
        }
        for (match in matches) {
            val x = match.source.x / span
            val y = match.source.y / span
            val targetX = match.target.x / unit
            val targetY = match.target.y / unit
            accumulate(doubleArrayOf(x, y, 1.0, 0.0, 0.0, 0.0, -x * targetX, -y * targetX), targetX)
            accumulate(doubleArrayOf(0.0, 0.0, 0.0, x, y, 1.0, -x * targetY, -y * targetY), targetY)
        }
        normal[6][6] += 1e-4
        normal[7][7] += 1e-4
        val solution = solve(normal) ?: return null
        return SDVXProjection(
            doubleArrayOf(
                solution[0] * unit / span, solution[1] * unit / span, solution[2] * unit,
                solution[3] * unit / span, solution[4] * unit / span, solution[5] * unit,
                solution[6] / span, solution[7] / span
            )
        )
    }

    private fun solve(matrix: Array<DoubleArray>): DoubleArray? {
        val count = matrix.size
        for (column in 0 until count) {
            val pivot = (column until count).maxBy { abs(matrix[it][column]) }
            if (abs(matrix[pivot][column]) <= 1e-12) return null
            matrix[column] = matrix[pivot].also { matrix[pivot] = matrix[column] }
            for (row in 0 until count) {
                if (row == column) continue
                val factor = matrix[row][column] / matrix[column][column]
                for (index in column..count) matrix[row][index] -= factor * matrix[column][index]
            }
        }
        return DoubleArray(count) { matrix[it][count] / matrix[it][it] }
    }
}
