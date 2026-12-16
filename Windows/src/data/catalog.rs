use super::db::{self, DdrRecord, IidxRecord, LevelScore, SdvxRecord};
use super::text::title_key;
use super::types::{IidxLevel, PlayType, iidx};
use std::collections::{HashMap, HashSet};

fn iidx_version_name(raw: i32) -> String {
    let number = if raw == 35 { 1 } else { raw };
    iidx::VERSIONS.iter().find(|version| version.number == number).map(|version| version.name.to_string()).unwrap_or_default()
}

pub fn iidx_unplayed(played: &[IidxRecord], play_type: PlayType) -> Vec<IidxRecord> {
    let mut seen: HashSet<String> = played.iter().map(|record| title_key(&record.title)).collect();
    let textage = db::textage_charts();
    let versions: HashMap<String, String> =
        textage.iter().map(|chart| (title_key(&chart.title), iidx_version_name(chart.version))).collect();
    let mut entries: Vec<(String, String, [i32; 5])> = db::iidx_songs()
        .into_iter()
        .map(|song| {
            let levels = if play_type == PlayType::Single { song.sp_levels } else { song.dp_levels };
            let version = versions.get(&title_key(&song.title)).cloned().unwrap_or_default();
            (song.title, version, levels)
        })
        .collect();
    if entries.is_empty() {
        entries = textage
            .into_iter()
            .map(|chart| {
                let levels = if play_type == PlayType::Single { chart.sp_levels } else { chart.dp_levels };
                (chart.title, iidx_version_name(chart.version), levels)
            })
            .collect();
    }
    let mut result = Vec::new();
    for (title, version, levels) in entries {
        let key = title_key(&title);
        if key.is_empty() || levels.iter().all(|level| *level <= 0) || !seen.insert(key) {
            continue;
        }
        let mut record =
            IidxRecord { title, version, play_type: play_type.value().to_string(), ..Default::default() };
        for level in IidxLevel::ALL {
            record.levels[level.index()] = LevelScore { difficulty: levels[level.index()].max(0), ..Default::default() };
        }
        result.push(record);
    }
    result
}

fn sdvx_slot(difficulty: &str) -> &'static str {
    match difficulty {
        "NOVICE" => "n",
        "ADVANCED" => "a",
        "EXHAUST" => "e",
        "ULTIMATE" => "u",
        _ => "m",
    }
}

pub fn sdvx_unplayed(played: &[SdvxRecord]) -> Vec<SdvxRecord> {
    let mut seen: HashSet<(String, String)> =
        played.iter().map(|record| (title_key(&record.title), sdvx_slot(&record.difficulty).to_string())).collect();
    let mut result = Vec::new();
    for chart in db::sdvx_in_charts() {
        let difficulty = match chart.slot.as_str() {
            "n" => "NOVICE",
            "a" => "ADVANCED",
            "e" => "EXHAUST",
            "m" => "MAXIMUM",
            "u" => "ULTIMATE",
            _ => continue,
        };
        let key = title_key(&chart.title);
        if chart.level <= 0 || key.is_empty() || !seen.insert((key, chart.slot.clone())) {
            continue;
        }
        result.push(SdvxRecord {
            title: chart.title,
            difficulty: difficulty.into(),
            level: chart.level.to_string(),
            clear_type: "NO PLAY".into(),
            ..Default::default()
        });
    }
    result
}

pub fn ddr_unplayed(played: &[DdrRecord], metas: &[&db::DdrSongMeta], style: &str) -> Vec<DdrRecord> {
    let mut seen: HashSet<(String, String)> =
        played.iter().map(|record| (title_key(&record.title), record.difficulty.clone())).collect();
    let difficulties: &[&str] = if style == "DOUBLE" {
        &["BASIC", "DIFFICULT", "EXPERT", "CHALLENGE"]
    } else {
        &["BEGINNER", "BASIC", "DIFFICULT", "EXPERT", "CHALLENGE"]
    };
    let mut result = Vec::new();
    for meta in metas {
        let key = title_key(&meta.title);
        if key.is_empty() {
            continue;
        }
        for difficulty in difficulties {
            let level = meta.level(style, difficulty);
            if level <= 0 || !seen.insert((key.clone(), difficulty.to_string())) {
                continue;
            }
            result.push(DdrRecord {
                title: meta.title.clone(),
                style: style.into(),
                difficulty: difficulty.to_string(),
                level,
                ..Default::default()
            });
        }
    }
    result
}
