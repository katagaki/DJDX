package com.tsubuzaki.djdxgo.data

import java.text.Normalizer

private val replacements = mapOf(
    "Ø" to "O",
    "ø" to "o",
    "！" to "!",
    "？" to "?",
    "（" to "(",
    "）" to ")",
    "：" to ":",
    "／" to "/",
    "，" to ",",
    "〜" to "~",
    "ー" to "-",
    "　" to "",
    " " to "",
    "・" to "•",
    "‘" to "'",
    "’" to "'",
    "“" to "\"",
    "”" to "\"",
    "¡" to "!",
    "■" to "",
    "□" to "",
    "★" to "",
    "☆" to "",
    "♥" to "",
    "♡" to "",
    "♨" to "",
    "♫" to "",
    "♪" to "",
    "†" to "",
    "‡" to "",
    "§" to "ss",
    "Ʞ" to "K",
    "ꓘ" to "K",
    "И" to "N",
    "и" to "n",
    "Ё" to "E",
    "ё" to "e",
    "Ф" to "O",
    "ф" to "o",
    "Χ" to "X",
    "χ" to "x",
    "Τ" to "T",
    "τ" to "t",
    "Ε" to "E",
    "ε" to "e",
    "Λ" to "L",
    "λ" to "l",
    "Ο" to "O",
    "ο" to "o",
    "Σ" to "S",
    "σ" to "s",
    "ς" to "s"
)

val String.compact: String
    get() {
        var result = Normalizer.normalize(this, Normalizer.Form.NFKC)
        replacements.forEach { (from, to) -> result = result.replace(from, to) }
        result = Normalizer.normalize(result, Normalizer.Form.NFD)
            .replace(Regex("\\p{Mn}+"), "")
        return result.lowercase()
    }

val String.ddrCompact: String
    get() = replace(Regex("【[^】]*】"), "")
        .replace(Regex("\\*\\d+$"), "")
        .compact

fun editDistance(a: String, b: String): Int {
    if (a == b) return 0
    if (a.isEmpty()) return b.length
    if (b.isEmpty()) return a.length
    var previous = IntArray(b.length + 1) { it }
    val current = IntArray(b.length + 1)
    for (i in 1..a.length) {
        current[0] = i
        for (j in 1..b.length) {
            val cost = if (a[i - 1] == b[j - 1]) 0 else 1
            current[j] = minOf(current[j - 1] + 1, previous[j] + 1, previous[j - 1] + cost)
        }
        previous = current.copyOf()
    }
    return previous[b.length]
}

fun editRatio(a: String, b: String): Double {
    val maxLength = maxOf(a.length, b.length)
    if (maxLength == 0) return 0.0
    return editDistance(a, b).toDouble() / maxLength
}

object SongTitleMatcher {

    data class LevelFingerprint(
        val normal: Int,
        val hyper: Int,
        val another: Int,
        val leggendaria: Int
    ) {
        val isValid: Boolean
            get() = normal > 0 || hyper > 0 || another > 0 || leggendaria > 0
    }

    private val charLookalikes = mapOf(
        'ø' to "o",
        'æ' to "ae",
        'œ' to "oe",
        'ß' to "ss",
        '§' to "ss",
        'Ʞ' to "k",
        'ꓘ' to "k",
        'и' to "n",
        'ё' to "e",
        'ф' to "o",
        'я' to "r",
        'д' to "a",
        'χ' to "x",
        'τ' to "t",
        'ε' to "e",
        'λ' to "l",
        'ο' to "o",
        'σ' to "s",
        'ς' to "s",
        'α' to "a",
        'β' to "b",
        'μ' to "u",
        'ω' to "w",
        '×' to "x",
        'ı' to "i",
        'ł' to "l",
        'đ' to "d",
        'ð' to "d",
        'þ' to "th",
        'ç' to "c"
    )

    private val canonicalAliases = mapOf(
        "code0" to "codeo",
        "act0" to "acto",
        "火影" to "焱影",
        "crossroadleftstory" to "crossroad"
    )

    private val combiningMarks = Regex("\\p{Mn}+")

    fun stripWikiFootnote(title: String): String {
        var end = title.length
        while (end > 0 && title[end - 1].isWhitespace()) end--
        var digitStart = end
        while (digitStart > 0 && title[digitStart - 1] in '0'..'9') digitStart--
        if (digitStart < end && digitStart > 0 && title[digitStart - 1] == '*') {
            return title.substring(0, digitStart - 1).trim()
        }
        return title.trim()
    }

    fun key(title: String): String {
        val cleaned = stripWikiFootnote(title)
        val folded = Normalizer.normalize(
            Normalizer.normalize(cleaned, Normalizer.Form.NFKC),
            Normalizer.Form.NFD
        ).replace(combiningMarks, "").lowercase()

        val sb = StringBuilder(folded.length)
        for (ch in folded) {
            val mapped = charLookalikes[ch]
            if (mapped != null) {
                sb.append(mapped)
            } else if (Character.isLetterOrDigit(ch)) {
                sb.append(ch)
            }
        }
        val key = sb.toString()
        return canonicalAliases[key] ?: key
    }
}

class SongTitleIndex {

    private val keys = HashSet<String>()
    private val bucketsByFingerprint = HashMap<SongTitleMatcher.LevelFingerprint, MutableList<String>>()

    fun insert(title: String, fingerprint: SongTitleMatcher.LevelFingerprint? = null) {
        val key = SongTitleMatcher.key(title)
        if (key.isEmpty()) return
        keys.add(key)
        if (fingerprint != null && fingerprint.isValid) {
            bucketsByFingerprint.getOrPut(fingerprint) { mutableListOf() }.add(key)
        }
    }

    fun contains(
        title: String,
        fingerprint: SongTitleMatcher.LevelFingerprint? = null,
        maxEditRatio: Double = 0.25
    ): Boolean {
        val key = SongTitleMatcher.key(title)
        if (key.isEmpty()) return false
        if (key in keys) return true
        if (fingerprint != null && fingerprint.isValid) {
            val candidates = bucketsByFingerprint[fingerprint] ?: return false
            for (candidate in candidates) {
                if (editRatio(key, candidate) <= maxEditRatio) return true
            }
        }
        return false
    }
}
