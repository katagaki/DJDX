use super::app::*;
use super::charts::*;
use super::glyphs::*;
use super::rows::*;
use super::theme::*;
use super::widgets::*;
use crate::data::db::{self, IidxRecord};
use crate::data::types::*;
use crate::l10n::t;
use gpui_kit::*;
use std::collections::{BTreeMap, HashMap};

pub struct Part {
    pub label: String,
    pub count: i64,
    pub color: u32,
}

pub struct Breakdown {
    pub title: String,
    pub parts: Vec<Part>,
}

pub struct LevelBreakdown {
    pub level: String,
    pub bars: Vec<Vec<(i64, u32)>>,
    pub total: i64,
}

pub struct NewEntry {
    pub record: IidxRecord,
    pub level: IidxLevel,
    pub delta: Option<i32>,
    pub note: Option<String>,
}

#[derive(Default)]
pub struct AnalyticsData {
    pub tiles: Vec<(String, String, Option<u32>)>,
    pub breakdowns: Vec<Breakdown>,
    pub per_level: Vec<LevelBreakdown>,
    pub trends: Vec<(String, Vec<f64>)>,
    pub new_clears: Vec<NewEntry>,
    pub new_scores: Vec<NewEntry>,
    pub suggestions: Vec<NewEntry>,
}

fn lamp_bar_color(clear_type: &str, dark: bool) -> u32 {
    match clear_type {
        "FULLCOMBO CLEAR" => 0xFFD54A,
        "HARD CLEAR" => {
            if dark { 0xFFFFFF } else { palette::GRAY }
        }
        _ => iidx::clear_color(clear_type),
    }
}

fn breakdown<'a>(title: String, order: impl Iterator<Item = (&'a str, String, u32)>, counts: &HashMap<String, i64>) -> Breakdown {
    Breakdown {
        title,
        parts: order.map(|(key, label, color)| Part { label, count: counts.get(key).copied().unwrap_or(0), color }).collect(),
    }
}

fn level_key(level: &str) -> f64 {
    level.trim_end_matches('+').parse::<f64>().unwrap_or(0.0) + if level.ends_with('+') { 0.5 } else { 0.0 }
}

fn per_level<'a>(rows: impl Iterator<Item = (String, &'a str, &'a str)>, clears: &[(&str, u32)], grades: &[(&str, u32)]) -> Vec<LevelBreakdown> {
    let mut map: BTreeMap<i64, (String, HashMap<String, i64>, HashMap<String, i64>)> = BTreeMap::new();
    for (level, clear, grade) in rows {
        if level.is_empty() || level == "0" || level == "-" {
            continue;
        }
        let entry = map.entry((level_key(&level) * 10.0) as i64).or_insert_with(|| (level.clone(), HashMap::new(), HashMap::new()));
        *entry.1.entry(clear.to_string()).or_default() += 1;
        *entry.2.entry(grade.to_string()).or_default() += 1;
    }
    map.into_values()
        .rev()
        .map(|(level, clear_counts, grade_counts)| LevelBreakdown {
            level,
            total: clear_counts.values().sum(),
            bars: vec![
                clears.iter().map(|(key, color)| (clear_counts.get(*key).copied().unwrap_or(0), *color)).collect(),
                grades.iter().map(|(key, color)| (grade_counts.get(*key).copied().unwrap_or(0), *color)).collect(),
            ],
        })
        .collect()
}

