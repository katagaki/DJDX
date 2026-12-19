use super::app::*;
use super::charts::*;
use super::glyphs::*;
use super::rows::*;
use super::theme::*;
use super::widgets::*;
use crate::data::db::{self, DdrRecord, IidxRecord, PolarisRecord, PopnRecord, SdvxRecord};
use crate::data::profile;
use crate::data::types::*;
use crate::l10n::t;
use crate::platform;
use crate::settings;
use gpui_kit::component::input::Input;
use gpui_kit::component::switch::Switch;
use gpui_kit::*;
use std::path::PathBuf;
use std::time::Duration;

pub const CARD_WIDTH: f32 = 390.0;
const ROW_LIMITS: [i64; 4] = [3, 5, 10, 15];

#[derive(Clone)]
pub enum ShareItem {
    Iidx(IidxRecord, IidxLevel, Option<f32>),
    Sdvx(SdvxRecord),
    Polaris(PolarisRecord),
    Popn(PopnRecord),
    Ddr(DdrRecord),
}

impl ShareItem {
    fn sort_key(&self) -> (f64, i32, f64) {
        match self {
            ShareItem::Iidx(record, level, rate) => {
                let score = record.level(*level);
                (score.difficulty as f64, score.score, rate.unwrap_or(0.0) as f64)
            }
            ShareItem::Sdvx(record) => (record.level_value(), record.high_score, record.ex_score as f64),
            ShareItem::Polaris(record) => (record.level_value(), record.score, record.rate()),
            ShareItem::Popn(record) => (record.level as f64, record.score, record.class_point()),
            ShareItem::Ddr(record) => (record.level as f64, record.score, record.score as f64),
        }
    }

    fn play_date(&self) -> Option<i64> {
        match self {
            ShareItem::Iidx(record, level, _) => {
                let score = record.level(*level);
                Some(if score.score != 0 || score.clear_type != "NO PLAY" { record.last_play_date } else { 0 })
            }
            _ => None,
        }
    }
}

#[derive(Clone, Default)]
pub struct ShareProfile {
    pub name: Option<String>,
    pub ratings: Vec<(String, String)>,
    pub avatar: Option<PathBuf>,
    pub radar: Option<[f64; 6]>,
}

impl ShareProfile {
    fn has_visuals(&self) -> bool {
        self.avatar.is_some() || self.radar.is_some()
    }

    fn is_empty(&self) -> bool {
        self.name.as_deref().unwrap_or("").is_empty() && self.ratings.is_empty() && !self.has_visuals()
    }

    pub fn load(game: Game, play_type: PlayType) -> ShareProfile {
        let stored = |key: &str| Some(settings::string(key, "")).filter(|value| !value.is_empty());
        let rating = |label: &str, key: &str| stored(key).map(|value| (label.to_string(), value)).into_iter().collect::<Vec<_>>();
        let double = play_type == PlayType::Double;
        match game {
            Game::IidxArcade | Game::IidxInfinitas => ShareProfile {
                name: stored("Profile.IIDX.DJName"),
                ratings: stored(if double { "Profile.IIDX.DPRank" } else { "Profile.IIDX.SPRank" })
                    .filter(|rank| rank != "--")
                    .map(|rank| (String::new(), rank))
                    .into_iter()
                    .collect(),
                avatar: profile::image("Qpro"),
                radar: profile::radar(play_type.code()),
            },
            Game::SoundVoltex => ShareProfile {
                name: stored("SDVXProfile.PlayerName").map(|name| name.replace('\n', " ")),
                ratings: rating("VOLFORCE", "SDVXProfile.Volforce"),
                ..Default::default()
            },
            Game::Ddr => ShareProfile {
                name: stored("DDRProfile.DancerName"),
                ratings: rating("FLARE SKILL", if double { "DDRProfile.FlareSkill.DOUBLE" } else { "DDRProfile.FlareSkill.SINGLE" }),
                ..Default::default()
            },
            Game::PolarisChord => ShareProfile {
                name: stored("PolarisChordProfile.PlayerName"),
                ratings: rating("PA SKILL", "PolarisChordProfile.PASkill"),
                ..Default::default()
            },
            Game::Popn => ShareProfile {
                name: stored("PopnProfile.PlayerName"),
                ratings: rating(&t("Shared.Popn.PopnClass"), "PopnProfile.PopnClass"),
                ..Default::default()
            },
        }
    }
}

