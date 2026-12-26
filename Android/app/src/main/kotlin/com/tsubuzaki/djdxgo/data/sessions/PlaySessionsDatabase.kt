package com.tsubuzaki.djdxgo.data.sessions

import com.tsubuzaki.djdxgo.data.sdvx.SDVXVolforce
import android.content.Context
import androidx.room.ColumnInfo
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
import androidx.room.Transaction
import androidx.room.Update
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXDJLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevelScore
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.data.iidx.IIDXSongRecord
import com.tsubuzaki.djdxgo.data.sdvx.SDVXClearType
import com.tsubuzaki.djdxgo.data.sdvx.SDVXDifficulty
import com.tsubuzaki.djdxgo.data.sdvx.SDVXGrade
import com.tsubuzaki.djdxgo.data.sdvx.SDVXSongRecord
import java.util.UUID
import kotlinx.coroutines.flow.Flow

enum class CapturedPlayState { PENDING, PROCESSING, DONE, NEEDS_REVIEW, FAILED }

enum class CapturedPlaySource { CAMERA, PICKER }

@Entity
data class PlaySession(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    @ColumnInfo(defaultValue = "IIDX_ARCADE") val game: Game = Game.IIDX_ARCADE,
    val startDate: Long = System.currentTimeMillis(),
    val endDate: Long? = null
) {
    val isActive: Boolean get() = endDate == null
    val duration: Long get() = (endDate ?: System.currentTimeMillis()) - startDate
}

sealed interface SessionPlay {
    val id: String
    val songTitle: String?
    val state: CapturedPlayState
    val hasConfidentResult: Boolean

