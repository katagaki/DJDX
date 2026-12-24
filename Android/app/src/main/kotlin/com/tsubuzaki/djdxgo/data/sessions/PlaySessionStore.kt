package com.tsubuzaki.djdxgo.data.sessions

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Log
import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.external.ExternalDataDao
import com.tsubuzaki.djdxgo.data.external.IIDXSong
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.data.iidx.IIDXRepository
import com.tsubuzaki.djdxgo.data.iidx.IIDXSongRecord
import java.io.File
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.mapLatest
import kotlinx.coroutines.flow.shareIn
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

class SessionSongInfo(
    val songs: Map<String, IIDXSong> = emptyMap(),
    val records: Map<String, IIDXSongRecord> = emptyMap(),
    val candidates: List<IIDXSongCandidate> = emptyList()
) {
    fun song(title: String?): IIDXSong? = title?.let { songs[it.compact] }
}

@OptIn(ExperimentalCoroutinesApi::class)
class PlaySessionStore(
    private val context: Context,
    private val externalDao: ExternalDataDao,
    private val iidxRepository: IIDXRepository,
    dataVersion: StateFlow<Int>
) {
    private val dao = PlaySessionsDatabase.open(context).dao()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val sessionLock = Mutex()
    private val readerLock = Mutex()
    private val saveLock = Mutex()
    private val saveDispatcher = Dispatchers.Default.limitedParallelism(1)
    private var reader: IIDXResultReader? = null
    private val imageDirectory = File(context.noBackupFilesDir, "sessions")

    val sessions: StateFlow<List<PlaySession>?> = dao.sessions().stateIn(scope, SharingStarted.Eagerly, null)
    val summaries: Flow<Map<String, PlaySessionSummary>> = dao.counts().map { counts ->
        counts.groupBy { it.sessionID }.mapValues { PlaySessionSummary(it.value) }
    }
    val songInfo: Flow<SessionSongInfo> = dataVersion.mapLatest { loadSongInfo() }
        .shareIn(scope, SharingStarted.WhileSubscribed(60_000, 0), 1)

    init {
        scope.launch { dao.incompletePlayIDs().forEach { process(it) } }
    }

    fun plays(sessionID: String): Flow<List<CapturedPlay>> = dao.plays(sessionID)

    fun play(id: String): Flow<CapturedPlay?> = dao.playUpdates(id)

    suspend fun image(playID: String): Bitmap? = withContext(Dispatchers.IO) {
        BitmapFactory.decodeFile(imageFile(playID).path)
    }

    fun imageFile(playID: String): File = File(imageDirectory, "$playID.jpg")

    suspend fun startSession() = sessionLock.withLock {
        if (dao.activeSession() == null) dao.insert(PlaySession())
    }

    suspend fun endSession() {
        sessionLock.withLock {
            val session = dao.activeSession() ?: return
            if (session.duration < 60_000 && dao.playIDs(session.id).isEmpty()) {
                dao.deleteSession(session.id)
            } else {
                dao.end(session.id, System.currentTimeMillis())
            }
        }
        scope.launch { readerLock.withLock { releaseReaderIfIdle() } }
    }

    fun prewarm() {
        scope.launch {
            launch { songInfo.first() }
            readerLock.withLock { if (dao.activeSession() != null) currentReader() }
        }
    }

    fun capture(source: CapturedPlaySource, data: suspend () -> ByteArray?) {
        val captureDate = System.currentTimeMillis()
        scope.launch {
            val play = sessionLock.withLock {
                val session = dao.activeSession() ?: return@launch
                CapturedPlay(sessionID = session.id, captureDate = captureDate, source = source)
                    .also { dao.insert(it) }
            }
            val image = try {
                withContext(Dispatchers.IO) {
                    data()?.let { SessionBitmaps.decodeUpright(it) }?.also { write(it, play.id) }
                }
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                Log.w(TAG, "Could not store the photo", error)
                null
            }
            if (image == null) {
                dao.updateState(play.id, CapturedPlayState.FAILED)
            } else {
                process(play.id, image)
            }
        }
    }

    fun reprocess(id: String) {
        scope.launch {
            dao.updateState(id, CapturedPlayState.PENDING)
            process(id)
        }
    }

    fun save(play: CapturedPlay) {
        scope.launch(saveDispatcher) {
            saveLock.withLock {
                val matched = songInfo.first().candidates
                    .firstOrNull { it.playType == play.playType && it.compact == play.songTitle?.compact }
                dao.update(play.copy(state = CapturedPlayState.DONE, matchedSongID = matched?.id))
            }
        }
    }

    suspend fun deletePlay(id: String) {
        dao.deletePlay(id)
        withContext(Dispatchers.IO) { imageFile(id).delete() }
    }

    suspend fun deleteSession(id: String) {
        val playIDs = dao.playIDs(id)
        dao.deleteSession(id)
        withContext(Dispatchers.IO) { playIDs.forEach { imageFile(it).delete() } }
    }

    private suspend fun process(id: String, captured: Bitmap? = null) = readerLock.withLock {
        val play = dao.play(id)?.takeIf { it.isInProgress } ?: return@withLock
        dao.updateState(id, CapturedPlayState.PROCESSING)
        val result = try {
            val image = captured ?: image(id)
            image?.let {
                val regions = currentReader().detect(it)
                val parse = IIDXResultParser.heal(IIDXResultParser.parse(regions, songInfo.first().candidates))
                val parsed = play.applying(parse)
                val isAcceptable = parse.confidence >= ACCEPTABLE_CONFIDENCE && parsed.hasConfidentResult &&
                    regions.none { region -> region.recognitionFailed }
                parsed.copy(state = if (isAcceptable) CapturedPlayState.DONE else CapturedPlayState.NEEDS_REVIEW)
            }
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG, "Could not read the result", error)
            null
        }
        dao.update(result ?: play.copy(state = CapturedPlayState.FAILED))
        releaseReaderIfIdle()
    }

    private fun currentReader(): IIDXResultReader = reader ?: IIDXResultReader(context).also { reader = it }

    private suspend fun releaseReaderIfIdle() {
        if (dao.activeSession() != null || dao.incompletePlayIDs().isNotEmpty()) return
        reader?.close()
        reader = null
    }

    private fun write(image: Bitmap, id: String) {
        imageDirectory.mkdirs()
        val temporary = File(imageDirectory, "$id.tmp")
        temporary.outputStream().use { image.compress(Bitmap.CompressFormat.JPEG, 92, it) }
        check(temporary.renameTo(imageFile(id)))
    }

    private suspend fun loadSongInfo(): SessionSongInfo {
        val songs = externalDao.allIIDXSongs()
        val now = System.currentTimeMillis() / 1000L
        val records = IIDXPlayType.entries.flatMap { iidxRepository.songRecords(now, it) }
        return SessionSongInfo(
            songs = songs.associateBy { it.titleCompact },
            records = records.associateBy { it.title.compact },
            candidates = songCandidates(songs, records)
        )
    }

    private fun songCandidates(songs: List<IIDXSong>, records: List<IIDXSongRecord>): List<IIDXSongCandidate> {
        val candidates = LinkedHashMap<Pair<String, IIDXPlayType>, IIDXSongCandidate>()
        for (record in records) {
            if (record.title.isEmpty()) continue
            val candidate = IIDXSongCandidate(
                id = record.id,
                title = record.title,
                playType = IIDXPlayType.fromValue(record.playType),
                difficulties = record.playedLevels().associate { (level, score) -> level to score.difficulty },
                artist = record.artist
            )
            candidates.putIfAbsent(candidate.compact to candidate.playType, candidate)
        }
        for (song in songs) {
            if (song.title.isEmpty()) continue
            val charts = IIDXPlayType.entries.associateWith { song.levels(it) }
            for ((playType, levels) in charts) {
                if (levels.isEmpty() && (playType == IIDXPlayType.DOUBLE || charts.values.any { it.isNotEmpty() })) continue
                val candidate = IIDXSongCandidate(song.id, song.title, playType, levels, song.noteCounts(playType))
                val key = candidate.compact to playType
                val existing = candidates[key]
                candidates[key] = if (existing == null) {
                    candidate
                } else {
                    IIDXSongCandidate(
                        existing.id, existing.title, playType,
                        candidate.difficulties + existing.difficulties, candidate.noteCounts, existing.artist
                    )
                }
            }
        }
        return candidates.values.toList()
    }

    private companion object {
        const val TAG = "PlaySessionStore"
        const val ACCEPTABLE_CONFIDENCE = 0.6
    }
}

private fun IIDXSong.levels(playType: IIDXPlayType): Map<IIDXLevel, Int> = positive(
    if (playType == IIDXPlayType.SINGLE) {
        listOf(spBeginnerLevel, spNormalLevel, spHyperLevel, spAnotherLevel, spLeggendariaLevel)
    } else {
        listOf(null, dpNormalLevel, dpHyperLevel, dpAnotherLevel, dpLeggendariaLevel)
    }
)

private fun IIDXSong.noteCounts(playType: IIDXPlayType): Map<IIDXLevel, Int> = positive(
    if (playType == IIDXPlayType.SINGLE) {
        listOf(
            spBeginnerNoteCount, spNormalNoteCount, spHyperNoteCount, spAnotherNoteCount, spLeggendariaNoteCount
        )
    } else {
        listOf(
            dpBeginnerNoteCount, dpNormalNoteCount, dpHyperNoteCount, dpAnotherNoteCount, dpLeggendariaNoteCount
        )
    }
)

private fun positive(values: List<Int?>): Map<IIDXLevel, Int> =
    IIDXLevel.entries.zip(values).mapNotNull { (level, value) -> value?.takeIf { it > 0 }?.let { level to it } }.toMap()
