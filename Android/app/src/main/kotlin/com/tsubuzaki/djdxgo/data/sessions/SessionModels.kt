package com.tsubuzaki.djdxgo.data.sessions

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.graphics.Bitmap
import java.nio.ByteBuffer
import java.nio.ByteOrder

internal class ModelBox(val classIndex: Int, val confidence: Float, val box: RegionBox)

internal class SessionModel(context: Context, name: String, threads: Int) : AutoCloseable {
    private val environment = OrtEnvironment.getEnvironment()
    private val session: OrtSession = OrtSession.SessionOptions().use { options ->
        options.setIntraOpNumThreads(threads)
        options.addConfigEntry("mlas.disable_kleidiai", "1")
        environment.createSession(context.assets.open("sessions/$name.onnx").use { it.readBytes() }, options)
    }

    fun run(image: Bitmap, isGrayscale: Boolean = false): FloatArray = run(
        pixels(image, isGrayscale), 1, if (isGrayscale) 1 else 3, image.height.toLong(), image.width.toLong()
    )

    fun run(values: FloatArray, vararg shape: Long): FloatArray {
        val buffer = ByteBuffer.allocateDirect(values.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
        buffer.put(values).rewind()
        return OnnxTensor.createTensor(environment, buffer, shape).use { input ->
            session.run(mapOf("images" to input)).use { result ->
                val output = (result[0] as OnnxTensor).floatBuffer
                FloatArray(output.remaining()).also(output::get)
            }
        }
    }

    override fun close() = session.close()

    private fun pixels(image: Bitmap, isGrayscale: Boolean): FloatArray {
        val count = image.width * image.height
        val source = IntArray(count)
        image.getPixels(source, 0, image.width, 0, 0, image.width, image.height)
        val values = FloatArray(if (isGrayscale) count else count * 3)
        for (index in 0 until count) {
            val pixel = source[index]
            val red = (pixel shr 16 and 0xFF) / 255f
            val green = (pixel shr 8 and 0xFF) / 255f
            val blue = (pixel and 0xFF) / 255f
            if (isGrayscale) {
                values[index] = 0.299f * red + 0.587f * green + 0.114f * blue
            } else {
                values[index] = red
                values[index + count] = green
                values[index + count * 2] = blue
            }
        }
        return values
    }
}

internal class BoxDetector(context: Context, name: String, private val size: Int, threads: Int) : AutoCloseable {
    private val model = SessionModel(context, name, threads)

    fun detect(image: Bitmap, fills: Boolean): List<ModelBox> {
        if (fills) return boxes(SessionBitmaps.resized(image, size, size), 0, 0, size, size)
        val fitted = SessionBitmaps.letterboxed(image, size)
        return boxes(fitted.bitmap, fitted.left, fitted.top, fitted.width, fitted.height)
    }

    override fun close() = model.close()

    private fun boxes(input: Bitmap, left: Int, top: Int, width: Int, height: Int): List<ModelBox> {
        val output = model.run(input)
        val anchors = anchorCount(size)
        val classes = output.size / anchors - 4
        val found = mutableListOf<ModelBox>()
        for (anchor in 0 until anchors) {
            var best = 0
            var confidence = 0f
            for (index in 0 until classes) {
                val value = output[(4 + index) * anchors + anchor]
                if (value > confidence) {
                    confidence = value
                    best = index
                }
            }
            if (confidence < CONFIDENCE) continue
            val boxWidth = output[2 * anchors + anchor].toDouble() / width
            val boxHeight = output[3 * anchors + anchor].toDouble() / height
            val centerX = (output[anchor].toDouble() - left) / width
            val centerY = 1 - (output[anchors + anchor].toDouble() - top) / height
            found += ModelBox(
                best, confidence,
                RegionBox(centerX - boxWidth / 2, centerY - boxHeight / 2, boxWidth, boxHeight)
            )
        }
        val kept = mutableListOf<ModelBox>()
        for (candidate in found.sortedByDescending { it.confidence }) {
            if (kept.none { it.classIndex == candidate.classIndex && overlap(it.box, candidate.box) > MAX_OVERLAP }) {
                kept += candidate
            }
        }
        return kept
    }

    private fun overlap(lhs: RegionBox, rhs: RegionBox): Double {
        val width = minOf(lhs.maxX, rhs.maxX) - maxOf(lhs.minX, rhs.minX)
        val height = minOf(lhs.maxY, rhs.maxY) - maxOf(lhs.minY, rhs.minY)
        if (width <= 0 || height <= 0) return 0.0
        val shared = width * height
        return shared / (lhs.width * lhs.height + rhs.width * rhs.height - shared)
    }

    private companion object {
        const val CONFIDENCE = 0.25f
        const val MAX_OVERLAP = 0.45

        fun anchorCount(size: Int): Int = listOf(8, 16, 32).sumOf { (size / it) * (size / it) }
    }
}
