use super::types::{Game, IidxLevel, PlayType};
use chrono::{Duration, Local, LocalResult, NaiveDate, TimeZone};
use rusqlite::{Connection, OptionalExtension, Row, params, params_from_iter};
use std::path::Path;
use std::sync::{Mutex, MutexGuard, OnceLock};

static DB: OnceLock<Mutex<Connection>> = OnceLock::new();

pub fn open(path: &Path) -> anyhow::Result<()> {
    let connection = Connection::open(path)?;
    connection.pragma_update(None, "journal_mode", "WAL")?;
    connection.execute_batch(&schema())?;
    DB.set(Mutex::new(connection)).ok();
    Ok(())
}

pub fn conn() -> MutexGuard<'static, Connection> {
    DB.get().expect("database is not open").lock().unwrap_or_else(|poisoned| poisoned.into_inner())
}

const LEVEL_FIELDS: [(&str, &str); 7] = [
    ("difficulty", "INTEGER NOT NULL DEFAULT 0"),
    ("score", "INTEGER NOT NULL DEFAULT 0"),
    ("pgreat", "INTEGER NOT NULL DEFAULT 0"),
    ("great", "INTEGER NOT NULL DEFAULT 0"),
    ("miss", "INTEGER NOT NULL DEFAULT 0"),
    ("clear_type", "TEXT NOT NULL DEFAULT 'NO PLAY'"),
    ("dj_level", "TEXT NOT NULL DEFAULT '---'"),
];

fn level_columns() -> Vec<String> {
    IidxLevel::ALL
        .iter()
        .flat_map(|level| LEVEL_FIELDS.iter().map(move |(field, _)| format!("{}_{}", level.column(), field)))
        .collect()
}

fn schema() -> String {
    let level_definitions: Vec<String> = IidxLevel::ALL
        .iter()
        .flat_map(|level| LEVEL_FIELDS.iter().map(move |(field, kind)| format!("{}_{} {}", level.column(), field, kind)))
        .collect();
    format!(
        "
        CREATE TABLE IF NOT EXISTS iidx_import_group (
            id TEXT PRIMARY KEY, game INTEGER NOT NULL, import_date INTEGER NOT NULL, version INTEGER);
        CREATE TABLE IF NOT EXISTS iidx_song_record (
            id INTEGER PRIMARY KEY AUTOINCREMENT, group_id TEXT NOT NULL, version TEXT NOT NULL DEFAULT '',
            title TEXT NOT NULL DEFAULT '', genre TEXT NOT NULL DEFAULT '', artist TEXT NOT NULL DEFAULT '',
            play_count INTEGER NOT NULL DEFAULT 0, play_type TEXT NOT NULL DEFAULT 'single',
            last_play_date INTEGER NOT NULL DEFAULT 0, {levels});
        CREATE INDEX IF NOT EXISTS iidx_song_record_group ON iidx_song_record (group_id, play_type);
        CREATE INDEX IF NOT EXISTS iidx_song_record_title ON iidx_song_record (title, play_type);
        CREATE TABLE IF NOT EXISTS iidx_tower_entry (
            play_date INTEGER PRIMARY KEY, key_count INTEGER NOT NULL DEFAULT 0, scratch_count INTEGER NOT NULL DEFAULT 0);

        CREATE TABLE IF NOT EXISTS sdvx_import_group (id TEXT PRIMARY KEY, import_date INTEGER NOT NULL, version INTEGER);
        CREATE TABLE IF NOT EXISTS sdvx_song_record (
            id INTEGER PRIMARY KEY AUTOINCREMENT, group_id TEXT NOT NULL, title TEXT NOT NULL DEFAULT '',
            difficulty TEXT NOT NULL DEFAULT '', level TEXT NOT NULL DEFAULT '', clear_type TEXT NOT NULL DEFAULT 'NO PLAY',
            grade TEXT NOT NULL DEFAULT '---', high_score INTEGER NOT NULL DEFAULT 0, ex_score INTEGER NOT NULL DEFAULT 0,
            play_count INTEGER NOT NULL DEFAULT 0, clear_count INTEGER NOT NULL DEFAULT 0,
            ultimate_chain_count INTEGER NOT NULL DEFAULT 0, perfect_count INTEGER NOT NULL DEFAULT 0);
        CREATE INDEX IF NOT EXISTS sdvx_song_record_group ON sdvx_song_record (group_id);

        CREATE TABLE IF NOT EXISTS polaris_import_group (id TEXT PRIMARY KEY, import_date INTEGER NOT NULL, version INTEGER);
        CREATE TABLE IF NOT EXISTS polaris_song_record (
            id INTEGER PRIMARY KEY AUTOINCREMENT, group_id TEXT NOT NULL, title TEXT NOT NULL DEFAULT '',
            music_id TEXT NOT NULL DEFAULT '', category TEXT NOT NULL DEFAULT '', difficulty TEXT NOT NULL DEFAULT '',
            level TEXT NOT NULL DEFAULT '', achievement_rate TEXT NOT NULL DEFAULT '', score INTEGER NOT NULL DEFAULT 0,
            clear_type TEXT NOT NULL DEFAULT 'NO PLAY', grade TEXT NOT NULL DEFAULT '---');
        CREATE INDEX IF NOT EXISTS polaris_song_record_group ON polaris_song_record (group_id);

        CREATE TABLE IF NOT EXISTS popn_import_group (id TEXT PRIMARY KEY, import_date INTEGER NOT NULL, version INTEGER);
        CREATE TABLE IF NOT EXISTS popn_song_record (
            id INTEGER PRIMARY KEY AUTOINCREMENT, group_id TEXT NOT NULL, title TEXT NOT NULL DEFAULT '',
            genre TEXT NOT NULL DEFAULT '', artist TEXT NOT NULL DEFAULT '', difficulty TEXT NOT NULL DEFAULT '',
            level INTEGER NOT NULL DEFAULT 0, score INTEGER NOT NULL DEFAULT 0, medal TEXT NOT NULL DEFAULT 'none',
            rank TEXT NOT NULL DEFAULT '---');
        CREATE INDEX IF NOT EXISTS popn_song_record_group ON popn_song_record (group_id);

        CREATE TABLE IF NOT EXISTS ddr_import_group (id TEXT PRIMARY KEY, import_date INTEGER NOT NULL, version INTEGER);
        CREATE TABLE IF NOT EXISTS ddr_song_record (
            id INTEGER PRIMARY KEY AUTOINCREMENT, group_id TEXT NOT NULL, song_index TEXT NOT NULL DEFAULT '',
            title TEXT NOT NULL DEFAULT '', style TEXT NOT NULL DEFAULT '', difficulty TEXT NOT NULL DEFAULT '',
            level INTEGER NOT NULL DEFAULT 0, score INTEGER NOT NULL DEFAULT 0, rank TEXT NOT NULL DEFAULT '',
            clear_kind TEXT NOT NULL DEFAULT '', flare_skill INTEGER NOT NULL DEFAULT 0,
            flare_rank TEXT NOT NULL DEFAULT '', jacket_path TEXT NOT NULL DEFAULT '');
        CREATE INDEX IF NOT EXISTS ddr_song_record_group ON ddr_song_record (group_id);

        CREATE TABLE IF NOT EXISTS iidx_song (
            title_compact TEXT PRIMARY KEY, title TEXT NOT NULL, time TEXT NOT NULL DEFAULT '',
            sp_notes TEXT NOT NULL DEFAULT '', dp_notes TEXT NOT NULL DEFAULT '',
            sp_levels TEXT NOT NULL DEFAULT '', dp_levels TEXT NOT NULL DEFAULT '');
        CREATE TABLE IF NOT EXISTS textage_chart (
            title_compact TEXT PRIMARY KEY, tag TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 0, title TEXT NOT NULL,
            sp_levels TEXT NOT NULL DEFAULT '', dp_levels TEXT NOT NULL DEFAULT '');
        CREATE TABLE IF NOT EXISTS chart_viewer_chart (
            title_compact TEXT PRIMARY KEY, tag TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 0, title TEXT NOT NULL,
            sp_levels TEXT NOT NULL DEFAULT '', dp_levels TEXT NOT NULL DEFAULT '');
        CREATE TABLE IF NOT EXISTS notes_radar (
            id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, title_compact TEXT NOT NULL, play_type TEXT NOT NULL,
            difficulty INTEGER NOT NULL, note_count INTEGER NOT NULL DEFAULT 0, notes REAL NOT NULL DEFAULT 0,
            chord REAL NOT NULL DEFAULT 0, peak REAL NOT NULL DEFAULT 0, charge REAL NOT NULL DEFAULT 0,
            scratch REAL NOT NULL DEFAULT 0, soflan REAL NOT NULL DEFAULT 0,
            UNIQUE (title, play_type, difficulty));
        CREATE INDEX IF NOT EXISTS notes_radar_title ON notes_radar (title_compact, play_type);
        CREATE TABLE IF NOT EXISTS sdvx_in_chart (
            id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT NOT NULL, slot TEXT NOT NULL, title TEXT NOT NULL,
            title_compact TEXT NOT NULL, level INTEGER NOT NULL DEFAULT 0, UNIQUE (title_compact, slot));
        CREATE TABLE IF NOT EXISTS ddr_song_meta (
            title_compact TEXT PRIMARY KEY, title TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 0,
            sp_levels TEXT NOT NULL DEFAULT '', dp_levels TEXT NOT NULL DEFAULT '');
        CREATE TABLE IF NOT EXISTS chart_note (chart_key TEXT PRIMARY KEY, body TEXT NOT NULL, updated INTEGER NOT NULL);
        ",
        levels = level_definitions.join(", ")
    )
}

