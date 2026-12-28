package com.tsubuzaki.djdxgo.data

import com.tsubuzaki.djdxgo.data.analytics.IIDXAnalytics
import com.tsubuzaki.djdxgo.data.analytics.IIDXFilterOptions
import com.tsubuzaki.djdxgo.data.analytics.IIDXNewEntryKind
import com.tsubuzaki.djdxgo.data.ddr.DDRDao
import com.tsubuzaki.djdxgo.data.ddr.DDRDao_Impl
import com.tsubuzaki.djdxgo.data.ddr.DDRImportGroup
import com.tsubuzaki.djdxgo.data.ddr.DDRRepository
import com.tsubuzaki.djdxgo.data.ddr.DDRSongRecord
import com.tsubuzaki.djdxgo.data.external.ExternalDataDao
import com.tsubuzaki.djdxgo.data.iidx.IIDXDao
import com.tsubuzaki.djdxgo.data.iidx.IIDXDao_Impl
import com.tsubuzaki.djdxgo.data.iidx.IIDXImportEntry
import com.tsubuzaki.djdxgo.data.iidx.IIDXImportGroup
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.data.iidx.IIDXRepository
import com.tsubuzaki.djdxgo.data.iidx.IIDXSongRecord
import com.tsubuzaki.djdxgo.data.iidx.IIDXTowerEntry
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordDao
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordDao_Impl
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordImportGroup
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordRepository
import com.tsubuzaki.djdxgo.data.polarischord.PolarisChordSongRecord
import com.tsubuzaki.djdxgo.data.sdvx.SDVXDao
import com.tsubuzaki.djdxgo.data.sdvx.SDVXDao_Impl
import com.tsubuzaki.djdxgo.data.sdvx.SDVXImportGroup
import com.tsubuzaki.djdxgo.data.sdvx.SDVXRepository
import com.tsubuzaki.djdxgo.data.sdvx.SDVXSongRecord
import com.tsubuzaki.djdxgo.data.sdvx.SDVXVersion
import java.lang.reflect.Proxy
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SDVXImportTest {

    private class FakeSDVXDao : SDVXDao {
        val groups = mutableListOf<SDVXImportGroup>()
        val records = mutableListOf<SDVXSongRecord>()
        var failInsert = false
        var directDeleteOutsideTransaction = false
        private var inTransaction = false

        override suspend fun replaceImport(
            startOfDay: Long,
            startOfNextDay: Long,
            importDate: Long,
            version: Int,
            records: List<SDVXSongRecord>
        ) {
            val savedGroups = groups.toList()
            val savedRecords = this.records.toList()
            inTransaction = true
            try {
                super.replaceImport(startOfDay, startOfNextDay, importDate, version, records)
            } catch (error: Throwable) {
                groups.clear()
                groups.addAll(savedGroups)
                this.records.clear()
                this.records.addAll(savedRecords)
                throw error
            } finally {
                inTransaction = false
            }
        }

        override suspend fun insertImportGroup(group: SDVXImportGroup) {
            groups.add(group)
        }

        override suspend fun insertSongRecords(records: List<SDVXSongRecord>) {
            if (failInsert) throw IllegalStateException("insert failed")
            this.records.addAll(records)
        }

        override fun importGroupsFlow(): Flow<List<SDVXImportGroup>> = emptyFlow()
        override suspend fun importGroups(): List<SDVXImportGroup> = groups.toList()
        override suspend fun importGroup(startOfDay: Long, startOfNextDay: Long): SDVXImportGroup? =
            groups.firstOrNull { it.importDate in startOfDay until startOfNextDay }
        override suspend fun closestImportGroupBefore(date: Long): SDVXImportGroup? = null
        override suspend fun deleteSongRecords(groupID: String) {
            if (!inTransaction) directDeleteOutsideTransaction = true
            records.removeAll { it.importGroupID == groupID }
        }
        override suspend fun deleteImportGroup(groupID: String) {
            groups.removeAll { it.id == groupID }
        }
        override suspend fun songRecords(groupID: String): List<SDVXSongRecord> =
            records.filter { it.importGroupID == groupID }
        override suspend fun songRecordsForTitle(groupID: String, title: String) = emptyList<SDVXSongRecord>()
        override suspend fun scoreHistory(title: String, difficulty: String) = emptyList<ScoreHistoryPoint>()
        override suspend fun volforceRows() = emptyList<com.tsubuzaki.djdxgo.data.sdvx.SDVXVolforceRow>()
        override suspend fun importedCharts() = emptyList<com.tsubuzaki.djdxgo.data.sdvx.SDVXImportedChart>()
        override suspend fun deleteAllScoreData() { records.clear() }
        override suspend fun deleteAllImportGroups() { groups.clear() }
    }

    private class FakeIIDXDao : IIDXDao {
        val groups = mutableListOf<IIDXImportGroup>()
        val records = mutableListOf<IIDXSongRecord>()
        val tower = mutableListOf<IIDXTowerEntry>()
        var failInsert = false
        var directDeleteOutsideTransaction = false
        private var inTransaction = false

        override suspend fun replaceImport(
            version: Int,
            startOfDay: Long,
            startOfNextDay: Long,
            importDate: Long,
            playType: String,
            records: List<IIDXSongRecord>
        ) {
            val savedGroups = groups.toList()
            val savedRecords = this.records.toList()
            inTransaction = true
            try {
                super.replaceImport(version, startOfDay, startOfNextDay, importDate, playType, records)
            } catch (error: Throwable) {
                groups.clear()
                groups.addAll(savedGroups)
                this.records.clear()
                this.records.addAll(savedRecords)
                throw error
            } finally {
                inTransaction = false
            }
        }

        override suspend fun replaceTowerEntries(entries: List<IIDXTowerEntry>) {
            val saved = tower.toList()
            inTransaction = true
            try {
                super.replaceTowerEntries(entries)
            } catch (error: Throwable) {
                tower.clear()
                tower.addAll(saved)
                throw error
            } finally {
                inTransaction = false
            }
        }

        override suspend fun insertImportGroup(group: IIDXImportGroup) { groups.add(group) }
        override suspend fun insertSongRecords(records: List<IIDXSongRecord>) {
            if (failInsert) throw IllegalStateException("insert failed")
            this.records.addAll(records)
        }
        override fun importEntriesFlow(version: Int) = emptyFlow<List<IIDXImportEntry>>()
        override suspend fun importGroups(version: Int) = groups.filter { it.iidxVersion == version }
        override suspend fun importGroupsContaining(version: Int, playType: String) =
            importGroups(version)
                .filter { group -> records.any { it.importGroupID == group.id && it.playType == playType } }
                .sortedByDescending { it.importDate }
        override suspend fun importGroup(version: Int, startOfDay: Long, startOfNextDay: Long) =
            groups.firstOrNull { it.iidxVersion == version && it.importDate in startOfDay until startOfNextDay }
        override suspend fun closestImportGroupBefore(version: Int, date: Long) = null
        override suspend fun deleteSongRecords(groupID: String, playType: String) {
            if (!inTransaction) directDeleteOutsideTransaction = true
            records.removeAll { it.importGroupID == groupID && it.playType == playType }
        }
        override suspend fun songRecordCount(groupID: String) = records.count { it.importGroupID == groupID }
        override suspend fun deleteImportGroup(groupID: String) { groups.removeAll { it.id == groupID } }
        override suspend fun songRecords(groupID: String, playType: String) =
            records.filter { it.importGroupID == groupID && it.playType == playType }
        override suspend fun songRecordsForTitle(title: String, playType: String) = emptyList<IIDXSongRecord>()
        override suspend fun deleteAllTowerEntries() {
            if (!inTransaction) directDeleteOutsideTransaction = true
            tower.clear()
        }
        override suspend fun insertTowerEntries(entries: List<IIDXTowerEntry>) {
            if (failInsert) throw IllegalStateException("insert failed")
            tower.addAll(entries)
        }
        override suspend fun towerEntries() = tower.toList()
        override suspend fun deleteAllScoreData() { records.clear() }
        override suspend fun deleteAllImportGroups() { groups.clear() }
        override suspend fun levelAggregates(query: androidx.sqlite.db.SupportSQLiteQuery) =
            emptyList<com.tsubuzaki.djdxgo.data.iidx.IIDXLevelAggregate>()
    }

    private class FakeDDRDao : DDRDao {
        val groups = mutableListOf<DDRImportGroup>()
        val records = mutableListOf<DDRSongRecord>()
        var failInsert = false
        var directDeleteOutsideTransaction = false
        private var inTransaction = false

        override suspend fun replaceImport(
            startOfDay: Long,
            startOfNextDay: Long,
            importDate: Long,
            version: Int,
            records: List<DDRSongRecord>
        ) {
            val savedGroups = groups.toList()
            val savedRecords = this.records.toList()
            inTransaction = true
            try {
                super.replaceImport(startOfDay, startOfNextDay, importDate, version, records)
            } catch (error: Throwable) {
                groups.clear()
                groups.addAll(savedGroups)
                this.records.clear()
                this.records.addAll(savedRecords)
                throw error
            } finally {
                inTransaction = false
            }
        }

        override suspend fun insertImportGroup(group: DDRImportGroup) { groups.add(group) }
        override suspend fun insertSongRecords(records: List<DDRSongRecord>) {
            if (failInsert) throw IllegalStateException("insert failed")
            this.records.addAll(records)
        }
        override fun importGroupsFlow() = emptyFlow<List<DDRImportGroup>>()
        override suspend fun importGroups() = groups.toList()
        override suspend fun importGroup(startOfDay: Long, startOfNextDay: Long) =
            groups.firstOrNull { it.importDate in startOfDay until startOfNextDay }
        override suspend fun closestImportGroupBefore(date: Long) = null
        override suspend fun deleteSongRecords(groupID: String) {
            if (!inTransaction) directDeleteOutsideTransaction = true
            records.removeAll { it.importGroupID == groupID }
        }
        override suspend fun deleteImportGroup(groupID: String) { groups.removeAll { it.id == groupID } }
        override suspend fun songRecords(groupID: String, style: String) =
            records.filter { it.importGroupID == groupID && it.style == style }
        override suspend fun songRecordsForIndex(groupID: String, songIndex: String) = emptyList<DDRSongRecord>()
        override suspend fun scoreHistory(songIndex: String, style: String, difficulty: String) = emptyList<ScoreHistoryPoint>()
        override suspend fun flareSkillRows(style: String) = emptyList<com.tsubuzaki.djdxgo.data.ddr.DDRFlareSkillRow>()
        override suspend fun deleteAllScoreData() { records.clear() }
        override suspend fun deleteAllImportGroups() { groups.clear() }
    }

    private class FakePolarisDao : PolarisChordDao {
        val groups = mutableListOf<PolarisChordImportGroup>()
        val records = mutableListOf<PolarisChordSongRecord>()
        var failInsert = false
        var directDeleteOutsideTransaction = false
        private var inTransaction = false

        override suspend fun replaceImport(
            startOfDay: Long,
            startOfNextDay: Long,
            importDate: Long,
            version: Int,
            records: List<PolarisChordSongRecord>
        ) {
            val savedGroups = groups.toList()
            val savedRecords = this.records.toList()
            inTransaction = true
            try {
                super.replaceImport(startOfDay, startOfNextDay, importDate, version, records)
            } catch (error: Throwable) {
                groups.clear()
                groups.addAll(savedGroups)
                this.records.clear()
                this.records.addAll(savedRecords)
                throw error
            } finally {
                inTransaction = false
            }
        }

        override suspend fun insertImportGroup(group: PolarisChordImportGroup) { groups.add(group) }
        override suspend fun insertSongRecords(records: List<PolarisChordSongRecord>) {
            if (failInsert) throw IllegalStateException("insert failed")
            this.records.addAll(records)
        }
        override fun importGroupsFlow() = emptyFlow<List<PolarisChordImportGroup>>()
        override suspend fun importGroups() = groups.toList()
        override suspend fun importGroup(startOfDay: Long, startOfNextDay: Long) =
            groups.firstOrNull { it.importDate in startOfDay until startOfNextDay }
        override suspend fun closestImportGroupBefore(date: Long) = null
        override suspend fun deleteSongRecords(groupID: String) {
            if (!inTransaction) directDeleteOutsideTransaction = true
            records.removeAll { it.importGroupID == groupID }
        }
        override suspend fun deleteImportGroup(groupID: String) { groups.removeAll { it.id == groupID } }
        override suspend fun songRecords(groupID: String) = records.filter { it.importGroupID == groupID }
        override suspend fun songRecordsForTitle(groupID: String, title: String) = emptyList<PolarisChordSongRecord>()
        override suspend fun achievementRateHistory(title: String, difficulty: String) =
            emptyList<com.tsubuzaki.djdxgo.data.polarischord.PolarisChordRatePoint>()
        override suspend fun deleteAllScoreData() { records.clear() }
        override suspend fun deleteAllImportGroups() { groups.clear() }
    }

    private val externalDao = Proxy.newProxyInstance(
        ExternalDataDao::class.java.classLoader,
        arrayOf(ExternalDataDao::class.java)
    ) { _, _, _ -> emptyList<Any>() } as ExternalDataDao

    private val version = SDVXVersion.entries.last()
    private val date = 1_700_000_000L
    private val sdvxHeader = "楽曲名,難易度,楽曲レベル,クリアランク,ハイスコア"
    private val iidxHeader = "タイトル,NORMAL スコア,NORMAL クリアタイプ,HYPER スコア,HYPER クリアタイプ,ANOTHER スコア,ANOTHER クリアタイプ"

    @Test
    fun sdvxImportRejectsMissingColumnsAndMalformedRows() = runBlocking {
        val dao = FakeSDVXDao()
        val repository = SDVXRepository(dao)

        assertFalse(repository.hasScores(date))
        assertEquals(1, repository.importCSV("$sdvxHeader\nSong,EXHAUST,16,COMPLETE,9000000\n", date, version))
        assertTrue(repository.hasScores(date))

        val invalidInputs = listOf(
            "",
            "<html></html>",
            "楽曲名,備考\nSong,Test\n",
            "$sdvxHeader\n",
            "$sdvxHeader\n,EXHAUST,16,COMPLETE,1\n",
            "$sdvxHeader\nSong,EXHAUST,16,COMPLETE,not_a_number\n",
            "$sdvxHeader\nSong,EXHAUST\n"
        )
        for (csv in invalidInputs) {
            assertEquals(0, repository.importCSV(csv, date, version))
            assertEquals(listOf(9_000_000), dao.records.map { it.highScore })
        }
    }

    @Test
    fun iidxAndTowerRejectMissingScoreColumns() = runBlocking {
        val dao = FakeIIDXDao()
        val repository = IIDXRepository(dao)

        assertEquals(
            1,
            repository.importCSV("$iidxHeader\nSong,100,CLEAR,200,HARD CLEAR,300,EX HARD CLEAR\n", date, IIDXPlayType.SINGLE)
        )
        for (csv in listOf(
            "タイトル,備考\nSong,Test\n",
            "$iidxHeader\nSong,bad,CLEAR,200,CLEAR,300,CLEAR\n",
            "$iidxHeader\nSong,100,,200,CLEAR,300,CLEAR\n"
        )) {
            assertEquals(0, repository.importCSV(csv, date, IIDXPlayType.SINGLE))
            assertEquals(listOf(300), dao.records.map { it.another.score })
        }

        assertEquals(1, repository.importTowerCSV("プレー日,鍵盤,スクラッチ\n2026/01/01,500,50\n"))
        assertEquals(0, repository.importTowerCSV("プレー日,メモ\n2026/01/01,Note\n"))
        assertEquals(listOf(500), dao.tower.map { it.keyCount })
    }

    @Test
    fun importingDoubleKeepsSingleScoresAndAnalytics() = runBlocking {
        val dao = FakeIIDXDao()
        val repository = IIDXRepository(dao)
        val day = 24L * 60 * 60
        fun csv(score: Int) = "$iidxHeader,ANOTHER 難易度\nSong,100,CLEAR,200,CLEAR,$score,CLEAR,10\n"

        repository.importCSV(csv(300), date, IIDXPlayType.SINGLE)
        repository.importCSV(csv(400), date + day, IIDXPlayType.SINGLE)
        val filters = IIDXFilterOptions()
        val before = IIDXAnalytics.compute(dao, IIDXPlayType.SINGLE, filters)
        repository.importCSV(csv(900), date + 2 * day, IIDXPlayType.DOUBLE)
        val after = IIDXAnalytics.compute(dao, IIDXPlayType.SINGLE, filters)

        assertTrue(before.newEntries.values.any { it.isNotEmpty() })
        assertEquals(before, after)
        assertEquals(listOf(400), repository.songRecords(date + 2 * day, IIDXPlayType.SINGLE).map { it.another.score })
        assertEquals(listOf(300), repository.songRecords(date, IIDXPlayType.SINGLE).map { it.another.score })
        assertEquals(listOf(900), repository.songRecords(date + 2 * day, IIDXPlayType.DOUBLE).map { it.another.score })
    }

    @Test
    fun reimportingWithoutNewPlaysKeepsNewEntries() = runBlocking {
        val dao = FakeIIDXDao()
        val repository = IIDXRepository(dao)
        val day = 24L * 60 * 60
        fun csv(score: Int) = "$iidxHeader,ANOTHER 難易度\nSong,100,CLEAR,200,CLEAR,$score,CLEAR,10\n"
        suspend fun highScores() = IIDXAnalytics.compute(dao, IIDXPlayType.DOUBLE, IIDXFilterOptions())
            .newEntries(IIDXNewEntryKind.HIGH_SCORES).map { it.previousScore to it.score.score }

        repository.importCSV(csv(300), date, IIDXPlayType.DOUBLE)
        repository.importCSV(csv(300), date + day, IIDXPlayType.DOUBLE)
        assertTrue(highScores().isEmpty())
        repository.importCSV(csv(400), date + 2 * day, IIDXPlayType.DOUBLE)
        repository.importCSV(csv(400), date + 3 * day, IIDXPlayType.DOUBLE)
        repository.importCSV(csv(400), date + 4 * day, IIDXPlayType.DOUBLE)
        assertEquals(listOf(300 to 400), highScores())
    }

    @Test
    fun alternatingPlayTypesCompareWithinTheSamePlayType() = runBlocking {
        val dao = FakeIIDXDao()
        val repository = IIDXRepository(dao)
        val day = 24L * 60 * 60
        fun csv(score: Int) = "$iidxHeader,ANOTHER 難易度\nSong,100,CLEAR,200,CLEAR,$score,CLEAR,10\n"
        suspend fun highScores(playType: IIDXPlayType) = IIDXAnalytics.compute(dao, playType, IIDXFilterOptions())
            .newEntries(IIDXNewEntryKind.HIGH_SCORES).map { it.previousScore to it.score.score }

        repository.importCSV(csv(300), date, IIDXPlayType.SINGLE)
        repository.importCSV(csv(900), date + day, IIDXPlayType.DOUBLE)
        repository.importCSV(csv(400), date + 2 * day, IIDXPlayType.SINGLE)
        assertEquals(listOf(300 to 400), highScores(IIDXPlayType.SINGLE))
        assertTrue(highScores(IIDXPlayType.DOUBLE).isEmpty())

        repository.importCSV(csv(950), date + 3 * day, IIDXPlayType.DOUBLE)
        repository.importCSV(csv(400), date + 4 * day, IIDXPlayType.SINGLE)
        assertEquals(listOf(300 to 400), highScores(IIDXPlayType.SINGLE))
        assertEquals(listOf(900 to 950), highScores(IIDXPlayType.DOUBLE))
    }

    @Test
    fun deletingOneIIDXPlayTypeKeepsTheOther() = runBlocking {
        val dao = FakeIIDXDao()
        val repository = IIDXRepository(dao)
        fun csv(score: Int) = "$iidxHeader\nSong,100,CLEAR,200,CLEAR,$score,CLEAR\n"

        repository.importCSV(csv(300), date, IIDXPlayType.SINGLE)
        repository.importCSV(csv(900), date, IIDXPlayType.DOUBLE)
        val groupID = dao.groups.single().id

        repository.deleteImport(groupID, IIDXPlayType.DOUBLE)
        assertEquals(listOf(300), dao.records.map { it.another.score })
        assertEquals(listOf(groupID), dao.groups.map { it.id })

        repository.deleteImport(groupID, IIDXPlayType.SINGLE)
        assertTrue(dao.records.isEmpty())
        assertTrue(dao.groups.isEmpty())
    }

    @Test
    fun ddrAndPolarisRejectIncompleteJsonPayloads() = runBlocking {
        val ddrDao = FakeDDRDao()
        val ddrRepo = DDRRepository(ddrDao, externalDao)
        assertEquals(
            1,
            ddrRepo.importJSON(
                """[{"songIndex":"1","title":"Song","style":"SINGLE","difficulty":"EXPERT","score":"950000"}]""",
                date
            )
        )
        assertEquals(0, ddrRepo.importJSON("""[{"songIndex":"1","title":"Song"}]""", date))
        assertEquals(listOf(950_000), ddrDao.records.map { it.score })

        val polarisDao = FakePolarisDao()
        val polarisRepo = PolarisChordRepository(polarisDao)
        assertEquals(
            1,
            polarisRepo.importJSON(
                """[{"title":"Song","difficulty":2,"rate":9850,"score":985000,"clearStatus":2}]""",
                date
            )
        )
        assertEquals(0, polarisRepo.importJSON("""[{"title":"Song"}]""", date))
        assertEquals(listOf(985_000), polarisDao.records.map { it.score })
    }

    @Test
    fun allFourGameImportsRunInRoomTransactionsAndPreserveExistingDataOnInsertFailure() = runBlocking {
        val daoImplMethods = listOf(
            SDVXDao_Impl::class.java to "replaceImport",
            IIDXDao_Impl::class.java to "replaceImport",
            IIDXDao_Impl::class.java to "replaceTowerEntries",
            DDRDao_Impl::class.java to "replaceImport",
            PolarisChordDao_Impl::class.java to "replaceImport"
        )
        for ((daoImplClass, methodName) in daoImplMethods) {
            val method = daoImplClass.declaredMethods.firstOrNull { it.name == methodName }
            assertNotNull("$daoImplClass must generate a @Transaction override for $methodName", method)
        }

        val sdvxDao = FakeSDVXDao()
        val sdvxRepo = SDVXRepository(sdvxDao)
        sdvxRepo.importCSV("$sdvxHeader\nSong,EXHAUST,16,COMPLETE,9000000\n", date, version)
        sdvxDao.failInsert = true
        runCatching { sdvxRepo.importCSV("$sdvxHeader\nSong,EXHAUST,16,COMPLETE,9500000\n", date, version) }
        assertFalse(sdvxDao.directDeleteOutsideTransaction)
        assertEquals(listOf(9_000_000), sdvxDao.records.map { it.highScore })

        val iidxDao = FakeIIDXDao()
        val iidxRepo = IIDXRepository(iidxDao)
        iidxRepo.importCSV("$iidxHeader\nSong,100,CLEAR,200,CLEAR,300,CLEAR\n", date, IIDXPlayType.SINGLE)
        iidxRepo.importTowerCSV("プレー日,鍵盤,スクラッチ\n2026/01/01,500,50\n")
        iidxDao.failInsert = true
        runCatching { iidxRepo.importCSV("$iidxHeader\nSong,999,CLEAR,999,CLEAR,999,CLEAR\n", date, IIDXPlayType.SINGLE) }
        runCatching { iidxRepo.importTowerCSV("プレー日,鍵盤,スクラッチ\n2026/01/02,1000,100\n") }
        assertFalse(iidxDao.directDeleteOutsideTransaction)
        assertEquals(listOf(300), iidxDao.records.map { it.another.score })
        assertEquals(listOf(500), iidxDao.tower.map { it.keyCount })

        val ddrDao = FakeDDRDao()
        val ddrRepo = DDRRepository(ddrDao, externalDao)
        ddrRepo.importJSON("""[{"songIndex":"1","title":"Song","style":"SINGLE","difficulty":"EXPERT","score":"950000"}]""", date)
        ddrDao.failInsert = true
        runCatching { ddrRepo.importJSON("""[{"songIndex":"1","title":"Song","style":"SINGLE","difficulty":"EXPERT","score":"990000"}]""", date) }
        assertFalse(ddrDao.directDeleteOutsideTransaction)
        assertEquals(listOf(950_000), ddrDao.records.map { it.score })

        val polarisDao = FakePolarisDao()
        val polarisRepo = PolarisChordRepository(polarisDao)
        polarisRepo.importJSON("""[{"title":"Song","difficulty":2,"rate":9850,"score":985000,"clearStatus":2}]""", date)
        polarisDao.failInsert = true
        runCatching { polarisRepo.importJSON("""[{"title":"Song","difficulty":2,"rate":9950,"score":995000,"clearStatus":3}]""", date) }
        assertFalse(polarisDao.directDeleteOutsideTransaction)
        assertEquals(listOf(985_000), polarisDao.records.map { it.score })
    }
}
