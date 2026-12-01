package com.tsubuzaki.djdxgo.ui.theme

import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.R

enum class LineWidth { CONDENSED, STANDARD, EXPANDED }

object LineWeight {
    val regular = FontWeight.Normal
    val medium = FontWeight.Medium
    val bold = FontWeight.Bold
    val heavy = FontWeight.Black
}

private fun lineFamily(regular: Int, medium: Int, bold: Int, heavy: Int) = FontFamily(
    Font(regular, LineWeight.regular),
    Font(medium, LineWeight.medium),
    Font(bold, LineWeight.bold),
    Font(heavy, LineWeight.heavy)
)

object PlaylineFont {
    private val families = mapOf(
        LineWidth.CONDENSED to lineFamily(
            R.font.playline_condensed_regular, R.font.playline_condensed_medium,
            R.font.playline_condensed_bold, R.font.playline_condensed_heavy
        ),
        LineWidth.STANDARD to lineFamily(
            R.font.playline_regular, R.font.playline_medium, R.font.playline_bold, R.font.playline_heavy
        ),
        LineWidth.EXPANDED to lineFamily(
            R.font.playline_expanded_regular, R.font.playline_expanded_medium,
            R.font.playline_expanded_bold, R.font.playline_expanded_heavy
        )
    )

    fun family(width: LineWidth = LineWidth.STANDARD): FontFamily = families.getValue(width)
}

object ScorelineFont {
    private val families = mapOf(
        LineWidth.CONDENSED to lineFamily(
            R.font.scoreline_condensed_regular, R.font.scoreline_condensed_medium,
            R.font.scoreline_condensed_bold, R.font.scoreline_condensed_heavy
        ),
        LineWidth.STANDARD to lineFamily(
            R.font.scoreline_regular, R.font.scoreline_medium, R.font.scoreline_bold, R.font.scoreline_heavy
        ),
        LineWidth.EXPANDED to lineFamily(
            R.font.scoreline_expanded_regular, R.font.scoreline_expanded_medium,
            R.font.scoreline_expanded_bold, R.font.scoreline_expanded_heavy
        )
    )

    fun family(width: LineWidth = LineWidth.STANDARD): FontFamily = families.getValue(width)
}

object RadarlineFont {
    private val families = mapOf(
        LineWidth.CONDENSED to lineFamily(
            R.font.radarline_condensed_regular, R.font.radarline_condensed_medium,
            R.font.radarline_condensed_bold, R.font.radarline_condensed_heavy
        ),
        LineWidth.STANDARD to lineFamily(
            R.font.radarline_regular, R.font.radarline_medium, R.font.radarline_bold, R.font.radarline_heavy
        ),
        LineWidth.EXPANDED to lineFamily(
            R.font.radarline_expanded_regular, R.font.radarline_expanded_medium,
            R.font.radarline_expanded_bold, R.font.radarline_expanded_heavy
        )
    )

    fun family(width: LineWidth = LineWidth.STANDARD): FontFamily = families.getValue(width)
}

val hitlineFamily = FontFamily(Font(R.font.hitline_black, FontWeight.Black))

object LineSize {
    val largeTitle = 34.sp
    val title = 28.sp
    val title2 = 22.sp
    val title3 = 20.sp
    val body = 17.sp
    val callout = 16.sp
    val subheadline = 15.sp
    val footnote = 13.sp
    val caption = 12.sp
    val caption2 = 11.sp
}

fun playline(
    size: TextUnit = LineSize.caption,
    weight: FontWeight = LineWeight.heavy,
    width: LineWidth = LineWidth.STANDARD
) = TextStyle(fontFamily = PlaylineFont.family(width), fontWeight = weight, fontSize = size)

fun scoreline(
    size: TextUnit = LineSize.caption,
    weight: FontWeight = LineWeight.heavy,
    width: LineWidth = LineWidth.STANDARD
) = TextStyle(fontFamily = ScorelineFont.family(width), fontWeight = weight, fontSize = size)

fun radarline(
    size: TextUnit = LineSize.caption,
    weight: FontWeight = LineWeight.heavy,
    width: LineWidth = LineWidth.STANDARD
) = TextStyle(fontFamily = RadarlineFont.family(width), fontWeight = weight, fontSize = size)

@Composable
fun Dp.fixedSp(): TextUnit = with(LocalDensity.current) { toSp() }
