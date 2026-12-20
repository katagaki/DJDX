use super::app::*;
use super::charts::*;
use super::glyphs::*;
use super::rows::*;
use super::theme::*;
use super::widgets::*;
use crate::data::db;
use crate::data::text::compact;
use crate::data::types::*;
use crate::l10n::{t, tf};
use gpui_kit::component::input::Input;
use gpui_kit::prelude::FluentBuilder;
use gpui_kit::*;

#[derive(Default)]
pub struct ViewerData {
    pub level: Option<IidxLevel>,
    pub history: Vec<f64>,
    pub radar: Option<[f64; 6]>,
    pub links: Vec<(String, String)>,
    pub charts: Vec<(String, Option<String>, Option<String>)>,
    pub note_count: Option<i32>,
}

fn url_encode(value: &str) -> String {
    value
        .bytes()
        .map(|byte| match byte {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => (byte as char).to_string(),
            _ => format!("%{byte:02X}"),
        })
        .collect()
}

fn youtube(query: &str) -> (String, String) {
    (t("Scores.Viewer.OpenYouTube"), format!("https://www.youtube.com/results?search_query={}", url_encode(query)))
}

fn textage_url(chart: &db::TextageChart, level: IidxLevel, play_type: PlayType, second_side: bool) -> Option<String> {
    const BASE36: &[u8] = b"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ";
    let levels = if play_type == PlayType::Single { chart.sp_levels } else { chart.dp_levels };
    let value = levels[level.index()];
    if value <= 0 || value as usize >= BASE36.len() {
        return None;
    }
    let difficulty = match level {
        IidxLevel::Normal => 'N',
        IidxLevel::Hyper => 'H',
        IidxLevel::Another => 'A',
        IidxLevel::Leggendaria => 'X',
        IidxLevel::Beginner => return None,
    };
    let side = if play_type == PlayType::Double { 'D' } else if second_side { '2' } else { '1' };
    let folder = if chart.version == 35 { "s".to_string() } else { chart.version.to_string() };
    Some(format!("https://textage.cc/score/{folder}/{}.html?{side}{difficulty}{}00", chart.tag, BASE36[value as usize] as char))
}

fn chart_viewer_url(chart: &db::TextageChart, level: IidxLevel, play_type: PlayType) -> Option<String> {
    let levels = if play_type == PlayType::Single { chart.sp_levels } else { chart.dp_levels };
    if levels[level.index()] <= 0 {
        return None;
    }
    let difficulty = match level {
        IidxLevel::Beginner => 'b',
        IidxLevel::Normal => 'n',
        IidxLevel::Hyper => 'h',
        IidxLevel::Another => 'a',
        IidxLevel::Leggendaria => 'l',
    };
    let folder = if chart.version == 35 { "s".to_string() } else { chart.version.to_string() };
    let style = if play_type == PlayType::Single { "sp" } else { "dp" };
    Some(format!("https://textage-chart-viewer.vercel.app/chart/{folder}/{}/{difficulty}/{style}", chart.tag))
}

impl AppView {
    pub fn select_row(&mut self, index: usize, window: &mut Window, cx: &mut Context<Self>) {
        if self.selected == Some(index) {
            self.selected = None;
            self.viewer = None;
            self.note_key.clear();
            cx.notify();
            return;
        }
        self.selected = Some(index);
        let level = match self.rows.get(index) {
            Some(Row::Iidx { level, .. }) => Some(*level),
            _ => None,
        };
        self.load_viewer(level, window, cx);
    }

