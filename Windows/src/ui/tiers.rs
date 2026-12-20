use super::app::*;
use super::glyphs::*;
use super::rows::*;
use super::share::{export_buttons, preview_height};
use super::theme::*;
use super::widgets::*;
use crate::data::text::compact;
use crate::data::types::*;
use crate::l10n::{t, tf};
use crate::settings;
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use gpui_kit::component::input::Input;
use gpui_kit::*;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};
use std::io::{Read, Write};

pub const TIERS: [(&str, u32); 7] =
    [("S", 0xFF8080), ("A", 0xFFBF80), ("B", 0xFFDE80), ("C", 0xFFFF80), ("D", 0xBFFF80), ("E", 0x80FFBF), ("F", 0x80BFFF)];
const TILE_WIDTH: f32 = 138.0;
const TILE_HEIGHT: f32 = 48.0;
const TILE_GAP: f32 = 6.0;
const IMAGE_LABEL: f32 = 80.0;
const UNPLACED_LIMIT: usize = 160;

#[derive(Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct TierList {
    #[serde(default)]
    pub tiers: BTreeMap<String, Vec<String>>,
}

impl TierList {
    fn charts(&self, tier: &str) -> &[String] {
        self.tiers.get(tier).map(Vec::as_slice).unwrap_or(&[])
    }

    fn tier_of(&self, id: &str) -> Option<&'static str> {
        TIERS.iter().map(|tier| tier.0).find(|tier| self.charts(tier).iter().any(|chart| chart == id))
    }

    fn is_empty(&self) -> bool {
        self.tiers.values().all(Vec::is_empty)
    }

    fn place(&mut self, id: &str, tier: Option<&str>, before: Option<&str>) {
        for ids in self.tiers.values_mut() {
            ids.retain(|chart| chart != id);
        }
        let Some(tier) = tier else { return };
        let ids = self.tiers.entry(tier.to_string()).or_default();
        match before.and_then(|target| ids.iter().position(|chart| chart == target)) {
            Some(index) => ids.insert(index, id.to_string()),
            None => ids.push(id.to_string()),
        }
    }
}

#[derive(Serialize, Deserialize)]
struct Snapshot {
    version: i32,
    lists: BTreeMap<String, TierList>,
}

#[derive(Clone, Serialize, Deserialize)]
pub struct TierShare {
    #[serde(rename = "v")]
    version: i32,
    #[serde(rename = "g")]
    game: String,
    #[serde(rename = "p")]
    play_type: String,
    #[serde(rename = "l")]
    level: String,
    #[serde(rename = "t")]
    tiers: BTreeMap<String, Vec<String>>,
}

impl TierShare {
    fn url(&self) -> Option<String> {
        let json = serde_json::to_vec(self).ok()?;
        let mut encoder = flate2::write::DeflateEncoder::new(Vec::new(), flate2::Compression::default());
        encoder.write_all(&json).ok()?;
        Some(format!("djdx://tierlist?code={}", URL_SAFE_NO_PAD.encode(encoder.finish().ok()?)))
    }

    fn decode(input: &str) -> Option<TierShare> {
        let input = input.trim();
        let code = input.split_once("code=").map(|parts| parts.1.split('&').next().unwrap_or("")).unwrap_or(input);
        let code = code.replace('+', "-").replace('/', "_");
        let data = URL_SAFE_NO_PAD.decode(code.trim_end_matches('=')).ok()?;
        let mut json = Vec::new();
        flate2::read::DeflateDecoder::new(data.as_slice()).read_to_end(&mut json).ok()?;
        serde_json::from_slice(&json).ok()
    }
}

fn store_path() -> std::path::PathBuf {
    settings::data_dir().join("TierLists.json")
}

fn load_lists() -> BTreeMap<String, TierList> {
    std::fs::read(store_path())
        .ok()
        .and_then(|data| serde_json::from_slice::<Snapshot>(&data).ok())
        .map(|snapshot| snapshot.lists)
        .unwrap_or_default()
}

#[derive(Clone)]
pub struct TierChart {
    pub id: String,
    pub title: String,
    pub level: String,
    pub lamp: Option<u32>,
    pub rainbow: bool,
    pub badge: String,
    pub badge_color: u32,
    pub grade: String,
    pub grade_color: u32,
    pub iidx: Option<(IidxLevel, String)>,
}