#[derive(Clone, PartialEq)]
pub enum ShareBackground {
    Gradient(usize),
    Custom,
    Photo,
}

pub const GRADIENTS: [Option<(u32, u32)>; 6] = [
    None,
    Some((0x291F5C, 0x05051A)),
    Some((0xFA7354, 0x731C6B)),
    Some((0x009ED1, 0x08245C)),
    Some((0x33D999, 0x3D298C)),
    Some((0x474747, 0x0D0D0D)),
];

pub fn gradient_colors(index: usize, accent: u32) -> (Hsla, Hsla) {
    match GRADIENTS.get(index).copied().flatten() {
        Some((top, bottom)) => (hex(top), hex(bottom)),
        None => (hex(accent), mix(hex(accent), solid_black(), 0.75)),
    }
}

fn diagonal(colors: (Hsla, Hsla)) -> Background {
    linear_gradient(135.0, linear_color_stop(colors.0, 0.0), linear_color_stop(colors.1, 1.0))
}

pub struct ShareCard<'a> {
    pub game: Game,
    pub profile: Option<&'a ShareProfile>,
    pub items: &'a [ShareItem],
    pub play_style: Option<&'a str>,
    pub title: Option<String>,
    pub colors: (Hsla, Hsla),
    pub photo: Option<PathBuf>,
}

fn white(alpha: f32) -> Hsla {
    hexa(0xFFFFFF, alpha)
}

fn profile_text(profile: &ShareProfile, trailing: bool) -> Div {
    let mut column = div().flex().flex_col().gap(px(2.0)).min_w_0();
    if trailing {
        column = column.items_end();
    }
    if let Some(name) = profile.name.as_ref().filter(|name| !name.is_empty()) {
        column = column.child(glyph_text(name.clone(), PLAYLINE, 16.0, solid_white()));
    }
    for (label, value) in &profile.ratings {
        let numeric = value.chars().next().is_some_and(|character| character.is_ascii_digit());
        let mut row = div().flex().items_center().gap(px(4.0));
        if !label.is_empty() {
            row = row.child(glyph_text(label.clone(), FontSpec::new(Family::Playline, Weight::Regular, Width::Standard), 11.0, white(0.7)));
        }
        column = column.child(row.child(glyph_text(value.clone(), if numeric { SCORELINE } else { PLAYLINE }, 13.0, solid_white())));
    }
    column
}