    pub fn load_viewer(&mut self, level: Option<IidxLevel>, window: &mut Window, cx: &mut Context<Self>) {
        let Some(row) = self.selected.and_then(|index| self.rows.get(index).copied()) else { return };
        let mut data = ViewerData { level, ..Default::default() };
        let key;
        match (row, self.game) {
            (Row::Iidx { record, .. }, _) => {
                let record = &self.data.iidx[record];
                let level = level.unwrap_or(IidxLevel::Another);
                let chart_type = if level == IidxLevel::Beginner { PlayType::Single } else { self.play_type };
                data.history = db::iidx_title_history(self.game, self.group_version(), &record.title, self.play_type)
                    .into_iter()
                    .map(|(_, history)| history.level(level).score as f64)
                    .filter(|score| *score > 0.0)
                    .collect();
                data.radar = db::notes_radar(&compact(&record.title), chart_type.code())
                    .into_iter()
                    .find(|entry| entry.difficulty == level.index() as i32)
                    .map(|entry| entry.values);
                if let Some(lookup) = &self.data.lookup {
                    data.note_count = lookup.note_count(&record.title, chart_type, level);
                    data.links.push(youtube(&format!("IIDX {}{} {}", self.play_type.code(), level.code(), record.title)));
                    let legacy = lookup.textage(&record.title);
                    let chart_viewer = lookup.chart_viewer(&record.title).and_then(|chart| chart_viewer_url(chart, level, self.play_type));
                    let sides: &[(&str, bool)] = if self.play_type == PlayType::Single {
                        &[("Scores.Viewer.OpenTextage.1P", false), ("Scores.Viewer.OpenTextage.2P", true)]
                    } else {
                        &[("Scores.Viewer.OpenTextage.DP", false)]
                    };
                    for (key, second_side) in sides {
                        let legacy = legacy.and_then(|chart| textage_url(chart, level, self.play_type, *second_side));
                        if legacy.is_some() || chart_viewer.is_some() {
                            data.charts.push((t(key), legacy, chart_viewer.clone()));
                        }
                    }
                }
                key = format!("{}|{}|{}{}", self.game.id(), record.title, self.play_type.code(), level.code());
            }
            (Row::Index(index), Game::SoundVoltex) => {
                let record = &self.data.sdvx[index];
                data.history = db::sdvx_score_history(&record.title, &record.difficulty).into_iter().map(|point| point.1).collect();
                data.links.push(youtube(&format!("SDVX {} {}", record.title, record.difficulty)));
                key = format!("{}|{}|{}", self.game.id(), record.title, record.difficulty);
            }
            (Row::Index(index), Game::PolarisChord) => {
                let record = &self.data.polaris[index];
                data.history = db::polaris_rate_history(&record.title, &record.difficulty).into_iter().map(|point| point.1).collect();
                data.links.push(youtube(&format!("ポラリスコード {} {}", record.title, record.difficulty)));
                key = format!("{}|{}|{}", self.game.id(), record.title, record.difficulty);
            }
            (Row::Index(index), Game::Popn) => {
                let record = &self.data.popn[index];
                data.history =
                    db::popn_score_history(&record.title, &record.genre, &record.difficulty, record.level).into_iter().map(|point| point.1).collect();
                data.links.push(youtube(&format!("pop'n music {} {}", record.title, record.difficulty)));
                key = format!("{}|{}|{}|{}|{}", self.game.id(), record.title, record.genre, record.difficulty, record.level);
            }
            (Row::Index(index), _) => {
                let record = &self.data.ddr[index];
                data.history =
                    db::ddr_score_history(&record.song_index, &record.style, &record.difficulty).into_iter().map(|point| point.1).collect();
                data.links.push(youtube(&format!("DDR {} {} {}", record.title, record.style, record.difficulty)));
                key = format!("{}|{}|{}{}", self.game.id(), record.title, record.style, record.difficulty);
            }
        }
        self.viewer = Some(data);
        self.note_key.clear();
        let body = db::chart_note(&key);
        self.note.update(cx, |state, cx| state.set_value(body, window, cx));
        self.note_key = key;
        cx.notify();
    }

