use super::db::{self, DdrSongMeta, IidxSong, NotesRadar, SdvxInChart, TextageChart};
use super::text::{compact, ddr_compact, strip_wiki_footnote};
use super::types::ddr;
use anyhow::{Context, bail};
use scraper::{ElementRef, Html, Selector};
use serde_json::Value;
use std::collections::{HashMap, HashSet};
use std::io::Read;
use std::sync::Arc;
use std::time::Duration;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Source {
    BemaniWiki,
    Textage,
    ChartViewer,
    Bm2dx,
    SdvxIn,
    DdrMeta,
}

impl Source {
    pub const ALL: [Source; 6] = [Source::BemaniWiki, Source::Textage, Source::ChartViewer, Source::Bm2dx, Source::SdvxIn, Source::DdrMeta];

    pub fn table(self) -> &'static str {
        match self {
            Source::BemaniWiki => "iidx_song",
            Source::Textage => "textage_chart",
            Source::ChartViewer => "chart_viewer_chart",
            Source::Bm2dx => "notes_radar",
            Source::SdvxIn => "sdvx_in_chart",
            Source::DdrMeta => "ddr_song_meta",
        }
    }

    pub fn name_key(self) -> &'static str {
        match self {
            Source::BemaniWiki => "More.ExternalData.BemaniWiki2nd",
            Source::Textage => "More.ExternalData.Textage",
            Source::ChartViewer => "More.ExternalData.TextageChartViewer",
            Source::Bm2dx => "More.ExternalData.BM2DX",
            Source::SdvxIn => "More.ExternalData.SDVXIn",
            Source::DdrMeta => "Windows.External.DDR",
        }
    }

    pub fn description_key(self) -> &'static str {
        match self {
            Source::BemaniWiki => "More.ExternalData.BemaniWiki2nd.Description",
            Source::Textage => "More.ExternalData.Textage.Description",
            Source::ChartViewer => "More.ExternalData.TextageChartViewer.Description",
            Source::Bm2dx => "More.ExternalData.BM2DX.Description",
            Source::SdvxIn => "More.ExternalData.SDVXIn.Description",
            Source::DdrMeta => "Windows.External.DDR.Description",
        }
    }

    pub fn site(self) -> &'static str {
        match self {
            Source::BemaniWiki | Source::DdrMeta => "https://bemaniwiki.com/",
            Source::Textage => "https://textage.cc/",
            Source::ChartViewer => "https://textage-chart-viewer.vercel.app/",
            Source::Bm2dx => "https://bm2dx.com/",
            Source::SdvxIn => "https://sdvx.in/",
        }
    }
}


const USER_AGENT: &str =
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36";
const IIDX_NEW_SONGS_URL: &str =
    "https://bemaniwiki.com/?beatmania+IIDX+34+ZINRAI/%E6%96%B0%E6%9B%B2%E3%83%AA%E3%82%B9%E3%83%88";
const IIDX_OLD_SONGS_URL: &str = "https://bemaniwiki.com/?beatmania+IIDX+34+ZINRAI/%E6%97%A7%E6%9B%B2%E7%B7%8F%E3%83%8E%E3%83%BC%E3%83%84%E6%95%B0%E3%83%AA%E3%82%B9%E3%83%88";

pub(super) fn agent() -> anyhow::Result<ureq::Agent> {
    Ok(ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(30))
        .user_agent(USER_AGENT)
        .tls_connector(Arc::new(native_tls::TlsConnector::new()?))
        .build())
}

fn fetch_bytes(url: &str) -> anyhow::Result<Vec<u8>> {
    let mut bytes = Vec::new();
    agent()?.get(url).call()?.into_reader().read_to_end(&mut bytes)?;
    Ok(bytes)
}

fn fetch_text(url: &str) -> anyhow::Result<String> {
    Ok(String::from_utf8_lossy(&fetch_bytes(url)?).into_owned())
}