fn share_row(item: &ShareItem, p: &Pal) -> Div {
    const SIZE: f32 = 11.0;
    let mut metrics = div().flex().items_center().gap(px(8.0)).h(px(14.0));
    let mut column = div().flex().flex_col().flex_1().min_w_0().overflow_hidden().justify_center().gap(px(2.0));
    let (lamp, badge, height) = match item {
        ShareItem::Iidx(record, level, rate) => {
            let score = record.level(*level);
            column = column.child(iidx_title(&record.title, &record.version, *level, 15.0, p));
            if !record.artist.is_empty() {
                column = column.child(small_outlined(&record.artist, 11.0));
            }
            if score.score != 0 {
                if !score.dj_level.is_empty() && score.dj_level != "---" {
                    metrics = metrics.child(iidx_dj_level(&score.dj_level, SIZE, p));
                }
                if let Some(rate) = rate {
                    metrics = metrics.child(glyph_text(format!("{:.1}%", rate * 100.0), SCORELINE, SIZE, white(0.7)));
                }
                metrics = metrics.child(iidx_score_text(score.score, SIZE, p));
                column = column.child(metrics);
            }
            (iidx_lamp(&score.clear_type, p), iidx_level_badge(*level, score.difficulty, BadgeLayout::Horizontal), 62.0)
        }
        ShareItem::Sdvx(record) => {
            column = column.child(game_title(&record.title, 14.0, p));
            if !record.grade.is_empty() && record.grade != "---" {
                metrics = metrics.child(sdvx_grade_text(&record.grade, SIZE));
            }
            if record.high_score > 0 {
                metrics = metrics.child(sdvx_score_text(record.high_score, SIZE));
            }
            let color = hex(sdvx::clear_color(&record.clear_type));
            column = column.child(metrics.child(clear_label(sdvx::clear_abbreviation(&record.clear_type), color, SIZE)));
            let played = record.clear_type != "NO PLAY" && !record.clear_type.is_empty();
            (
                lamp(played.then_some(color), false),
                level_badge(
                    sdvx::difficulty_abbreviation(&record.difficulty),
                    &record.level,
                    hex(sdvx::difficulty_color(&record.difficulty)),
                    BadgeLayout::Horizontal,
                ),
                50.0,
            )
        }
        ShareItem::Polaris(record) => {
            column = column.child(game_title(&record.title, 14.0, p));
            if !record.achievement_rate.is_empty() {
                metrics = metrics.child(gradient_score(format!("{}%", record.achievement_rate), SIZE));
            }
            if !record.grade.is_empty() && record.grade != "---" {
                metrics = metrics.child(polaris_grade_text(&record.grade, SIZE, p));
            }
            let color = hex(polaris::clear_color(&record.clear_type));
            column = column.child(metrics.child(clear_label(polaris::clear_abbreviation(&record.clear_type), color, SIZE)));
            let played = record.clear_type != "NO PLAY" && !record.clear_type.is_empty();
            (
                lamp(played.then_some(color), false),
                level_badge(record.difficulty.clone(), &record.level, hex(polaris::difficulty_color(&record.difficulty)), BadgeLayout::Horizontal),
                50.0,
            )
        }
        ShareItem::Popn(record) => {
            column = column.child(game_title(&record.title, 14.0, p));
            let color = hex(popn::clear_color(record.clear_type()));
            if record.played() {
                metrics = metrics.child(gradient_score(record.score.to_string(), SIZE));
                if record.rank != "---" {
                    metrics = metrics.child(popn_rank_text(&record.rank, SIZE, p));
                }
                metrics = metrics.child(clear_label(&popn::medal_abbreviation(&record.medal), color, SIZE));
            }
            column = column.child(metrics);
            (
                lamp(record.played().then_some(color), false),
                level_badge(record.difficulty.clone(), &popn_level(record), hex(popn::difficulty_color(&record.difficulty)), BadgeLayout::Horizontal),
                50.0,
            )
        }
        ShareItem::Ddr(record) => {
            column = column.child(game_title(&record.title, 14.0, p));
            if record.score > 0 {
                metrics = metrics.child(gradient_score(record.score.to_string(), SIZE));
            }
            if !record.rank.is_empty() {
                metrics = metrics.child(glyph_text(ddr::rank_display(&record.rank), PLAYLINE, SIZE, hex(ddr::rank_color(&record.rank, true))));
            }
            let color = (!record.clear_kind.is_empty()).then(|| hex(ddr::clear_color(&record.clear_kind, true)));
            if let Some(color) = color {
                metrics = metrics.child(clear_label(&ddr::clear_display(&record.clear_kind), color, SIZE));
            }
            column = column.child(metrics);
            let level = if record.level > 0 { record.level.to_string() } else { "-".to_string() };
            (
                lamp(color, false),
                level_badge(record.difficulty.clone(), &level, hex(ddr::difficulty_color(&record.difficulty)), BadgeLayout::Horizontal),
                50.0,
            )
        }
    };
    div().flex().flex_shrink_0().items_center().w_full().h(px(height)).gap(px(10.0)).pr(px(6.0)).child(lamp).child(column).child(badge)
}