pub struct DayBucket {
    pub start: i64,
    pub next: i64,
}

pub fn day_bucket(epoch: i64) -> DayBucket {
    let date = local_date(epoch);
    DayBucket { start: start_of_day(date), next: start_of_day(date + Duration::days(1)) }
}

pub fn local_date(epoch: i64) -> NaiveDate {
    match Local.timestamp_opt(epoch, 0) {
        LocalResult::Single(value) | LocalResult::Ambiguous(value, _) => value.date_naive(),
        LocalResult::None => Local::now().date_naive(),
    }
}

pub fn start_of_day(date: NaiveDate) -> i64 {
    let midnight = date.and_hms_opt(0, 0, 0).unwrap();
    match Local.from_local_datetime(&midnight) {
        LocalResult::Single(value) | LocalResult::Ambiguous(value, _) => value.timestamp(),
        LocalResult::None => midnight.and_utc().timestamp(),
    }
}

pub fn now() -> i64 {
    Local::now().timestamp()
}

#[derive(Clone, Debug)]
pub struct ImportGroup {
    pub id: String,
    pub import_date: i64,
    pub version: Option<i32>,
}

fn group_from(row: &Row) -> rusqlite::Result<ImportGroup> {
    Ok(ImportGroup { id: row.get(0)?, import_date: row.get(1)?, version: row.get(2)? })
}

fn joined_ints(values: &[i32]) -> String {
    values.iter().map(|value| value.to_string()).collect::<Vec<_>>().join(",")
}

fn split_ints<const N: usize>(value: &str) -> [i32; N] {
    let mut result = [0; N];
    for (index, part) in value.split(',').enumerate().take(N) {
        result[index] = part.parse().unwrap_or(0);
    }
    result
}

// MARK: IIDX

#[derive(Clone, Debug, PartialEq)]
pub struct LevelScore {
    pub difficulty: i32,
    pub score: i32,
    pub pgreat: i32,
    pub great: i32,
    pub miss: i32,
    pub clear_type: String,
    pub dj_level: String,
}

