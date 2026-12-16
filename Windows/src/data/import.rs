use super::csv::{self, Row};
use super::db::{self, DdrRecord, IidxRecord, IidxSong, LevelScore, PolarisRecord, PopnRecord, SdvxRecord, TowerEntry};
use super::text::{compact, ddr_compact, title_key};
use super::types::{Game, IidxLevel, PlayType, ddr, iidx, polaris, popn};
use chrono::{Local, NaiveDate, NaiveDateTime, TimeZone};
use crate::settings;
use serde::Deserialize;
use std::collections::HashMap;

pub struct ChartLookup {
    songs: HashMap<String, IidxSong>,
    textage: HashMap<String, db::TextageChart>,
    chart_viewer: HashMap<String, db::TextageChart>,
}

impl ChartLookup {
    pub fn load() -> Self {
        Self {
            songs: db::iidx_songs().into_iter().map(|song| (song.title_compact.clone(), song)).collect(),
            textage: db::textage_charts().into_iter().map(|chart| (chart.title_compact.clone(), chart)).collect(),
            chart_viewer: db::chart_viewer_charts().into_iter().map(|chart| (chart.title_compact.clone(), chart)).collect(),
        }
    }

    pub fn song(&self, title: &str) -> Option<&IidxSong> {
        self.songs.get(&compact(title))
    }

    pub fn note_count(&self, title: &str, play_type: PlayType, level: IidxLevel) -> Option<i32> {
        self.song(title).and_then(|song| song.notes(play_type, level))
    }

    pub fn difficulty(&self, title: &str, play_type: PlayType, level: IidxLevel) -> Option<i32> {
        let key = compact(title);
        if let Some(value) = self.songs.get(&key).and_then(|song| song.difficulty(play_type, level)) {
            return Some(value);
        }
        self.textage.get(&key).and_then(|chart| {
            let value = match play_type {
                PlayType::Single => chart.sp_levels[level.index()],
                PlayType::Double => chart.dp_levels[level.index()],
            };
            (value > 0).then_some(value)
        })
    }

    pub fn textage(&self, title: &str) -> Option<&db::TextageChart> {
        self.textage.get(&compact(title))
    }

    pub fn chart_viewer(&self, title: &str) -> Option<&db::TextageChart> {
        self.chart_viewer.get(&compact(title))
    }

    fn enrich(&self, record: &mut IidxRecord, play_type: PlayType) {
        for level in IidxLevel::ALL {
            let title = record.title.clone();
            let slot = &mut record.levels[level.index()];
            if slot.difficulty == 0 {
                if let Some(difficulty) = self.difficulty(&title, play_type, level) {
                    slot.difficulty = difficulty;
                }
            }
            if slot.dj_level == "---" || slot.dj_level.is_empty() {
                slot.dj_level =
                    iidx::dj_level_for(slot.score, &slot.clear_type, self.note_count(&title, play_type, level)).into();
            }
        }
    }
}

fn parse_last_play(value: &str) -> Option<i64> {
    let parsed = NaiveDateTime::parse_from_str(value, "%Y-%m-%d %H:%M").ok()?;
    Local.from_local_datetime(&parsed).earliest().map(|date| date.timestamp())
}

fn iidx_record(row: &Row, play_type: PlayType) -> Option<IidxRecord> {
    let title = row.get("タイトル")?.clone();
    let play_count = match row.get("プレー回数") {
        Some(value) => value.parse().unwrap_or(0),
        None => IidxLevel::ALL.iter().map(|level| csv::int(row, &format!("{} プレー回数", level.name()))).sum(),
    };
    let last_play_date = match row.get("最終プレー日時") {
        Some(value) => parse_last_play(value).unwrap_or(0),
        None => IidxLevel::ALL
            .iter()
            .filter_map(|level| row.get(&format!("{} 最終プレー日時", level.name())))
            .filter_map(|value| parse_last_play(value))
            .max()
            .unwrap_or(0),
    };
    let mut levels: [LevelScore; 5] = Default::default();
    for level in IidxLevel::ALL {
        let prefix = level.name();
        levels[level.index()] = LevelScore {
            difficulty: csv::int(row, &format!("{prefix} 難易度")),
            score: csv::int(row, &format!("{prefix} スコア")),
            pgreat: csv::int(row, &format!("{prefix} PGreat")),
            great: csv::int(row, &format!("{prefix} Great")),
            miss: csv::int(row, &format!("{prefix} ミスカウント")),
            clear_type: csv::text_or(row, &format!("{prefix} クリアタイプ"), "NO PLAY"),
            dj_level: csv::text_or(row, &format!("{prefix} DJ LEVEL"), "---"),
        };
    }
    Some(IidxRecord {
        id: 0,
        version: csv::text(row, "バージョン"),
        title,
        genre: csv::text(row, "ジャンル"),
        artist: csv::text(row, "アーティスト"),
        play_count,
        play_type: play_type.value().into(),
        last_play_date,
        levels,
    })
}