pub fn share_card(card: ShareCard) -> Div {
    let p = pal_for(AppTheme { dark: true, accent: 0xFFFFFF });
    let regular = FontSpec::new(Family::Playline, Weight::Regular, Width::Standard);
    let mut top = div()
        .flex()
        .items_center()
        .gap(px(10.0))
        .child(
            img(SharedString::from(format!("icons/{}-dark.png", card.game.icon())))
                .size(px(36.0))
                .flex_shrink_0()
                .rounded(px(8.0)),
        )
        .child(
            div()
                .flex()
                .flex_col()
                .gap(px(1.0))
                .min_w_0()
                .child(div().flex().items_center().h(px(19.0)).child(glyph_text(card.game.display_name(), PLAYLINE, 15.0, solid_white())))
                .child(div().flex().items_center().h(px(14.0)).child(glyph_text(format_date(db::now()), regular, 11.0, white(0.7)))),
        )
        .child(div().flex_1());
    let profile = card.profile.filter(|profile| !profile.is_empty());
    if let Some(profile) = profile.filter(|profile| !profile.has_visuals()) {
        top = top.child(profile_text(profile, true));
    }
    if let Some(style) = card.play_style {
        top = top.child(
            div()
                .flex()
                .flex_shrink_0()
                .items_center()
                .h(px(26.0))
                .px(px(10.0))
                .rounded(px(13.0))
                .bg(white(0.2))
                .child(glyph_text(style.to_string(), PLAYLINE, 13.0, solid_white())),
        );
    }
    let mut content = div().relative().flex().flex_col().gap(px(14.0)).p(px(20.0)).child(top);
    if let Some(profile) = profile.filter(|profile| profile.has_visuals()) {
        let mut band = div().flex().items_center().gap(px(12.0));
        if let Some(avatar) = &profile.avatar {
            band = band.child(img(avatar.clone()).h(px(110.0)).flex_shrink_0().object_fit(ObjectFit::Contain));
        }
        band = band.child(profile_text(profile, false)).child(div().flex_1());
        if let Some(radar) = profile.radar {
            band = band.child(radar_chart_styled(radar, 40.0, 8.0, 1.5, player_radar_color(&radar), &p));
        }
        content = content.child(band);
    }
    if !card.items.is_empty() {
        let mut list = div().flex().flex_col().rounded(px(14.0)).bg(hexa(0x000000, 0.4)).overflow_hidden();
        for (index, item) in card.items.iter().enumerate() {
            if index > 0 {
                list = list.child(div().flex_shrink_0().h(px(1.0)).ml(px(18.0)).bg(white(0.12)));
            }
            list = list.child(share_row(item, &p));
        }
        let mut block = div().flex().flex_col().gap(px(6.0));
        if let Some(title) = card.title {
            block = block.child(div().px(px(4.0)).child(glyph_text(title, PLAYLINE, 13.0, white(0.85))));
        }
        content = content.child(block.child(list));
    }
    content = content.child(div().flex().justify_end().px(px(4.0)).child(glyph_text("DJDX", PLAYLINE, 11.0, white(0.7))));
    let mut frame = div().relative().flex_shrink_0().w(px(CARD_WIDTH)).overflow_hidden().text_color(solid_white());
    frame = match card.photo {
        Some(photo) => frame
            .bg(solid_black())
            .child(img(photo).absolute().top_0().left_0().size_full().object_fit(ObjectFit::Cover))
            .child(div().absolute().top_0().left_0().size_full().bg(hexa(0x000000, 0.35))),
        None => frame.bg(diagonal(card.colors)),
    };
    frame.child(content)
}

pub struct ShareState {
    pub background: ShareBackground,
    pub photo: Option<PathBuf>,
    pub scroll: ScrollHandle,
    pub exporting: bool,
}

impl Default for ShareState {
    fn default() -> Self {
        Self { background: ShareBackground::Gradient(0), photo: None, scroll: ScrollHandle::new(), exporting: false }
    }
}

pub fn parse_hex(value: &str) -> Option<u32> {
    let value = value.trim().trim_start_matches('#');
    (value.len() == 6).then(|| u32::from_str_radix(value, 16).ok()).flatten()
}