impl Default for LevelScore {
    fn default() -> Self {
        Self { difficulty: 0, score: 0, pgreat: 0, great: 0, miss: 0, clear_type: "NO PLAY".into(), dj_level: "---".into() }
    }
}

#[derive(Clone, Debug, Default)]
pub struct IidxRecord {
    pub id: i64,
    pub version: String,
    pub title: String,
    pub genre: String,
    pub artist: String,
    pub play_count: i32,
    pub play_type: String,
    pub last_play_date: i64,
    pub levels: [LevelScore; 5],
}

impl IidxRecord {
    pub fn level(&self, level: IidxLevel) -> &LevelScore {
        &self.levels[level.index()]
    }
}

#[derive(Clone, Debug)]
pub struct TowerEntry {
    pub play_date: i64,
    pub key_count: i32,
    pub scratch_count: i32,
}

fn iidx_select() -> String {
    format!(
        "id, version, title, genre, artist, play_count, play_type, last_play_date, {}",
        level_columns().join(", ")
    )
}

fn iidx_record_from(row: &Row) -> rusqlite::Result<IidxRecord> {
    iidx_record_at(row, 0)
}

fn iidx_record_at(row: &Row, o: usize) -> rusqlite::Result<IidxRecord> {
    let mut levels: [LevelScore; 5] = Default::default();
    for (index, level) in levels.iter_mut().enumerate() {
        let base = o + 8 + index * 7;
        *level = LevelScore {
            difficulty: row.get(base)?,
            score: row.get(base + 1)?,
            pgreat: row.get(base + 2)?,
            great: row.get(base + 3)?,
            miss: row.get(base + 4)?,
            clear_type: row.get(base + 5)?,
            dj_level: row.get(base + 6)?,
        };
    }
    Ok(IidxRecord {
        id: row.get(o)?,
        version: row.get(o + 1)?,
        title: row.get(o + 2)?,
        genre: row.get(o + 3)?,
        artist: row.get(o + 4)?,
        play_count: row.get(o + 5)?,
        play_type: row.get(o + 6)?,
        last_play_date: row.get(o + 7)?,
        levels,
    })
}

pub fn iidx_prepare_group(
    connection: &Connection,
    game: Game,
    import_date: i64,
    play_type: PlayType,
    version: Option<i32>,
) -> rusqlite::Result<String> {
    let bucket = day_bucket(import_date);
    let existing: Option<String> = connection
        .query_row(
            "SELECT id FROM iidx_import_group WHERE game = ?1 AND version IS ?2 AND import_date >= ?3 AND import_date < ?4
             ORDER BY import_date LIMIT 1",
            params![game.id(), version, bucket.start, bucket.next],
            |row| row.get(0),
        )
        .optional()?;
    if let Some(id) = existing {
        connection.execute(
            "DELETE FROM iidx_song_record WHERE group_id = ?1 AND play_type = ?2",
            params![id, play_type.value()],
        )?;
        return Ok(id);
    }
    let id = uuid::Uuid::new_v4().to_string();
    connection.execute(
        "INSERT INTO iidx_import_group (id, game, import_date, version) VALUES (?1, ?2, ?3, ?4)",
        params![id, game.id(), import_date, version],
    )?;
    Ok(id)
}

pub fn iidx_insert_records(connection: &Connection, group_id: &str, records: &[IidxRecord]) -> rusqlite::Result<()> {
    let columns = level_columns();
    let placeholders: Vec<String> = (1..=8 + columns.len()).map(|index| format!("?{index}")).collect();
    let sql = format!(
        "INSERT INTO iidx_song_record (group_id, version, title, genre, artist, play_count, play_type, last_play_date, {})
         VALUES ({})",
        columns.join(", "),
        placeholders.join(", ")
    );
    let mut statement = connection.prepare(&sql)?;
    for record in records {
        let mut values: Vec<rusqlite::types::Value> = vec![
            group_id.to_string().into(),
            record.version.clone().into(),
            record.title.clone().into(),
            record.genre.clone().into(),
            record.artist.clone().into(),
            (record.play_count as i64).into(),
            record.play_type.clone().into(),
            record.last_play_date.into(),
        ];
        for level in &record.levels {
            values.push((level.difficulty as i64).into());
            values.push((level.score as i64).into());
            values.push((level.pgreat as i64).into());
            values.push((level.great as i64).into());
            values.push((level.miss as i64).into());
            values.push(level.clear_type.clone().into());
            values.push(level.dj_level.clone().into());
        }
        statement.execute(params_from_iter(values))?;
    }
    Ok(())
}

pub fn iidx_groups(game: Game, version: Option<i32>) -> Vec<ImportGroup> {
    let connection = conn();
    let mut statement = connection
        .prepare(
            "SELECT id, import_date, version FROM iidx_import_group WHERE game = ?1 AND version IS ?2
             ORDER BY import_date DESC",
        )
        .unwrap();
    statement.query_map(params![game.id(), version], group_from).unwrap().flatten().collect()
}

pub fn iidx_records(group_id: &str, play_type: PlayType) -> Vec<IidxRecord> {
    let connection = conn();
    let sql = format!(
        "SELECT {} FROM iidx_song_record WHERE group_id = ?1 AND play_type = ?2 ORDER BY title",
        iidx_select()
    );
    let mut statement = connection.prepare(&sql).unwrap();
    statement.query_map(params![group_id, play_type.value()], iidx_record_from).unwrap().flatten().collect()
}

