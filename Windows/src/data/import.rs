use super::csv::{self, Row};
use super::db::{self, DdrRecord, IidxRecord, IidxSong, LevelScore, PolarisRecord, SdvxRecord, TowerEntry};
use super::text::{compact, ddr_compact, title_key};
use super::types::{Game, IidxLevel, PlayType, ddr, iidx, polaris};
use chrono::{Local, NaiveDate, NaiveDateTime, TimeZone};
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

const REQUIRED_IIDX_HEADERS: [&str; 7] = [
    "タイトル",
    "NORMAL スコア",
    "NORMAL クリアタイプ",
    "HYPER スコア",
    "HYPER クリアタイプ",
    "ANOTHER スコア",
    "ANOTHER クリアタイプ",
];

const REQUIRED_IIDX_SCORE_LEVELS: [&str; 3] = ["NORMAL", "HYPER", "ANOTHER"];

const REQUIRED_TOWER_HEADERS: [&str; 3] = ["プレー日", "鍵盤", "スクラッチ"];

const REQUIRED_SDVX_HEADERS: [&str; 5] = ["楽曲名", "難易度", "楽曲レベル", "クリアランク", "ハイスコア"];

fn has_headers(headers: &std::collections::HashSet<String>, required: &[&str]) -> bool {
    required.iter().all(|header| headers.contains(*header))
}

fn iidx_record(row: &Row, play_type: PlayType) -> Option<IidxRecord> {
    let title = row.get("タイトル").filter(|value| !value.is_empty())?.clone();
    for level in REQUIRED_IIDX_SCORE_LEVELS {
        let score = row.get(&format!("{level} スコア")).and_then(|value| value.parse::<i32>().ok())?;
        if score < 0 {
            return None;
        }
        row.get(&format!("{level} クリアタイプ")).filter(|value| !value.is_empty())?;
    }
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
    has_headers(&csv::parse(csv).headers, &REQUIRED_IIDX_HEADERS)
}

pub fn is_tower_csv(csv: &str) -> bool {
    has_headers(&csv::parse(csv).headers, &REQUIRED_TOWER_HEADERS)
}

pub fn is_sdvx_csv(csv: &str) -> bool {
    has_headers(&csv::parse(csv).headers, &REQUIRED_SDVX_HEADERS)
}

pub fn valid_iidx_records(csv: &str, play_type: PlayType) -> Vec<IidxRecord> {
    let parsed = csv::parse(csv);
    if !has_headers(&parsed.headers, &REQUIRED_IIDX_HEADERS) {
        return Vec::new();
    }
    parsed.rows.iter().filter_map(|row| iidx_record(row, play_type)).collect()
}

pub fn import_iidx_csv(game: Game, csv: &str, import_date: i64, play_type: PlayType, version: i32) -> usize {
    let mut records = valid_iidx_records(csv, play_type);
    if records.is_empty() {
        return 0;
    }
    let lookup = (game == Game::IidxInfinitas).then(ChartLookup::load);
    if let Some(lookup) = &lookup {
        for record in &mut records {
            lookup.enrich(record, play_type);
        }
    }
    let version = (game == Game::IidxArcade).then_some(version);
    let mut connection = db::conn();
    let Ok(transaction) = connection.transaction() else { return 0 };
    let Ok(group_id) = db::iidx_prepare_group(&transaction, game, import_date, play_type, version) else { return 0 };
    if db::iidx_insert_records(&transaction, &group_id, &records).is_err() || transaction.commit().is_err() {
        return 0;
    }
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
            let replaced = transaction
                .execute(
                    "DELETE FROM iidx_song_record WHERE group_id = ?1 AND play_type = ?2",
                    rusqlite::params![group.id, play_type.value()],
                )
                .and_then(|_| db::iidx_insert_records(&transaction, &group.id, &records));
            if replaced.is_ok() {
                transaction.commit().ok();
            }
        }
    }
}

pub fn valid_tower_entries(csv: &str) -> Vec<TowerEntry> {
    let parsed = csv::parse(csv);
    if !has_headers(&parsed.headers, &REQUIRED_TOWER_HEADERS) {
        return Vec::new();
    }
    parsed
        .rows
        .iter()
        .filter_map(|row| {
            let date = NaiveDate::parse_from_str(row.get("プレー日")?, "%Y/%m/%d").ok()?;
            let key_count = row.get("鍵盤")?.parse::<i32>().ok().filter(|value| *value >= 0)?;
            let scratch_count = row.get("スクラッチ")?.parse::<i32>().ok().filter(|value| *value >= 0)?;
            Some(TowerEntry { play_date: db::start_of_day(date), key_count, scratch_count })
        })
        .collect()
}

