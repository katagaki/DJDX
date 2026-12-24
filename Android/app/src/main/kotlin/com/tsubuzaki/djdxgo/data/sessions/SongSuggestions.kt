package com.tsubuzaki.djdxgo.data.sessions

import com.tsubuzaki.djdxgo.data.editRatio
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import kotlin.math.abs

fun suggestedSongTitles(needle: String, playType: IIDXPlayType, candidates: List<IIDXSongCandidate>): List<String> {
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
        compareBy({ it.second }, { it.first.playType != playType }, { it.first.title.length }, { it.first.title })
    ).map { it.first.title }.distinct().take(6)
}

private const val MAX_EDIT_RATIO = 0.4
