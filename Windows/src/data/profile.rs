use super::types::{EAGATE, Game, ddr, polaris, sdvx};
use crate::settings;
use scraper::{Html, Selector};
use std::hash::{Hash, Hasher};
use std::io::Read;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

const USER_AGENT: &str =
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36";
pub const RADAR_KEYS: [&str; 6] = ["Notes", "Chord", "Peak", "Charge", "Scratch", "Soflan"];
const RADAR_NAMES: [&str; 6] = ["NOTES", "CHORD", "PEAK", "CHARGE", "SCRATCH", "SOF-LAN"];

fn request(url: &str, cookie: &str, form: Option<&str>) -> anyhow::Result<Vec<u8>> {
    let agent = ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(30))
        .user_agent(USER_AGENT)
        .tls_connector(Arc::new(native_tls::TlsConnector::new()?))
        .build();
    let response = match form {
        Some(form) => agent
            .post(url)
            .set("Cookie", cookie)
            .set("Content-Type", "application/x-www-form-urlencoded")
            .send_string(form)?,
        None => agent.get(url).set("Cookie", cookie).call()?,
    };
    let mut bytes = Vec::new();
    response.into_reader().read_to_end(&mut bytes)?;
    Ok(bytes)
}

fn page(url: &str, cookie: &str) -> anyhow::Result<Html> {
    let bytes = request(url, cookie, None)?;
    let text = match String::from_utf8(bytes) {
        Ok(text) => text,
        Err(error) => encoding_rs::SHIFT_JIS.decode(error.as_bytes()).0.into_owned(),
    };
    Ok(Html::parse_document(&text))
}

fn selector(value: &str) -> Selector {
    Selector::parse(value).expect("valid selector")
}

fn text_of(element: scraper::ElementRef) -> String {
    element.text().collect::<Vec<_>>().join("").split_whitespace().collect::<Vec<_>>().join(" ")
}

fn absolute(source: &str) -> Option<String> {
    if source.is_empty() {
        None
    } else if source.starts_with("http") {
        Some(source.to_string())
    } else if let Some(rest) = source.strip_prefix("//") {
        Some(format!("https://{rest}"))
    } else {
        Some(format!("{EAGATE}/{}", source.trim_start_matches('/')))
    }
}

pub fn images_dir() -> PathBuf {
    let directory = settings::data_dir().join("Images");
    std::fs::create_dir_all(&directory).ok();
    directory
}

pub fn image(name: &str) -> Option<PathBuf> {
    let file = settings::string(&format!("Profile.Image.{name}"), "");
    if file.is_empty() {
        return None;
    }
    let path = images_dir().join(file);
    path.exists().then_some(path)
}

fn save_image(name: &str, url: &str, cookie: &str) {
    let Ok(bytes) = request(url, cookie, None) else { return };
    if image::guess_format(&bytes).is_err() {
        return;
    }
    let mut hasher = std::collections::hash_map::DefaultHasher::new();
    bytes.hash(&mut hasher);
    let file = format!("{name}-{:016x}.png", hasher.finish());
    let key = format!("Profile.Image.{name}");
    let previous = settings::string(&key, "");
    if previous != file {
        if std::fs::write(images_dir().join(&file), &bytes).is_err() {
            return;
        }
        if !previous.is_empty() {
            std::fs::remove_file(images_dir().join(previous)).ok();
        }
        settings::set_string(&key, &file);
    }
}

pub fn radar(play_type: &str) -> Option<[f64; 6]> {
    let mut values = [0.0; 6];
    for (index, key) in RADAR_KEYS.iter().enumerate() {
        values[index] = settings::string(&format!("NotesRadar.{play_type}.{key}"), "").parse().ok()?;
    }
    Some(values)
}

pub fn group_radar(group_id: &str, play_type: &str) -> Option<[f64; 6]> {
    let stored = settings::string(&format!("NotesRadar.Import.{group_id}.{play_type}"), "");
    let values: Vec<f64> = stored.split(',').filter_map(|value| value.parse().ok()).collect();
    values.try_into().ok()
}