fn unescape(value: &str) -> String {
    if !value.contains('&') {
        return value.to_string();
    }
    let mut result = String::with_capacity(value.len());
    let mut rest = value;
    while let Some(start) = rest.find('&') {
        result.push_str(&rest[..start]);
        let tail = &rest[start..];
        let Some(end) = tail.find(';').filter(|end| *end <= 10) else {
            result.push('&');
            rest = &tail[1..];
            continue;
        };
        let entity = &tail[1..end];
        let decoded = match entity {
            "amp" => Some('&'),
            "lt" => Some('<'),
            "gt" => Some('>'),
            "quot" => Some('"'),
            "apos" => Some('\''),
            "nbsp" => Some('\u{A0}'),
            _ => entity
                .strip_prefix("#x")
                .or_else(|| entity.strip_prefix("#X"))
                .and_then(|hex| u32::from_str_radix(hex, 16).ok())
                .or_else(|| entity.strip_prefix('#').and_then(|number| number.parse().ok()))
                .and_then(char::from_u32),
        };
        match decoded {
            Some(character) => {
                result.push(character);
                rest = &tail[end + 1..];
            }
            None => {
                result.push('&');
                rest = &tail[1..];
            }
        }
    }
    result.push_str(rest);
    result
}

pub(super) fn element_text(element: ElementRef) -> String {
    element.text().collect::<String>().split_whitespace().collect::<Vec<_>>().join(" ")
}

fn unique<T>(items: Vec<T>, key: impl Fn(&T) -> String) -> anyhow::Result<Vec<T>> {
    let mut seen = HashSet::new();
    let result: Vec<T> = items.into_iter().filter(|item| seen.insert(key(item))).collect();
    if result.is_empty() {
        bail!("no data");
    }
    Ok(result)
}

// MARK: Textage

fn strip_block_comments(line: &str) -> String {
    let mut result = String::new();
    let mut rest = line;
    while let Some(start) = rest.find("/*") {
        result.push_str(&rest[..start]);
        match rest[start..].find("*/") {
            Some(end) => rest = &rest[start + end + 2..],
            None => return result,
        }
    }
    result.push_str(rest);
    result
}

fn table_entry(raw: &str) -> Option<(String, String)> {
    let line = strip_block_comments(raw);
    if line.trim().starts_with("//") {
        return None;
    }
    let first = line.find('\'')?;
    let second = first + 1 + line[first + 1..].find('\'')?;
    let tag = &line[first + 1..second];
    if tag.is_empty() || !tag.chars().all(|character| character.is_alphanumeric() || character == '_') {
        return None;
    }
    let open = line.find('[')?;
    let close = line.rfind(']')?;
    (close > open).then(|| (tag.to_string(), line[open + 1..close].to_string()))
}

fn quoted_strings(value: &str) -> Vec<String> {
    let mut result = Vec::new();
    let mut current = String::new();
    let (mut in_quote, mut escaped) = (false, false);
    for character in value.chars() {
        if in_quote {
            if escaped {
                current.push(character);
                escaped = false;
            } else if character == '\\' {
                escaped = true;
            } else if character == '"' {
                result.push(std::mem::take(&mut current));
                in_quote = false;
            } else {
                current.push(character);
            }
        } else if character == '"' {
            in_quote = true;
            current.clear();
        }
    }
    result
}

fn strip_tags(value: &str) -> String {
    let mut result = String::new();
    let mut inside = false;
    for character in value.chars() {
        match character {
            '<' => inside = true,
            '>' if inside => inside = false,
            _ if !inside => result.push(character),
            _ => {}
        }
    }
    result
}

fn level_token(token: &str) -> i32 {
    let value = token.trim();
    value.parse().ok().or_else(|| (value.len() == 1).then(|| i32::from_str_radix(value, 16).ok()).flatten()).unwrap_or(0)
}