pub struct TierState {
    pub level: String,
    pub lists: BTreeMap<String, TierList>,
    pub search: Entity<gpui_kit::component::input::InputState>,
    pub scroll: ScrollHandle,
    pub columns: usize,
}

#[derive(Clone)]
struct DraggedChart {
    id: String,
    title: String,
}

struct DragPreview {
    title: String,
}

impl Render for DragPreview {
    fn render(&mut self, _: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let p = pal(cx);
        div()
            .flex()
            .items_center()
            .w(px(TILE_WIDTH))
            .h(px(28.0))
            .px(px(8.0))
            .bg(p.flyout)
            .border_1()
            .border_color(p.accent)
            .shadow_lg()
            .child(game_title(&self.title, 12.0, &p))
    }
}

fn level_key(level: &str) -> (i32, String) {
    (level.chars().take_while(char::is_ascii_digit).collect::<String>().parse().unwrap_or(0), level.to_string())
}

fn tier_code(game: Game) -> &'static str {
    match game {
        Game::IidxArcade => "iidx",
        Game::IidxInfinitas => "infinitas",
        Game::SoundVoltex => "sdvx",
        Game::PolarisChord => "polarischord",
        Game::Ddr => "ddr",
        Game::Popn => "popn",
    }
}

pub fn tier_tile(chart: &TierChart, p: &Pal) -> Div {
    let title = match &chart.iidx {
        Some((level, version)) => iidx_title(&chart.title, version, *level, 13.5, p).into_any_element(),
        None => game_title(&chart.title, 12.5, p).into_any_element(),
    };
    let badge = match &chart.iidx {
        Some((level, _)) => iidx_level_badge(*level, chart.level.parse().unwrap_or(0), BadgeLayout::Compact),
        None => level_badge(chart.badge.clone(), &chart.level, hex(chart.badge_color), BadgeLayout::Compact),
    };
    let mut meta = div().flex().items_center().gap(px(4.0)).child(badge).child(div().flex_1());
    if !chart.grade.is_empty() {
        meta = meta.child(match chart.iidx {
            Some(_) => iidx_dj_level(&chart.grade, 11.0, p).into_any_element(),
            None => glyph_text(chart.grade.clone(), PLAYLINE, 10.5, hex(chart.grade_color)).into_any_element(),
        });
    }
    let bar = if chart.rainbow {
        lamp(None, true).w(px(5.0))
    } else {
        div().flex_shrink_0().w(px(5.0)).h_full().bg(chart.lamp.map(hex).unwrap_or(hexa(0x000000, 0.0)))
    };
    div().flex().flex_shrink_0().w(px(TILE_WIDTH)).h(px(TILE_HEIGHT)).bg(if p.dark { hex(0x2C2C2E) } else { hex(0xFFFFFF) }).overflow_hidden().child(bar).child(
        div().flex().flex_col().flex_1().min_w_0().justify_center().gap(px(2.0)).px(px(6.0)).child(div().overflow_hidden().child(title)).child(meta),
    )
}

fn tier_label(name: &str, color: u32, width: f32, size: f32) -> Div {
    div()
        .flex()
        .flex_shrink_0()
        .items_center()
        .justify_center()
        .w(px(width))
        .min_h(px(60.0))
        .bg(hex(color))
        .text_size(px(size))
        .font_weight(FontWeight::BOLD)
        .text_color(hexa(0x000000, 0.85))
        .child(name.to_string())
}

fn image_width(columns: usize) -> f32 {
    IMAGE_LABEL + columns as f32 * TILE_WIDTH + columns.saturating_sub(1) as f32 * TILE_GAP + TILE_GAP * 2.0 + 32.0
}

impl AppView {
    pub fn new_tier_state(window: &mut Window, cx: &mut Context<Self>) -> TierState {
        TierState {
            level: String::new(),
            lists: load_lists(),
            search: cx.new(|cx| gpui_kit::component::input::InputState::new(window, cx).placeholder(t("Scores.Search.Prompt"))),
            scroll: ScrollHandle::new(),
            columns: 4,
        }
    }