fn refresh_iidx(version: i32, cookie: &str, group_id: Option<&str>) -> anyhow::Result<()> {
    let document = page(&format!("{EAGATE}/game/2dx/{version}/djdata/status.html"), cookie)?;
    if let Some(source) = document.select(&selector("div.qpro-img img")).next().and_then(|element| element.value().attr("src")) {
        if let Some(url) = absolute(source) {
            save_image("Qpro", &url, cookie);
        }
    }
    let cell = selector("td");
    for row in document.select(&selector("div.dj-profile table tr")) {
        let cells: Vec<_> = row.select(&cell).collect();
        if cells.len() == 2 && text_of(cells[0]) == "DJ NAME" {
            settings::set_string("Profile.IIDX.DJName", &text_of(cells[1]));
        }
    }
    let (span, category) = (selector("span"), selector("div.rank-cat"));
    for section in document.select(&selector("div.dj-rank")) {
        let name = section.select(&selector("div.cat-name")).next().map(text_of).unwrap_or_default();
        if name != "段位認定" {
            continue;
        }
        for entry in section.select(&category) {
            let Some(label) = entry.select(&span).next().map(text_of) else { continue };
            let children: Vec<_> = entry.children().filter_map(scraper::ElementRef::wrap).collect();
            if children.len() != 2 {
                continue;
            }
            let rank = text_of(children[1]);
            match label.as_str() {
                "SP" => settings::set_string("Profile.IIDX.SPRank", &rank),
                "DP" => settings::set_string("Profile.IIDX.DPRank", &rank),
                _ => {}
            }
        }
    }
    let (item, paragraph) = (selector("ul li"), selector("p"));
    for entry in document.select(&selector("div#notes div.rank-cat")) {
        let Some(label) = entry.select(&span).next().map(text_of) else { continue };
        if label != "SP" && label != "DP" {
            continue;
        }
        let mut values = [0.0f64; 6];
        for row in entry.select(&item) {
            let parts: Vec<_> = row.select(&paragraph).collect();
            if parts.len() != 2 {
                continue;
            }
            if let (Some(index), Ok(value)) =
                (RADAR_NAMES.iter().position(|name| *name == text_of(parts[0])), text_of(parts[1]).parse::<f64>())
            {
                values[index] = value;
            }
        }
        for (index, key) in RADAR_KEYS.iter().enumerate() {
            settings::set_string(&format!("NotesRadar.{label}.{key}"), &values[index].to_string());
        }
        if let Some(group_id) = group_id {
            let joined = values.iter().map(f64::to_string).collect::<Vec<_>>().join(",");
            settings::set_string(&format!("NotesRadar.Import.{group_id}.{label}"), &joined);
        }
    }
    Ok(())
}

fn refresh_sdvx(version: i32, cookie: &str) -> anyhow::Result<()> {
    let slug = sdvx::version(version).slug;
    let document = page(&format!("{EAGATE}/game/sdvx/{slug}/playdata/profile/index.html"), cookie)?;
    if let Some(url) =
        document.select(&selector("#apcard img")).next().and_then(|element| element.value().attr("src")).and_then(absolute)
    {
        save_image("APCard", &url, cookie);
    }
    let lines: Vec<String> =
        document.select(&selector("#player_name p")).map(text_of).filter(|line| !line.is_empty()).collect();
    if !lines.is_empty() {
        settings::set_string("SDVXProfile.PlayerName", &lines.join("\n"));
    }
    if let Some(id) = document.select(&selector(".force_class")).next().and_then(|element| element.value().attr("id")) {
        let number = id.replace("force_", "");
        if !number.is_empty() {
            let url =
                format!("https://eacache.s.konaminet.jp/game/sdvx/{slug}/images/playdata/profile/force_icon_{number}.png");
            save_image("VolforceIcon", &url, cookie);
        }
    }
    if let Some(force) = document.select(&selector("#force_point")).next().map(text_of).filter(|force| !force.is_empty()) {
        settings::set_string("SDVXProfile.Volforce", &force);
    }
    Ok(())
}

fn loose_string(value: &serde_json::Value) -> Option<String> {
    match value {
        serde_json::Value::String(text) if !text.is_empty() => Some(text.clone()),
        serde_json::Value::Number(number) => Some(number.to_string()),
        _ => None,
    }
}