fn download_textage() -> anyhow::Result<usize> {
    let decode = |bytes: Vec<u8>| encoding_rs::SHIFT_JIS.decode(&bytes).0.into_owned();
    let titles_text = decode(fetch_bytes("https://textage.cc/score/titletbl.js")?);
    let access_text = decode(fetch_bytes("https://textage.cc/score/actbl.js")?);
    let mut titles: HashMap<String, (i32, String)> = HashMap::new();
    for line in titles_text.lines() {
        let Some((tag, bracket)) = table_entry(line) else { continue };
        let first = bracket.split(',').next().unwrap_or("").trim();
        let Some(version) = (if first == "SS" { Some(35) } else { first.parse().ok() }) else { continue };
        let strings = quoted_strings(&bracket);
        if strings.len() < 3 {
            continue;
        }
        let title = unescape(&strip_tags(&strings[2])).trim().to_string();
        if !title.is_empty() {
            titles.insert(tag, (version, title));
        }
    }
    let mut charts = Vec::new();
    for line in access_text.lines() {
        let Some((tag, bracket)) = table_entry(line) else { continue };
        let values: Vec<i32> = bracket.split(',').take(23).map(level_token).collect();
        if values.len() < 23 {
            continue;
        }
        let Some((version, title)) = titles.get(&tag) else { continue };
        let chart = TextageChart {
            tag,
            version: *version,
            title: title.clone(),
            title_compact: compact(title),
            sp_levels: [0, values[5], values[7], values[9], values[11]],
            dp_levels: [0, values[15], values[17], values[19], values[21]],
        };
        if chart.sp_levels.iter().chain(&chart.dp_levels).any(|level| *level > 0) {
            charts.push(chart);
        }
    }
    let charts = unique(charts, |chart| chart.title_compact.clone())?;
    db::replace_textage_charts(&charts)?;
    Ok(charts.len())
}

fn download_chart_viewer() -> anyhow::Result<usize> {
    let response: Value = serde_json::from_slice(&fetch_bytes("https://textage-chart-viewer.vercel.app/api/songs")?)?;
    let songs = response.get("data").and_then(Value::as_array).context("missing songs")?;
    let mut charts = Vec::new();
    for song in songs {
        let text = |key: &str| song.get(key).and_then(Value::as_str).unwrap_or("");
        let level = |key: &str| song.get("levels").and_then(|levels| levels.get(key)).and_then(Value::as_i64).unwrap_or(0) as i32;
        let title = unescape(&format!("{}{}", text("title"), text("subtitle"))).trim().to_string();
        let chart = TextageChart {
            tag: text("songId").to_string(),
            version: song.get("version").and_then(Value::as_i64).unwrap_or(0) as i32,
            title_compact: compact(&title),
            title,
            sp_levels: [level("spBeginner"), level("spNormal"), level("spHyper"), level("spAnother"), level("spLeggendaria")],
            dp_levels: [level("dpBeginner"), level("dpNormal"), level("dpHyper"), level("dpAnother"), level("dpLeggendaria")],
        };
        if !chart.title.is_empty() && !chart.tag.is_empty() && chart.sp_levels.iter().chain(&chart.dp_levels).any(|level| *level > 0) {
            charts.push(chart);
        }
    }
    let charts = unique(charts, |chart| chart.title_compact.clone())?;
    db::replace_chart_viewer_charts(&charts)?;
    Ok(charts.len())
}

// MARK: SDVX譜面保管所

fn download_sdvx_in() -> anyhow::Result<usize> {
    let file_count = fetch_text("https://sdvx.in/sdvx/_/data.js")
        .ok()
        .and_then(|script| {
            let rest = &script[script.find("FILE_COUNT:")? + 11..];
            rest.trim_start().chars().take_while(char::is_ascii_digit).collect::<String>().parse::<usize>().ok()
        })
        .filter(|count| *count > 0)
        .unwrap_or(7);
    let mut charts = Vec::new();
    for number in 1..=file_count {
        let text = fetch_text(&format!("https://sdvx.in/sdvx/_/json/songs{number:02}.json"))?;
        let songs: Vec<Value> = serde_json::from_str(&text)?;
        let mut file_charts = Vec::new();
        for song in songs {
            let digits: String = song["id"].as_str().unwrap_or("").chars().filter(char::is_ascii_digit).collect();
            let title = unescape(song["title"].as_str().unwrap_or("")).trim().to_string();
            if digits.is_empty() || title.is_empty() {
                continue;
            }
            let padded = format!("{digits:0>5}");
            let code = padded[padded.len() - 5..].to_string();
            for (key, slot) in [("nov", "n"), ("adv", "a"), ("exh", "e"), ("mxm", "m"), ("ult", "u")] {
                let Some(raw) = song["levels"][key].as_str() else { continue };
                if raw.starts_with('_') {
                    continue;
                }
                let level: i32 = raw
                    .chars()
                    .skip_while(|character| !character.is_ascii_digit())
                    .take_while(char::is_ascii_digit)
                    .take(2)
                    .collect::<String>()
                    .parse()
                    .unwrap_or(0);
                if level > 0 {
                    file_charts.push(SdvxInChart {
                        code: code.clone(),
                        slot: slot.to_string(),
                        title: title.clone(),
                        title_compact: compact(&title),
                        level,
                    });
                }
            }
        }
        if file_charts.is_empty() {
            bail!("empty sdvx.in page {number}");
        }
        charts.extend(file_charts);
    }
    let charts = unique(charts, |chart| format!("{}|{}", chart.title_compact, chart.slot))?;
    db::replace_sdvx_in_charts(&charts)?;
    Ok(charts.len())
}

