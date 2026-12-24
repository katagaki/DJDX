package com.tsubuzaki.djdxgo.data.sessions

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Log
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.SongTitleMatcher
import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.external.ExternalDataDao
import com.tsubuzaki.djdxgo.data.external.IIDXSong
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.data.iidx.IIDXRepository
import com.tsubuzaki.djdxgo.data.iidx.IIDXSongRecord
import com.tsubuzaki.djdxgo.data.sdvx.SDVXDao
import com.tsubuzaki.djdxgo.data.sdvx.SDVXDifficulty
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
    val candidates: List<IIDXSongCandidate> = emptyList(),
    val sdvxCandidates: List<SDVXSongCandidate> = emptyList()
) {
    val hasSongNames: Boolean get() = songs.isNotEmpty() || sdvxCandidates.isNotEmpty()

    fun song(title: String?): IIDXSong? = title?.let { songs[it.compact] }
}

@OptIn(ExperimentalCoroutinesApi::class)
class PlaySessionStore(
    private val context: Context,
    private val externalDao: ExternalDataDao,
    private val iidxRepository: IIDXRepository,
    private val sdvxDao: SDVXDao,
    dataVersion: StateFlow<Int>
) {
    private val dao = PlaySessionsDatabase.open(context).dao()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val sessionLock = Mutex()
    private val readerLock = Mutex()
    private val saveLock = Mutex()
    private val saveDispatcher = Dispatchers.Default.limitedParallelism(1)
    private var iidxReader: IIDXResultReader? = null
    private var sdvxReader: SDVXResultReader? = null
    private val imageDirectory = File(context.noBackupFilesDir, "sessions")

    val sessions: StateFlow<List<PlaySession>?> = dao.sessions().stateIn(scope, SharingStarted.Eagerly, null)
    val summaries: Flow<Map<String, PlaySessionSummary>> = dao.counts().map { counts ->
        counts.groupBy { it.sessionID }.mapValues { PlaySessionSummary(it.value) }
    }
    private val iidxSongInfo: Flow<SessionSongInfo> = dataVersion.mapLatest { loadIIDXSongInfo() }
        .shareIn(scope, SharingStarted.WhileSubscribed(60_000, 0), 1)
    private val sdvxSongInfo: Flow<SessionSongInfo> = dataVersion.mapLatest { loadSDVXSongInfo() }
        .shareIn(scope, SharingStarted.WhileSubscribed(60_000, 0), 1)

    init {
        scope.launch { dao.incompletePlayIDs().forEach { process(it) } }
    }

    fun songInfo(game: Game): Flow<SessionSongInfo> = if (game == Game.SOUND_VOLTEX) sdvxSongInfo else iidxSongInfo

    fun plays(session: PlaySession): Flow<List<SessionPlay>> =
        if (session.game == Game.SOUND_VOLTEX) dao.sdvxPlays(session.id) else dao.plays(session.id)

    fun play(id: String): Flow<CapturedPlay?> = dao.playUpdates(id)

    fun sdvxPlay(id: String): Flow<SDVXCapturedPlay?> = dao.sdvxPlayUpdates(id)

    suspend fun image(playID: String): Bitmap? = withContext(Dispatchers.IO) {
        BitmapFactory.decodeFile(imageFile(playID).path)
    }

    fun imageFile(playID: String): File = File(imageDirectory, "$playID.jpg")

    suspend fun startSession(game: Game) = sessionLock.withLock {
        if (dao.activeSession() == null) dao.insert(PlaySession(game = game))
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
        scope.launch { readerLock.withLock { releaseReadersIfIdle() } }
    }

    fun prewarm() {
        scope.launch {
            val game = dao.activeSession()?.game ?: return@launch
            launch { songInfo(game).first() }
            readerLock.withLock {
                when {
                    dao.activeSession()?.game != game -> Unit
                    game == Game.SOUND_VOLTEX -> currentSDVXReader()
                    else -> currentIIDXReader()
                }
            }
        }
    }

    fun capture(source: CapturedPlaySource, data: suspend () -> ByteArray?) {
        val captureDate = System.currentTimeMillis()
        scope.launch {
            val playID = sessionLock.withLock {
                val session = dao.activeSession() ?: return@launch
                if (session.game == Game.SOUND_VOLTEX) {
                    SDVXCapturedPlay(sessionID = session.id, captureDate = captureDate, source = source)
                        .also { dao.insert(it) }.id
                } else {
                    CapturedPlay(sessionID = session.id, captureDate = captureDate, source = source)
                        .also { dao.insert(it) }.id
                }
            }
            val image = try {
                withContext(Dispatchers.IO) {
                    data()?.let { SessionBitmaps.decodeUpright(it) }?.also { write(it, playID) }
                }
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                Log.w(TAG, "Could not store the photo", error)
                null
            }
            if (image == null) {
                dao.updateState(playID, CapturedPlayState.FAILED)
            } else {
                process(playID, image)
            }
        }
    }

    fun reprocess(id: String) {
        scope.launch {
            dao.updateState(id, CapturedPlayState.PENDING)
            process(id)
        }
    }

    fun save(play: SessionPlay) {
        scope.launch(saveDispatcher) {
            saveLock.withLock {
                when (play) {
                    is CapturedPlay -> {
                        val matched = iidxSongInfo.first().candidates
                            .firstOrNull { it.playType == play.playType && it.compact == play.songTitle?.compact }
                        dao.update(play.copy(state = CapturedPlayState.DONE, matchedSongID = matched?.id))
                    }
                    is SDVXCapturedPlay -> dao.update(
                        play.copy(state = CapturedPlayState.DONE, isSongMatched = !play.songTitle.isNullOrBlank())
                    )
                }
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
        val play = (dao.play(id) ?: dao.sdvxPlay(id))?.takeIf { it.isInProgress } ?: return@withLock
        dao.updateState(id, CapturedPlayState.PROCESSING)
        try {
            when (val result = (captured ?: image(id))?.let { read(play, it) }) {
                is CapturedPlay -> dao.update(result)
                is SDVXCapturedPlay -> dao.update(result)
                null -> dao.updateState(id, CapturedPlayState.FAILED)
            }
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG, "Could not read the result", error)
            dao.updateState(id, CapturedPlayState.FAILED)
        }
        releaseReadersIfIdle()
    }

    private suspend fun read(play: SessionPlay, image: Bitmap): SessionPlay = when (play) {
        is CapturedPlay -> {
            val regions = currentIIDXReader().detect(image)
            val parse = IIDXResultParser.heal(IIDXResultParser.parse(regions, iidxSongInfo.first().candidates))
            val parsed = play.applying(parse)
            parsed.copy(state = state(parsed, parse.confidence, regions.none { it.recognitionFailed }))
        }
        is SDVXCapturedPlay -> {
            val regions = currentSDVXReader().detect(image)
            val parse = SDVXResultParser.parse(regions, sdvxSongInfo.first().sdvxCandidates)
            val parsed = play.applying(parse)
            parsed.copy(state = state(parsed, parse.confidence))
        }
    }

    private fun state(play: SessionPlay, confidence: Double, isRead: Boolean = true): CapturedPlayState =
        if (isRead && confidence >= ACCEPTABLE_CONFIDENCE && play.hasConfidentResult) {
            CapturedPlayState.DONE
        } else {
            CapturedPlayState.NEEDS_REVIEW
        }

    private fun currentIIDXReader(): IIDXResultReader =
        iidxReader ?: IIDXResultReader(context).also { iidxReader = it }

    private fun currentSDVXReader(): SDVXResultReader =
        sdvxReader ?: SDVXResultReader(context).also { sdvxReader = it }

    private suspend fun releaseReadersIfIdle() {
        if (dao.activeSession() != null || dao.incompletePlayIDs().isNotEmpty()) return
        iidxReader?.close()
        iidxReader = null
        sdvxReader?.close()
        sdvxReader = null
    }

    private fun write(image: Bitmap, id: String) {
        imageDirectory.mkdirs()
        val temporary = File(imageDirectory, "$id.tmp")
        temporary.outputStream().use { image.compress(Bitmap.CompressFormat.JPEG, 92, it) }
        check(temporary.renameTo(imageFile(id)))
    }

    private suspend fun loadIIDXSongInfo(): SessionSongInfo {
        val songs = externalDao.allIIDXSongs()
        val now = System.currentTimeMillis() / 1000L
        val records = IIDXPlayType.entries.flatMap { iidxRepository.songRecords(now, it) }
        return SessionSongInfo(
            songs = songs.associateBy { it.titleCompact },
            records = records.associateBy { it.title.compact },
            candidates = songCandidates(songs, records)
        )
    }

    private suspend fun loadSDVXSongInfo(): SessionSongInfo {
        val candidates = LinkedHashMap<String, Pair<String, MutableMap<String, String>>>()
        fun add(title: String, slot: String, level: String) {
            val key = SongTitleMatcher.key(title)
            if (key.isEmpty() || level.isEmpty()) return
            candidates.getOrPut(key) { title to mutableMapOf() }.second.putIfAbsent(slot, level)
        }
        for (chart in sdvxDao.importedCharts()) {
            add(chart.title, SDVXDifficulty.fromValue(chart.difficulty)?.sdvxInSlot ?: continue, chart.level)
        }
        for (chart in externalDao.allSDVXInCharts()) {
            if (chart.level > 0) add(chart.title, chart.slot, chart.level.toString())
        }
        return SessionSongInfo(
            sdvxCandidates = candidates.map { (key, song) -> SDVXSongCandidate(song.first, song.second, key) }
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