pub fn export_image(
    scroll: ScrollHandle,
    width: f32,
    name: &'static str,
    copy: bool,
    window: &mut Window,
    cx: &mut Context<AppView>,
) {
    let bounds = scroll.bounds();
    let scale = window.scale_factor();
    let x = (f32::from(bounds.origin.x) * scale).round() as i32;
    let y = (f32::from(bounds.origin.y) * scale).round() as i32;
    let width = (width.min(f32::from(bounds.size.width)) * scale).floor() as i32;
    let visible = (f32::from(bounds.size.height) * scale).floor() as i32;
    let total = ((f32::from(bounds.size.height) + f32::from(scroll.max_offset().y)) * scale).floor() as i32;
    let start = scroll.offset();
    cx.spawn_in(window, async move |this, cx| {
        let mut image = image::RgbaImage::new(width.max(1) as u32, total.max(1) as u32);
        let mut done = 0;
        let mut failed = width <= 0 || visible <= 0;
        while !failed && done < total {
            let top = done.min(total - visible).max(0);
            scroll.set_offset(point(start.x, px(-(top as f32) / scale)));
            this.update(cx, |_, cx| cx.notify()).ok();
            cx.background_executor().timer(Duration::from_millis(220)).await;
            match platform::capture_client(x, y, width, visible.min(total)) {
                Some(shot) => {
                    let skip = (done - top) as u32;
                    for row in skip..shot.height() {
                        for column in 0..shot.width() {
                            image.put_pixel(column, done as u32 + row - skip, *shot.get_pixel(column, row));
                        }
                    }
                    done += shot.height() as i32 - skip as i32;
                }
                None => failed = true,
            }
        }
        scroll.set_offset(start);
        let bytes = if failed { None } else { platform::encode_png(&image) };
        let Some(bytes) = bytes else {
            this.update(cx, |this, cx| {
                this.share.exporting = false;
                this.alert(t("ShareCard.Title"), t("TierList.Share.Image.Failed"), cx);
            })
            .ok();
            return;
        };
        if copy {
            this.update(cx, |this, cx| {
                cx.write_to_clipboard(ClipboardItem::new_image(&Image::from_bytes(ImageFormat::Png, bytes)));
                this.share.exporting = false;
                this.alert(t("ShareCard.Title"), t("Windows.Share.Copied"), cx);
            })
            .ok();
            return;
        }
        let directory = dirs::picture_dir().or_else(dirs::home_dir).unwrap_or_default();
        let path = this.update(cx, |_, cx| cx.prompt_for_new_path(&directory, Some(name))).ok();
        if let Some(path) = path {
            if let Ok(Ok(Some(path))) = path.await {
                let path = if path.extension().is_none() { path.with_extension("png") } else { path };
                let written = std::fs::write(&path, &bytes).is_ok();
                this.update(cx, |this, cx| {
                    if !written {
                        this.alert(t("ShareCard.Title"), t("TierList.Share.Image.Failed"), cx);
                    }
                })
                .ok();
            }
        }
        this.update(cx, |this, cx| {
            this.share.exporting = false;
            cx.notify();
        })
        .ok();
    })
    .detach();
}

pub fn export_buttons(
    id: &'static str,
    scroll: &ScrollHandle,
    width: f32,
    name: &'static str,
    cx: &mut Context<AppView>,
    p: &Pal,
) -> Div {
    let (save_scroll, copy_scroll) = (scroll.clone(), scroll.clone());
    div()
        .flex()
        .gap(px(8.0))
        .child(
            accent_button((id, 0usize), p)
                .child(icon(glyph::DOWNLOAD, 13.0))
                .child(t("Windows.Share.Save"))
                .on_click(cx.listener(move |this, _, window, cx| {
                    if !std::mem::replace(&mut this.share.exporting, true) {
                        export_image(save_scroll.clone(), width, name, false, window, cx);
                    }
                })),
        )
        .child(button((id, 1usize), p).child(t("Windows.Share.Copy")).on_click(cx.listener(move |this, _, window, cx| {
            if !std::mem::replace(&mut this.share.exporting, true) {
                export_image(copy_scroll.clone(), width, name, true, window, cx);
            }
        })))
}

pub fn preview_height(window: &Window) -> f32 {
    (f32::from(window.viewport_size().height) * 0.9 - 52.0 - 26.0).max(240.0)
}

impl AppView {
    pub fn share_items(&self) -> Vec<ShareItem> {
        self.rows
            .iter()
            .map(|row| match (*row, self.game) {
                (Row::Iidx { record, level, rate }, _) => ShareItem::Iidx(self.data.iidx[record].clone(), level, rate),
                (Row::Index(index), Game::SoundVoltex) => ShareItem::Sdvx(self.data.sdvx[index].clone()),
                (Row::Index(index), Game::PolarisChord) => ShareItem::Polaris(self.data.polaris[index].clone()),
                (Row::Index(index), Game::Popn) => ShareItem::Popn(self.data.popn[index].clone()),
                (Row::Index(index), _) => ShareItem::Ddr(self.data.ddr[index].clone()),
            })
            .collect()
    }