impl AppView {
    fn compute_iidx_analytics(&self, dark: bool) -> AnalyticsData {
        let mut data = AnalyticsData::default();
        let records = &self.data.iidx[..self.data.played.min(self.data.iidx.len())];
        let clears: Vec<(&str, u32)> =
            IIDX_CLEAR_TYPES.iter().filter(|clear| **clear != "NO PLAY").map(|clear| (*clear, lamp_bar_color(clear, dark))).collect();
        let grades: Vec<(&str, u32)> =
            iidx::DJ_LEVELS_ASCENDING.iter().rev().map(|level| (*level, iidx::dj_level_color(level))).collect();
        let mut clear_counts: HashMap<String, i64> = HashMap::new();
        let mut grade_counts: HashMap<String, i64> = HashMap::new();
        let mut rows: Vec<(String, &str, &str)> = Vec::new();
        let mut played = 0;
        for record in records {
            for level in IidxLevel::ALL {
                let score = record.level(level);
                if score.difficulty <= 0 || score.clear_type == "NO PLAY" {
                    continue;
                }
                played += 1;
                *clear_counts.entry(score.clear_type.clone()).or_default() += 1;
                if score.score > 0 {
                    *grade_counts.entry(score.dj_level.clone()).or_default() += 1;
                }
                rows.push((score.difficulty.to_string(), score.clear_type.as_str(), score.dj_level.as_str()));
            }
        }
        data.tiles.push((played.to_string(), t("Analytics.SDVX.TotalCharts"), None));
        for (clear, color) in &clears {
            data.tiles.push((clear_counts.get(*clear).copied().unwrap_or(0).to_string(), iidx::clear_abbreviation(clear).to_string(), Some(*color)));
        }
        data.breakdowns.push(breakdown(
            t("Analytics.ClearType.Overall"),
            clears.iter().map(|(clear, color)| (*clear, iidx::clear_abbreviation(clear).to_string(), *color)),
            &clear_counts,
        ));
        data.breakdowns.push(breakdown(
            t("Analytics.DJLevel.Overall"),
            grades.iter().map(|(grade, color)| (*grade, grade.to_string(), *color)),
            &grade_counts,
        ));
        data.per_level = per_level(rows.into_iter(), &clears, &grades);

        if let Some(previous) = self.data.groups.get(self.data.group + 1) {
            let previous: HashMap<String, IidxRecord> =
                db::iidx_records(&previous.id, self.play_type).into_iter().map(|record| (record.title.clone(), record)).collect();
            let mut latest: Vec<&IidxRecord> = records.iter().collect();
            latest.sort_by_key(|record| std::cmp::Reverse(record.last_play_date));
            for record in latest {
                let old = previous.get(&record.title);
                for level in IidxLevel::ALL {
                    let score = record.level(level);
                    if score.difficulty <= 0 {
                        continue;
                    }
                    let (old_score, old_clear) = old.map(|old| (old.level(level).score, old.level(level).clear_type.as_str())).unwrap_or((0, "NO PLAY"));
                    if score.score > old_score {
                        data.new_scores.push(NewEntry { record: record.clone(), level, delta: Some(score.score - old_score), note: None });
                    }
                    let improved = iidx::clear_rank(&score.clear_type) > iidx::clear_rank(old_clear)
                        && score.clear_type != "FAILED"
                        && score.clear_type != "NO PLAY";
                    if improved {
                        data.new_clears.push(NewEntry { record: record.clone(), level, delta: None, note: None });
                    }
                }
            }
        }

        if let Some(lookup) = &self.data.lookup {
            let mut candidates: Vec<(i32, NewEntry)> = Vec::new();
            for record in records {
                for level in IidxLevel::ALL {
                    let score = record.level(level);
                    if score.score <= 0 {
                        continue;
                    }
                    let Some(notes) = lookup.note_count(&record.title, self.play_type, level).filter(|notes| *notes > 0) else { continue };
                    let top = notes * 2;
                    for (ninths, name) in [(6, "A"), (7, "AA"), (8, "AAA")] {
                        let threshold = (top * ninths + 8) / 9;
                        if score.score < threshold {
                            let gap = threshold - score.score;
                            if gap <= top / 36 {
                                candidates.push((gap, NewEntry { record: record.clone(), level, delta: None, note: Some(format!("{name} -{gap}")) }));
                            }
                            break;
                        }
                    }
                }
            }
            candidates.sort_by_key(|candidate| candidate.0);
            data.suggestions = candidates.into_iter().take(12).map(|candidate| candidate.1).collect();
        }

        let mut cleared = Vec::new();
        let mut high = Vec::new();
        for group in self.data.groups.iter().rev().take(60).collect::<Vec<_>>() {
            let records = db::iidx_records(&group.id, self.play_type);
            let (mut clear_total, mut high_total) = (0.0, 0.0);
            for record in &records {
                for level in IidxLevel::ALL {
                    let score = record.level(level);
                    if score.difficulty > 0 && !matches!(score.clear_type.as_str(), "NO PLAY" | "FAILED") {
                        clear_total += 1.0;
                    }
                    if score.difficulty > 0 && matches!(score.dj_level.as_str(), "AAA" | "AA") {
                        high_total += 1.0;
                    }
                }
            }
            cleared.push(clear_total);
            high.push(high_total);
        }
        if cleared.len() > 1 {
            data.trends.push((t("Analytics.Trends.ClearType"), cleared));
            data.trends.push((t("Analytics.Trends.DJLevel"), high));
        }
        data
    }