pub fn iidx_title_history(game: Game, version: Option<i32>, title: &str, play_type: PlayType) -> Vec<(i64, IidxRecord)> {
    let connection = conn();
    let sql = format!(
        "SELECT g.import_date, {} FROM iidx_song_record r JOIN iidx_import_group g ON r.group_id = g.id
         WHERE g.game = ?1 AND g.version IS ?2 AND r.title = ?3 AND r.play_type = ?4 ORDER BY g.import_date",
        iidx_select().split(", ").map(|column| format!("r.{column}")).collect::<Vec<_>>().join(", ")
    );
    let mut statement = connection.prepare(&sql).unwrap();
    statement
        .query_map(params![game.id(), version, title, play_type.value()], |row| {
            Ok((row.get(0)?, iidx_record_at(row, 1)?))
        })
        .unwrap()
        .flatten()
        .collect()
}

pub fn iidx_delete_group(group_id: &str) {
    let connection = conn();
    connection.execute("DELETE FROM iidx_song_record WHERE group_id = ?1", params![group_id]).ok();
    connection.execute("DELETE FROM iidx_import_group WHERE id = ?1", params![group_id]).ok();
}

pub fn iidx_replace_tower(connection: &Connection, entries: &[TowerEntry]) -> rusqlite::Result<()> {
    let mut statement = connection
        .prepare("INSERT OR REPLACE INTO iidx_tower_entry (play_date, key_count, scratch_count) VALUES (?1, ?2, ?3)")?;
    for entry in entries {
        statement.execute(params![entry.play_date, entry.key_count, entry.scratch_count])?;
    }
    Ok(())
}

pub fn iidx_tower_entries() -> Vec<TowerEntry> {
    let connection = conn();
    let mut statement = connection
        .prepare("SELECT play_date, key_count, scratch_count FROM iidx_tower_entry ORDER BY play_date DESC")
        .unwrap();
    statement
        .query_map([], |row| Ok(TowerEntry { play_date: row.get(0)?, key_count: row.get(1)?, scratch_count: row.get(2)? }))
        .unwrap()
        .flatten()
        .collect()
}

// MARK: Generic groups

pub fn prepare_group(connection: &Connection, table: &str, records: &str, import_date: i64, version: i32) -> rusqlite::Result<String> {
    let bucket = day_bucket(import_date);
    let existing: Option<String> = connection
        .query_row(
            &format!("SELECT id FROM {table} WHERE import_date >= ?1 AND import_date < ?2 LIMIT 1"),
            params![bucket.start, bucket.next],
            |row| row.get(0),
        )
        .optional()?;
    if let Some(id) = existing {
        connection.execute(&format!("DELETE FROM {records} WHERE group_id = ?1"), params![id])?;
        return Ok(id);
    }
    let id = uuid::Uuid::new_v4().to_string();
    connection.execute(
        &format!("INSERT INTO {table} (id, import_date, version) VALUES (?1, ?2, ?3)"),
        params![id, import_date, version],
    )?;
    Ok(id)
}

pub fn groups(table: &str) -> Vec<ImportGroup> {
    let connection = conn();
    let mut statement =
        connection.prepare(&format!("SELECT id, import_date, version FROM {table} ORDER BY import_date DESC")).unwrap();
    statement.query_map([], group_from).unwrap().flatten().collect()
}

pub fn delete_group(table: &str, records: &str, group_id: &str) {
    let connection = conn();
    connection.execute(&format!("DELETE FROM {records} WHERE group_id = ?1"), params![group_id]).ok();
    connection.execute(&format!("DELETE FROM {table} WHERE id = ?1"), params![group_id]).ok();
}

pub fn group_tables(game: Game) -> (&'static str, &'static str) {
    match game {
        Game::IidxArcade | Game::IidxInfinitas => ("iidx_import_group", "iidx_song_record"),
        Game::SoundVoltex => ("sdvx_import_group", "sdvx_song_record"),
        Game::PolarisChord => ("polaris_import_group", "polaris_song_record"),
        Game::Ddr => ("ddr_import_group", "ddr_song_record"),
        Game::Popn => ("popn_import_group", "popn_song_record"),
    }
}

pub fn delete_all(game: Game) {
    let connection = conn();
    match game {
        Game::IidxArcade | Game::IidxInfinitas => {
            connection
                .execute(
                    "DELETE FROM iidx_song_record WHERE group_id IN (SELECT id FROM iidx_import_group WHERE game = ?1)",
                    params![game.id()],
                )
                .ok();
            connection.execute("DELETE FROM iidx_import_group WHERE game = ?1", params![game.id()]).ok();
            if game == Game::IidxArcade {
                connection.execute("DELETE FROM iidx_tower_entry", []).ok();
            }
        }
        _ => {
            let (groups, records) = group_tables(game);
            connection.execute(&format!("DELETE FROM {records}"), []).ok();
            connection.execute(&format!("DELETE FROM {groups}"), []).ok();
        }
    }
}

// MARK: SDVX

#[derive(Clone, Debug, Default)]
pub struct SdvxRecord {
    pub id: i64,
    pub title: String,
    pub difficulty: String,
    pub level: String,
    pub clear_type: String,
    pub grade: String,
    pub high_score: i32,
    pub ex_score: i32,
    pub play_count: i32,
    pub clear_count: i32,
    pub ultimate_chain_count: i32,
    pub perfect_count: i32,
}

impl SdvxRecord {
    pub fn level_value(&self) -> f64 {
        self.level.parse().unwrap_or(0.0)
    }

    pub fn force(&self) -> i32 {
        super::types::sdvx::force(self.level_value(), self.high_score, &self.clear_type)
    }
}

pub fn sdvx_insert_records(connection: &Connection, group_id: &str, records: &[SdvxRecord]) -> rusqlite::Result<()> {
    let mut statement = connection.prepare(
        "INSERT INTO sdvx_song_record (group_id, title, difficulty, level, clear_type, grade, high_score, ex_score,
         play_count, clear_count, ultimate_chain_count, perfect_count) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12)",
    )?;
    for r in records {
        statement.execute(params![
            group_id, r.title, r.difficulty, r.level, r.clear_type, r.grade, r.high_score, r.ex_score, r.play_count,
            r.clear_count, r.ultimate_chain_count, r.perfect_count
        ])?;
    }
    Ok(())
}

