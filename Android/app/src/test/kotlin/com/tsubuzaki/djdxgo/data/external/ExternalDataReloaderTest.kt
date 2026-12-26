package com.tsubuzaki.djdxgo.data.external

import java.lang.reflect.Proxy
import org.jsoup.Jsoup
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class ExternalDataReloaderTest {

    private val dao = Proxy.newProxyInstance(
        ExternalDataDao::class.java.classLoader,
        arrayOf(ExternalDataDao::class.java)
    ) { _, _, _ -> 0 } as ExternalDataDao

    private val reloader = ExternalDataReloader(dao)

    private fun iidxLatestHtml(includeLevels: Boolean, includeNoteCounts: Boolean): String = buildString {
        append("<html><body><div id='contents'><div id='body'>")
        if (includeLevels) {
            append("<div class='ie5'><table><tr>")
            append("<td>1</td><td>4</td><td>8</td><td>11</td><td>-</td>")
            append("<td>4</td><td>8</td><td>11</td><td>-</td>")
            append("<td>GENRE</td><td>150</td><td>New Song</td><td>Artist</td>")
            append("</tr></table></div>")
        }
        if (includeNoteCounts) {
            append("<h3>総ノーツ数</h3><div class='ie5'><table><tr>")
            append("<td>New Song</td><td>100</td><td>400</td><td>800</td><td>1200</td><td>-</td>")
            append("<td>400</td><td>800</td><td>1200</td><td>-</td>")
            append("<td>2:00</td><td>M</td><td>L</td>")
            append("</tr></table></div>")
        }
        append("</div></div></body></html>")
    }

    private fun iidxExistingHtml(includeSongs: Boolean): String = buildString {
        append("<html><body><div id='contents'><div id='body'>")
        if (includeSongs) {
            append("<div class='ie5'><table><tr>")
            append("<td>Old Song</td><td>100</td><td>400</td><td>800</td><td>1200</td><td>-</td>")
            append("<td>400</td><td>800</td><td>1200</td><td>-</td>")
            append("<td>2:00</td><td>M</td><td>L</td>")
            append("</tr></table></div>")
        }
        append("</div></div></body></html>")
    }

    private fun ddrHtml(title: String?): String = buildString {
        append("<html><body><table>")
        append("<tr><td>DDR WORLD</td></tr>")
        if (title != null) {
            append("<tr>")
            append("<td>$title</td><td>Artist</td><td>150</td><td>0</td><td>0</td>")
            append("<td>3</td><td>6</td><td>10</td><td>14</td><td>17</td>")
            append("<td>6</td><td>10</td><td>14</td><td>17</td>")
            append("</tr>")
        }
        append("</table></body></html>")
    }

    @Test
    fun iidxWikiRejectsEmptyLatestSongsOrLevelsOrExistingSongs() {
        val validLatest = Jsoup.parse(iidxLatestHtml(includeLevels = true, includeNoteCounts = true))
        val validExisting = Jsoup.parse(iidxExistingHtml(includeSongs = true))

        val merged = reloader.mergeWikiIIDXDocuments(validLatest, validExisting)
        assertEquals(2, merged.size)
        assertEquals(11, merged.first { it.title == "New Song" }.spAnotherLevel)

        assertThrows(ExternalDataUnavailableException::class.java) {
            reloader.mergeWikiIIDXDocuments(
                Jsoup.parse(iidxLatestHtml(includeLevels = true, includeNoteCounts = false)),
                validExisting
            )
        }
        assertThrows(ExternalDataUnavailableException::class.java) {
            reloader.mergeWikiIIDXDocuments(
                Jsoup.parse(iidxLatestHtml(includeLevels = false, includeNoteCounts = true)),
                validExisting
            )
        }
        assertThrows(ExternalDataUnavailableException::class.java) {
            reloader.mergeWikiIIDXDocuments(
                validLatest,
                Jsoup.parse(iidxExistingHtml(includeSongs = false))
            )
        }
    }

    @Test
    fun ddrWikiRejectsEmptyOldOrNewSongs() {
        val validOld = Jsoup.parse(ddrHtml("Old DDR Song"))
        val validNew = Jsoup.parse(ddrHtml("New DDR Song"))

        val merged = reloader.mergeWikiDDRDocuments(validOld, validNew)
        assertEquals(2, merged.size)

        assertThrows(ExternalDataUnavailableException::class.java) {
            reloader.mergeWikiDDRDocuments(validOld, Jsoup.parse(ddrHtml(null)))
        }
        assertThrows(ExternalDataUnavailableException::class.java) {
            reloader.mergeWikiDDRDocuments(Jsoup.parse(ddrHtml(null)), validNew)
        }
    }
}
