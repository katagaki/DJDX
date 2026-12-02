package com.tsubuzaki.djdxgo.data.lamp

import android.content.Context
import com.tsubuzaki.djdxgo.BuildConfig
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.data.iidx.IIDXVersionInfo
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.text.Normalizer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

data class LampScoreBucket(val start: Int, val count: Int)

data class LampChartSnapshot(
    val players: Int,
    val lamps: List<Int>,
    val scores: List<LampScoreBucket>,
    val maxScore: Int,
    val generatedAt: Long?
) {
    private val total: Double get() = players.coerceAtLeast(1).toDouble()

    fun rateOrBetter(clearType: String): Double? {
        val index = lampOrder.indexOf(clearType).takeIf { it >= 0 } ?: return null
        return lamps.drop(index).sum() / total
    }

    fun share(clearType: String): Double {
        val index = lampOrder.indexOf(clearType).takeIf { it >= 0 } ?: return 0.0
        return lamps[index] / total
    }

    fun quantileScore(quantile: Double): Int {
        var seen = 0
        for (bucket in scores) {
            seen += bucket.count
            if (seen >= players * quantile) return bucket.start
        }
        return scores.lastOrNull()?.start ?: 0
    }

    companion object {
        const val MINIMUM_SAMPLE_SIZE = 10
        val lampOrder = listOf(
            "FAILED", "ASSIST CLEAR", "EASY CLEAR", "CLEAR", "HARD CLEAR", "EX HARD CLEAR", "FULLCOMBO CLEAR"
        )
    }
}

@Serializable
private data class LampSnapshotFile(
    val generatedAt: Long? = null,
    val lampOrder: List<String> = emptyList(),
    val scoreBucketWidth: Int = 0,
    val songs: Map<String, Map<String, Map<String, Chart>>> = emptyMap()
) {
    @Serializable
    data class Chart(val n: Int = 0, val lamps: List<Int> = emptyList(), val scores: List<List<Int>> = emptyList())
}

class LampSnapshotStore(private val context: Context) {
    private val json = Json { ignoreUnknownKeys = true }
    private val mutex = Mutex()
    private val files = HashMap<String, Pair<LampSnapshotFile, Long>>()

    val isAvailable: Boolean get() = BuildConfig.LAMP_SERVER_URL.isNotEmpty()

    val currentSource: String get() = "arcade-${IIDXVersionInfo.NUMBER}"

    suspend fun snapshot(
        title: String,
        level: IIDXLevel,
        playType: IIDXPlayType,
        noteCount: Int?,
        source: String = currentSource
    ): LampChartSnapshot? {
        if (!isAvailable) return null
        val file = file(source) ?: return null
        val chart = file.songs[songKey(title)]?.get(playType.code)?.get(level.csvPrefix) ?: return null
        if (chart.n < LampChartSnapshot.MINIMUM_SAMPLE_SIZE) return null
        val lamps = IntArray(LampChartSnapshot.lampOrder.size)
        file.lampOrder.forEachIndexed { index, name ->
            val target = LampChartSnapshot.lampOrder.indexOf(name)
            if (target >= 0 && index < chart.lamps.size) lamps[target] = chart.lamps[index]
        }
        val scores = chart.scores.mapNotNull { pair ->
            if (pair.size == 2) LampScoreBucket(pair[0], pair[1]) else null
        }
        return LampChartSnapshot(
            players = chart.n,
            lamps = lamps.toList(),
            scores = scores,
            maxScore = noteCount?.let { it * 2 } ?: ((scores.lastOrNull()?.start ?: 0) + file.scoreBucketWidth),
            generatedAt = file.generatedAt
        )
    }

    private suspend fun file(source: String): LampSnapshotFile? = mutex.withLock {
        val now = System.currentTimeMillis()
        files[source]?.let { (file, fetchedAt) -> if (now - fetchedAt < REFRESH_INTERVAL) return file }
        val fetched = withContext(Dispatchers.IO) { fetch(source) } ?: files[source]?.first
        if (fetched != null) files[source] = fetched to now
        fetched
    }

    private fun fetch(source: String): LampSnapshotFile? {
        val directory = File(context.cacheDir, "Lamp").apply { mkdirs() }
        val dataFile = File(directory, "iidx-$source.json")
        val etagFile = File(directory, "iidx-$source.etag")
        var data = runCatching { dataFile.takeIf { it.exists() }?.readText() }.getOrNull()
        runCatching {
            val url = URL(BuildConfig.LAMP_SERVER_URL.trimEnd('/') + "/v1/snapshots/iidx/$source.json")
            val connection = url.openConnection() as HttpURLConnection
            connection.connectTimeout = 15_000
            connection.readTimeout = 15_000
            if (data != null && etagFile.exists()) {
                connection.setRequestProperty("If-None-Match", etagFile.readText())
            }
            try {
                when (connection.responseCode) {
                    200 -> {
                        val body = connection.inputStream.bufferedReader().use { it.readText() }
                        data = body
                        dataFile.writeText(body)
                        connection.getHeaderField("ETag")?.let(etagFile::writeText)
                    }
                    404 -> {
                        data = null
                        dataFile.delete()
                        etagFile.delete()
                    }
                }
            } finally {
                connection.disconnect()
            }
        }
        return data?.let { runCatching { json.decodeFromString<LampSnapshotFile>(it) }.getOrNull() }
    }

    companion object {
        private const val REFRESH_INTERVAL = 300_000L

        fun songKey(title: String): String =
            Normalizer.normalize(title, Normalizer.Form.NFKC).lowercase().filterNot { it.isWhitespace() }
    }
}