pub fn sdvx_records(group_id: &str) -> Vec<SdvxRecord> {
    let connection = conn();
    let mut statement = connection
        .prepare(
            "SELECT id, title, difficulty, level, clear_type, grade, high_score, ex_score, play_count, clear_count,
             ultimate_chain_count, perfect_count FROM sdvx_song_record WHERE group_id = ?1 ORDER BY title",
        )
        .unwrap();
    statement
        .query_map(params![group_id], |row| {
            Ok(SdvxRecord {
                id: row.get(0)?,
                title: row.get(1)?,
                difficulty: row.get(2)?,
                level: row.get(3)?,
                clear_type: row.get(4)?,
                grade: row.get(5)?,
                high_score: row.get(6)?,
                ex_score: row.get(7)?,
                play_count: row.get(8)?,
                clear_count: row.get(9)?,
                ultimate_chain_count: row.get(10)?,
                perfect_count: row.get(11)?,
            })
        })
        .unwrap()
        .flatten()
        .collect()
}

pub fn score_history(sql: &str, values: &[&str]) -> Vec<(i64, f64)> {
    let connection = conn();
    let mut statement = connection.prepare(sql).unwrap();
    statement
        .query_map(params_from_iter(values.iter()), |row| {
            let date: i64 = row.get(0)?;
            let value = match row.get_ref(1)? {
                rusqlite::types::ValueRef::Integer(value) => value as f64,
                rusqlite::types::ValueRef::Real(value) => value,
                rusqlite::types::ValueRef::Text(text) => {
                    std::str::from_utf8(text).ok().and_then(|text| text.parse().ok()).unwrap_or(0.0)
                }
                _ => 0.0,
            };
            Ok((date, value))
        })
        .unwrap()
        .flatten()
        .collect()
}

pub fn sdvx_score_history(title: &str, difficulty: &str) -> Vec<(i64, f64)> {
    score_history(
        "SELECT g.import_date, r.high_score FROM sdvx_song_record r JOIN sdvx_import_group g ON r.group_id = g.id
         WHERE r.title = ?1 AND r.difficulty = ?2 AND r.high_score > 0 ORDER BY g.import_date",
        &[title, difficulty],
    )
}

pub fn sdvx_volforce_history() -> Vec<(i64, f64)> {
    let connection = conn();
    let mut statement = connection
        .prepare(
            "SELECT g.import_date, r.level, r.high_score, r.clear_type FROM sdvx_song_record r
             JOIN sdvx_import_group g ON r.group_id = g.id WHERE r.high_score > 0 ORDER BY g.import_date",
        )
        .unwrap();
    let rows: Vec<(i64, String, i32, String)> = statement
        .query_map([], |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?, row.get(3)?)))
        .unwrap()
        .flatten()
        .collect();
    let mut result: Vec<(i64, Vec<i32>)> = Vec::new();
    for (date, level, score, clear_type) in rows {
        let force = super::types::sdvx::force(level.parse().unwrap_or(0.0), score, &clear_type);
        match result.last_mut() {
            Some((last, forces)) if *last == date => forces.push(force),
            _ => result.push((date, vec![force])),
        }
    }
    result.into_iter().map(|(date, forces)| (date, super::types::sdvx::volforce_total(forces.into_iter()))).collect()
}

// MARK: Polaris Chord

#[derive(Clone, Debug, Default)]
pub struct PolarisRecord {
    pub id: i64,
    pub title: String,
    pub music_id: String,
    pub category: String,
    pub difficulty: String,
    pub level: String,
    pub achievement_rate: String,
    pub score: i32,
    pub clear_type: String,
    pub grade: String,
}

impl PolarisRecord {
    pub fn rate(&self) -> f64 {
        self.achievement_rate.parse().unwrap_or(0.0)
    }

    pub fn level_value(&self) -> f64 {
        self.level.trim_end_matches('+').parse::<f64>().unwrap_or(0.0) + if self.level.ends_with('+') { 0.5 } else { 0.0 }
    }
}

pub fn polaris_insert_records(connection: &Connection, group_id: &str, records: &[PolarisRecord]) -> rusqlite::Result<()> {
    let mut statement = connection.prepare(
        "INSERT INTO polaris_song_record (group_id, title, music_id, category, difficulty, level, achievement_rate,
         score, clear_type, grade) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10)",
    )?;
    for r in records {
        statement.execute(params![
            group_id, r.title, r.music_id, r.category, r.difficulty, r.level, r.achievement_rate, r.score,
            r.clear_type, r.grade
        ])?;
    }
    Ok(())
}

pub fn polaris_records(group_id: &str) -> Vec<PolarisRecord> {
    let connection = conn();
    let mut statement = connection
        .prepare(
            "SELECT id, title, music_id, category, difficulty, level, achievement_rate, score, clear_type, grade
             FROM polaris_song_record WHERE group_id = ?1 ORDER BY title",
        )
        .unwrap();
    statement
        .query_map(params![group_id], |row| {
            Ok(PolarisRecord {
                id: row.get(0)?,
                title: row.get(1)?,
                music_id: row.get(2)?,
                category: row.get(3)?,
                difficulty: row.get(4)?,
                level: row.get(5)?,
                achievement_rate: row.get(6)?,
                score: row.get(7)?,
                clear_type: row.get(8)?,
                grade: row.get(9)?,
            })
        })
        .unwrap()
        .flatten()
        .collect()
}

pub fn polaris_rate_history(title: &str, difficulty: &str) -> Vec<(i64, f64)> {
    score_history(
        "SELECT g.import_date, r.achievement_rate FROM polaris_song_record r JOIN polaris_import_group g
         ON r.group_id = g.id WHERE r.title = ?1 AND r.difficulty = ?2 AND r.achievement_rate != ''
         ORDER BY g.import_date",
        &[title, difficulty],
    )
}