pub fn import_tower_csv(csv: &str) -> usize {
    let entries = valid_tower_entries(csv);
    if entries.is_empty() {
        return 0;
    }
    let mut connection = db::conn();
    let Ok(transaction) = connection.transaction() else { return 0 };
    if db::iidx_replace_tower(&transaction, &entries).is_err() || transaction.commit().is_err() {
        return 0;
    }
    entries.len()
}

pub fn valid_sdvx_records(csv: &str) -> Vec<SdvxRecord> {
    let parsed = csv::parse(csv);
    if !has_headers(&parsed.headers, &REQUIRED_SDVX_HEADERS) {
        return Vec::new();
    }
    parsed
        .rows
        .iter()
        .filter_map(|row| {
            let title = row.get("楽曲名").filter(|value| !value.is_empty())?.clone();
            let difficulty = row.get("難易度").filter(|value| !value.is_empty())?.clone();
            let level = row.get("楽曲レベル").filter(|value| !value.is_empty())?.clone();
            let clear_type = row.get("クリアランク").filter(|value| !value.is_empty())?.clone();
            let high_score = row.get("ハイスコア").and_then(|value| value.parse::<i32>().ok()).filter(|value| *value >= 0)?;
            Some(SdvxRecord {
                id: 0,
                title,
                difficulty,
                level,
                clear_type,
                grade: csv::text_or(row, "スコアグレード", "---"),
                high_score,
                ex_score: csv::int(row, "EXスコア"),
                play_count: csv::int(row, "プレー回数"),
                clear_count: csv::int(row, "クリア回数"),
                ultimate_chain_count: csv::int(row, "ULTIMATE CHAIN"),
                perfect_count: csv::int(row, "PERFECT"),
            })
        })
        .collect()
}

