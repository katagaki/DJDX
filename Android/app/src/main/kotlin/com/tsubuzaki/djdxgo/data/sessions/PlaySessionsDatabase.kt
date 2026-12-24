package com.tsubuzaki.djdxgo.data.sessions

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.ForeignKey
import androidx.room.Index
import androidx.room.Insert
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Update
import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXDJLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevelScore
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.data.iidx.IIDXSongRecord
import java.util.UUID
import kotlinx.coroutines.flow.Flow

enum class CapturedPlayState { PENDING, PROCESSING, DONE, NEEDS_REVIEW, FAILED }

enum class CapturedPlaySource { CAMERA, PICKER }

@Entity
data class PlaySession(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val startDate: Long = System.currentTimeMillis(),
    val endDate: Long? = null
) {
    val isActive: Boolean get() = endDate == null
    val duration: Long get() = (endDate ?: System.currentTimeMillis()) - startDate
}

@Entity(
    indices = [Index("sessionID")],
    foreignKeys = [
        ForeignKey(
            entity = PlaySession::class,
            parentColumns = ["id"],
            childColumns = ["sessionID"],
            onDelete = ForeignKey.CASCADE
        )
    ]
)
data class CapturedPlay(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val sessionID: String,
    val captureDate: Long = System.currentTimeMillis(),
    val source: CapturedPlaySource,
    val state: CapturedPlayState = CapturedPlayState.PENDING,
    val songTitle: String? = null,
    val matchedSongID: Long? = null,
    val level: IIDXLevel? = null,
    val difficulty: Int = 0,
    val playType: IIDXPlayType = IIDXPlayType.SINGLE,
    val exScore: Int = 0,
    val perfectGreat: Int = 0,
    val great: Int = 0,
    val good: Int = 0,
    val bad: Int = 0,
    val poor: Int = 0,
    val miss: Int = 0,
    val clearType: String = IIDXClearType.NO_PLAY.value,
    val djLevel: String = IIDXDJLevel.NONE.value,
    val confidence: Double = 0.0
) {
    val hasResult: Boolean get() = state == CapturedPlayState.DONE || state == CapturedPlayState.NEEDS_REVIEW

    val isInProgress: Boolean get() = state == CapturedPlayState.PENDING || state == CapturedPlayState.PROCESSING

    val hasConfidentResult: Boolean
        get() = matchedSongID != null && level != null && difficulty > 0 && exScore > 0 &&
            perfectGreat + great > 0 && djLevel != IIDXDJLevel.NONE.value &&
            IIDXClearType.fromValue(clearType).let { it != null && it != IIDXClearType.NO_PLAY }

    val levelScore: IIDXLevelScore
        get() = IIDXLevelScore(
            level = level?.code.orEmpty(),
            difficulty = difficulty,
            score = exScore,
            perfectGreatCount = perfectGreat,
            greatCount = great,
            missCount = miss,
            clearType = clearType,
            djLevel = djLevel
        )

    fun songRecord(unknownTitle: String, records: Map<String, IIDXSongRecord>): IIDXSongRecord {
        val match = songTitle?.let { records[it.compact] }
        return IIDXSongRecord(
            importGroupID = "",
            version = match?.version.orEmpty(),
            title = match?.title ?: songTitle ?: unknownTitle,
            genre = match?.genre.orEmpty(),
            artist = match?.artist.orEmpty(),
            playType = playType.value,
            lastPlayDate = captureDate / 1000L
        )
    }

    fun applying(parse: IIDXResultParse): CapturedPlay = copy(
        songTitle = parse.songTitle,
        matchedSongID = parse.matchedSongID,
        level = parse.level,
        difficulty = parse.difficulty,
        playType = parse.playType,
        exScore = parse.exScore,
        perfectGreat = parse.perfectGreat,
        great = parse.great,
        good = parse.good,
        bad = parse.bad,
        poor = parse.poor,
        miss = parse.miss,
        clearType = parse.clearType,
        djLevel = parse.djLevel,
        confidence = parse.confidence
    )
}

data class PlaySessionCount(
    val sessionID: String,
    val clearType: String,
    val state: CapturedPlayState,
    val count: Int
)

class PlaySessionSummary(counts: List<PlaySessionCount> = emptyList()) {
    val playCount: Int = counts.sumOf { it.count }
    val reviewCount: Int = counts.filter { it.state == CapturedPlayState.NEEDS_REVIEW }.sumOf { it.count }
    val clearTypes: List<Pair<IIDXClearType, Int>> = IIDXClearType.sortedWithoutNoPlay.mapNotNull { type ->
        val count = counts.filter { it.clearType == type.value }.sumOf { it.count }
        if (count > 0) type to count else null
    }
}

@Dao
interface PlaySessionDao {
    @Query("SELECT * FROM PlaySession ORDER BY startDate DESC")
    fun sessions(): Flow<List<PlaySession>>

    @Query("SELECT * FROM PlaySession WHERE endDate IS NULL ORDER BY startDate DESC LIMIT 1")
    suspend fun activeSession(): PlaySession?

    @Query("SELECT sessionID, clearType, state, COUNT(*) AS count FROM CapturedPlay GROUP BY sessionID, clearType, state")
    fun counts(): Flow<List<PlaySessionCount>>

    @Query("SELECT * FROM CapturedPlay WHERE sessionID = :sessionID ORDER BY captureDate DESC")
    fun plays(sessionID: String): Flow<List<CapturedPlay>>

    @Query("SELECT * FROM CapturedPlay WHERE id = :id")
    fun playUpdates(id: String): Flow<CapturedPlay?>

    @Query("SELECT * FROM CapturedPlay WHERE id = :id")
    suspend fun play(id: String): CapturedPlay?

    @Query("SELECT id FROM CapturedPlay WHERE sessionID = :sessionID")
    suspend fun playIDs(sessionID: String): List<String>

    @Query("SELECT id FROM CapturedPlay WHERE state IN ('PENDING', 'PROCESSING') ORDER BY captureDate")
    suspend fun incompletePlayIDs(): List<String>

    @Query("UPDATE CapturedPlay SET state = :state WHERE id = :id")
    suspend fun updateState(id: String, state: CapturedPlayState)

    @Query("UPDATE PlaySession SET endDate = :endDate WHERE id = :id")
    suspend fun end(id: String, endDate: Long)

    @Insert
    suspend fun insert(session: PlaySession)

    @Insert
    suspend fun insert(play: CapturedPlay)

    @Update
    suspend fun update(play: CapturedPlay)

    @Query("DELETE FROM PlaySession WHERE id = :id")
    suspend fun deleteSession(id: String)

    @Query("DELETE FROM CapturedPlay WHERE id = :id")
    suspend fun deletePlay(id: String)
}

@Database(entities = [PlaySession::class, CapturedPlay::class], version = 1, exportSchema = false)
abstract class PlaySessionsDatabase : RoomDatabase() {
    abstract fun dao(): PlaySessionDao

    companion object {
        fun open(context: Context): PlaySessionsDatabase = Room.databaseBuilder(
            context.applicationContext, PlaySessionsDatabase::class.java, "PlaySessions.db"
        ).build()
    }
}