// MARK: pop'n music

#[derive(Clone, Debug, Default)]
pub struct PopnRecord {
    pub id: i64,
    pub title: String,
    pub genre: String,
    pub artist: String,
    pub difficulty: String,
    pub level: i32,
    pub score: i32,
    pub medal: String,
    pub rank: String,
}

impl PopnRecord {
    pub fn clear_type(&self) -> &'static str {
        super::types::popn::medal_clear_type(&self.medal)
    }

    pub fn played(&self) -> bool {
        self.medal != "none"
    }

    pub fn class_point(&self) -> f64 {
        super::types::popn::class_point(self.level, self.score, &self.medal)
    }
}

pub fn popn_insert_records(connection: &Connection, group_id: &str, records: &[PopnRecord]) -> rusqlite::Result<()> {
    let mut statement = connection.prepare(
        "INSERT INTO popn_song_record (group_id, title, genre, artist, difficulty, level, score, medal, rank)
         VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9)",
    )?;
    for r in records {
        statement.execute(params![group_id, r.title, r.genre, r.artist, r.difficulty, r.level, r.score, r.medal, r.rank])?;
    }
    Ok(())
}

pub fn popn_records(group_id: &str) -> Vec<PopnRecord> {
    let connection = conn();
    let mut statement = connection
        .prepare(
            "SELECT id, title, genre, artist, difficulty, level, score, medal, rank
             FROM popn_song_record WHERE group_id = ?1 ORDER BY title",
        )
        .unwrap();
    statement
        .query_map(params![group_id], |row| {
            Ok(PopnRecord {
                id: row.get(0)?,
                title: row.get(1)?,
                genre: row.get(2)?,
                artist: row.get(3)?,
                difficulty: row.get(4)?,
                level: row.get(5)?,
                score: row.get(6)?,
                medal: row.get(7)?,
                rank: row.get(8)?,
            })
        })
        .unwrap()
        .flatten()
        .collect()
}

pub fn popn_score_history(title: &str, genre: &str, difficulty: &str, level: i32) -> Vec<(i64, f64)> {
    score_history(
        "SELECT g.import_date, r.score FROM popn_song_record r JOIN popn_import_group g
         ON r.group_id = g.id WHERE r.title = ?1 AND r.genre = ?2 AND r.difficulty = ?3 AND r.level = ?4 AND r.medal != 'none'
         ORDER BY g.import_date",
        &[title, genre, difficulty, &level.to_string()],
    )
}

// MARK: DDR

#[derive(Clone, Debug, Default)]
pub struct DdrRecord {
    pub id: i64,
    pub song_index: String,
    pub title: String,
    pub style: String,
    pub difficulty: String,
    pub level: i32,
    pub score: i32,
    pub rank: String,
    pub clear_kind: String,
    pub flare_skill: i32,
    pub flare_rank: String,
    pub jacket_path: String,
}

pub fn ddr_insert_records(connection: &Connection, group_id: &str, records: &[DdrRecord]) -> rusqlite::Result<()> {
    let mut statement = connection.prepare(
        "INSERT INTO ddr_song_record (group_id, song_index, title, style, difficulty, level, score, rank, clear_kind,
         flare_skill, flare_rank, jacket_path) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12)",
    )?;
    for r in records {
        statement.execute(params![
            group_id, r.song_index, r.title, r.style, r.difficulty, r.level, r.score, r.rank, r.clear_kind,
            r.flare_skill, r.flare_rank, r.jacket_path
        ])?;
    }
    Ok(())
}

pub fn ddr_records(group_id: &str, style: &str) -> Vec<DdrRecord> {
    let connection = conn();
    let mut statement = connection
        .prepare(
            "SELECT id, song_index, title, style, difficulty, level, score, rank, clear_kind, flare_skill, flare_rank,
             jacket_path FROM ddr_song_record WHERE group_id = ?1 AND style = ?2 ORDER BY title",
        )
        .unwrap();
    statement
        .query_map(params![group_id, style], |row| {
            Ok(DdrRecord {
                id: row.get(0)?,
                song_index: row.get(1)?,
                title: row.get(2)?,
                style: row.get(3)?,
                difficulty: row.get(4)?,
                level: row.get(5)?,
                score: row.get(6)?,
                rank: row.get(7)?,
                clear_kind: row.get(8)?,
                flare_skill: row.get(9)?,
                flare_rank: row.get(10)?,
                jacket_path: row.get(11)?,
            })
        })
        .unwrap()
        .flatten()
        .collect()
}

pub fn ddr_score_history(song_index: &str, style: &str, difficulty: &str) -> Vec<(i64, f64)> {
    score_history(
        "SELECT g.import_date, r.score FROM ddr_song_record r JOIN ddr_import_group g ON r.group_id = g.id
         WHERE r.song_index = ?1 AND r.style = ?2 AND r.difficulty = ?3 AND r.score > 0 ORDER BY g.import_date",
        &[song_index, style, difficulty],
    )
}

pub fn ddr_flare_rows(style: &str) -> Vec<(i64, String, i32)> {
    let connection = conn();
    let mut statement = connection
        .prepare(
            "SELECT g.import_date, r.title, r.flare_skill FROM ddr_song_record r JOIN ddr_import_group g
             ON r.group_id = g.id WHERE r.style = ?1 AND r.flare_skill > 0 ORDER BY g.import_date",
        )
        .unwrap();
    statement.query_map(params![style], |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?))).unwrap().flatten().collect()
}

// MARK: External data

#[derive(Clone, Debug, Default)]
pub struct IidxSong {
    pub title: String,
    pub title_compact: String,
    pub time: String,
    pub sp_notes: [i32; 5],
    pub dp_notes: [i32; 5],
    pub sp_levels: [i32; 5],
    pub dp_levels: [i32; 5],
}