// MARK: BEMANIWiki 2nd

fn wiki_rows<'a>(elements: impl Iterator<Item = ElementRef<'a>>) -> Vec<Vec<String>> {
    let tables = Selector::parse("div.ie5").unwrap();
    let rows = Selector::parse("tr").unwrap();
    let cells = Selector::parse("td").unwrap();
    let mut result = Vec::new();
    for element in elements {
        let matching_tables = tables.matches(&element).then_some(element).into_iter().chain(element.select(&tables));
        for table in matching_tables {
            for row in table.select(&rows) {
                let columns: Vec<String> = row.select(&cells).map(element_text).collect();
                if columns.len() == 13 {
                    result.push(columns);
                }
            }
        }
    }
    result
}

fn note_count_songs(rows: Vec<Vec<String>>) -> Vec<IidxSong> {
    rows.into_iter()
        .filter(|columns| !columns[0].is_empty())
        .map(|columns| {
            let count = |index: usize| columns[index].parse::<i32>().unwrap_or(0);
            IidxSong {
                title: columns[0].clone(),
                title_compact: compact(&columns[0]),
                time: columns[10].clone(),
                sp_notes: [count(1), count(2), count(3), count(4), count(5)],
                dp_notes: [0, count(6), count(7), count(8), count(9)],
                ..Default::default()
            }
        })
        .collect()
}

fn wiki_body(html: &Html) -> Vec<ElementRef<'_>> {
    let selector = Selector::parse("#contents #body").unwrap();
    html.select(&selector).next().map(|body| body.children().filter_map(ElementRef::wrap).collect()).unwrap_or_default()
}

fn parse_wiki_iidx_pages(new_html: &str, old_html: &str) -> anyhow::Result<Vec<IidxSong>> {
    let mut levels: HashMap<String, ([i32; 5], [i32; 5])> = HashMap::new();
    let html = Html::parse_document(new_html);
    let children = wiki_body(&html);
    let header = children
        .iter()
        .position(|element| matches!(element.value().name(), "h3" | "h4") && element_text(*element).contains("総ノーツ数"))
        .context("missing note count header")?;
    let latest_songs = note_count_songs(wiki_rows(children[header..].iter().copied()));
    if latest_songs.is_empty() {
        bail!("missing latest version songs");
    }
    for columns in wiki_rows(children[..header].iter().copied()) {
        let title = &columns[11];
        if title.is_empty() {
            continue;
        }
        let level = |index: usize| {
            let raw = &columns[index];
            let cleaned = match (raw.find('['), raw.rfind(']')) {
                (Some(open), Some(close)) if close > open => format!("{}{}", &raw[..open], &raw[close + 1..]),
                _ => raw.clone(),
            };
            cleaned.trim().parse::<i32>().ok().filter(|value| (1..=12).contains(value)).unwrap_or(0)
        };
        levels.insert(compact(title), ([level(0), level(1), level(2), level(3), level(4)], [0, level(5), level(6), level(7), level(8)]));
    }
    if levels.is_empty() {
        bail!("missing latest version levels");
    }
    let old_doc = Html::parse_document(old_html);
    let existing_songs = note_count_songs(wiki_rows(wiki_body(&old_doc).into_iter()));
    if existing_songs.is_empty() {
        bail!("missing existing version songs");
    }
    let mut songs = latest_songs;
    songs.extend(existing_songs);
    for song in &mut songs {
        if let Some((sp, dp)) = levels.get(&song.title_compact) {
            song.sp_levels = *sp;
            song.dp_levels = *dp;
        }
    }
    unique(songs, |song| song.title_compact.clone())
}

