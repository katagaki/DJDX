package com.tsubuzaki.djdxgo.data.sessions

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import com.google.android.gms.tasks.Task
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.Text
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.suspendCancellableCoroutine

internal class OCRLine(val text: String, val box: RegionBox)

internal data class OCRText(val text: String, val failed: Boolean = false) {
    val hasDigits: Boolean get() = text.any { it in '0'..'9' }

    fun contains(keyword: String): Boolean = text.contains(keyword, ignoreCase = true)
}

internal class SessionTextRecognizer : AutoCloseable {
    private val latin = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
    private val japanese = TextRecognition.getClient(JapaneseTextRecognizerOptions.Builder().build())

    override fun close() {
        latin.close()
        japanese.close()
    }

    suspend fun lines(image: Bitmap, isTitle: Boolean, corrects: Boolean = !isTitle): List<OCRLine>? = try {
        val input = padded(image)
        val result = (if (isTitle) japanese else latin).process(InputImage.fromBitmap(input, 0)).await()
        val width = image.width.toDouble()
        val height = image.height.toDouble()
        result.textBlocks.flatMap { it.lines }.mapNotNull { line ->
            val bounds = line.boundingBox ?: return@mapNotNull null
            OCRLine(
                if (corrects) corrected(line.text) else line.text,
                RegionBox(
                    bounds.left / width, 1 - bounds.bottom / height, bounds.width() / width, bounds.height() / height
                )
            )
        }
    } catch (error: CancellationException) {
        throw error
    } catch (_: Exception) {
        null
    }

    suspend fun text(image: Bitmap, isTitle: Boolean): OCRText {
        val lines = lines(image, isTitle) ?: return OCRText("", failed = true)
        return OCRText(joined(lines))
    }

    fun joined(lines: List<OCRLine>): String = lines.sortedByDescending { it.box.height }
        .map { it.text.trim() }
        .filter { it.isNotEmpty() }
        .joinToString("\n")

    private fun corrected(text: String): String =
        corrections.fold(text.uppercase()) { result, (pattern, replacement) -> pattern.replace(result, replacement) }

    private fun padded(image: Bitmap): Bitmap {
        if (image.width >= MIN_SIZE && image.height >= MIN_SIZE) return image
        val output = Bitmap.createBitmap(
            maxOf(MIN_SIZE, image.width), maxOf(MIN_SIZE, image.height), Bitmap.Config.ARGB_8888
        )
        Canvas(output).apply {
            drawColor(Color.BLACK)
            drawBitmap(image, 0f, 0f, null)
        }
        return output
    }

    private companion object {
        const val MIN_SIZE = 32
        const val LEVELS = "(ANOTHER|HYPER|NORMAL|LEGGENDARIA)"
        val corrections = listOf(
            Regex("CLGAR") to "CLEAR",
            Regex("^[GC]-?CLEAR") to "E-CLEAR",
            Regex("^(HI|CI)-CLEAR") to "H-CLEAR",
            Regex("^[^F]?-?COMBO.*") to "F-COMBO",
            Regex("$LEVELS *[I(] ?[O0]$") to "$1 10",
            Regex("$LEVELS *I2$") to "$1 12",
            Regex("$LEVELS *II$") to "$1 11"
        )
    }
}

private suspend fun Task<Text>.await(): Text = suspendCancellableCoroutine { continuation ->
    addOnSuccessListener { continuation.resume(it) }
    addOnFailureListener { continuation.resumeWithException(it) }
    addOnCanceledListener { continuation.cancel() }
}
