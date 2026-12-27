package com.tsubuzaki.djdxgo.data.iidx

import com.tsubuzaki.djdxgo.data.Csv
import com.tsubuzaki.djdxgo.data.dayBucket
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

class IIDXRepository(private val dao: IIDXDao) {

    private val lastPlayDateFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm")
    private val towerDateFormatter = DateTimeFormatter.ofPattern("yyyy/MM/dd")

    suspend fun importCSV(csv: String, importDate: Long, playType: IIDXPlayType): Int {
        val parsed = Csv.parse(csv)
        if (!parsed.headers.containsAll(REQUIRED_CSV_HEADERS)) return 0
        val records = parsed.rows.mapNotNull { row -> songRecord(row, playType) }
        if (records.isEmpty()) return 0
        val bucket = dayBucket(importDate)
        dao.replaceImport(
            version = IIDXVersionInfo.NUMBER,
            startOfDay = bucket.startOfDay,
            startOfNextDay = bucket.startOfNextDay,
            importDate = importDate,
            playType = playType.value,
            records = records
        )
        return records.size
    }

    suspend fun importTowerCSV(csv: String): Int {
        val parsed = Csv.parse(csv)
        if (!parsed.headers.containsAll(REQUIRED_TOWER_HEADERS)) return 0
        val entries = parsed.rows.mapNotNull { row ->
            val playDate = row["プレー日"]?.let {
                runCatching {
                    LocalDate.parse(it, towerDateFormatter)
                        .atStartOfDay(ZoneId.systemDefault())
                        .toEpochSecond()
                }.getOrNull()
            } ?: return@mapNotNull null
            val keyCount = row["鍵盤"]?.toIntOrNull()?.takeIf { it >= 0 } ?: return@mapNotNull null
            val scratchCount = row["スクラッチ"]?.toIntOrNull()?.takeIf { it >= 0 } ?: return@mapNotNull null
            IIDXTowerEntry(
                playDate = playDate,
                keyCount = keyCount,
                scratchCount = scratchCount
            )
        }
        if (entries.isEmpty()) return 0
        dao.replaceTowerEntries(entries)
        return entries.size
    }

    suspend fun hasScores(date: Long, playType: IIDXPlayType): Boolean {
        val bucket = dayBucket(date)
        val group = dao.importGroup(IIDXVersionInfo.NUMBER, bucket.startOfDay, bucket.startOfNextDay)
            ?: return false
        return dao.songRecords(group.id, playType.value).isNotEmpty()
    }

    private fun songRecord(
        row: Map<String, String>,
        playType: IIDXPlayType
    ): IIDXSongRecord? {
        val title = row["タイトル"]?.takeIf { it.isNotEmpty() } ?: return null
        for (level in REQUIRED_SCORE_LEVELS) {
            val score = row["$level スコア"]?.toIntOrNull()
            val clearType = row["$level クリアタイプ"]
            if (score == null || score < 0 || clearType.isNullOrEmpty()) return null
        }
        val lastPlayDate = row["最終プレー日時"]?.let {
            runCatching {
                LocalDateTime.parse(it, lastPlayDateFormatter)
                    .atZone(ZoneId.systemDefault())
                    .toEpochSecond()
            }.getOrNull()
        } ?: 0

        fun slot(level: IIDXLevel): IIDXLevelScore {
            val prefix = level.csvPrefix
            return IIDXLevelScore(
                level = if ((row["$prefix 難易度"]?.toIntOrNull() ?: 0) != 0) level.code else "",
                difficulty = row["$prefix 難易度"]?.toIntOrNull() ?: 0,
                score = row["$prefix スコア"]?.toIntOrNull() ?: 0,
                perfectGreatCount = row["$prefix PGreat"]?.toIntOrNull() ?: 0,
                greatCount = row["$prefix Great"]?.toIntOrNull() ?: 0,
                missCount = row["$prefix ミスカウント"]?.toIntOrNull() ?: 0,
                clearType = row["$prefix クリアタイプ"] ?: "NO PLAY",
                djLevel = row["$prefix DJ LEVEL"] ?: "---"
            )
        }

        return IIDXSongRecord(
            importGroupID = "",
            version = row["バージョン"] ?: "",
            title = title,
            genre = row["ジャンル"] ?: "",
            artist = row["アーティスト"] ?: "",
            playCount = row["プレー回数"]?.toIntOrNull() ?: 0,
            playType = playType.value,
            lastPlayDate = lastPlayDate,
            beginner = slot(IIDXLevel.BEGINNER),
            normal = slot(IIDXLevel.NORMAL),
            hyper = slot(IIDXLevel.HYPER),
            another = slot(IIDXLevel.ANOTHER),
            leggendaria = slot(IIDXLevel.LEGGENDARIA)
        )
    }

    suspend fun importGroupFor(date: Long): IIDXImportGroup? {
        val bucket = dayBucket(date)
        return dao.importGroup(IIDXVersionInfo.NUMBER, bucket.startOfDay, bucket.startOfNextDay)
            ?: dao.closestImportGroupBefore(IIDXVersionInfo.NUMBER, bucket.startOfNextDay)
    }

    suspend fun importGroups(): List<IIDXImportGroup> = dao.importGroups(IIDXVersionInfo.NUMBER)

    suspend fun songRecords(groupID: String, playType: IIDXPlayType): List<IIDXSongRecord> =
        dao.songRecords(groupID, playType.value)

    suspend fun towerEntries(): List<IIDXTowerEntry> = dao.towerEntries()

    suspend fun songRecords(date: Long, playType: IIDXPlayType): List<IIDXSongRecord> {
        val bucket = dayBucket(date)
        val group = dao.importGroupsContaining(IIDXVersionInfo.NUMBER, playType.value)
            .firstOrNull { it.importDate < bucket.startOfNextDay } ?: return emptyList()
        return dao.songRecords(group.id, playType.value)
    }

    suspend fun deleteImport(groupID: String, playType: IIDXPlayType?) =
        dao.deleteImport(groupID, playType?.value)

    suspend fun deleteAllData() {
        dao.deleteAllScoreData()
        dao.deleteAllImportGroups()
        dao.deleteAllTowerEntries()
    }

    companion object {
        private val REQUIRED_SCORE_LEVELS = listOf("NORMAL", "HYPER", "ANOTHER")
        private val REQUIRED_CSV_HEADERS = setOf(
            "タイトル",
            "NORMAL スコア", "NORMAL クリアタイプ",
            "HYPER スコア", "HYPER クリアタイプ",
            "ANOTHER スコア", "ANOTHER クリアタイプ"
        )
        private val REQUIRED_TOWER_HEADERS = setOf("プレー日", "鍵盤", "スクラッチ")
    }
}