fn download_wiki_iidx() -> anyhow::Result<usize> {
    let new_html = fetch_text(IIDX_NEW_SONGS_URL)?;
    let old_html = fetch_text(IIDX_OLD_SONGS_URL)?;
    let songs = parse_wiki_iidx_pages(&new_html, &old_html)?;
    db::replace_iidx_songs(&songs)?;
    Ok(songs.len())
}

fn ddr_songs(text: &str, base_version: Option<i32>) -> Vec<DdrSongMeta> {
    let html = Html::parse_document(text);
    let tables = Selector::parse("table").unwrap();
    let rows = Selector::parse("tr").unwrap();
    let cells = Selector::parse("td, th").unwrap();
    let mut result = Vec::new();
    let mut version_index = 0;
    for table in html.select(&tables) {
        for row in table.select(&rows) {
            let texts: Vec<String> = row.select(&cells).map(element_text).collect();
            let count = texts.len();
            if count == 1 {
                if texts[0].contains("DDR") || texts[0].contains("DanceDance") {
                    version_index += 1;
                }
                continue;
            }
            if count < 14 {
                continue;
            }
            let title = strip_wiki_footnote(&texts[count - 14], true);
            if title.is_empty() {
                continue;
            }
            let level = |index: usize| {
                texts[count - 9 + index].chars().filter(char::is_ascii_digit).collect::<String>().parse::<i32>().unwrap_or(0)
            };
            result.push(DdrSongMeta {
                title_compact: ddr_compact(&title),
                title,
                version: base_version.unwrap_or(version_index),
                sp_levels: [level(0), level(1), level(2), level(3), level(4)],
                dp_levels: [0, level(5), level(6), level(7), level(8)],
            });
        }
    }
    result
}

fn parse_wiki_ddr_pages(old_html: &str, new_html: &str) -> anyhow::Result<Vec<DdrSongMeta>> {
    let old_songs = ddr_songs(old_html, None);
    if old_songs.is_empty() {
        bail!("missing old DDR songs");
    }
    let new_songs = ddr_songs(new_html, Some(ddr::WORLD_VERSION_NUMBER));
    if new_songs.is_empty() {
        bail!("missing new DDR songs");
    }
    let mut metas = old_songs;
    metas.extend(new_songs);
    unique(metas, |meta| meta.title_compact.clone())
}

fn download_wiki_ddr() -> anyhow::Result<usize> {
    let old_html = fetch_text(ddr::OLD_SONGS_URL)?;
    let new_html = fetch_text(ddr::NEW_SONGS_URL)?;
    let metas = parse_wiki_ddr_pages(&old_html, &new_html)?;
    db::replace_ddr_song_metas(&metas)?;
    Ok(metas.len())
}

// MARK: bm2dx.com

fn download_bm2dx() -> anyhow::Result<usize> {
    let bytes = fetch_bytes("https://bm2dx.com/IIDX/notes_radar/notes_radar_data.json.gz")?;
    let payload = if bytes.starts_with(&[0x1f, 0x8b]) {
        let mut text = String::new();
        flate2::read::GzDecoder::new(bytes.as_slice()).read_to_string(&mut text)?;
        text
    } else {
        String::from_utf8_lossy(&bytes).into_owned()
    };
    let root: Value = serde_json::from_str(&payload)?;
    let titles = root["mid"].as_object().context("no data")?;
    let mut all_entries = Vec::new();
    for (play_type, key) in [("SP", "radar_sp"), ("DP", "radar_dp")] {
        let charts = root[key].as_array().context("missing radar array")?;
        let mut entries = Vec::new();
        for chart in charts {
            let Some(chart) = chart.as_array().filter(|chart| chart.len() >= 10) else { continue };
            let mid = match &chart[0] {
                Value::String(value) => value.clone(),
                Value::Number(value) => value.to_string(),
                _ => continue,
            };
            let Some(title) = titles.get(&mid).and_then(Value::as_str) else { continue };
            let Some(difficulty) = chart[1].as_f64() else { continue };
            let number = |index: usize| chart[index].as_f64().unwrap_or(0.0);
            entries.push(NotesRadar {
                title: title.to_string(),
                title_compact: compact(title),
                play_type: play_type.to_string(),
                difficulty: difficulty as i32,
                note_count: number(3) as i32,
                values: [number(4), number(5), number(6), number(7), number(8), number(9)],
            });
        }
        let entries = unique(entries, |entry| format!("{}|{}", entry.title, entry.difficulty))?;
        all_entries.extend(entries);
    }
    db::replace_all_notes_radar(&all_entries)?;
    Ok(all_entries.len())
}