fn refresh_polaris(cookie: &str) -> anyhow::Result<()> {
    let slug = polaris::SLUG;
    let bytes = request(
        &format!("{EAGATE}/game/polarischord/{slug}/json/pdata_getdata.html"),
        cookie,
        Some("service_kind=profile&pdata_kind=profile"),
    )?;
    let root: serde_json::Value = serde_json::from_slice(&bytes)?;
    let play_data = &root["data"]["play_data"];
    let profile = &play_data["usr_profile"];
    if let Some(name) = profile["usr_name"].as_str().filter(|name| !name.is_empty()) {
        settings::set_string("PolarisChordProfile.PlayerName", name);
    }
    let images = format!("https://eacache.s.konaminet.jp/game/polarischord/{slug}/img/playdata");
    if let Some(class) = loose_string(&profile["pa_class"]) {
        settings::set_string("PolarisChordProfile.PAClass", &class);
        save_image("PolarisChordPAClassIcon", &format!("{images}/profile/icn_star.png"), cookie);
    }
    if let Some(skill) = loose_string(&profile["pa_skill"]) {
        settings::set_string("PolarisChordProfile.PASkill", &skill);
        let value: f64 = skill.parse().unwrap_or(0.0);
        let tiers = [
            (1.0, "none"), (3.0, "A"), (6.0, "B"), (9.0, "C"), (11.0, "D"), (12.0, "E"), (13.0, "F"), (14.0, "G"),
            (15.0, "H"), (15.5, "I"), (16.0, "J"),
        ];
        let name = tiers.iter().find(|(limit, _)| value < *limit).map(|tier| tier.1).unwrap_or("K");
        save_image("PolarisChordPASkillIcon", &format!("{images}/paskill/{name}.png"), cookie);
    }
    if let Some(title) =
        play_data["usr_nametag"]["set_title_name"].as_str().map(str::trim).filter(|title| !title.is_empty())
    {
        settings::set_string("PolarisChordProfile.Title", title);
    }
    Ok(())
}

fn refresh_popn(cookie: &str) -> anyhow::Result<()> {
    let url = settings::string("PopnProfile.PopnClassIconURL", "");
    if !url.is_empty() {
        save_image("PopnClassIcon", &url, cookie);
    }
    Ok(())
}

fn refresh_ddr(cookie: &str) -> anyhow::Result<()> {
    let document = page(&format!("{EAGATE}/game/ddr/{}/playdata/index.html", ddr::SLUG), cookie)?;
    let (header, cell) = (selector("th"), selector("td"));
    for row in document.select(&selector("#sougou tr")) {
        if row.select(&header).next().map(text_of).as_deref() == Some("DANCER NAME") {
            if let Some(name) = row.select(&cell).next().map(text_of).filter(|name| !name.is_empty()) {
                settings::set_string("DDRProfile.DancerName", &name);
            }
            break;
        }
    }
    let styles = ["SINGLE", "DOUBLE"];
    let (value, rank) = (selector(".total-flare-skill-value"), selector("img.flare-rank"));
    for (index, cell) in document.select(&selector("td.total-flare-skill")).take(2).enumerate() {
        if let Some(skill) = cell.select(&value).next().map(text_of).filter(|skill| !skill.is_empty()) {
            settings::set_string(&format!("DDRProfile.FlareSkill.{}", styles[index]), &skill);
        }
        if let Some(url) = cell.select(&rank).next().and_then(|element| element.value().attr("src")).and_then(absolute) {
            save_image(&format!("DDRFlareIcon{}", styles[index]), &url, cookie);
        }
    }
    for (index, element) in document.select(&selector(".danrank-grade img")).take(2).enumerate() {
        if let Some(url) = element.value().attr("src").and_then(absolute) {
            save_image(&format!("DDRDanRank{}", styles[index]), &url, cookie);
        }
    }
    Ok(())
}

pub fn refresh(game: Game, version: i32, cookie: &str, group_id: Option<&str>) -> anyhow::Result<()> {
    match game {
        Game::IidxArcade => refresh_iidx(version, cookie, group_id),
        Game::IidxInfinitas => Ok(()),
        Game::SoundVoltex => refresh_sdvx(version, cookie),
        Game::PolarisChord => refresh_polaris(cookie),
        Game::Ddr => refresh_ddr(cookie),
        Game::Popn => refresh_popn(cookie),
    }
}
