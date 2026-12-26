package com.tsubuzaki.djdxgo.data.sdvx

import com.tsubuzaki.djdxgo.data.Csv
import com.tsubuzaki.djdxgo.data.dayBucket

class SDVXRepository(private val dao: SDVXDao) {

    suspend fun importCSV(csv: String, importDate: Long, version: SDVXVersion): Int {
        val parsed = Csv.parse(csv)
        if (!parsed.headers.containsAll(REQUIRED_CSV_HEADERS)) return 0
        val records = parsed.rows.mapNotNull { row ->
            val title = row["楽曲名"]?.takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            val difficulty = row["難易度"]?.takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            val level = row["楽曲レベル"]?.takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            val clearRank = row["クリアランク"]?.takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            val highScore = row["ハイスコア"]?.toIntOrNull()?.takeIf { it >= 0 } ?: return@mapNotNull null
            SDVXSongRecord(
                importGroupID = "",
                title = title,
                difficulty = difficulty,
                level = level,
                clearType = SDVXClearType.normalized(clearRank),
                grade = row["スコアグレード"] ?: "---",
                highScore = highScore,
                exScore = row["EXスコア"]?.toIntOrNull() ?: 0,
                playCount = row["プレー回数"]?.toIntOrNull() ?: 0,
                clearCount = row["クリア回数"]?.toIntOrNull() ?: 0,
                ultimateChainCount = row["ULTIMATE CHAIN"]?.toIntOrNull() ?: 0,
                perfectCount = row["PERFECT"]?.toIntOrNull() ?: 0
            )
        }
        if (records.isEmpty()) return 0
        val bucket = dayBucket(importDate)
        dao.replaceImport(
            startOfDay = bucket.startOfDay,
            startOfNextDay = bucket.startOfNextDay,
            importDate = importDate,
            version = version.number,
            records = records
        )
        return records.size
    }

    companion object {
        private val REQUIRED_CSV_HEADERS = setOf("楽曲名", "難易度", "楽曲レベル", "クリアランク", "ハイスコア")
    }

    suspend fun hasScores(date: Long): Boolean {
        val bucket = dayBucket(date)
        val group = dao.importGroup(bucket.startOfDay, bucket.startOfNextDay) ?: return false
        return dao.songRecords(group.id).isNotEmpty()
    }

    suspend fun importGroupFor(date: Long): SDVXImportGroup? {
        val bucket = dayBucket(date)
        return dao.importGroup(bucket.startOfDay, bucket.startOfNextDay)
            ?: dao.closestImportGroupBefore(bucket.startOfNextDay)
    }

    suspend fun importGroups(): List<SDVXImportGroup> = dao.importGroups()

    suspend fun songRecords(groupID: String): List<SDVXSongRecord> = dao.songRecords(groupID)

    suspend fun songRecords(date: Long): List<SDVXSongRecord> {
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
