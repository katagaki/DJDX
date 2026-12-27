package com.tsubuzaki.djdxgo.data.iidx

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.Query
import androidx.room.RawQuery
import androidx.room.Transaction
import androidx.sqlite.db.SupportSQLiteQuery
import java.util.UUID
import kotlinx.coroutines.flow.Flow

@Dao
interface IIDXDao {
    @Insert
    suspend fun insertImportGroup(group: IIDXImportGroup)

    @Insert
    suspend fun insertSongRecords(records: List<IIDXSongRecord>)

    @Transaction
    suspend fun replaceImport(
        version: Int,
        startOfDay: Long,
        startOfNextDay: Long,
        importDate: Long,
        playType: String,
        records: List<IIDXSongRecord>
    ) {
        val existing = importGroup(version, startOfDay, startOfNextDay)
        val groupID = if (existing != null) {
            deleteSongRecords(existing.id, playType)
            existing.id
        } else {
            val group = IIDXImportGroup(
                id = UUID.randomUUID().toString(),
                importDate = importDate,
                iidxVersion = version
            )
            insertImportGroup(group)
            group.id
        }
        insertSongRecords(records.map { it.copy(importGroupID = groupID) })
    }

    @Transaction
    suspend fun replaceTowerEntries(entries: List<IIDXTowerEntry>) {
        deleteAllTowerEntries()
        insertTowerEntries(entries)
    }

    @Transaction
    suspend fun deleteImport(groupID: String, playType: String?) {
        if (playType != null) deleteSongRecords(groupID, playType)
        if (songRecordCount(groupID) == 0) deleteImportGroup(groupID)
    }

    @Query(
        "SELECT DISTINCT IIDXImportGroup.id, importDate, playType FROM IIDXImportGroup " +
            "LEFT JOIN IIDXSongRecord ON importGroupID = IIDXImportGroup.id " +
            "WHERE iidxVersion = :version ORDER BY importDate DESC, playType DESC"
    )
    fun importEntriesFlow(version: Int): Flow<List<IIDXImportEntry>>

    @Query("SELECT * FROM IIDXImportGroup WHERE iidxVersion = :version ORDER BY importDate DESC")
    suspend fun importGroups(version: Int): List<IIDXImportGroup>

    @Query(
        "SELECT * FROM IIDXImportGroup WHERE iidxVersion = :version AND EXISTS (" +
            "SELECT 1 FROM IIDXSongRecord WHERE importGroupID = IIDXImportGroup.id AND playType = :playType" +
            ") ORDER BY importDate DESC"
    )
    suspend fun importGroupsContaining(version: Int, playType: String): List<IIDXImportGroup>

    @Query(
        "SELECT * FROM IIDXImportGroup WHERE iidxVersion = :version AND importDate >= :startOfDay " +
            "AND importDate < :startOfNextDay ORDER BY importDate LIMIT 1"
    )
    suspend fun importGroup(version: Int, startOfDay: Long, startOfNextDay: Long): IIDXImportGroup?

    @Query(
        "SELECT * FROM IIDXImportGroup WHERE iidxVersion = :version AND importDate < :date " +
            "ORDER BY importDate DESC LIMIT 1"
    )
    suspend fun closestImportGroupBefore(version: Int, date: Long): IIDXImportGroup?

    @Query("DELETE FROM IIDXSongRecord WHERE importGroupID = :groupID AND playType = :playType")
    suspend fun deleteSongRecords(groupID: String, playType: String)

    @Query("SELECT COUNT(*) FROM IIDXSongRecord WHERE importGroupID = :groupID")
    suspend fun songRecordCount(groupID: String): Int

    @Query("DELETE FROM IIDXImportGroup WHERE id = :groupID")
    suspend fun deleteImportGroup(groupID: String)

    @Query("SELECT * FROM IIDXSongRecord WHERE importGroupID = :groupID AND playType = :playType ORDER BY title")
    suspend fun songRecords(groupID: String, playType: String): List<IIDXSongRecord>

    @Query("SELECT * FROM IIDXSongRecord WHERE title = :title AND playType = :playType ORDER BY id")
    suspend fun songRecordsForTitle(title: String, playType: String): List<IIDXSongRecord>

    @Query("DELETE FROM IIDXTowerEntry")
    suspend fun deleteAllTowerEntries()

    @Insert
    suspend fun insertTowerEntries(entries: List<IIDXTowerEntry>)

    @Query("SELECT * FROM IIDXTowerEntry ORDER BY playDate DESC")
    suspend fun towerEntries(): List<IIDXTowerEntry>

    @Query("DELETE FROM IIDXSongRecord")
    suspend fun deleteAllScoreData()

    @Query("DELETE FROM IIDXImportGroup")
    suspend fun deleteAllImportGroups()

    @RawQuery
    suspend fun levelAggregates(query: SupportSQLiteQuery): List<IIDXLevelAggregate>
}