pub fn download(source: Source) -> anyhow::Result<usize> {
    match source {
        Source::BemaniWiki => download_wiki_iidx(),
        Source::Textage => download_textage(),
        Source::ChartViewer => download_chart_viewer(),
        Source::Bm2dx => download_bm2dx(),
        Source::SdvxIn => download_sdvx_in(),
        Source::DdrMeta => download_wiki_ddr(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn iidx_new_html(with_levels: bool, with_notes: bool) -> String {
        let mut html = String::from("<html><body><div id='contents'><div id='body'>");
        if with_levels {
            html.push_str(
                "<div class='ie5'><table><tr><td>1</td><td>4</td><td>8</td><td>11</td><td>-</td>\
                 <td>4</td><td>8</td><td>11</td><td>-</td><td>GENRE</td><td>150</td><td>New Song</td><td>Artist</td></tr></table></div>",
            );
        }
        if with_notes {
            html.push_str(
                "<h3>総ノーツ数</h3><div class='ie5'><table><tr><td>New Song</td><td>100</td><td>400</td><td>800</td><td>1200</td><td>-</td>\
                 <td>400</td><td>800</td><td>1200</td><td>-</td><td>2:00</td><td>M</td><td>L</td></tr></table></div>",
            );
        }
        html.push_str("</div></div></body></html>");
        html
    }

    fn iidx_old_html(with_songs: bool) -> String {
        let mut html = String::from("<html><body><div id='contents'><div id='body'>");
        if with_songs {
            html.push_str(
                "<div class='ie5'><table><tr><td>Old Song</td><td>100</td><td>400</td><td>800</td><td>1200</td><td>-</td>\
                 <td>400</td><td>800</td><td>1200</td><td>-</td><td>2:00</td><td>M</td><td>L</td></tr></table></div>",
            );
        }
        html.push_str("</div></div></body></html>");
        html
    }

    fn ddr_html(title: Option<&str>) -> String {
        let mut html = String::from("<html><body><table><tr><td>DDR WORLD</td></tr>");
        if let Some(title) = title {
            html.push_str(&format!(
                "<tr><td>{title}</td><td>Artist</td><td>150</td><td>0</td><td>0</td>\
                 <td>3</td><td>6</td><td>10</td><td>14</td><td>17</td><td>6</td><td>10</td><td>14</td><td>17</td></tr>"
            ));
        }
        html.push_str("</table></body></html>");
        html
    }

    #[test]
    fn iidx_wiki_rejects_empty_datasets() {
        let valid_new = iidx_new_html(true, true);
        let valid_old = iidx_old_html(true);
        assert_eq!(parse_wiki_iidx_pages(&valid_new, &valid_old).unwrap().len(), 2);
        assert!(parse_wiki_iidx_pages(&iidx_new_html(true, false), &valid_old).is_err());
        assert!(parse_wiki_iidx_pages(&iidx_new_html(false, true), &valid_old).is_err());
        assert!(parse_wiki_iidx_pages(&valid_new, &iidx_old_html(false)).is_err());
    }

    #[test]
    fn ddr_wiki_rejects_empty_datasets() {
        let valid_old = ddr_html(Some("Old DDR"));
        let valid_new = ddr_html(Some("New DDR"));
        assert_eq!(parse_wiki_ddr_pages(&valid_old, &valid_new).unwrap().len(), 2);
        assert!(parse_wiki_ddr_pages(&valid_old, &ddr_html(None)).is_err());
        assert!(parse_wiki_ddr_pages(&ddr_html(None), &valid_new).is_err());
    }
}