impl IidxSong {
    pub fn notes(&self, play_type: PlayType, level: IidxLevel) -> Option<i32> {
        let value = match play_type {
            PlayType::Single => self.sp_notes[level.index()],
            PlayType::Double => self.dp_notes[level.index()],
        };
        (value > 0).then_some(value)
    }

    pub fn difficulty(&self, play_type: PlayType, level: IidxLevel) -> Option<i32> {
        let value = match play_type {
            PlayType::Single => self.sp_levels[level.index()],
            PlayType::Double => self.dp_levels[level.index()],
        };
        (value > 0).then_some(value)
    }
}

pub fn replace_iidx_songs(songs: &[IidxSong]) -> rusqlite::Result<()> {
    let mut connection = conn();
    let transaction = connection.transaction()?;
    transaction.execute("DELETE FROM iidx_song", [])?;
    {
        let mut statement = transaction.prepare(
            "INSERT OR REPLACE INTO iidx_song (title_compact, title, time, sp_notes, dp_notes, sp_levels, dp_levels)
             VALUES (?1,?2,?3,?4,?5,?6,?7)",
        )?;
        for song in songs {
            statement.execute(params![
                song.title_compact,
                song.title,
                song.time,
                joined_ints(&song.sp_notes),
                joined_ints(&song.dp_notes),
                joined_ints(&song.sp_levels),
                joined_ints(&song.dp_levels)
            ])?;
        }
    }
    transaction.commit()
}

pub fn iidx_songs() -> Vec<IidxSong> {
    let connection = conn();
    let mut statement = connection
        .prepare("SELECT title_compact, title, time, sp_notes, dp_notes, sp_levels, dp_levels FROM iidx_song")
        .unwrap();
    statement
        .query_map([], |row| {
            Ok(IidxSong {
                title_compact: row.get(0)?,
                title: row.get(1)?,
                time: row.get(2)?,
                sp_notes: split_ints(&row.get::<_, String>(3)?),
                dp_notes: split_ints(&row.get::<_, String>(4)?),
                sp_levels: split_ints(&row.get::<_, String>(5)?),
                dp_levels: split_ints(&row.get::<_, String>(6)?),
            })
        })
        .unwrap()
        .flatten()
        .collect()
}

#[derive(Clone, Debug, Default)]
pub struct TextageChart {
    pub tag: String,
    pub version: i32,
    pub title: String,
    pub title_compact: String,
    pub sp_levels: [i32; 5],
    pub dp_levels: [i32; 5],
}

pub fn replace_textage_charts(charts: &[TextageChart]) -> rusqlite::Result<()> {
    replace_chart_index("textage_chart", charts)
}

pub fn replace_chart_viewer_charts(charts: &[TextageChart]) -> rusqlite::Result<()> {
    replace_chart_index("chart_viewer_chart", charts)
}

pub fn textage_charts() -> Vec<TextageChart> {
    chart_index("textage_chart")
}

pub fn chart_viewer_charts() -> Vec<TextageChart> {
    chart_index("chart_viewer_chart")
}

fn replace_chart_index(table: &str, charts: &[TextageChart]) -> rusqlite::Result<()> {
    let mut connection = conn();
    let transaction = connection.transaction()?;
    transaction.execute(&format!("DELETE FROM {table}"), [])?;
    {
        let mut statement = transaction.prepare(&format!(
            "INSERT OR IGNORE INTO {table} (title_compact, tag, version, title, sp_levels, dp_levels)
             VALUES (?1,?2,?3,?4,?5,?6)"
        ))?;
        for chart in charts {
            statement.execute(params![
                chart.title_compact,
                chart.tag,
                chart.version,
                chart.title,
                joined_ints(&chart.sp_levels),
                joined_ints(&chart.dp_levels)
            ])?;
        }
    }
    transaction.commit()
}

fn chart_index(table: &str) -> Vec<TextageChart> {
    let connection = conn();
    let mut statement =
        connection.prepare(&format!("SELECT title_compact, tag, version, title, sp_levels, dp_levels FROM {table}")).unwrap();
    statement
        .query_map([], |row| {
            Ok(TextageChart {
                title_compact: row.get(0)?,
                tag: row.get(1)?,
                version: row.get(2)?,
                title: row.get(3)?,
                sp_levels: split_ints(&row.get::<_, String>(4)?),
                dp_levels: split_ints(&row.get::<_, String>(5)?),
            })
        })
        .unwrap()
        .flatten()
        .collect()
}

#[derive(Clone, Debug, Default)]
pub struct DdrSongMeta {
    pub title: String,
    pub title_compact: String,
    pub version: i32,
    pub sp_levels: [i32; 5],
    pub dp_levels: [i32; 5],
}

impl DdrSongMeta {
    pub fn level(&self, style: &str, difficulty: &str) -> i32 {
        let index = super::types::ddr::difficulty_index(difficulty);
        if index >= 5 {
            return 0;
        }
        if style == "DOUBLE" { self.dp_levels[index] } else { self.sp_levels[index] }
    }
}

pub fn replace_ddr_song_metas(metas: &[DdrSongMeta]) -> rusqlite::Result<()> {
    let mut connection = conn();
    let transaction = connection.transaction()?;
    transaction.execute("DELETE FROM ddr_song_meta", [])?;
    {
        let mut statement = transaction.prepare(
            "INSERT OR REPLACE INTO ddr_song_meta (title_compact, title, version, sp_levels, dp_levels)
             VALUES (?1,?2,?3,?4,?5)",
        )?;
        for meta in metas {
            statement.execute(params![
                meta.title_compact,
                meta.title,
                meta.version,
                joined_ints(&meta.sp_levels),
                joined_ints(&meta.dp_levels)
            ])?;
        }
    }
    transaction.commit()
}