    fn viewer_links(&self, data: &ViewerData, cx: &mut Context<Self>, p: &Pal) -> Div {
        let link = |id: ElementId, label: String, glyph: &'static str| {
            button(id, p).h(px(28.0)).text_size(px(12.0)).child(icon(glyph, 12.0).text_color(p.text_secondary)).child(label)
        };
        let charts = data.charts.iter().enumerate().map(|(index, (label, legacy, chart_viewer))| {
            let (legacy, chart_viewer) = (legacy.clone(), chart_viewer.clone());
            link(("viewer-chart", index).into(), label.clone(), glyph::NOTE)
                .on_click(cx.listener(move |this, _, window, cx| this.open_textage(legacy.clone(), chart_viewer.clone(), window, cx)))
        });
        let links = data.links.iter().enumerate().map(|(index, (label, url))| {
            let url = url.clone();
            link(("viewer-link", index).into(), label.clone(), glyph::LINK).on_click(move |_, _, cx| cx.open_url(&url))
        });
        chart_card(t("Scores.Viewer.Section.Reference"), p)
            .child(div().flex().flex_wrap().gap(px(6.0)).children(charts.collect::<Vec<_>>()).children(links.collect::<Vec<_>>()))
    }

    fn viewer_note(&self, p: &Pal) -> Div {
        chart_card(t("Scores.Notes"), p).child(Input::new(&self.note))
    }

    fn viewer_history(&self, history: &[f64], min: f64, max: f64, guides: Vec<(f64, Hsla)>, p: &Pal) -> Div {
        let card = chart_card(t("Scores.Viewer.ShowHistory"), p);
        if history.len() < 2 {
            return card.child(text(t("Windows.History.NotEnough"), 12.0, p.text_secondary));
        }
        card.child(line_chart(history.to_vec(), min, max, guides, p.accent, 110.0, p))
    }

    fn generic_history(&self, history: &[f64], p: &Pal) -> Div {
        let low = history.iter().cloned().fold(f64::MAX, f64::min);
        let high = history.iter().cloned().fold(f64::MIN, f64::max);
        let pad = ((high - low) * 0.15).max(high.abs() * 0.002).max(0.01);
        self.viewer_history(history, low - pad, high + pad, Vec::new(), p)
    }

    fn stat(&self, label: String, value: String, p: &Pal) -> Div {
        count_tile(value, label, None, p).min_w(px(110.0))
    }

    fn viewer_iidx(&self, record_index: usize, data: &ViewerData, cx: &mut Context<Self>, p: &Pal) -> Div {
        let record = &self.data.iidx[record_index];
        let level = data.level.unwrap_or(IidxLevel::Another);
        let score = record.level(level);
        let mut header = div().flex().flex_col().items_center().gap(px(5.0)).pt(px(4.0));
        if let Some(version) = iidx::version_named(&record.version) {
            header = header.child(playline_badge(version.name, hex(version.dark), 10.0));
        }
        if !record.genre.is_empty() {
            header = header.child(glyph_text(record.genre.clone(), SYSTEM_HEAVY, 12.0, solid_white()).stroke(hexa(0x000000, 0.7), 0.8).squash(0.92));
        }
        header = header.child(div().max_w_full().overflow_hidden().child(iidx_title(&record.title, &record.version, level, 24.0, p)));
        if !record.artist.is_empty() {
            header = header.child(glyph_text(record.artist.clone(), SYSTEM_HEAVY, 12.0, solid_white()).stroke(hexa(0x000000, 0.7), 0.8).squash(0.92));
        }
        if record.last_play_date != 0 {
            header = header.child(text(tf("Scores.Viewer.LastPlayDate.%@", &[&format_date(record.last_play_date)]), 12.0, p.text_secondary));
        }
        let mut selector = div().flex().flex_wrap().justify_center().gap(px(6.0));
        for option in IidxLevel::ALL {
            let slot = record.level(option);
            if slot.difficulty <= 0 {
                continue;
            }
            let selected = option == level;
            selector = selector.child(
                div()
                    .id(("viewer-level", option.index()))
                    .p(px(3.0))
                    .rounded(px(8.0))
                    .border_2()
                    .border_color(if selected { hex(option.color()) } else { hexa(0x000000, 0.0) })
                    .when(!selected, |element| element.opacity(0.6))
                    .child(iidx_level_badge(option, slot.difficulty, BadgeLayout::Horizontal))
                    .on_click(cx.listener(move |this, _, window, cx| this.load_viewer(Some(option), window, cx))),
            );
        }
        let mut column = div().flex().flex_col().gap(px(SECTION_GAP)).child(header).child(selector);
        let has_score = score.dj_level != "---" && !score.dj_level.is_empty() && score.score > 0;
        if has_score {
            let rate = data.note_count.filter(|notes| *notes > 0).map(|notes| score.score as f32 / (notes * 2) as f32);
            let mut detail = div().flex().flex_col().gap(px(4.0)).child(iidx_clear_type(&score.clear_type, 12.0, p));
            if let Some(rate) = rate {
                detail = detail.child(score_rate_text(rate, 12.0, p));
            }
            column = column.child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(12.0))
                    .px(px(4.0))
                    .child(iidx_dj_level(&score.dj_level, 34.0, p))
                    .child(detail)
                    .child(div().flex_1())
                    .child(iidx_score_text(score.score, 28.0, p)),
            );
            let mut tiles = div().flex().gap(px(GAP));
            if score.pgreat + score.great > 0 {
                tiles = tiles
                    .child(count_tile(score.pgreat.to_string(), "PGREAT", Some(hex(palette::CYAN)), p))
                    .child(count_tile(score.great.to_string(), "GREAT", Some(hex(palette::YELLOW)), p));
            }
            column = column.child(tiles.child(count_tile(score.miss.to_string(), "MISS", Some(hex(palette::RED)), p)));
        } else {
            let mut empty = div().flex().flex_col().gap(px(8.0)).px(px(4.0)).child(text(t("Scores.Viewer.NoDataForCurrentVersion"), 13.0, p.text_secondary));
            if score.clear_type != "NO PLAY" {
                empty = empty.child(
                    div()
                        .flex()
                        .items_center()
                        .child(card_label("CLEAR TYPE", p))
                        .child(div().flex_1())
                        .child(iidx_clear_type(&score.clear_type, 12.0, p)),
                );
            }
            column = column.child(empty);
        }
        column = column.child(section_header(t("Scores.Viewer.Section.Chart"), p));
        if has_score {
            let top = data
                .note_count
                .filter(|notes| *notes > 0)
                .map(|notes| (notes * 2) as f64)
                .unwrap_or_else(|| data.history.iter().cloned().fold(0.0, f64::max));
            let lowest = data.history.iter().cloned().fold(f64::MAX, f64::min).min(top);
            let band = if top > 0.0 { ((lowest * 9.0 / top).floor() - 1.0).clamp(0.0, 7.0) } else { 0.0 };
            let guides = if data.note_count.is_some() {
                vec![
                    (top * 8.0 / 9.0, hex(palette::ORANGE)),
                    (top * 7.0 / 9.0, hex(palette::GRAY)),
                    (top * 6.0 / 9.0, hex(palette::TEAL)),
                ]
            } else {
                Vec::new()
            };
            column = column.child(self.viewer_history(&data.history, top * band / 9.0, top, guides, p));
        }
        if let Some(radar) = data.radar {
            column = column.child(
                chart_card(t("Shared.IIDX.NotesRadar"), p)
                    .child(div().flex().items_center().gap(px(8.0)).child(radar_chart_styled(radar, 43.0, 7.0, 1.5, radar_color(&radar), p)).child(radar_values(radar, p))),
            );
        }
        column
    }

    fn game_header(&self, title: &str, badge: Div, p: &Pal) -> Div {
        div()
            .flex()
            .flex_col()
            .items_center()
            .gap(px(8.0))
            .pt(px(4.0))
            .child(div().max_w_full().text_size(px(22.0)).font_weight(FontWeight::BOLD).text_color(p.text).child(title.to_string()))
            .child(badge)
    }

    fn viewer_other(&self, index: usize, data: &ViewerData, p: &Pal) -> Div {
        let mut column = div().flex().flex_col().gap(px(SECTION_GAP));
        match self.game {
            Game::SoundVoltex => {
                let record = &self.data.sdvx[index];
                column = column.child(self.game_header(
                    &record.title,
                    level_badge(record.difficulty.clone(), &record.level, hex(sdvx::difficulty_color(&record.difficulty)), BadgeLayout::Horizontal),
                    p,
                ));
                if record.high_score > 0 {
                    column = column.child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(12.0))
                            .px(px(4.0))
                            .child(sdvx_grade_text(&record.grade, 28.0))
                            .child(clear_label(&record.clear_type, hex(sdvx::clear_color(&record.clear_type)), 12.0))
                            .child(div().flex_1())
                            .child(sdvx_score_text(record.high_score, 21.0)),
                    );
                    column = column.child(
                        div()
                            .flex()
                            .flex_wrap()
                            .gap(px(GAP))
                            .child(self.stat(t("Analytics.SDVX.Volforce"), format!("{:.3}", record.force() as f64 / 1000.0), p))
                            .child(self.stat("EX SCORE".into(), record.ex_score.to_string(), p))
                            .child(self.stat("PLAY COUNT".into(), record.play_count.to_string(), p))
                            .child(self.stat(t("Shared.ClearCount"), record.clear_count.to_string(), p))
                            .child(self.stat("UC".into(), record.ultimate_chain_count.to_string(), p))
                            .child(self.stat("PUC".into(), record.perfect_count.to_string(), p)),
                    );
                }
            }
            Game::PolarisChord => {
                let record = &self.data.polaris[index];
                column = column.child(self.game_header(
                    &record.title,
                    level_badge(record.difficulty.clone(), &record.level, hex(polaris::difficulty_color(&record.difficulty)), BadgeLayout::Horizontal),
                    p,
                ));
                if record.score > 0 {
                    column = column.child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(12.0))
                            .px(px(4.0))
                            .child(polaris_grade_text(&record.grade, 34.0, p))
                            .child(clear_label(&record.clear_type, hex(polaris::clear_color(&record.clear_type)), 12.0))
                            .child(div().flex_1())
                            .child(gradient_score(format!("{}%", record.achievement_rate), 28.0)),
                    );
                    column = column.child(div().flex().gap(px(GAP)).child(self.stat(t("Shared.Score"), record.score.to_string(), p)));
                }
            }
            Game::Popn => {
                let record = &self.data.popn[index];
                column = column.child(self.game_header(
                    &record.title,
                    level_badge(record.difficulty.clone(), &popn_level(record), hex(popn::difficulty_color(&record.difficulty)), BadgeLayout::Horizontal),
                    p,
                ));
                if record.played() {
                    let mut line = div().flex().items_center().gap(px(12.0)).px(px(4.0));
                    if record.rank != "---" {
                        line = line.child(popn_rank_text(&record.rank, 34.0, p));
                    }
                    column = column.child(
                        line.child(clear_label(&popn::medal_abbreviation(&record.medal), hex(popn::clear_color(record.clear_type())), 12.0))
                            .child(div().flex_1())
                            .child(gradient_score(record.score.to_string(), 28.0)),
                    );
                    column = column.child(
                        div().flex().gap(px(GAP)).child(self.stat(t("Shared.Popn.PopnClass"), format!("{:.2}", record.class_point()), p)),
                    );
                }
            }
            _ => {
                let record = &self.data.ddr[index];
                let level = if record.level > 0 { record.level.to_string() } else { "-".into() };
                column = column.child(self.game_header(
                    &record.title,
                    level_badge(
                        format!("{} {}", record.style, record.difficulty),
                        &level,
                        hex(ddr::difficulty_color(&record.difficulty)),
                        BadgeLayout::Horizontal,
                    ),
                    p,
                ));
                if record.score > 0 {
                    column = column.child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(12.0))
                            .px(px(4.0))
                            .child(glyph_text(ddr::rank_display(&record.rank), PLAYLINE, 34.0, hex(ddr::rank_color(&record.rank, p.dark))))
                            .child(clear_label(&ddr::clear_display(&record.clear_kind), hex(ddr::clear_color(&record.clear_kind, p.dark)), 12.0))
                            .child(div().flex_1())
                            .child(gradient_score(record.score.to_string(), 28.0)),
                    );
                    if record.flare_skill > 0 {
                        column = column.child(
                            div()
                                .flex()
                                .gap(px(GAP))
                                .child(self.stat("FLARE SKILL".into(), record.flare_skill.to_string(), p))
                                .child(self.stat("FLARE RANK".into(), record.flare_rank.to_uppercase(), p)),
                        );
                    }
                }
            }
        }
        column.child(section_header(t("Scores.Viewer.Section.Chart"), p)).child(self.generic_history(&data.history, p))
    }

    pub fn render_viewer(&mut self, index: usize, fill: bool, cx: &mut Context<Self>, p: &Pal) -> AnyElement {
        let (Some(row), Some(data)) = (self.rows.get(index).copied(), self.viewer.take()) else {
            return div().into_any_element();
        };
        let body = match row {
            Row::Iidx { record, .. } => self.viewer_iidx(record, &data, cx, p),
            Row::Index(index) => self.viewer_other(index, &data, p),
        };
        let body = body.child(self.viewer_links(&data, cx, p)).child(self.viewer_note(p));
        self.viewer = Some(data);
        let frame = if fill { div().flex_1().min_w_0() } else { div().flex_shrink_0().w(px(420.0)) };
        frame
            .relative()
            .h_full()
            .rounded(px(6.0))
            .bg(card_fill(p))
            .border_1()
            .border_color(p.card_stroke)
            .overflow_hidden()
            .child(div().id("viewer-scroll").size_full().overflow_y_scroll().p(px(14.0)).child(body))
            .child(
                subtle_button("viewer-close", p)
                    .absolute()
                    .top(px(6.0))
                    .right(px(6.0))
                    .w(px(28.0))
                    .h(px(28.0))
                    .px(px(0.0))
                    .child(icon(glyph::CANCEL, 10.0))
                    .on_click(cx.listener(|this, _, _, cx| {
                        this.selected = None;
                        this.viewer = None;
                        this.note_key.clear();
                        cx.notify();
                    })),
            )
            .into_any_element()
    }
}
