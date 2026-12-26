package com.tsubuzaki.djdxgo.data.ddr

import com.tsubuzaki.djdxgo.data.SongTitleMatcher
import com.tsubuzaki.djdxgo.data.TrendPoint
import com.tsubuzaki.djdxgo.data.dayBucket
import com.tsubuzaki.djdxgo.data.ddrCompact
import com.tsubuzaki.djdxgo.data.external.DDRSongMeta
import com.tsubuzaki.djdxgo.data.external.ExternalDataDao
import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

@Serializable
data class DDRScrapedRow(
    val songIndex: String = "",
    val title: String = "",
    val jacket: String = "",
    val style: String = "",
    val difficulty: String = "",
    val score: String = "",
    val rank: String = "",
    val clearKind: String = "",
    val flareSkill: String = "",
    val flareRank: String = ""
)

class DDRRepository(
    private val dao: DDRDao,
    private val externalDao: ExternalDataDao
) {

    private val json = Json { ignoreUnknownKeys = true }

    suspend fun importJSON(payload: String, importDate: Long): Int {
        val rows = runCatching {
            json.decodeFromString<List<DDRScrapedRow>>(payload)
        }.getOrElse { return 0 }
        val records = rows.mapNotNull { row ->
            if (row.songIndex.isEmpty() || row.title.isEmpty()) return@mapNotNull null
            DDRSongRecord(
                importGroupID = "",
                songIndex = row.songIndex,
                title = row.title,
                style = DDRPlayStyle.fromValue(row.style).value,
                difficulty = DDRDifficulty.fromValue(row.difficulty)?.value ?: "",
                score = row.score.filter { it.isDigit() }.toIntOrNull() ?: 0,
                rank = strippedStem(row.rank, "rank_s_"),
                clearKind = strippedStem(row.clearKind, "cl_"),
                flareSkill = row.flareSkill.filter { it.isDigit() }.toIntOrNull() ?: 0,
                flareRank = strippedStem(row.flareRank, "flare_"),
                jacketPath = row.jacket
            )
        }
        if (records.isEmpty()) return 0
        val groupID = prepareImportGroup(importDate)
        dao.insertSongRecords(records.map { it.copy(importGroupID = groupID) })
        return records.size
    }

    private fun strippedStem(value: String, prefix: String): String {
        val stem = value.removePrefix(prefix)
        return if (stem == "none" || stem == "nodisp") "" else stem
    }

    private suspend fun prepareImportGroup(importDate: Long): String {
        val bucket = dayBucket(importDate)
        val existing = dao.importGroup(bucket.startOfDay, bucket.startOfNextDay)
        if (existing != null) {
            dao.deleteSongRecords(existing.id)
            return existing.id
        }
        val group = DDRImportGroup(
            id = UUID.randomUUID().toString(),
            importDate = importDate,
            version = DDRVersionInfo.NUMBER
        )
        dao.insertImportGroup(group)
        return group.id
    }

    suspend fun importGroupFor(date: Long): DDRImportGroup? {
        val bucket = dayBucket(date)
        return dao.importGroup(bucket.startOfDay, bucket.startOfNextDay)
            ?: dao.closestImportGroupBefore(bucket.startOfNextDay)
    }

    suspend fun importGroups(): List<DDRImportGroup> = dao.importGroups()

    suspend fun songRecords(groupID: String, style: DDRPlayStyle): List<DDRSongRecord> =
        applyMetadata(dao.songRecords(groupID, style.value))

    suspend fun songVersions(): Map<String, Int> =
        externalDao.allDDRSongMetas().associate { it.titleCompact to it.version }

    suspend fun songRecords(
        date: Long,
        style: DDRPlayStyle,
        includeUnplayedCatalog: Boolean = false
    ): List<DDRSongRecord> {
        val group = importGroupFor(date) ?: return emptyList()
        val played = applyMetadata(dao.songRecords(group.id, style.value))
        if (!includeUnplayedCatalog) return played
        return played + unplayedCatalogRecords(style, played)
    }

    private suspend fun unplayedCatalogRecords(
        style: DDRPlayStyle,
        playedRecords: List<DDRSongRecord>
    ): List<DDRSongRecord> {
        val metas = externalDao.allDDRSongMetas()
        if (metas.isEmpty()) return emptyList()
        val existingKeys = HashSet<Pair<String, String>>(playedRecords.size)
        for (record in playedRecords) {
            val key = SongTitleMatcher.key(record.title)
            if (key.isNotEmpty()) {
                existingKeys.add(key to record.difficulty)
            }
        }
        val difficulties = if (style == DDRPlayStyle.SINGLE) {
            listOf(
                DDRDifficulty.BEGINNER, DDRDifficulty.BASIC, DDRDifficulty.DIFFICULT,
                DDRDifficulty.EXPERT, DDRDifficulty.CHALLENGE
            )
        } else {
            listOf(
                DDRDifficulty.BASIC, DDRDifficulty.DIFFICULT,
                DDRDifficulty.EXPERT, DDRDifficulty.CHALLENGE
            )
        }
        val unplayed = mutableListOf<DDRSongRecord>()
        for (meta in metas) {
            val titleKey = SongTitleMatcher.key(meta.title)
            if (titleKey.isEmpty()) continue
            for (difficulty in difficulties) {
                val level = meta.level(style, difficulty)
                if (level <= 0) continue
                val chartKey = titleKey to difficulty.value
                if (!existingKeys.add(chartKey)) continue
                unplayed.add(
                    DDRSongRecord(
                        importGroupID = "",
                        songIndex = "",
                        title = meta.title,
                        style = style.value,
                        difficulty = difficulty.value,
                        level = level
                    )
                )
            }
        }
        return unplayed
    }

    suspend fun songRecordsForGroup(groupID: String, style: DDRPlayStyle): List<DDRSongRecord> =
        applyMetadata(dao.songRecords(groupID, style.value))

    suspend fun songRecordsForSong(date: Long, songIndex: String, style: DDRPlayStyle): List<DDRSongRecord> {
        val group = importGroupFor(date) ?: return emptyList()
        val order = DDRDifficulty.entries
        val played = applyMetadata(
            dao.songRecordsForIndex(group.id, songIndex).filter { it.style == style.value }
        )
        // Songs without scores have no index and are opened by title instead.
        val records = played.ifEmpty {
            val titleKey = SongTitleMatcher.key(songIndex)
            songRecords(date, style, includeUnplayedCatalog = true)
                .filter { SongTitleMatcher.key(it.title) == titleKey }
        }
        return records.sortedBy { DDRDifficulty.fromValue(it.difficulty)?.let(order::indexOf) ?: Int.MAX_VALUE }
    }

    private suspend fun applyMetadata(records: List<DDRSongRecord>): List<DDRSongRecord> {
        if (records.isEmpty()) return records
        val metas = externalDao.allDDRSongMetas()
        if (metas.isEmpty()) return records
        val metaByCompact = metas.associateBy { it.titleCompact }
        val metaByMatchKey = metas.associateBy { SongTitleMatcher.key(it.title) }
        return records.map { record ->
            val meta = metaByCompact[record.title.ddrCompact]
                ?: metaByMatchKey[SongTitleMatcher.key(record.title)]
                ?: return@map record
            val level = meta.level(
                DDRPlayStyle.fromValue(record.style),
                DDRDifficulty.fromValue(record.difficulty)
            )
            if (level > 0) record.copy(level = level) else record
        }
    }

    suspend fun flareSkillHistory(style: DDRPlayStyle): List<TrendPoint> {
        val rows = dao.flareSkillRows(style.value)
        if (rows.isEmpty()) return emptyList()
        val versionByTitle = externalDao.allDDRSongMetas().associate { it.titleCompact to it.version }
        return rows.groupBy { it.date }.toSortedMap().map { (date, groupRows) ->
            TrendPoint(
                date = date,
                value = DDRFlareSkill.totalForRows(groupRows) {
                    versionByTitle[it.title.ddrCompact] ?: 0
                }.toDouble()
            )
        }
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

private fun DDRSongMeta.level(style: DDRPlayStyle, difficulty: DDRDifficulty?): Int =
    when (style) {
        DDRPlayStyle.SINGLE -> when (difficulty) {
            DDRDifficulty.BEGINNER -> spBeginner
            DDRDifficulty.BASIC -> spBasic
            DDRDifficulty.DIFFICULT -> spDifficult
            DDRDifficulty.EXPERT -> spExpert
            DDRDifficulty.CHALLENGE -> spChallenge
            null -> 0
        }
        DDRPlayStyle.DOUBLE -> when (difficulty) {
            DDRDifficulty.BASIC -> dpBasic
            DDRDifficulty.DIFFICULT -> dpDifficult
            DDRDifficulty.EXPERT -> dpExpert
            DDRDifficulty.CHALLENGE -> dpChallenge
            else -> 0
        }
    }
