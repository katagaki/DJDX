package com.tsubuzaki.djdxgo.data.sessions

import com.tsubuzaki.djdxgo.data.editRatio
import kotlin.math.abs

interface SuggestibleSong {
    val title: String
    val compact: String
}

fun <Song : SuggestibleSong> suggestedSongTitles(
    needle: String,
    candidates: List<Song>,
    isPreferred: (Song) -> Boolean = { true }
): List<String> {
    if (candidates.any { it.compact == needle }) return emptyList()
    return candidates.mapNotNull { song ->
        val candidate = song.compact
        val difference = candidate.length - needle.length
        when {
            candidate.length < 2 -> null
            needle in candidate -> song to difference.toDouble() / candidate.length
            abs(difference).toDouble() / maxOf(candidate.length, needle.length) > MAX_EDIT_RATIO -> null
            else -> editRatio(needle, candidate).takeIf { it <= MAX_EDIT_RATIO }?.let { song to 1.0 + it }
        }
    }.sortedWith(
        compareBy({ it.second }, { !isPreferred(it.first) }, { it.first.title.length }, { it.first.title })
    ).map { it.first.title }.distinct().take(6)
}

private const val MAX_EDIT_RATIO = 0.4