pub fn is_iidx_csv(csv: &str) -> bool {
    csv.contains("タイトル") && csv.contains("クリアタイプ")
}

pub fn is_tower_csv(csv: &str) -> bool {
    csv.contains("プレー日") && csv.contains("鍵盤")
}

pub fn is_sdvx_csv(csv: &str) -> bool {
    csv.contains("楽曲名")
}

pub fn import_iidx_csv(game: Game, csv: &str, import_date: i64, play_type: PlayType, version: i32) -> usize {
    let rows = csv::keyed_rows(csv);
    if rows.is_empty() {
        return 0;
    }
    let lookup = (game == Game::IidxInfinitas).then(ChartLookup::load);
    let mut records: Vec<IidxRecord> = rows.iter().filter_map(|row| iidx_record(row, play_type)).collect();
    if let Some(lookup) = &lookup {
        for record in &mut records {
            lookup.enrich(record, play_type);
        }
    }
    let version = (game == Game::IidxArcade).then_some(version);
    let mut connection = db::conn();
    let Ok(transaction) = connection.transaction() else { return 0 };
    let Ok(group_id) = db::iidx_prepare_group(&transaction, game, import_date, play_type, version) else { return 0 };
    if db::iidx_insert_records(&transaction, &group_id, &records).is_err() {
        return 0;
    }
    transaction.commit().ok();
    records.len()
}

pub fn refresh_infinitas_chart_data() {
    let lookup = ChartLookup::load();
    for group in db::iidx_groups(Game::IidxInfinitas, None) {
        for play_type in [PlayType::Single, PlayType::Double] {
            let mut records = db::iidx_records(&group.id, play_type);
            if records.is_empty() {
                continue;
            }
            for record in &mut records {
                lookup.enrich(record, play_type);
            }
            let mut connection = db::conn();
            let Ok(transaction) = connection.transaction() else { continue };
            transaction
                .execute(
                    "DELETE FROM iidx_song_record WHERE group_id = ?1 AND play_type = ?2",
                    rusqlite::params![group.id, play_type.value()],
                )
                .ok();
            db::iidx_insert_records(&transaction, &group.id, &records).ok();
            transaction.commit().ok();
        }
    }
}

pub fn import_tower_csv(csv: &str) -> usize {
    let entries: Vec<TowerEntry> = csv::keyed_rows(csv)
        .iter()
        .filter_map(|row| {
            let date = NaiveDate::parse_from_str(row.get("プレー日")?, "%Y/%m/%d").ok()?;
            Some(TowerEntry {
                play_date: db::start_of_day(date),
                key_count: row.get("鍵盤")?.parse().ok()?,
                scratch_count: row.get("スクラッチ")?.parse().ok()?,
            })
        })
        .collect();
    if entries.is_empty() {
        return 0;
    }
    let mut connection = db::conn();
    let Ok(transaction) = connection.transaction() else { return 0 };
    db::iidx_replace_tower(&transaction, &entries).ok();
    transaction.commit().ok();
    entries.len()
}

pub fn import_sdvx_csv(csv: &str, import_date: i64, version: i32) -> usize {
    if !is_sdvx_csv(csv) {
        return 0;
    }
    let records: Vec<SdvxRecord> = csv::keyed_rows(csv)
        .iter()
        .filter_map(|row| {
            let title = row.get("楽曲名")?.clone();
            Some(SdvxRecord {
                id: 0,
                title,
                difficulty: csv::text(row, "難易度"),
                level: csv::text(row, "楽曲レベル"),
                clear_type: csv::text_or(row, "クリアランク", "NO PLAY"),
                grade: csv::text_or(row, "スコアグレード", "---"),
                high_score: csv::int(row, "ハイスコア"),
                ex_score: csv::int(row, "EXスコア"),
                play_count: csv::int(row, "プレー回数"),
                clear_count: csv::int(row, "クリア回数"),
                ultimate_chain_count: csv::int(row, "ULTIMATE CHAIN"),
                perfect_count: csv::int(row, "PERFECT"),
            })
        })
        .collect();
    if records.is_empty() {
        return 0;
    }
    let mut connection = db::conn();
    let Ok(transaction) = connection.transaction() else { return 0 };
    let Ok(group_id) = db::prepare_group(&transaction, "sdvx_import_group", "sdvx_song_record", import_date, version)
    else {
        return 0;
    };
    db::sdvx_insert_records(&transaction, &group_id, &records).ok();
    transaction.commit().ok();
    records.len()
}