    fn tier_play_type(&self) -> &'static str {
        if self.game.is_iidx() || self.game == Game::Ddr { self.play_type.code() } else { "" }
    }

    fn tier_key(&self, level: &str) -> String {
        format!("{}/{}/{level}", tier_code(self.game), self.tier_play_type())
    }

    fn save_tiers(&mut self) {
        self.tier.lists.retain(|_, list| !list.is_empty());
        let snapshot = Snapshot { version: 1, lists: self.tier.lists.clone() };
        if let Ok(data) = serde_json::to_vec(&snapshot) {
            std::fs::write(store_path(), data).ok();
        }
    }

    fn place_chart(&mut self, level: &str, id: &str, tier: Option<&str>, before: Option<&str>, cx: &mut Context<Self>) {
        if before == Some(id) {
            return;
        }
        self.tier.lists.entry(self.tier_key(level)).or_default().place(id, tier, before);
        self.save_tiers();
        cx.notify();
    }

    fn tier_charts(&self) -> Vec<TierChart> {
        let dark = true;
        let played = self.data.played;
        match self.game {
            Game::IidxArcade | Game::IidxInfinitas => self.data.iidx[..played.min(self.data.iidx.len())]
                .iter()
                .flat_map(|record| {
                    IidxLevel::ALL.into_iter().filter_map(move |level| {
                        let score = record.level(level);
                        (score.difficulty > 0).then(|| TierChart {
                            id: format!("{}|{}", record.title, level.name()),
                            title: record.title.clone(),
                            level: score.difficulty.to_string(),
                            lamp: iidx::lamp_color(&score.clear_type, dark),
                            rainbow: score.clear_type == "FULLCOMBO CLEAR",
                            badge: String::new(),
                            badge_color: level.color(),
                            grade: if score.dj_level == "---" { String::new() } else { score.dj_level.clone() },
                            grade_color: 0,
                            iidx: Some((level, record.version.clone())),
                        })
                    })
                })
                .collect(),
            Game::SoundVoltex => self.data.sdvx[..played.min(self.data.sdvx.len())]
                .iter()
                .filter(|record| !record.level.is_empty())
                .map(|record| TierChart {
                    id: format!("{}|{}", record.title, record.difficulty),
                    title: record.title.clone(),
                    level: record.level.clone(),
                    lamp: Some(sdvx::clear_color(&record.clear_type)),
                    rainbow: false,
                    badge: sdvx::difficulty_abbreviation(&record.difficulty).to_string(),
                    badge_color: sdvx::difficulty_color(&record.difficulty),
                    grade: if record.grade == "---" { String::new() } else { record.grade.clone() },
                    grade_color: sdvx::grade_color(&record.grade, dark),
                    iidx: None,
                })
                .collect(),
            Game::PolarisChord => self
                .data
                .polaris
                .iter()
                .filter(|record| !record.level.is_empty())
                .map(|record| TierChart {
                    id: format!("{}|{}", record.title, record.difficulty),
                    title: record.title.clone(),
                    level: record.level.clone(),
                    lamp: Some(polaris::clear_color(&record.clear_type)),
                    rainbow: false,
                    badge: record.difficulty.chars().take(3).collect(),
                    badge_color: polaris::difficulty_color(&record.difficulty),
                    grade: if record.grade == "---" { String::new() } else { record.grade.clone() },
                    grade_color: polaris::grade_color(&record.grade),
                    iidx: None,
                })
                .collect(),
            Game::Popn => self
                .data
                .popn
                .iter()
                .filter(|record| record.level > 0)
                .map(|record| TierChart {
                    id: format!("{}|{}|{}|{}", record.title, record.genre, record.difficulty, record.level),
                    title: record.title.clone(),
                    level: record.level.to_string(),
                    lamp: record.played().then(|| popn::clear_color(record.clear_type())),
                    rainbow: false,
                    badge: record.difficulty.chars().take(3).collect(),
                    badge_color: popn::difficulty_color(&record.difficulty),
                    grade: if record.rank == "---" { String::new() } else { record.rank.clone() },
                    grade_color: popn::rank_color(&record.rank),
                    iidx: None,
                })
                .collect(),
            Game::Ddr => self.data.ddr[..played.min(self.data.ddr.len())]
                .iter()
                .filter(|record| record.level > 0)
                .map(|record| TierChart {
                    id: format!("{}|{}", record.title, record.difficulty),
                    title: record.title.clone(),
                    level: record.level.to_string(),
                    lamp: (!record.clear_kind.is_empty()).then(|| ddr::clear_color(&record.clear_kind, dark)),
                    rainbow: false,
                    badge: record.difficulty.chars().take(3).collect(),
                    badge_color: ddr::difficulty_color(&record.difficulty),
                    grade: ddr::rank_display(&record.rank),
                    grade_color: ddr::rank_color(&record.rank, dark),
                    iidx: None,
                })
                .collect(),
        }
    }

    fn tier_levels(&self, charts: &[TierChart]) -> Vec<String> {
        let prefix = self.tier_key("");
        let mut levels: BTreeSet<String> = charts.iter().map(|chart| chart.level.clone()).collect();
        levels.extend(self.tier.lists.keys().filter_map(|key| key.strip_prefix(&prefix)).map(str::to_string));
        let mut levels: Vec<String> = levels.into_iter().collect();
        levels.sort_by_key(|level| level_key(level));
        levels
    }

    fn tier_tile_element(&self, chart: &TierChart, level: &str, tier: Option<&'static str>, cx: &mut Context<Self>, p: &Pal) -> Stateful<Div> {
        let (id, drop_level, menu_level) = (chart.id.clone(), level.to_string(), level.to_string());
        let (drop_id, menu_id) = (id.clone(), id.clone());
        let hover = p.accent;
        div()
            .id(SharedString::from(format!("tier-tile-{id}")))
            .flex_shrink_0()
            .border_1()
            .border_color(p.accent.opacity(0.0))
            .hover(move |style| style.border_color(hover))
            .drag_over::<DraggedChart>(move |style, _, _, _| style.border_color(hover))
            .child(tier_tile(chart, p))
            .on_drag(DraggedChart { id, title: chart.title.clone() }, |dragged, _, _, cx| {
                let title = dragged.title.clone();
                cx.new(|_| DragPreview { title })
            })
            .on_drop(cx.listener(move |this, dragged: &DraggedChart, _, cx| {
                this.place_chart(&drop_level, &dragged.id, tier, Some(&drop_id), cx);
            }))
            .on_click(cx.listener(move |this, event: &ClickEvent, _, cx| {
                let mut items: Vec<FlyoutItem> = TIERS
                    .iter()
                    .map(|(name, _)| {
                        let (level, id) = (menu_level.clone(), menu_id.clone());
                        FlyoutItem {
                            icon: None,
label: (*name).into(),
                            checked: tier == Some(*name),
                            action: action(move |this, _, cx| this.place_chart(&level, &id, Some(name), None, cx)),
                        }
                    })
                    .collect();
                if tier.is_some() {
                    let (level, id) = (menu_level.clone(), menu_id.clone());
                    items.push(FlyoutItem {
                        icon: None,
label: t("Windows.TierList.Unplace").into(),
                        checked: false,
                        action: action(move |this, _, cx| this.place_chart(&level, &id, None, None, cx)),
                    });
                }
                this.open_flyout(event.position(), items, cx);
            }))
    }

    fn tier_flow(&self, id: SharedString, level: &str, tier: Option<&'static str>, tiles: Vec<Stateful<Div>>, cx: &mut Context<Self>, p: &Pal) -> Stateful<Div> {
        let level = level.to_string();
        let highlight = p.accent.opacity(0.2);
        div()
            .id(id)
            .flex()
            .flex_wrap()
            .flex_1()
            .content_start()
            .gap(px(TILE_GAP - 2.0))
            .p(px(TILE_GAP - 1.0))
            .min_h(px(60.0))
            .bg(card_fill(p))
            .drag_over::<DraggedChart>(move |style, _, _, _| style.bg(highlight))
            .on_drop(cx.listener(move |this, dragged: &DraggedChart, _, cx| this.place_chart(&level, &dragged.id, tier, None, cx)))
            .children(tiles)
    }

    fn tier_title(&self, level: &str) -> String {
        let mut parts = vec![self.game.short_name().to_string()];
        if !self.tier_play_type().is_empty() {
            parts.push(self.tier_play_type().to_string());
        }
        parts.push(format!("LEVEL {level}"));
        parts.join(" ")
    }

    fn copy_tier_link(&mut self, level: &str, cx: &mut Context<Self>) {
        let list = self.tier.lists.get(&self.tier_key(level)).cloned().unwrap_or_default();
        let share = TierShare {
            version: 1,
            game: tier_code(self.game).into(),
            play_type: self.tier_play_type().into(),
            level: level.into(),
            tiers: list.tiers.into_iter().filter(|tier| !tier.1.is_empty()).collect(),
        };
        if let Some(url) = share.url() {
            cx.write_to_clipboard(ClipboardItem::new_string(url));
            self.alert(t("TierList.Share.Link"), t("Windows.TierList.LinkCopied"), cx);
        }
    }

    fn import_tier_link(&mut self, cx: &mut Context<Self>) {
        let share = cx.read_from_clipboard().and_then(|item| item.text()).and_then(|text| TierShare::decode(&text));
        let Some(share) = share.filter(|share| Game::ALL.iter().any(|game| tier_code(*game) == share.game)) else {
            self.alert(t("Windows.TierList.ImportLink"), t("Windows.TierList.ImportLink.Invalid"), cx);
            return;
        };
        let name = Game::ALL.iter().find(|game| tier_code(**game) == share.game).map(|game| game.short_name()).unwrap_or("");
        let description = [name.to_string(), share.play_type.clone(), format!("LEVEL {}", share.level)]
            .into_iter()
            .filter(|part| !part.is_empty())
            .collect::<Vec<_>>()
            .join(" ");
        self.confirm(
            t("TierList.Import.Confirm.Title"),
            tf("TierList.Import.Confirm.Subtitle.%@", &[&description]),
            t("TierList.Import.Confirm.Replace"),
            true,
            action(move |this, window, cx| {
                let share = share.clone();
                if let Some(game) = Game::ALL.into_iter().find(|game| tier_code(*game) == share.game) {
                    this.set_game(game, window, cx);
                }
                if share.play_type == "DP" && this.play_type != PlayType::Double {
                    this.set_play_type(PlayType::Double, cx);
                } else if share.play_type == "SP" && this.play_type != PlayType::Single {
                    this.set_play_type(PlayType::Single, cx);
                }
                this.tier.lists.insert(format!("{}/{}/{}", share.game, share.play_type, share.level), TierList { tiers: share.tiers });
                this.tier.level = share.level;
                this.save_tiers();
                cx.notify();
            }),
            cx,
        );
    }

    fn tier_resolved(&self) -> (Vec<TierChart>, Vec<String>, String) {
        let charts = self.tier_charts();
        let levels = self.tier_levels(&charts);
        let level = if levels.contains(&self.tier.level) { self.tier.level.clone() } else { levels.last().cloned().unwrap_or_default() };
        (charts.into_iter().filter(|chart| chart.level == level).collect(), levels, level)
    }

    pub fn render_tiers(&mut self, window: &mut Window, cx: &mut Context<Self>, p: &Pal) -> AnyElement {
        let (charts, levels, level) = self.tier_resolved();
        let list = self.tier.lists.get(&self.tier_key(&level)).cloned().unwrap_or_default();
        let mut column = div()
            .id("tiers-scroll")
            .flex()
            .flex_col()
            .size_full()
            .overflow_y_scroll()
            .gap(px(8.0))
            .px(px(24.0))
            .pt(px(16.0))
            .pb(px(24.0))
            .child(self.page_title(t("TierList.Title"), p));
        if charts.is_empty() && levels.is_empty() {
            return column
                .child(empty_state(glyph::GRID, t("TierList.NoData.Title"), t("TierList.NoData.Subtitle"), p).h(px(360.0)).child(
                    accent_button("tiers-import", p).mt(px(8.0)).child(t("Shared.Import")).on_click(cx.listener(|this, _, _, cx| this.set_page(Page::Import, cx))),
                ))
                .child(div().flex().justify_center().child(
                    button("tiers-import-link", p).child(icon(glyph::LINK, 13.0)).child(t("Windows.TierList.ImportLink")).on_click(cx.listener(|this, _, _, cx| this.import_tier_link(cx))),
                ))
                .into_any_element();
        }
        let level_items: Vec<(String, bool)> = levels.iter().map(|value| (value.clone(), *value == level)).collect();
        let (image_level, link_level, reset_level) = (level.clone(), level.clone(), level.clone());
        let mut bar = div().flex().flex_wrap().items_center().gap(px(8.0));
        bar = bar
            .child(self.dropdown("tier-level", format!("LEVEL {level}").into(), p).on_click(cx.listener(move |this, event: &ClickEvent, _, cx| {
                let items = level_items
                    .iter()
                    .map(|(value, checked)| {
                        let value = value.clone();
                        FlyoutItem {
                            icon: None,
label: format!("LEVEL {value}").into(),
                            checked: *checked,
                            action: action(move |this, _, cx| {
                                this.tier.level = value.clone();
                                cx.notify();
                            }),
                        }
                    })
                    .collect();
                this.open_flyout(event.position(), items, cx);
            })))
            .child(div().w(px(240.0)).child(Input::new(&self.tier.search).prefix(icon(glyph::SEARCH, 12.0).text_color(p.text_secondary)).cleanable(true)))
            .child(div().flex_1())
            .child(button("tier-image", p).child(icon(glyph::PICTURE, 13.0)).child(t("TierList.Share.Image")).on_click(cx.listener(
                move |this, _, window, cx| {
                    this.tier.level = image_level.clone();
                    this.open_tier_image(window, cx);
                },
            )))
            .child(button("tier-link", p).child(icon(glyph::LINK, 13.0)).child(t("TierList.Share.Link")).on_click(cx.listener(
                move |this, _, _, cx| this.copy_tier_link(&link_level, cx),
            )))
            .child(button("tier-import-link", p).child(t("Windows.TierList.ImportLink")).on_click(cx.listener(|this, _, _, cx| this.import_tier_link(cx))))
            .child(button("tier-reset", p).w(px(32.0)).px(px(0.0)).child(icon(glyph::DELETE, 14.0)).on_click(cx.listener(move |this, _, _, cx| {
                let level = reset_level.clone();
                this.confirm(
                    t("TierList.Reset.Title"),
                    "",
                    t("TierList.Reset.Confirm"),
                    true,
                    action(move |this, _, cx| {
                        let key = this.tier_key(&level);
                        this.tier.lists.remove(&key);
                        this.save_tiers();
                        cx.notify();
                    }),
                    cx,
                );
            })));
        column = column.child(bar).child(text(t("Windows.TierList.Hint"), 12.0, p.text_tertiary));
        let by_id: BTreeMap<&str, &TierChart> = charts.iter().map(|chart| (chart.id.as_str(), chart)).collect();
        let mut rows = div().flex().flex_col().gap(px(2.0)).py(px(2.0)).bg(if p.dark { hexa(0x000000, 0.5) } else { hexa(0x000000, 0.12) });
        for (name, color) in TIERS {
            let tiles = list
                .charts(name)
                .iter()
                .filter_map(|id| by_id.get(id.as_str()))
                .map(|chart| self.tier_tile_element(chart, &level, Some(name), cx, p))
                .collect();
            rows = rows.child(
                div().flex().child(tier_label(name, color, 64.0, 24.0)).child(self.tier_flow(SharedString::from(format!("tier-{name}")), &level, Some(name), tiles, cx, p)),
            );
        }
        let term = compact(&self.tier.search.read(cx).value());
        let mut unplaced: Vec<&TierChart> =
            charts.iter().filter(|chart| list.tier_of(&chart.id).is_none() && (term.is_empty() || compact(&chart.title).contains(&term))).collect();
        unplaced.sort_by(|a, b| a.title.to_lowercase().cmp(&b.title.to_lowercase()));
        let total = unplaced.len();
        let tiles = unplaced.iter().take(UNPLACED_LIMIT).map(|chart| self.tier_tile_element(chart, &level, None, cx, p)).collect();
        column = column
            .child(rows)
            .child(section_header(tf("TierList.Unplaced.%lld", &[&total.to_string()]), p))
            .child(div().flex().child(self.tier_flow("tier-unplaced".into(), &level, None, tiles, cx, p)));
        if total > UNPLACED_LIMIT {
            column = column.child(text(tf("Windows.TierList.More.%lld", &[&(total - UNPLACED_LIMIT).to_string()]), 12.0, p.text_tertiary));
        }
        let _ = window;
        column.into_any_element()
    }

    fn open_tier_image(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        let (charts, _, level) = self.tier_resolved();
        let list = self.tier.lists.get(&self.tier_key(&level)).cloned().unwrap_or_default();
        let ids: BTreeSet<&str> = charts.iter().map(|chart| chart.id.as_str()).collect();
        let counts: Vec<usize> = TIERS.iter().map(|tier| list.charts(tier.0).iter().filter(|id| ids.contains(id.as_str())).count()).collect();
        let available = f32::from(window.viewport_size().width) * 0.94 - 50.0;
        let mut best = (4usize, f32::MAX);
        for columns in 4..=24 {
            let width = image_width(columns);
            if width > available && columns > 4 {
                break;
            }
            let height: f32 = counts
                .iter()
                .map(|count| {
                    let lines = count.div_ceil(columns).max(1) as f32;
                    (lines * (TILE_HEIGHT + 2.0) + (lines - 1.0) * TILE_GAP + TILE_GAP * 2.0).max(60.0) + 2.0
                })
                .sum::<f32>()
                + 80.0;
            let ratio = width / height;
            let difference = (ratio - 4.0 / 3.0).abs();
            if difference < best.1 {
                best = (columns, difference);
            }
            if ratio >= 4.0 / 3.0 {
                break;
            }
        }
        self.tier.columns = best.0;
        self.share.exporting = false;
        self.sheet = Some(Sheet::TierImage);
        cx.notify();
    }

    pub fn render_tier_image_sheet(&mut self, window: &mut Window, cx: &mut Context<Self>, _: &Pal) -> (SharedString, f32, AnyElement) {
        let dark = pal_for(AppTheme { dark: true, accent: self.accent(true) });
        let (charts, _, level) = self.tier_resolved();
        let list = self.tier.lists.get(&self.tier_key(&level)).cloned().unwrap_or_default();
        let by_id: BTreeMap<&str, &TierChart> = charts.iter().map(|chart| (chart.id.as_str(), chart)).collect();
        let width = image_width(self.tier.columns);
        let background = hex(0x1C1C1E);
        let mut rows = div().flex().flex_col().gap(px(2.0)).py(px(2.0)).bg(solid_black());
        for (name, color) in TIERS {
            let tiles = list.charts(name).iter().filter_map(|id| by_id.get(id.as_str())).map(|chart| tier_tile(chart, &dark));
            rows = rows.child(
                div().flex().child(tier_label(name, color, IMAGE_LABEL, 28.0)).child(
                    div().flex().flex_wrap().flex_1().content_start().gap(px(TILE_GAP)).p(px(TILE_GAP)).min_h(px(60.0)).bg(background).children(tiles),
                ),
            );
        }
        let image = div()
            .flex()
            .flex_col()
            .flex_shrink_0()
            .w(px(width))
            .gap(px(12.0))
            .p(px(16.0))
            .bg(background)
            .child(
                div()
                    .flex()
                    .items_center()
                    .px(px(4.0))
                    .child(text(t("TierList.Title"), 20.0, solid_white()).font_weight(FontWeight::BOLD))
                    .child(div().flex_1())
                    .child(text(self.tier_title(&level), 20.0, hexa(0xFFFFFF, 0.6)).font_weight(FontWeight::BOLD)),
            )
            .child(rows);
        let p = pal(cx);
        let preview = div()
            .id("tier-image-preview")
            .flex_shrink_0()
            .w(px(width))
            .max_h(px(preview_height(window) - 48.0))
            .overflow_y_scroll()
            .track_scroll(&self.tier.scroll)
            .child(image);
        let body = div()
            .flex()
            .flex_col()
            .gap(px(16.0))
            .child(preview)
            .child(div().flex().child(div().flex_1()).child(export_buttons("tier-export", &self.tier.scroll, width, "DJDX Tier List.png", cx, &p)));
        (t("TierList.Share.Image").into(), width + 50.0, body.into_any_element())
    }
}
