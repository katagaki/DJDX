package com.tsubuzaki.djdxgo.data.polarischord

import com.tsubuzaki.djdxgo.data.dayBucket
import java.util.Locale
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonPrimitive

@Serializable
data class PolarisChordScrapedRow(
    val musicID: String = "",
    val title: String = "",
    val category: String = "",
    val difficulty: JsonPrimitive? = null,
    val level: String = "",
    val rate: JsonPrimitive? = null,
    val score: JsonPrimitive? = null,
    val clearStatus: JsonPrimitive? = null
)

class PolarisChordRepository(private val dao: PolarisChordDao) {

    private val json = Json { ignoreUnknownKeys = true }

    suspend fun importJSON(payload: String, importDate: Long): Int {
        val rows = runCatching {
            json.decodeFromString<List<PolarisChordScrapedRow>>(payload)
        }.getOrElse { return 0 }
        val records = rows.mapNotNull { row ->
            if (row.title.isEmpty()) return@mapNotNull null
            val difficultyCode = row.difficulty ?: return@mapNotNull null
            val difficulty = PolarisChordDifficulty.fromTypeCode(difficultyCode.intOrZero()) ?: return@mapNotNull null
            if (row.rate == null || row.score == null || row.clearStatus == null) return@mapNotNull null
            val rate = row.rate.intOrZero()
            PolarisChordSongRecord(
                importGroupID = "",
                title = row.title,
                musicID = row.musicID,
                category = row.category,
                difficulty = difficulty.value,
                level = row.level,
                achievementRate = if (rate > 0) {
                    String.format(Locale.US, "%.2f", rate / 100.0)
                } else {
                    ""
                },
                score = row.score.intOrZero(),
                clearType = PolarisChordClearType.fromStatusCode(row.clearStatus.intOrZero()).value,
                grade = PolarisChordGrade.forAchievementRate(rate).value
            )
        }
        if (records.isEmpty()) return 0
        val bucket = dayBucket(importDate)
        dao.replaceImport(
            startOfDay = bucket.startOfDay,
            startOfNextDay = bucket.startOfNextDay,
            importDate = importDate,
            version = PolarisChordVersionInfo.NUMBER,
            records = records
        )
        return records.size
    }

    private fun JsonPrimitive?.intOrZero(): Int {
        val content = this?.content ?: return 0
        return content.toIntOrNull()
            ?: content.toDoubleOrNull()?.toInt()
            ?: content.filter { it.isDigit() }.toIntOrNull()
            ?: 0
    }

    suspend fun importGroupFor(date: Long): PolarisChordImportGroup? {
        val bucket = dayBucket(date)
        return dao.importGroup(bucket.startOfDay, bucket.startOfNextDay)
            ?: dao.closestImportGroupBefore(bucket.startOfNextDay)
    }

    suspend fun importGroups(): List<PolarisChordImportGroup> = dao.importGroups()

    suspend fun songRecords(groupID: String): List<PolarisChordSongRecord> = dao.songRecords(groupID)

    suspend fun songRecords(date: Long): List<PolarisChordSongRecord> {
        val group = importGroupFor(date) ?: return emptyList()
        return dao.songRecords(group.id)
    }

    suspend fun deleteImportGroup(groupID: String) {
        dao.deleteSongRecords(groupID)
        dao.deleteImportGroup(groupID)
    }

    suspend fun deleteAllData() {
        dao.deleteAllScoreData()
        dao.deleteAllImportGroups()
    }
}
