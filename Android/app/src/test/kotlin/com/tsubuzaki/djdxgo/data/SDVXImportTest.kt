package com.tsubuzaki.djdxgo.data

import com.tsubuzaki.djdxgo.data.sdvx.SDVXDao
import com.tsubuzaki.djdxgo.data.sdvx.SDVXImportGroup
import com.tsubuzaki.djdxgo.data.sdvx.SDVXRepository
import com.tsubuzaki.djdxgo.data.sdvx.SDVXSongRecord
import com.tsubuzaki.djdxgo.data.sdvx.SDVXVersion
import java.lang.reflect.Proxy
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SDVXImportTest {

    private val groups = mutableListOf<SDVXImportGroup>()
    private val records = mutableListOf<SDVXSongRecord>()

    private val dao = Proxy.newProxyInstance(
        SDVXDao::class.java.classLoader,
        arrayOf(SDVXDao::class.java)
    ) { _, method, args ->
        when (method.name) {
            "importGroup" -> groups.firstOrNull { it.importDate in (args[0] as Long) until (args[1] as Long) }
            "songRecords" -> records.filter { it.importGroupID == args[0] }
            "insertImportGroup" -> groups.add(args[0] as SDVXImportGroup).let { }
            "insertSongRecords" -> records.addAll((args[0] as List<*>).map { it as SDVXSongRecord }).let { }
            "deleteSongRecords" -> records.removeAll { it.importGroupID == args[0] }.let { }
            else -> error("Unexpected call to ${method.name}")
        }
    } as SDVXDao

    private val repository = SDVXRepository(dao)
    private val version = SDVXVersion.entries.last()
    private val date = 1_700_000_000L
    private val header = "楽曲名,難易度,楽曲レベル,ハイスコア"

    @Test
    fun importWithoutUsableRowsKeepsExistingScores() = runBlocking {
        assertFalse(repository.hasScores(date))
        assertEquals(1, repository.importCSV("$header\nSong,EXHAUST,16,9000000\n", date, version))
        assertTrue(repository.hasScores(date))

        for (csv in listOf("", "<html></html>", "$header\n", "$header\n,EXHAUST,16,1\n")) {
            assertEquals(0, repository.importCSV(csv, date, version))
            assertEquals(listOf(9_000_000), records.map { it.highScore })
        }
    }

    @Test
    fun sameDayImportReplacesScores() = runBlocking {
        repository.importCSV("$header\nSong,EXHAUST,16,9000000\n", date, version)
        repository.importCSV("$header\nSong,EXHAUST,16,9500000\n", date, version)
        assertEquals(1, groups.size)
        assertEquals(listOf(9_500_000), records.map { it.highScore })
    }
}