pub fn ddr_song_metas() -> Vec<DdrSongMeta> {
    let connection = conn();
    let mut statement =
        connection.prepare("SELECT title_compact, title, version, sp_levels, dp_levels FROM ddr_song_meta").unwrap();
    statement
        .query_map([], |row| {
            Ok(DdrSongMeta {
                title_compact: row.get(0)?,
                title: row.get(1)?,
                version: row.get(2)?,
                sp_levels: split_ints(&row.get::<_, String>(3)?),
                dp_levels: split_ints(&row.get::<_, String>(4)?),
            })
        })
        .unwrap()
        .flatten()
        .collect()
}

#[derive(Clone, Debug, Default)]
pub struct SdvxInChart {
    pub code: String,
    pub slot: String,
    pub title: String,
    pub title_compact: String,
    pub level: i32,
}

impl SdvxInChart {
    pub fn page_url(&self) -> String {
        let folder: String = self.code.chars().take(2).collect();
        format!("https://sdvx.in/{folder}/{}{}.htm", self.code, self.slot)
    }
}

pub fn replace_sdvx_in_charts(charts: &[SdvxInChart]) -> rusqlite::Result<()> {
    let mut connection = conn();
    let transaction = connection.transaction()?;
    transaction.execute("DELETE FROM sdvx_in_chart", [])?;
    {
        let mut statement = transaction.prepare(
            "INSERT OR IGNORE INTO sdvx_in_chart (code, slot, title, title_compact, level) VALUES (?1,?2,?3,?4,?5)",
        )?;
        for chart in charts {
            statement.execute(params![chart.code, chart.slot, chart.title, chart.title_compact, chart.level])?;
        }
    }
    transaction.commit()
}

pub fn sdvx_in_charts() -> Vec<SdvxInChart> {
    let connection = conn();
    let Ok(mut statement) = connection.prepare("SELECT code, slot, title, title_compact, level FROM sdvx_in_chart ORDER BY id") else {
        return Vec::new();
    };
    statement
        .query_map([], |row| {
            Ok(SdvxInChart { code: row.get(0)?, slot: row.get(1)?, title: row.get(2)?, title_compact: row.get(3)?, level: row.get(4)? })
        })
        .map(|rows| rows.flatten().collect())
        .unwrap_or_default()
}

pub fn sdvx_in_chart(title_compact: &str, slot: &str) -> Option<SdvxInChart> {
    conn()
        .query_row(
            "SELECT code, slot, title, title_compact, level FROM sdvx_in_chart WHERE title_compact = ?1 AND slot = ?2",
            params![title_compact, slot],
            |row| {
                Ok(SdvxInChart {
                    code: row.get(0)?,
                    slot: row.get(1)?,
                    title: row.get(2)?,
                    title_compact: row.get(3)?,
                    level: row.get(4)?,
                })
            },
        )
        .optional()
        .ok()
        .flatten()
}

#[derive(Clone, Debug, Default)]
pub struct NotesRadar {
    pub title: String,
    pub title_compact: String,
    pub play_type: String,
    pub difficulty: i32,
    pub note_count: i32,
    pub values: [f64; 6],
}

pub fn replace_notes_radar(play_type: &str, entries: &[NotesRadar]) -> rusqlite::Result<()> {
    let mut connection = conn();
    let transaction = connection.transaction()?;
    transaction.execute("DELETE FROM notes_radar WHERE play_type = ?1", params![play_type])?;
    {
        let mut statement = transaction.prepare(
            "INSERT OR REPLACE INTO notes_radar (title, title_compact, play_type, difficulty, note_count, notes, chord,
             peak, charge, scratch, soflan) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11)",
        )?;
        for e in entries {
            statement.execute(params![
                e.title, e.title_compact, e.play_type, e.difficulty, e.note_count, e.values[0], e.values[1],
                e.values[2], e.values[3], e.values[4], e.values[5]
            ])?;
        }
    }
    transaction.commit()
}

pub fn notes_radar(title_compact: &str, play_type: &str) -> Vec<NotesRadar> {
    let connection = conn();
    let mut statement = connection
        .prepare(
            "SELECT title, title_compact, play_type, difficulty, note_count, notes, chord, peak, charge, scratch, soflan
             FROM notes_radar WHERE title_compact = ?1 AND play_type = ?2",
        )
        .unwrap();
    statement
        .query_map(params![title_compact, play_type], |row| {
            Ok(NotesRadar {
                title: row.get(0)?,
                title_compact: row.get(1)?,
                play_type: row.get(2)?,
                difficulty: row.get(3)?,
                note_count: row.get(4)?,
                values: [row.get(5)?, row.get(6)?, row.get(7)?, row.get(8)?, row.get(9)?, row.get(10)?],
            })
        })
        .unwrap()
        .flatten()
        .collect()
}

pub fn table_count(table: &str) -> i64 {
    conn().query_row(&format!("SELECT COUNT(*) FROM {table}"), [], |row| row.get(0)).unwrap_or(0)
}

pub fn clear_table(table: &str) {
    conn().execute(&format!("DELETE FROM {table}"), []).ok();
}

pub fn chart_note(key: &str) -> String {
    conn()
        .query_row("SELECT body FROM chart_note WHERE chart_key = ?1", params![key], |row| row.get(0))
        .optional()
        .ok()
        .flatten()
        .unwrap_or_default()
}

pub fn set_chart_note(key: &str, body: &str) {
    let connection = conn();
    if body.trim().is_empty() {
        connection.execute("DELETE FROM chart_note WHERE chart_key = ?1", params![key]).ok();
    } else {
        connection
            .execute(
                "INSERT OR REPLACE INTO chart_note (chart_key, body, updated) VALUES (?1, ?2, ?3)",
                params![key, body, now()],
            )
            .ok();
    }
}