fn loose_int(value: &serde_json::Value) -> i64 {
    match value {
        serde_json::Value::Number(number) => number.as_i64().or_else(|| number.as_f64().map(|f| f as i64)).unwrap_or(0),
        serde_json::Value::String(text) => text
            .parse::<i64>()
            .ok()
            .or_else(|| text.parse::<f64>().ok().map(|f| f as i64))
            .or_else(|| text.chars().filter(char::is_ascii_digit).collect::<String>().parse().ok())
            .unwrap_or(0),
        _ => 0,
    }
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct PolarisRow {
    #[serde(rename = "musicID")]
    music_id: String,
    title: String,
    category: String,
    difficulty: serde_json::Value,
    level: String,
    rate: serde_json::Value,
    score: serde_json::Value,
    #[serde(rename = "clearStatus")]
    clear_status: serde_json::Value,
}

pub fn import_polaris_json(payload: &str, import_date: i64) -> usize {
    let Ok(rows) = serde_json::from_str::<Vec<PolarisRow>>(payload) else { return 0 };
    let records: Vec<PolarisRecord> = rows
        .into_iter()
        .filter(|row| !row.title.is_empty())
        .map(|row| {
            let rate = loose_int(&row.rate);
            PolarisRecord {
                id: 0,
                title: row.title,
                music_id: row.music_id,
                category: row.category,
                difficulty: polaris::difficulty_from_code(loose_int(&row.difficulty)).into(),
                level: row.level,
                achievement_rate: if rate > 0 { format!("{:.2}", rate as f64 / 100.0) } else { String::new() },
                score: loose_int(&row.score) as i32,
                clear_type: polaris::clear_from_status(loose_int(&row.clear_status)).into(),
                grade: polaris::grade_for_rate(rate).into(),
            }
        })
        .collect();
    if records.is_empty() {
        return 0;
    }
    let mut connection = db::conn();
    let Ok(transaction) = connection.transaction() else { return 0 };
    let Ok(group_id) = db::prepare_group(&transaction, "polaris_import_group", "polaris_song_record", import_date, 1)
    else {
        return 0;
    };
    db::polaris_insert_records(&transaction, &group_id, &records).ok();
    transaction.commit().ok();
    records.len()
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct PopnProfile {
    name: String,
    #[serde(rename = "popnClass")]
    popn_class: String,
    #[serde(rename = "popnClassIcon")]
    popn_class_icon: String,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct PopnRow {
    title: String,
    genre: String,
    artist: String,
    difficulty: String,
    level: serde_json::Value,
    score: serde_json::Value,
    medal: String,
    rank: String,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct PopnPayload {
    profile: PopnProfile,
    rows: Vec<PopnRow>,
}

pub fn import_popn_json(payload: &str, import_date: i64) -> usize {
    let Ok(payload) = serde_json::from_str::<PopnPayload>(payload) else { return 0 };
    let records: Vec<PopnRecord> = payload
        .rows
        .into_iter()
        .filter_map(|row| {
            let difficulty = popn::difficulty_from_label(&row.difficulty);
            if row.title.is_empty() || difficulty.is_empty() {
                return None;
            }
            Some(PopnRecord {
                id: 0,
                title: row.title,
                genre: row.genre,
                artist: row.artist,
                difficulty: difficulty.into(),
                level: loose_int(&row.level) as i32,
                score: loose_int(&row.score) as i32,
                medal: popn::medal_code(&row.medal).into(),
                rank: popn::rank_from_code(&row.rank).into(),
            })
        })
        .collect();
    if records.is_empty() {
        return 0;
    }
    for (key, value) in [
        ("PopnProfile.PlayerName", payload.profile.name.trim()),
        ("PopnProfile.PopnClass", payload.profile.popn_class.trim()),
        ("PopnProfile.PopnClassIconURL", payload.profile.popn_class_icon.trim()),
    ] {
        if !value.is_empty() {
            settings::set_string(key, value);
        }
    }
    let mut connection = db::conn();
    let Ok(transaction) = connection.transaction() else { return 0 };
    let Ok(group_id) =
        db::prepare_group(&transaction, "popn_import_group", "popn_song_record", import_date, popn::VERSION)
    else {
        return 0;
    };
    db::popn_insert_records(&transaction, &group_id, &records).ok();
    transaction.commit().ok();
    records.len()
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct DdrRow {
    #[serde(rename = "songIndex")]
    song_index: String,
    title: String,
    jacket: String,
    style: String,
    difficulty: String,
    score: String,
    rank: String,
    #[serde(rename = "clearKind")]
    clear_kind: String,
    #[serde(rename = "flareSkill")]
    flare_skill: String,
    #[serde(rename = "flareRank")]
    flare_rank: String,
}

fn stripped_stem(value: &str, prefix: &str) -> String {
    let stem = value.strip_prefix(prefix).unwrap_or(value);
    if stem == "none" || stem == "nodisp" { String::new() } else { stem.to_string() }
}

fn digits(value: &str) -> i32 {
    value.chars().filter(char::is_ascii_digit).collect::<String>().parse().unwrap_or(0)
}

pub fn import_ddr_json(payload: &str, import_date: i64) -> usize {
    let Ok(rows) = serde_json::from_str::<Vec<DdrRow>>(payload) else { return 0 };
    let records: Vec<DdrRecord> = rows
        .into_iter()
        .filter(|row| !row.song_index.is_empty() && !row.title.is_empty())
        .map(|row| DdrRecord {
            id: 0,
            song_index: row.song_index,
            title: row.title,
            style: if row.style == "DOUBLE" { "DOUBLE".into() } else { "SINGLE".into() },
            difficulty: if ddr::DIFFICULTIES.contains(&row.difficulty.as_str()) { row.difficulty } else { String::new() },
            level: 0,
            score: digits(&row.score),
            rank: stripped_stem(&row.rank, "rank_s_"),
            clear_kind: stripped_stem(&row.clear_kind, "cl_"),
            flare_skill: digits(&row.flare_skill),
            flare_rank: stripped_stem(&row.flare_rank, "flare_"),
            jacket_path: row.jacket,
        })
        .collect();
    if records.is_empty() {
        return 0;
    }
    let mut connection = db::conn();
    let Ok(transaction) = connection.transaction() else { return 0 };
    let Ok(group_id) = db::prepare_group(&transaction, "ddr_import_group", "ddr_song_record", import_date, 1) else {
        return 0;
    };
    db::ddr_insert_records(&transaction, &group_id, &records).ok();
    transaction.commit().ok();
    records.len()
}

pub struct DdrMetaIndex {
    by_compact: HashMap<String, db::DdrSongMeta>,
    by_key: HashMap<String, String>,
}

impl DdrMetaIndex {
    pub fn load() -> Self {
        let metas = db::ddr_song_metas();
        let by_key = metas.iter().map(|meta| (title_key(&meta.title), meta.title_compact.clone())).collect();
        Self { by_compact: metas.into_iter().map(|meta| (meta.title_compact.clone(), meta)).collect(), by_key }
    }

    pub fn is_empty(&self) -> bool {
        self.by_compact.is_empty()
    }

    pub fn meta(&self, title: &str) -> Option<&db::DdrSongMeta> {
        self.by_compact
            .get(&ddr_compact(title))
            .or_else(|| self.by_key.get(&title_key(title)).and_then(|compact| self.by_compact.get(compact)))
    }

    pub fn apply(&self, records: &mut [DdrRecord]) {
        if self.is_empty() {
            return;
        }
        for record in records {
            if let Some(meta) = self.meta(&record.title) {
                let level = meta.level(&record.style, &record.difficulty);
                if level > 0 {
                    record.level = level;
                }
            }
        }
    }

    pub fn version(&self, title: &str) -> i32 {
        self.meta(title).map(|meta| meta.version).unwrap_or(0)
    }

    pub fn metas(&self) -> impl Iterator<Item = &db::DdrSongMeta> {
        self.by_compact.values()
    }
}