    fn compute_game_analytics(&self, dark: bool) -> AnalyticsData {
        let mut data = AnalyticsData::default();
        match self.game {
            Game::SoundVoltex => {
                let records = &self.data.sdvx[..self.data.played.min(self.data.sdvx.len())];
                let clears: Vec<(&str, u32)> =
                    sdvx::CLEAR_TYPES.iter().filter(|clear| **clear != "NO PLAY").map(|clear| (*clear, sdvx::clear_color(clear))).collect();
                let grades: Vec<(&str, u32)> =
                    sdvx::GRADES.iter().filter(|grade| **grade != "---").map(|grade| (*grade, sdvx::grade_color(grade, dark))).collect();
                let played: Vec<_> = records.iter().filter(|record| record.high_score > 0).collect();
                let mut clear_counts: HashMap<String, i64> = HashMap::new();
                let mut grade_counts: HashMap<String, i64> = HashMap::new();
                for record in &played {
                    *clear_counts.entry(record.clear_type.clone()).or_default() += 1;
                    *grade_counts.entry(record.grade.clone()).or_default() += 1;
                }
                let volforce = sdvx::volforce_total(played.iter().map(|record| record.force()));
                data.tiles.push((format!("{volforce:.3}"), t("Analytics.SDVX.Volforce"), Some(sdvx::version(self.sdvx_version).dark)));
                data.tiles.push((played.len().to_string(), t("Analytics.SDVX.TotalCharts"), None));
                for (clear, color) in &clears {
                    data.tiles.push((clear_counts.get(*clear).copied().unwrap_or(0).to_string(), sdvx::clear_abbreviation(clear).to_string(), Some(*color)));
                }
                data.breakdowns.push(breakdown(
                    t("Analytics.SDVX.ClearBreakdown"),
                    clears.iter().map(|(clear, color)| (*clear, sdvx::clear_abbreviation(clear).to_string(), *color)),
                    &clear_counts,
                ));
                data.breakdowns.push(breakdown(
                    t("Analytics.SDVX.GradeBreakdown"),
                    grades.iter().map(|(grade, color)| (*grade, grade.to_string(), *color)),
                    &grade_counts,
                ));
                data.per_level = per_level(
                    played.iter().map(|record| (record.level.clone(), record.clear_type.as_str(), record.grade.as_str())),
                    &clears,
                    &grades,
                );
                let history: Vec<f64> = db::sdvx_volforce_history().into_iter().map(|point| point.1).collect();
                if history.len() > 1 {
                    data.trends.push((t("Analytics.SDVX.VolforceTrend"), history));
                }
            }
            Game::PolarisChord => {
                let records = &self.data.polaris[..self.data.played.min(self.data.polaris.len())];
                let clears: Vec<(&str, u32)> =
                    polaris::CLEAR_TYPES.iter().filter(|clear| **clear != "NO PLAY").map(|clear| (*clear, polaris::clear_color(clear))).collect();
                let grades: Vec<(&str, u32)> =
                    polaris::GRADES.iter().filter(|grade| **grade != "---").map(|grade| (*grade, polaris::grade_color(grade))).collect();
                let played: Vec<_> = records.iter().filter(|record| record.score > 0).collect();
                let mut clear_counts: HashMap<String, i64> = HashMap::new();
                let mut grade_counts: HashMap<String, i64> = HashMap::new();
                for record in &played {
                    *clear_counts.entry(record.clear_type.clone()).or_default() += 1;
                    *grade_counts.entry(record.grade.clone()).or_default() += 1;
                }
                data.tiles.push((played.len().to_string(), t("Analytics.SDVX.TotalCharts"), None));
                for (clear, color) in &clears {
                    data.tiles.push((clear_counts.get(*clear).copied().unwrap_or(0).to_string(), polaris::clear_abbreviation(clear).to_string(), Some(*color)));
                }
                data.breakdowns.push(breakdown(
                    t("Analytics.PolarisChord.ClearBreakdown"),
                    clears.iter().map(|(clear, color)| (*clear, polaris::clear_abbreviation(clear).to_string(), *color)),
                    &clear_counts,
                ));
                data.breakdowns.push(breakdown(
                    t("Analytics.PolarisChord.GradeBreakdown"),
                    grades.iter().map(|(grade, color)| (*grade, grade.to_string(), *color)),
                    &grade_counts,
                ));
                data.per_level = per_level(
                    played.iter().map(|record| (record.level.clone(), record.clear_type.as_str(), record.grade.as_str())),
                    &clears,
                    &grades,
                );
            }
            Game::Popn => {
                let records = &self.data.popn[..self.data.played.min(self.data.popn.len())];
                let clears: Vec<(&str, u32)> =
                    popn::CLEAR_TYPES.iter().filter(|clear| **clear != "NO PLAY").map(|clear| (*clear, popn::clear_color(clear))).collect();
                let grades: Vec<(&str, u32)> =
                    popn::RANKS.iter().filter(|rank| **rank != "---").map(|rank| (*rank, popn::rank_color(rank))).collect();
                let played: Vec<_> = records.iter().filter(|record| record.played()).collect();
                let mut clear_counts: HashMap<String, i64> = HashMap::new();
                let mut grade_counts: HashMap<String, i64> = HashMap::new();
                for record in &played {
                    *clear_counts.entry(record.clear_type().to_string()).or_default() += 1;
                    *grade_counts.entry(record.rank.clone()).or_default() += 1;
                }
                let class = popn::class_value(played.iter().map(|record| record.class_point()));
                data.tiles.push((format!("{class:.2}"), t("Shared.Popn.PopnClass"), Some(popn::class_tier(class).1)));
                data.tiles.push((played.len().to_string(), t("Analytics.SDVX.TotalCharts"), None));
                for (clear, color) in &clears {
                    data.tiles.push((clear_counts.get(*clear).copied().unwrap_or(0).to_string(), popn::clear_abbreviation(clear).to_string(), Some(*color)));
                }
                data.breakdowns.push(breakdown(
                    t("Analytics.Popn.MedalBreakdown"),
                    clears.iter().map(|(clear, color)| (*clear, popn::clear_abbreviation(clear).to_string(), *color)),
                    &clear_counts,
                ));
                data.breakdowns.push(breakdown(
                    t("Analytics.Popn.RankBreakdown"),
                    grades.iter().map(|(grade, color)| (*grade, grade.to_string(), *color)),
                    &grade_counts,
                ));
                data.per_level = per_level(
                    played.iter().map(|record| (record.level.to_string(), record.clear_type(), record.rank.as_str())),
                    &clears,
                    &grades,
                );
            }
            _ => {
                let records = &self.data.ddr[..self.data.played.min(self.data.ddr.len())];
                let clears: Vec<(&str, u32)> = ddr::CLEAR_ORDER.iter().map(|clear| (*clear, ddr::clear_color(clear, dark))).collect();
                let grades: Vec<(&str, u32)> = ddr::RANK_ORDER.iter().map(|rank| (*rank, ddr::rank_color(rank, dark))).collect();
                let played: Vec<_> = records.iter().filter(|record| record.score > 0).collect();
                let mut clear_counts: HashMap<String, i64> = HashMap::new();
                let mut grade_counts: HashMap<String, i64> = HashMap::new();
                for record in &played {
                    *clear_counts.entry(record.clear_kind.clone()).or_default() += 1;
                    *grade_counts.entry(record.rank.clone()).or_default() += 1;
                }
                if let Some(meta) = &self.data.ddr_meta {
                    let flare = ddr::flare_total(played.iter().map(|record| (record.flare_skill, meta.version(&record.title))));
                    data.tiles.push((flare.to_string(), "FLARE SKILL".into(), Some(ddr::ACCENT)));
                }
                data.tiles.push((played.len().to_string(), t("Analytics.SDVX.TotalCharts"), None));
                for (clear, color) in clears.iter().take(4) {
                    data.tiles.push((clear_counts.get(*clear).copied().unwrap_or(0).to_string(), ddr::clear_display(clear), Some(*color)));
                }
                data.breakdowns.push(breakdown(
                    t("Analytics.DDR.ClearBreakdown"),
                    clears.iter().map(|(clear, color)| (*clear, ddr::clear_display(clear), *color)),
                    &clear_counts,
                ));
                data.breakdowns.push(breakdown(
                    t("Analytics.DDR.RankBreakdown"),
                    grades.iter().map(|(rank, color)| (*rank, ddr::rank_display(rank), *color)),
                    &grade_counts,
                ));
                data.per_level = per_level(
                    played.iter().map(|record| (record.level.to_string(), record.clear_kind.as_str(), record.rank.as_str())),
                    &clears,
                    &grades,
                );
                if let Some(meta) = &self.data.ddr_meta {
                    let mut by_date: BTreeMap<i64, Vec<(i32, i32)>> = BTreeMap::new();
                    for (date, title, skill) in db::ddr_flare_rows(self.ddr_style()) {
                        by_date.entry(date).or_default().push((skill, meta.version(&title)));
                    }
                    let history: Vec<f64> = by_date.into_values().map(|skills| ddr::flare_total(skills.into_iter()) as f64).collect();
                    if history.len() > 1 {
                        data.trends.push((t("Analytics.DDR.FlareSkillTrend"), history));
                    }
                }
            }
        }
        data
    }