    pub fn share_play_style(&self) -> Option<&'static str> {
        match self.game {
            Game::IidxArcade | Game::IidxInfinitas | Game::Ddr => Some(self.play_type.code()),
            _ => None,
        }
    }

    pub fn open_share(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        let color = format!("#{:06X}", settings::int("ShareCard.CustomColor", 0x7A4DFF));
        self.share_color.update(cx, |input, cx| input.set_value(color, window, cx));
        self.share.exporting = false;
        self.sheet = Some(Sheet::Share);
        cx.notify();
    }

    fn visible_share_items(&self) -> (Vec<ShareItem>, Option<String>) {
        if !settings::bool("ShareCard.ChartsVisible", true) {
            return (Vec::new(), None);
        }
        let best = settings::string("ShareCard.Order", "current") == "best";
        let limit = settings::int("ShareCard.RowLimit", 10);
        let mut items = self.share_items();
        if best {
            items.retain(|item| {
                let key = item.sort_key();
                key.1 > 0 || key.2 > 0.0
            });
            items.sort_by(|a, b| b.sort_key().partial_cmp(&a.sort_key()).unwrap_or(std::cmp::Ordering::Equal));
        }
        if limit == 0 && self.game.is_iidx() {
            let today = db::start_of_day(db::local_date(db::now()));
            items.retain(|item| item.play_date().is_some_and(|date| date >= today));
            items.truncate(40);
        } else {
            items.truncate(if limit == 0 { 10 } else { limit as usize });
        }
        let title = (best && !items.is_empty()).then(|| format!("BEST {}", items.len()));
        (items, title)
    }

    fn share_swatch(&self, index: usize, background: ShareBackground, fill: Div, cx: &mut Context<Self>, p: &Pal) -> Stateful<Div> {
        let selected = self.share.background == background;
        div()
            .id(("share-swatch", index))
            .p(px(3.0))
            .rounded(px(11.0))
            .border_2()
            .border_color(if selected { p.text } else { p.text.opacity(0.0) })
            .child(fill.size(px(44.0)).rounded(px(8.0)).overflow_hidden())
            .on_click(cx.listener(move |this, _, window, cx| {
                if background == ShareBackground::Photo && (this.share.photo.is_none() || this.share.background == ShareBackground::Photo) {
                    this.pick_share_photo(window, cx);
                } else {
                    this.share.background = background.clone();
                }
                cx.notify();
            }))
    }

    fn pick_share_photo(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        let paths = cx.prompt_for_paths(PathPromptOptions { files: true, directories: false, multiple: false, prompt: None });
        cx.spawn_in(window, async move |this, cx| {
            if let Ok(Ok(Some(paths))) = paths.await {
                if let Some(path) = paths.into_iter().next() {
                    this.update(cx, |this, cx| {
                        this.share.photo = Some(path);
                        this.share.background = ShareBackground::Photo;
                        cx.notify();
                    })
                    .ok();
                }
            }
        })
        .detach();
    }

    fn share_toggle(&self, title: String, key: &'static str, cx: &mut Context<Self>, p: &Pal) -> Div {
        let entity = cx.entity().downgrade();
        div().flex().items_center().gap(px(12.0)).h(px(36.0)).child(text(title, 14.0, p.text)).child(div().flex_1()).child(
            Switch::new(key).checked(settings::bool(key, true)).on_click(move |checked, _, cx| {
                settings::set_bool(key, *checked);
                entity.update(cx, |_, cx| cx.notify()).ok();
            }),
        )
    }

    pub fn render_share_sheet(&mut self, window: &mut Window, cx: &mut Context<Self>, p: &Pal) -> (SharedString, f32, AnyElement) {
        let accent = self.accent(true);
        let custom = parse_hex(&self.share_color.read(cx).value()).unwrap_or(settings::int("ShareCard.CustomColor", 0x7A4DFF) as u32);
        if custom as i64 != settings::int("ShareCard.CustomColor", 0x7A4DFF) {
            settings::set_int("ShareCard.CustomColor", custom as i64);
        }
        let custom_colors = (hex(custom), mix(hex(custom), solid_black(), 0.75));
        let profile = ShareProfile::load(self.game, self.play_type);
        let (items, title) = self.visible_share_items();
        let colors = match self.share.background {
            ShareBackground::Gradient(index) => gradient_colors(index, accent),
            _ => custom_colors,
        };
        let card = share_card(ShareCard {
            game: self.game,
            profile: settings::bool("ShareCard.ProfileVisible", true).then_some(&profile),
            items: &items,
            play_style: self.share_play_style(),
            title,
            colors,
            photo: (self.share.background == ShareBackground::Photo).then(|| self.share.photo.clone()).flatten(),
        });
        let preview = div()
            .id("share-preview")
            .flex_shrink_0()
            .w(px(CARD_WIDTH))
            .max_h(px(preview_height(window)))
            .overflow_y_scroll()
            .track_scroll(&self.share.scroll)
            .child(card);

        let mut swatches = div().flex().flex_wrap().gap(px(4.0));
        for index in 0..GRADIENTS.len() {
            let fill = div().bg(diagonal(gradient_colors(index, accent)));
            swatches = swatches.child(self.share_swatch(index, ShareBackground::Gradient(index), fill, cx, p));
        }
        swatches = swatches
            .child(self.share_swatch(
                10,
                ShareBackground::Custom,
                div().flex().items_center().justify_center().bg(diagonal(custom_colors)).child(icon(glyph::EDIT, 14.0).text_color(solid_white())),
                cx,
                p,
            ))
            .child(self.share_swatch(
                11,
                ShareBackground::Photo,
                div().flex().items_center().justify_center().bg(p.control_hover).child(icon(glyph::OPEN_FILE, 16.0).text_color(p.text)),
                cx,
                p,
            ));
        let mut options = div().flex().flex_col().flex_1().min_w(px(260.0)).gap(px(10.0)).child(card_label(t("ShareCard.Background"), p)).child(swatches);
        if self.share.background == ShareBackground::Custom {
            options = options.child(
                div().flex().items_center().gap(px(12.0)).child(text(t("ShareCard.Color"), 14.0, p.text)).child(div().flex_1()).child(
                    div().w(px(120.0)).child(Input::new(&self.share_color)),
                ),
            );
        }
        options = options.child(div().h(px(1.0)).bg(p.hairline));
        if !profile.is_empty() {
            options = options.child(self.share_toggle(t("ShareCard.ShowProfile"), "ShareCard.ProfileVisible", cx, p));
        }
        options = options.child(self.share_toggle(t("ShareCard.ShowCharts"), "ShareCard.ChartsVisible", cx, p));
        if settings::bool("ShareCard.ChartsVisible", true) {
            let order = settings::string("ShareCard.Order", "current");
            let mut orders = div().flex().flex_wrap().gap(px(6.0));
            for (index, (value, key)) in [("current", "ShareCard.Order.Current"), ("best", "ShareCard.Order.Best")].into_iter().enumerate() {
                orders = orders.child(chip(("share-order", index), t(key), order == value, p).on_click(cx.listener(move |_, _, _, cx| {
                    settings::set_string("ShareCard.Order", value);
                    cx.notify();
                })));
            }
            let limit = settings::int("ShareCard.RowLimit", 10);
            let mut limits = div().flex().flex_wrap().gap(px(6.0));
            let mut choices: Vec<(i64, String)> = ROW_LIMITS.iter().map(|limit| (*limit, limit.to_string())).collect();
            if self.game.is_iidx() {
                choices.push((0, t("ShareCard.RowLimit.Today")));
            }
            for (index, (value, label)) in choices.into_iter().enumerate() {
                limits = limits.child(chip(("share-limit", index), label, limit == value, p).on_click(cx.listener(move |_, _, _, cx| {
                    settings::set_int("ShareCard.RowLimit", value);
                    cx.notify();
                })));
            }
            options = options
                .child(card_label(t("ShareCard.Order"), p))
                .child(orders)
                .child(card_label(t("ShareCard.RowLimit"), p))
                .child(limits);
        }
        options = options.child(div().flex_1().min_h(px(8.0))).child(export_buttons("share-export", &self.share.scroll, CARD_WIDTH, "DJDX.png", cx, p));
        (t("ShareCard.Title").into(), 760.0, div().flex().items_start().gap(px(24.0)).child(preview).child(options).into_any_element())
    }
}