    val hasResult: Boolean get() = state == CapturedPlayState.DONE || state == CapturedPlayState.NEEDS_REVIEW
    val isInProgress: Boolean get() = state == CapturedPlayState.PENDING || state == CapturedPlayState.PROCESSING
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
    @PrimaryKey override val id: String = UUID.randomUUID().toString(),
    val sessionID: String,
    val captureDate: Long = System.currentTimeMillis(),
    val source: CapturedPlaySource,
    override val state: CapturedPlayState = CapturedPlayState.PENDING,
    override val songTitle: String? = null,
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
) : SessionPlay {
    override val hasConfidentResult: Boolean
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
data class SDVXCapturedPlay(
    @PrimaryKey override val id: String = UUID.randomUUID().toString(),
    val sessionID: String,
    val captureDate: Long = System.currentTimeMillis(),
    val source: CapturedPlaySource,
    override val state: CapturedPlayState = CapturedPlayState.PENDING,
    override val songTitle: String? = null,
    val isSongMatched: Boolean = false,
    val difficulty: SDVXDifficulty? = null,
    val level: String = "",
    val score: Int = 0,
    val exScore: Int = 0,
    val sCritical: Int = 0,
    val critical: Int = 0,
    val near: Int = 0,
    val error: Int = 0,
    val maxChain: Int = 0,
    val clearType: String = SDVXClearType.NO_PLAY.value,
    val confidence: Double = 0.0
) : SessionPlay {
    val grade: SDVXGrade get() = SDVXVolforce.grade(score)

    override val hasConfidentResult: Boolean
        get() = isSongMatched && difficulty != null && level.isNotEmpty() && score > 0 &&
            clearType != SDVXClearType.NO_PLAY.value

    fun songRecord(unknownTitle: String) = SDVXSongRecord(
        importGroupID = "",
        title = songTitle ?: unknownTitle,
        difficulty = difficulty?.value.orEmpty(),
        level = level,
        clearType = clearType,
        grade = grade.value,
        highScore = score,
        exScore = exScore
    )

    fun applying(parse: SDVXResultParse) = copy(
        songTitle = parse.songTitle,
        isSongMatched = parse.isSongMatched,
        difficulty = parse.difficulty,
        level = parse.level,
        score = parse.score,
        exScore = parse.exScore,
        sCritical = parse.judgements.sCritical,
        critical = parse.judgements.critical,
        near = parse.judgements.near,
        error = parse.judgements.error,
        maxChain = parse.maxChain,
        clearType = (parse.clearType ?: SDVXClearType.NO_PLAY).value,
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
    val clearCounts: Map<String, Int> = counts.groupBy { it.clearType }.mapValues { (_, rows) -> rows.sumOf { it.count } }
}

@Dao
interface PlaySessionDao {
    @Query("SELECT * FROM PlaySession ORDER BY startDate DESC")
    fun sessions(): Flow<List<PlaySession>>

    @Query("SELECT * FROM PlaySession WHERE endDate IS NULL ORDER BY startDate DESC LIMIT 1")
    suspend fun activeSession(): PlaySession?

    @Query(
        "SELECT sessionID, clearType, state, COUNT(*) AS count FROM CapturedPlay GROUP BY sessionID, clearType, state " +
            "UNION ALL SELECT sessionID, clearType, state, COUNT(*) AS count FROM SDVXCapturedPlay " +
            "GROUP BY sessionID, clearType, state"
    )
    fun counts(): Flow<List<PlaySessionCount>>

    @Query("SELECT * FROM CapturedPlay WHERE sessionID = :sessionID ORDER BY captureDate DESC")
    fun plays(sessionID: String): Flow<List<CapturedPlay>>

    @Query("SELECT * FROM SDVXCapturedPlay WHERE sessionID = :sessionID ORDER BY captureDate DESC")
    fun sdvxPlays(sessionID: String): Flow<List<SDVXCapturedPlay>>

    @Query("SELECT * FROM CapturedPlay WHERE id = :id")
    fun playUpdates(id: String): Flow<CapturedPlay?>

    @Query("SELECT * FROM SDVXCapturedPlay WHERE id = :id")
    fun sdvxPlayUpdates(id: String): Flow<SDVXCapturedPlay?>

    @Query("SELECT * FROM CapturedPlay WHERE id = :id")
    suspend fun play(id: String): CapturedPlay?

    @Query("SELECT * FROM SDVXCapturedPlay WHERE id = :id")
    suspend fun sdvxPlay(id: String): SDVXCapturedPlay?

    @Query(
        "SELECT id FROM CapturedPlay WHERE sessionID = :sessionID " +
            "UNION ALL SELECT id FROM SDVXCapturedPlay WHERE sessionID = :sessionID"
    )
    suspend fun playIDs(sessionID: String): List<String>

    @Query(
        "SELECT id FROM (SELECT id, captureDate, state FROM CapturedPlay " +
            "UNION ALL SELECT id, captureDate, state FROM SDVXCapturedPlay) " +
            "WHERE state IN ('PENDING', 'PROCESSING') ORDER BY captureDate"
    )
    suspend fun incompletePlayIDs(): List<String>

    @Query("UPDATE CapturedPlay SET state = :state WHERE id = :id")
    suspend fun updateIIDXState(id: String, state: CapturedPlayState)

    @Query("UPDATE SDVXCapturedPlay SET state = :state WHERE id = :id")
    suspend fun updateSDVXState(id: String, state: CapturedPlayState)

    @Transaction
    suspend fun updateState(id: String, state: CapturedPlayState) {
        updateIIDXState(id, state)
        updateSDVXState(id, state)
    }

    @Query("UPDATE PlaySession SET endDate = :endDate WHERE id = :id")
    suspend fun end(id: String, endDate: Long)

    @Insert
    suspend fun insert(session: PlaySession)

    @Insert
    suspend fun insert(play: CapturedPlay)

    @Insert
    suspend fun insert(play: SDVXCapturedPlay)

    @Update
    suspend fun update(play: CapturedPlay)

    @Update
    suspend fun update(play: SDVXCapturedPlay)

    @Query("DELETE FROM PlaySession WHERE id = :id")
    suspend fun deleteSession(id: String)

    @Query("DELETE FROM CapturedPlay WHERE id = :id")
    suspend fun deleteIIDXPlay(id: String)

    @Query("DELETE FROM SDVXCapturedPlay WHERE id = :id")
    suspend fun deleteSDVXPlay(id: String)

    @Transaction
    suspend fun deletePlay(id: String) {
        deleteIIDXPlay(id)
        deleteSDVXPlay(id)
    }
}

@Database(
    entities = [PlaySession::class, CapturedPlay::class, SDVXCapturedPlay::class],
    version = 2,
    exportSchema = false
)
abstract class PlaySessionsDatabase : RoomDatabase() {
    abstract fun dao(): PlaySessionDao

    companion object {
        private val MIGRATION_1_2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `PlaySession` ADD COLUMN `game` TEXT NOT NULL DEFAULT 'IIDX_ARCADE'")
                db.execSQL(
                    "CREATE TABLE IF NOT EXISTS `SDVXCapturedPlay` (`id` TEXT NOT NULL, `sessionID` TEXT NOT NULL, " +
                        "`captureDate` INTEGER NOT NULL, `source` TEXT NOT NULL, `state` TEXT NOT NULL, " +
                        "`songTitle` TEXT, `isSongMatched` INTEGER NOT NULL, `difficulty` TEXT, " +
                        "`level` TEXT NOT NULL, `score` INTEGER NOT NULL, `exScore` INTEGER NOT NULL, " +
                        "`sCritical` INTEGER NOT NULL, `critical` INTEGER NOT NULL, `near` INTEGER NOT NULL, " +
                        "`error` INTEGER NOT NULL, `maxChain` INTEGER NOT NULL, `clearType` TEXT NOT NULL, " +
                        "`confidence` REAL NOT NULL, PRIMARY KEY(`id`), " +
                        "FOREIGN KEY(`sessionID`) REFERENCES `PlaySession`(`id`) ON UPDATE NO ACTION ON DELETE CASCADE)"
                )
                db.execSQL(
                    "CREATE INDEX IF NOT EXISTS `index_SDVXCapturedPlay_sessionID` ON `SDVXCapturedPlay` (`sessionID`)"
                )
            }
        }

        fun open(context: Context): PlaySessionsDatabase = Room.databaseBuilder(
            context.applicationContext, PlaySessionsDatabase::class.java, "PlaySessions.db"
        ).addMigrations(MIGRATION_1_2).build()
    }
}