    fn breakdown_card(&self, breakdown: &Breakdown, p: &Pal) -> Div {
        let parts: Vec<(i64, Hsla)> = breakdown.parts.iter().map(|part| (part.count, hex(part.color))).collect();
        chart_card(breakdown.title.clone(), p).flex_1().min_w(px(320.0)).child(stacked_bar(&parts, 14.0, p)).child(
            div().flex().flex_wrap().gap_x(px(12.0)).gap_y(px(4.0)).children(breakdown.parts.iter().filter(|part| part.count > 0).map(|part| {
                div()
                    .flex()
                    .items_center()
                    .gap(px(5.0))
                    .child(div().w(px(8.0)).h(px(8.0)).bg(hex(part.color)))
                    .child(text(part.label.clone(), 11.0, p.text_secondary).font_weight(FontWeight::BOLD))
                    .child(glyph_text(part.count.to_string(), SCORELINE, 12.0, p.text))
            })),
        )
    }

    fn entry_list(&self, title: String, subtitle: String, entries: &[NewEntry], options: &IidxRowOptions, p: &Pal) -> Div {
        let mut card = rail_card(Some(p.accent), p).flex_1().min_w(px(360.0)).child(
            div()
                .flex()
                .items_center()
                .gap(px(8.0))
                .p(px(CARD_PADDING))
                .child(card_label(title, p))
                .child(text(subtitle, 11.0, p.text_tertiary))
                .child(div().flex_1())
                .child(glyph_text(entries.len().to_string(), SCORELINE, 16.0, p.text)),
        );
        if entries.is_empty() {
            return card.child(div().p(px(CARD_PADDING)).child(text(t("Analytics.NoData"), 12.0, p.text_tertiary)));
        }
        for entry in entries.iter().take(8) {
            let score = entry.record.level(entry.level);
            let mut row = div().relative().h(px(options.height())).border_t_1().border_color(p.hairline.opacity(0.08)).child(iidx_row(
                &entry.record,
                entry.level,
                score,
                None,
                entry.delta,
                options,
                p,
            ));
            if let Some(note) = &entry.note {
                row = row.child(div().absolute().right(px(150.0)).top(px(options.height() / 2.0 - 12.0)).child(playline_badge(note.clone(), hex(palette::ORANGE), 9.5)));
            }
            card = card.child(row);
        }
        if entries.len() > 8 {
            card = card.child(div().p(px(CARD_PADDING)).child(text(format!("+{}", entries.len() - 8), 12.0, p.text_tertiary)));
        }
        card
    }