pub fn import_sdvx_csv(csv: &str, import_date: i64, version: i32) -> usize {
    let records = valid_sdvx_records(csv);
    if records.is_empty() {
        return 0;
    }
    let mut connection = db::conn();
    let Ok(transaction) = connection.transaction() else { return 0 };
    let Ok(group_id) = db::prepare_group(&transaction, "sdvx_import_group", "sdvx_song_record", import_date, version)
    else {
        return 0;
    };
    if db::sdvx_insert_records(&transaction, &group_id, &records).is_err() || transaction.commit().is_err() {
        return 0;
    }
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
        .filter_map(|row| {
            if row.title.is_empty()
                || row.difficulty.is_null()
                || row.rate.is_null()
                || row.score.is_null()
                || row.clear_status.is_null()
            {
                return None;
            }
            let difficulty_code = loose_int(&row.difficulty);
            if difficulty_code < 0 {
                return None;
            }
            let difficulty = polaris::difficulty_from_code(difficulty_code);
            if difficulty.is_empty() {
                return None;
            }
            let rate = loose_int(&row.rate);
            Some(PolarisRecord {
                id: 0,
                title: row.title,
                music_id: row.music_id,
                category: row.category,
                difficulty: difficulty.into(),
                level: row.level,
                achievement_rate: if rate > 0 { format!("{:.2}", rate as f64 / 100.0) } else { String::new() },
                score: loose_int(&row.score) as i32,
                clear_type: polaris::clear_from_status(loose_int(&row.clear_status)).into(),
                grade: polaris::grade_for_rate(rate).into(),
            })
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
    if db::polaris_insert_records(&transaction, &group_id, &records).is_err() || transaction.commit().is_err() {
        return 0;
    }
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
        .filter_map(|row| {
            if row.song_index.is_empty()
                || row.title.is_empty()
                || (row.style != "SINGLE" && row.style != "DOUBLE")
                || !ddr::DIFFICULTIES.contains(&row.difficulty.as_str())
            {
                return None;
            }
            Some(DdrRecord {
                id: 0,
                song_index: row.song_index,
                title: row.title,
                style: row.style,
                difficulty: row.difficulty,
                level: 0,
                score: digits(&row.score),
                rank: stripped_stem(&row.rank, "rank_s_"),
                clear_kind: stripped_stem(&row.clear_kind, "cl_"),
                flare_skill: digits(&row.flare_skill),
                flare_rank: stripped_stem(&row.flare_rank, "flare_"),
                jacket_path: row.jacket,
            })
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
    if db::ddr_insert_records(&transaction, &group_id, &records).is_err() || transaction.commit().is_err() {
        return 0;
    }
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sdvx_csv_requires_score_columns_and_numeric_score() {
        assert!(!is_sdvx_csv("楽曲名,備考\nSong,Test\n"));
        assert!(valid_sdvx_records("楽曲名,備考\nSong,Test\n").is_empty());
        assert!(valid_sdvx_records("楽曲名,難易度,楽曲レベル,クリアランク,ハイスコア\nSong,EXHAUST,16,COMPLETE,bad\n").is_empty());
        assert!(valid_sdvx_records("楽曲名,難易度,楽曲レベル,クリアランク,ハイスコア\nSong,EXHAUST\n").is_empty());

        let valid = "\u{feff}楽曲名,難易度,楽曲レベル,クリアランク,ハイスコア\nSong,EXHAUST,16,COMPLETE,9500000\n";
        assert!(is_sdvx_csv(valid));
        let records = valid_sdvx_records(valid);
        assert_eq!(records.len(), 1);
        assert_eq!(records[0].high_score, 9_500_000);
    }

    #[test]
    fn iidx_play_types_are_separate_imports() {
        let path = std::env::temp_dir().join(format!("djdx-test-{}.db", uuid::Uuid::new_v4()));
        db::open(&path).unwrap();
        let csv = "タイトル,NORMAL スコア,NORMAL クリアタイプ,HYPER スコア,HYPER クリアタイプ,ANOTHER スコア,ANOTHER クリアタイプ\nSong,100,CLEAR,200,CLEAR,300,CLEAR\n";
        let (game, date, version) = (Game::IidxArcade, 1_700_000_000, 33);
        let ids = |play_type| -> Vec<String> {
            db::iidx_groups_containing(game, Some(version), play_type).into_iter().map(|group| group.id).collect()
        };
        import_iidx_csv(game, csv, date, PlayType::Single, version);
        import_iidx_csv(game, csv, date, PlayType::Double, version);
        import_iidx_csv(game, csv, date + 2 * 86_400, PlayType::Double, version);
        let single = ids(PlayType::Single);
        assert_eq!(single.len(), 1);
        assert_eq!(ids(PlayType::Double).len(), 2);

        db::iidx_delete_import(&single[0], PlayType::Double);
        assert_eq!(ids(PlayType::Double).len(), 1);
        assert_eq!(ids(PlayType::Single), single);
        assert_eq!(db::iidx_records(&single[0], PlayType::Single).len(), 1);

        db::iidx_delete_import(&single[0], PlayType::Single);
        assert!(ids(PlayType::Single).is_empty());
        assert_eq!(db::iidx_groups(game, Some(version)).len(), 1);
        std::fs::remove_file(&path).ok();
    }

    #[test]
    fn iidx_reimports_without_plays_are_not_new_plays() {
        let previous = IidxRecord { play_count: 3, ..Default::default() };
        assert!(!previous.clone().has_new_plays(Some(&previous)));
        let mut improved = previous.clone();
        improved.levels[3].score = 300;
        assert!(improved.has_new_plays(Some(&previous)));
        assert!(improved.has_new_plays(None));
        assert!(IidxRecord { play_count: 4, ..Default::default() }.has_new_plays(Some(&previous)));
    }

    #[test]
    fn iidx_and_tower_csv_require_score_columns() {
        assert!(!is_iidx_csv("タイトル,備考\nSong,Test\n"));
        assert!(valid_iidx_records("タイトル,備考\nSong,Test\n", PlayType::Single).is_empty());

        let header = "タイトル,NORMAL スコア,NORMAL クリアタイプ,HYPER スコア,HYPER クリアタイプ,ANOTHER スコア,ANOTHER クリアタイプ";
        assert!(valid_iidx_records(&format!("{header}\nSong,bad,CLEAR,0,NO PLAY,0,NO PLAY\n"), PlayType::Single).is_empty());
        let valid = format!("\u{feff}{header}\nSong,100,CLEAR,200,HARD CLEAR,300,EX HARD CLEAR\n");
        assert!(is_iidx_csv(&valid));
        assert_eq!(valid_iidx_records(&valid, PlayType::Single).len(), 1);

        assert!(!is_tower_csv("プレー日,メモ\n2026/01/01,Test\n"));
        assert!(valid_tower_entries("プレー日,メモ\n2026/01/01,Test\n").is_empty());
        assert_eq!(valid_tower_entries("プレー日,鍵盤,スクラッチ\n2026/01/01,500,50\n").len(), 1);
    }
}
