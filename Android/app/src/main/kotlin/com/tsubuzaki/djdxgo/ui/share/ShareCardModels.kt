package com.tsubuzaki.djdxgo.ui.share

import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.lerp
import com.tsubuzaki.djdxgo.data.RadarData

enum class ShareCardTypeface { SCORE, GRADE, CLEAR_TYPE }

data class ShareCardMetric(val text: String, val brush: Brush, val typeface: ShareCardTypeface)

data class ShareCardEntry(
    val title: String,
    val subtitle: String? = null,
    val lamp: Brush,
    val levelText: String,
    val difficultyText: String,
    val difficultyColor: Color,
    val metrics: List<ShareCardMetric>,
    val titleBrush: Brush = SolidColor(Color.White),
    val titleStrokeColor: Color? = null,
    val playDateEpochSeconds: Long? = null,
    val levelValue: Double = 0.0,
    val scoreValue: Int = 0,
    val accuracyValue: Double = 0.0
)

data class ShareCardRating(val label: String, val value: String)

data class ShareCardProfile(
    val playerName: String? = null,
    val ratings: List<ShareCardRating> = emptyList(),
    val avatar: ImageBitmap? = null,
    val radar: RadarData? = null
) {
    val hasVisuals: Boolean
        get() = avatar != null || radar != null

    val isEmpty: Boolean
        get() = playerName.isNullOrEmpty() && ratings.isEmpty() && !hasVisuals
}

enum class ShareCardGradient {
    ACCENT, MIDNIGHT, SUNSET, OCEAN, AURORA, MONO;

    fun colors(accentColor: Color): List<Color> = when (this) {
        ACCENT -> listOf(accentColor, lerp(accentColor, Color.Black, 0.75f))
        MIDNIGHT -> listOf(Color(0xFF291F5C), Color(0xFF05051A))
        SUNSET -> listOf(Color(0xFFFA7354), Color(0xFF731C6B))
        OCEAN -> listOf(Color(0xFF009ED1), Color(0xFF08245C))
        AURORA -> listOf(Color(0xFF33D999), Color(0xFF3D298C))
        MONO -> listOf(Color(0xFF474747), Color(0xFF0D0D0D))
    }
}

sealed interface ShareCardBackground {
    data class Gradient(val gradient: ShareCardGradient) : ShareCardBackground
    data object Custom : ShareCardBackground
    data object Photo : ShareCardBackground
}