    pub fn render_analytics(&mut self, _: &mut Window, cx: &mut Context<Self>, p: &Pal) -> AnyElement {
        if self.analytics.is_none() {
            self.analytics =
                Some(if self.game.is_iidx() { self.compute_iidx_analytics(p.dark) } else { self.compute_game_analytics(p.dark) });
        }
        let header = div().flex().items_center().gap(px(8.0)).child(self.page_title(t("ViewTitle.Analytics"), p)).child(div().flex_1());
        let mut column = div()
            .id("analytics-scroll")
            .flex()
            .flex_col()
            .size_full()
            .overflow_y_scroll()
            .gap(px(GAP))
            .px(px(24.0))
            .pt(px(16.0))
            .pb(px(24.0))
            .child(header);
        if self.data.groups.is_empty() {
            return column.child(empty_state(glyph::CHART, t("Windows.NoData.Title"), t("Windows.NoData.Subtitle"), p).h(px(360.0))).into_any_element();
        }
        column = column.children(self.goals_section(cx, p));
        let Some(data) = self.analytics.as_ref() else { return column.into_any_element() };
        column = column.child(section_header(t("Analytics.Section.Overview"), p)).child(
            div().flex().flex_wrap().gap(px(GAP)).children(
                data.tiles.iter().map(|(value, label, color)| count_tile(value.clone(), label.clone(), color.map(hex), p).min_w(px(104.0))),
            ),
        );
        column = column.child(
            div().flex().flex_wrap().gap(px(GAP)).children(data.breakdowns.iter().map(|breakdown| self.breakdown_card(breakdown, p))),
        );
        if self.game.is_iidx() && self.data.groups.len() > self.data.group + 1 {
            let options = IidxRowOptions::load();
            column = column.child(section_header(t("Analytics.Section.LastPlay"), p)).child(
                div()
                    .flex()
                    .flex_wrap()
                    .items_start()
                    .gap(px(GAP))
                    .child(self.entry_list(t("Analytics.Progress"), t("Analytics.NewClears.Subtitle"), &data.new_clears, &options, p))
                    .child(self.entry_list(t("Analytics.NewHighScores"), t("Analytics.NewHighScores.Subtitle"), &data.new_scores, &options, p)),
            );
        }
        if !data.suggestions.is_empty() {
            let options = IidxRowOptions::load();
            column = column.child(section_header(t("Analytics.Section.Suggestions"), p)).child(self.entry_list(
                t("Analytics.Suggestions.NextDJLevel"),
                String::new(),
                &data.suggestions,
                &options,
                p,
            ));
        }
        if !data.trends.is_empty() {
            column = column.child(section_header(t("Analytics.PerLevel.Trend"), p)).child(div().flex().flex_wrap().gap(px(GAP)).children(
                data.trends.iter().map(|(title, values)| {
                    let low = values.iter().cloned().fold(f64::MAX, f64::min);
                    let high = values.iter().cloned().fold(f64::MIN, f64::max);
                    let pad = ((high - low) * 0.15).max(0.5);
                    chart_card(title.clone(), p)
                        .flex_1()
                        .min_w(px(320.0))
                        .child(
                            div()
                                .flex()
                                .items_end()
                                .gap(px(6.0))
                                .child(glyph_text(format_trend(values.last().copied().unwrap_or(0.0)), SCORELINE, 20.0, p.text)),
                        )
                        .child(line_chart(values.clone(), low - pad, high + pad, Vec::new(), p.accent, 120.0, p))
                }),
            ));
        }
        if !data.per_level.is_empty() {
            column = column.child(section_header(t("Analytics.Section.PerLevel"), p));
            for level in &data.per_level {
                let mut bars = div().flex().flex_col().flex_1().gap(px(3.0));
                for bar in &level.bars {
                    let parts: Vec<(i64, Hsla)> = bar.iter().map(|(count, color)| (*count, hex(*color))).collect();
                    bars = bars.child(stacked_bar(&parts, 12.0, p));
                }
                column = column.child(
                    rail_card(None, p).child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(12.0))
                            .h(px(48.0))
                            .px(px(CARD_PADDING + 2.0))
                            .child(div().w(px(84.0)).child(level_number_badge(&level.level, true)))
                            .child(bars)
                            .child(div().w(px(56.0)).flex().justify_end().child(glyph_text(level.total.to_string(), SCORELINE, 16.0, p.text))),
                    ),
                );
            }
        }
        column.into_any_element()
    }
}

fn format_trend(value: f64) -> String {
    if value.fract().abs() < 1e-9 { format!("{}", value as i64) } else { format!("{value:.3}") }
}
