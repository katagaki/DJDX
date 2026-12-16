use super::app::*;
use super::glyphs::*;
use super::rows::*;
use super::theme::*;
use super::widgets::*;
use crate::data::text::compact;
use crate::data::types::*;
use crate::l10n::{t, tf};
use crate::settings;
use gpui_kit::component::input::Input;
use gpui_kit::prelude::FluentBuilder;
use gpui_kit::*;
use std::cmp::Ordering;
use std::collections::BTreeSet;
use std::ops::Range;

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Sort {
    Title,
    ClearType,
    Grade,
    Rate,
    Score,
    Miss,
    Level,
    LastPlay,
}

impl Sort {
    pub fn value(self) -> &'static str {
        match self {
            Sort::Title => "title",
            Sort::ClearType => "clearType",
            Sort::Grade => "djLevel",
            Sort::Rate => "scoreRate",
            Sort::Score => "score",
            Sort::Miss => "missCount",
            Sort::Level => "difficulty",
            Sort::LastPlay => "lastPlayDate",
        }
    }

    pub fn available(game: Game) -> Vec<Sort> {
        match game {
            Game::IidxArcade | Game::IidxInfinitas => vec![
                Sort::Title,
                Sort::ClearType,
                Sort::Grade,
                Sort::Rate,
                Sort::Score,
                Sort::Miss,
                Sort::Level,
                Sort::LastPlay,
            ],
            Game::PolarisChord => vec![Sort::Title, Sort::ClearType, Sort::Grade, Sort::Rate, Sort::Score, Sort::Level],
            _ => vec![Sort::Title, Sort::ClearType, Sort::Grade, Sort::Score, Sort::Level],
        }
    }

    pub fn label(self, game: Game) -> String {
        match (self, game) {
            (Sort::Title, _) => t("Shared.Sort.Title"),
            (Sort::ClearType, Game::Ddr) => t("Shared.DDR.ClearType"),
            (Sort::ClearType, Game::PolarisChord) => t("Shared.PolarisChord.ClearType"),
            (Sort::ClearType, Game::Popn) => t("Shared.Popn.Medal"),
            (Sort::ClearType, _) => t("Shared.IIDX.ClearType"),
            (Sort::Grade, Game::SoundVoltex) => t("Shared.SDVX.Grade"),
            (Sort::Grade, Game::PolarisChord) => t("Shared.PolarisChord.Grade"),
            (Sort::Grade, Game::Ddr) => t("Shared.DDR.Rank"),
            (Sort::Grade, Game::Popn) => t("Shared.Popn.Rank"),
            (Sort::Grade, _) => t("Shared.IIDX.DJLevel"),
            (Sort::Rate, Game::PolarisChord) => t("Shared.Sort.Rate"),
            (Sort::Rate, _) => t("Shared.Sort.ScoreRate"),
            (Sort::Score, _) => t("Shared.Sort.Score"),
            (Sort::Miss, _) => t("Shared.Sort.MissCount"),
            (Sort::Level, _) => t("Shared.Sort.Difficulty"),
            (Sort::LastPlay, _) => t("Shared.Sort.LastPlayDate"),
        }
    }

    pub fn current(game: Game) -> (Sort, bool) {
        let prefix = game.filter_prefix();
        let default = if game.is_iidx() { "lastPlayDate" } else { "title" };
        let value = settings::string(&format!("{prefix}.SortOrder"), default);
        let sort = Sort::available(game).into_iter().find(|sort| sort.value() == value).unwrap_or(Sort::Title);
        let descending =
            settings::string(&format!("{prefix}.SortDirection"), if game.is_iidx() { "descending" } else { "ascending" })
                == "descending";
        (sort, descending)
    }
}

pub struct FilterGroup {
    pub title: String,
    pub name: &'static str,
    pub key: String,
    pub options: Vec<(String, String)>,
}

fn distinct<'a>(values: impl Iterator<Item = &'a str>, order: &[&str]) -> Vec<(String, String)> {
    let present: BTreeSet<&str> = values.collect();
    let mut result: Vec<(String, String)> =
        order.iter().filter(|value| present.contains(**value)).map(|value| (value.to_string(), value.to_string())).collect();
    for value in present {
        if !order.contains(&value) && !value.is_empty() {
            result.push((value.to_string(), value.to_string()));
        }
    }
    result
}

fn level_options(levels: impl Iterator<Item = String>) -> Vec<(String, String)> {
    let mut values: Vec<String> = levels.filter(|level| !level.is_empty() && level != "0").collect::<BTreeSet<_>>().into_iter().collect();
    values.sort_by(|a, b| {
        let key = |value: &str| value.trim_end_matches('+').parse::<f64>().unwrap_or(0.0) + if value.ends_with('+') { 0.5 } else { 0.0 };
        key(a).partial_cmp(&key(b)).unwrap_or(Ordering::Equal)
    });
    values.into_iter().map(|value| (value.clone(), value)).collect()
}

fn passes(filter: &BTreeSet<String>, value: &str) -> bool {
    filter.is_empty() || filter.contains(value)
}

fn directional(ordering: Ordering, descending: bool) -> Ordering {
    if descending { ordering.reverse() } else { ordering }
}

impl AppView {
    pub fn filter_key(&self, name: &str) -> String {
        format!("{}.{name}", self.game.filter_prefix())
    }

    pub fn filter_groups(&self) -> Vec<FilterGroup> {
        let group = |title: &str, name: &'static str, options: Vec<(String, String)>| FilterGroup {
            title: t(title),
            name,
            key: self.filter_key(name),
            options,
        };
        let plain = |values: &[&str]| values.iter().map(|value| (value.to_string(), value.to_string())).collect::<Vec<_>>();
        match self.game {
            Game::IidxArcade | Game::IidxInfinitas => {
                let mut groups = vec![
                    group(
                        "Shared.Level",
                        "LevelFilters",
                        IidxLevel::ALL.iter().map(|level| (level.code().to_string(), level.name().to_string())).collect(),
                    ),
                    group("Shared.Difficulty", "DifficultyFilters", (1..=12).map(|n| (n.to_string(), n.to_string())).collect()),
                    group(
                        "Shared.IIDX.ClearType",
                        "ClearTypeFilters",
                        IIDX_CLEAR_TYPES.iter().map(|value| (value.to_string(), value.to_string())).collect(),
                    ),
                    group(
                        "Shared.IIDX.DJLevel",
                        "DJLevelFilters",
                        iidx::DJ_LEVELS_ASCENDING.iter().rev().map(|value| (value.to_string(), value.to_string())).collect(),
                    ),
                ];
                let present: BTreeSet<&str> = self.data.iidx.iter().map(|record| record.version.as_str()).collect();
                let versions: Vec<(String, String)> = iidx::VERSIONS
                    .iter()
                    .filter(|version| present.contains(version.name))
                    .map(|version| (version.name.to_string(), version.name.to_string()))
                    .collect();
                if versions.len() > 1 {
                    groups.push(group("Shared.Version", "VersionFilters", versions));
                }
                groups
            }
            Game::SoundVoltex => vec![
                group(
                    "Shared.Level",
                    "DifficultyFilters",
                    distinct(self.data.sdvx.iter().map(|record| record.difficulty.as_str()), &sdvx::DIFFICULTIES),
                ),
                group("Shared.Difficulty", "LevelFilters", level_options(self.data.sdvx.iter().map(|record| record.level.clone()))),
                group(
                    "Shared.SDVX.ClearType",
                    "ClearTypeFilters",
                    sdvx::CLEAR_TYPES.iter().map(|value| (value.to_string(), sdvx::clear_abbreviation(value).to_string())).collect(),
                ),
                group("Shared.SDVX.Grade", "GradeFilters", plain(&sdvx::GRADES)),
            ],
            Game::PolarisChord => vec![
                group("Shared.Level", "DifficultyFilters", plain(&polaris::DIFFICULTIES)),
                group("Shared.Difficulty", "LevelFilters", level_options(self.data.polaris.iter().map(|record| record.level.clone()))),
                group(
                    "Shared.PolarisChord.ClearType",
                    "ClearTypeFilters",
                    polaris::CLEAR_TYPES
                        .iter()
                        .map(|value| (value.to_string(), polaris::clear_abbreviation(value).to_string()))
                        .collect(),
                ),
                group("Shared.PolarisChord.Grade", "GradeFilters", plain(&polaris::GRADES)),
            ],
            Game::Popn => vec![
                group("Shared.Level", "DifficultyFilters", plain(&popn::DIFFICULTIES)),
                group(
                    "Shared.Difficulty",
                    "LevelFilters",
                    level_options(self.data.popn.iter().map(|record| record.level.to_string())),
                ),
                group(
                    "Shared.Popn.Medal",
                    "ClearTypeFilters",
                    popn::CLEAR_TYPES.iter().map(|value| (value.to_string(), popn::clear_abbreviation(value).to_string())).collect(),
                ),
                group("Shared.Popn.Rank", "GradeFilters", plain(&popn::RANKS)),
            ],
            Game::Ddr => vec![
                group("Shared.Level", "DifficultyFilters", plain(&ddr::DIFFICULTIES)),
                group(
                    "Shared.Difficulty",
                    "LevelFilters",
                    level_options(self.data.ddr.iter().map(|record| record.level.to_string())),
                ),
                group(
                    "Shared.DDR.ClearType",
                    "ClearTypeFilters",
                    ddr::CLEAR_ORDER.iter().map(|value| (value.to_string(), ddr::clear_display(value))).collect(),
                ),
                group(
                    "Shared.DDR.Rank",
                    "GradeFilters",
                    distinct(self.data.ddr.iter().map(|record| record.rank.as_str()), &ddr::RANK_ORDER)
                        .into_iter()
                        .map(|(value, _)| (value.clone(), ddr::rank_display(&value)))
                        .collect(),
                ),
            ],
        }
    }

    pub fn active_filter_count(&self) -> usize {
        ["LevelFilters", "DifficultyFilters", "ClearTypeFilters", "DJLevelFilters", "GradeFilters", "VersionFilters"]
            .iter()
            .map(|name| settings::set(&self.filter_key(name)).len())
            .sum::<usize>()
            + settings::bool(&self.filter_key("ScoreAvailableOnlyFilter"), false) as usize
    }

    pub fn row_height(&self) -> f32 {
        if self.game.is_iidx() { IidxRowOptions::load().height() } else { 58.0 }
    }

    pub fn row_title(&self, row: Row) -> &str {
        match (row, self.game) {
            (Row::Iidx { record, .. }, _) => &self.data.iidx[record].title,
            (Row::Index(index), Game::SoundVoltex) => &self.data.sdvx[index].title,
            (Row::Index(index), Game::PolarisChord) => &self.data.polaris[index].title,
            (Row::Index(index), Game::Popn) => &self.data.popn[index].title,
            (Row::Index(index), _) => &self.data.ddr[index].title,
        }
    }

    fn render_row(&self, index: usize, options: &IidxRowOptions, cx: &mut Context<Self>, p: &Pal) -> AnyElement {
        let Some(row) = self.rows.get(index).copied() else { return div().into_any_element() };
        let content = match (row, self.game) {
            (Row::Iidx { record, level, rate }, _) => {
                let record = &self.data.iidx[record];
                iidx_row(record, level, record.level(level), rate, None, options, p)
            }
            (Row::Index(index), Game::SoundVoltex) => sdvx_row(&self.data.sdvx[index], p),
            (Row::Index(index), Game::PolarisChord) => polaris_row(&self.data.polaris[index], p),
            (Row::Index(index), Game::Popn) => popn_row(&self.data.popn[index], p),
            (Row::Index(index), _) => ddr_row(&self.data.ddr[index], p),
        };
        let selected = self.selected == Some(index);
        let hover = p.subtle_hover;
        div()
            .id(("score-row", index))
            .w_full()
            .h(px(self.row_height()))
            .border_b_1()
            .border_color(p.hairline.opacity(0.08))
            .when(selected, |row| row.bg(p.accent.opacity(0.16)))
            .when(!selected, |row| row.hover(move |style| style.bg(hover)))
            .on_click(cx.listener(move |this, _, window, cx| this.select_row(index, window, cx)))
            .child(content)
            .into_any_element()
    }

    pub fn group_menu(&self) -> Vec<FlyoutItem> {
        self.data
            .groups
            .iter()
            .enumerate()
            .map(|(index, group)| FlyoutItem {
                icon: None,
label: format_date(group.import_date).into(),
                checked: index == self.data.group,
                action: action(move |this, _, cx| {
                    this.data.group = index;
                    this.reload(cx);
                }),
            })
            .collect()
    }

    pub fn play_type_control(&self, cx: &mut Context<Self>, p: &Pal) -> Option<Stateful<Div>> {
        if !(self.game.is_iidx() || self.game == Game::Ddr) {
            return None;
        }
        let labels = if self.game == Game::Ddr { ["SINGLE", "DOUBLE"] } else { ["SP", "DP"] };
        let current = if self.play_type == PlayType::Single { labels[0] } else { labels[1] };
        let dropdown = subtle_button("play-type-dropdown", p)
            .h(px(30.0))
            .px(px(8.0))
            .text_size(px(13.0))
            .child(current)
            .child(icon(glyph::CHEVRON_DOWN, 9.0).text_color(p.text_secondary));
        Some(dropdown.on_click(cx.listener(move |this, event: &ClickEvent, _, cx| {
            let items = [PlayType::Single, PlayType::Double]
                .into_iter()
                .zip(labels)
                .map(|(play_type, label)| FlyoutItem {
                    icon: None,
                    label: label.into(),
                    checked: this.play_type == play_type,
                    action: action(move |this, _, cx| this.set_play_type(play_type, cx)),
                })
                .collect();
            this.open_flyout(event.position(), items, cx);
        })))
    }

    pub fn dropdown(&self, id: &'static str, label: SharedString, p: &Pal) -> Stateful<Div> {
        button(id, p).child(label).child(icon(glyph::CHEVRON_DOWN, 10.0).text_color(p.text_secondary))
    }

    pub fn version_control(&self, cx: &mut Context<Self>, p: &Pal) -> Option<Stateful<Div>> {
        let label = self.version_label()?;
        let dropdown = subtle_button("version-dropdown", p)
            .h(px(30.0))
            .px(px(8.0))
            .text_size(px(13.0))
            .child(label)
            .child(icon(glyph::CHEVRON_DOWN, 9.0).text_color(p.text_secondary));
        Some(dropdown.on_click(cx.listener(|this, event: &ClickEvent, _, cx| {
            let items = this.version_menu();
            this.open_flyout(event.position(), items, cx);
        })))
    }

    fn filter_chip_content(&self, name: &str, value: &str, label: &str) -> (Option<Hsla>, AnyElement) {
        let dark = pal_for(AppTheme { dark: true, accent: 0xFFFFFF });
        let tinted = |color: u32| (Some(hex(color)), tint_chip_label(label.to_string(), hex(color)).into_any_element());
        let plain = |element: AnyElement| (None, element);
        let number = || plain(level_number(value, 16.0, hex(0x9AA3B2), false).into_any_element());
        let playline = |color: u32, size: f32| plain(glyph_text(label.to_string(), PLAYLINE, size, hex(color)).into_any_element());
        let iidx = matches!(self.game, Game::IidxArcade | Game::IidxInfinitas);
        match (self.game, name) {
            (_, "LevelFilters") if iidx => {
                tinted(IidxLevel::ALL.into_iter().find(|level| level.code() == value).map(|level| level.color()).unwrap_or(0x8E8E93))
            }
            (_, "DifficultyFilters") if iidx => number(),
            (_, "ClearTypeFilters") if iidx => plain(iidx_clear_type(value, 12.0, &dark).into_any_element()),
            (_, "DJLevelFilters") => plain(iidx_dj_level(value, 14.0, &dark).into_any_element()),
            (_, "VersionFilters") => playline(iidx::version_named(value).map(|version| version.dark).unwrap_or(0xFFFFFF), 12.0),
            (_, "LevelFilters") => number(),
            (Game::SoundVoltex, "DifficultyFilters") => tinted(sdvx::difficulty_color(value)),
            (Game::PolarisChord, "DifficultyFilters") => tinted(polaris::difficulty_color(value)),
            (Game::Popn, "DifficultyFilters") => tinted(popn::difficulty_color(value)),
            (_, "DifficultyFilters") => tinted(ddr::difficulty_color(value)),
            (Game::SoundVoltex, "ClearTypeFilters") => plain(clear_label(label, hex(sdvx::clear_color(value)), 12.0).into_any_element()),
            (Game::PolarisChord, "ClearTypeFilters") => plain(clear_label(label, hex(polaris::clear_color(value)), 12.0).into_any_element()),
            (Game::Popn, "ClearTypeFilters") => plain(clear_label(label, hex(popn::clear_color(value)), 12.0).into_any_element()),
            (_, "ClearTypeFilters") => plain(clear_label(label, hex(ddr::clear_color(value, true)), 12.0).into_any_element()),
            (Game::SoundVoltex, _) => plain(sdvx_grade_text(value, 13.0).into_any_element()),
            (Game::PolarisChord, _) => plain(polaris_grade_text(value, 12.0, &dark).into_any_element()),
            (Game::Popn, _) => plain(popn_rank_text(value, 12.0, &dark).into_any_element()),
            _ => playline(ddr::rank_color(value, true), 13.0),
        }
    }

    fn filter_panel(&self, cx: &mut Context<Self>, p: &Pal) -> Div {
        let mut panel = div().id("filter-panel").flex().flex_col().gap(px(10.0)).p(px(12.0)).max_h(px(380.0)).overflow_y_scroll();
        for (group_index, group) in self.filter_groups().into_iter().filter(|group| !group.options.is_empty()).enumerate() {
            let active = settings::set(&group.key);
            let mut chips = div().flex().flex_wrap().items_center().gap(px(6.0));
            for (option_index, (value, label)) in group.options.into_iter().enumerate() {
                let key = group.key.clone();
                let selected = active.contains(&value);
                let (fill, content) = self.filter_chip_content(group.name, &value, &label);
                chips = chips.child(
                    badge_chip(("filter-chip", group_index * 100 + option_index), fill, selected, !active.is_empty() && !selected, p)
                        .child(content)
                        .on_click(cx.listener(move |this, _, _, cx| {
                            settings::toggle_in_set(&key, &value);
                            this.recompute(cx);
                        })),
                );
            }
            panel = panel.child(div().flex().flex_col().gap(px(6.0)).child(card_label(group.title.clone(), p)).child(chips));
        }
        let only_key = self.filter_key("ScoreAvailableOnlyFilter");
        let only = settings::bool(&only_key, false);
        let panel = panel.child(
            div().flex().flex_col().gap(px(6.0)).child(card_label(t("Shared.Filter"), p)).child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(6.0))
                    .child(chip("filter-score-only", t("Scores.Filter.ShowWithScoreOnly"), only, p).on_click(cx.listener(
                        move |this, _, _, cx| {
                            settings::set_bool(&only_key, !only);
                            this.recompute(cx);
                        },
                    )))
                    .child(div().flex_1())
                    .child(subtle_button("filter-reset", p).h(px(26.0)).text_size(px(12.0)).child(t("Shared.Filter.ResetAll")).on_click(
                        cx.listener(|this, _, _, cx| {
                            for name in ["LevelFilters", "DifficultyFilters", "ClearTypeFilters", "DJLevelFilters", "GradeFilters", "VersionFilters"] {
                                settings::set_set(&this.filter_key(name), &BTreeSet::new());
                            }
                            settings::set_bool(&this.filter_key("ScoreAvailableOnlyFilter"), false);
                            this.recompute(cx);
                        }),
                    )),
            ),
        );
        div().flex().flex_col().flex_shrink_0().rounded(px(6.0)).bg(card_fill(p)).border_1().border_color(p.card_stroke).overflow_hidden().child(panel)
    }

    pub fn render_scores(&mut self, window: &mut Window, cx: &mut Context<Self>, p: &Pal) -> AnyElement {
        let p = *p;
        let (sort, descending) = Sort::current(self.game);
        let game = self.game;
        let filter_count = self.active_filter_count();
        let mut header = div().flex().items_center().gap(px(12.0)).child(self.page_title(t("ViewTitle.Scores"), &p)).child(div().flex_1());
        if let Some(group) = self.data.groups.get(self.data.group) {
            header = header.child(
                button("group-dropdown", &p)
                    .child(icon(glyph::CALENDAR, 14.0).text_color(p.text_secondary))
                    .child(format_date(group.import_date))
                    .child(icon(glyph::CHEVRON_DOWN, 10.0).text_color(p.text_secondary))
                    .on_click(cx.listener(|this, event: &ClickEvent, _, cx| {
                        let items = this.group_menu();
                        this.open_flyout(event.position(), items, cx);
                    })),
            );
            header = header.child(
                button("group-summary", &p)
                    .child(icon(glyph::CHART, 14.0).text_color(p.text_secondary))
                    .child(t("ImportSummary.Title"))
                    .on_click(cx.listener(|this, _, _, cx| this.open_summary(this.data.group, cx))),
            );
            header = header.child(
                button("group-share", &p)
                    .child(icon(glyph::SHARE, 14.0).text_color(p.text_secondary))
                    .child(t("ShareCard.Share"))
                    .on_click(cx.listener(|this, _, window, cx| this.open_share(window, cx))),
            );
            let (id, date) = (group.id.clone(), format_date(group.import_date));
            header = header.child(button("group-delete", &p).w(px(32.0)).px(px(0.0)).child(icon(glyph::DELETE, 14.0)).on_click(cx.listener(
                move |this, _, _, cx| {
                    let id = id.clone();
                    this.confirm(
                        tf("Windows.DeleteImport.Title.%@", &[&date]),
                        t("Windows.DeleteImport.Message"),
                        t("Shared.Delete"),
                        true,
                        action(move |this, _, cx| {
                            if this.game.is_iidx() {
                                crate::data::db::iidx_delete_group(&id);
                            } else {
                                let (groups, records) = crate::data::db::group_tables(this.game);
                                crate::data::db::delete_group(groups, records, &id);
                            }
                            this.data.group = 0;
                            this.reload(cx);
                        }),
                        cx,
                    );
                },
            )));
        }
        let mut bar = div().flex().items_center().gap(px(8.0)).child(
            div().w(px(280.0)).child(Input::new(&self.search).prefix(icon(glyph::SEARCH, 12.0).text_color(p.text_secondary)).cleanable(true)),
        );
        bar = bar.child(div().flex_1()).child(
            text(tf("Windows.ChartCount.%lld", &[&self.rows.len().to_string()]), 12.0, p.text_secondary).flex_shrink_0(),
        );
        bar = bar
            .child(
                button("sort-dropdown", &p)
                    .child(icon(glyph::SORT, 14.0).text_color(p.text_secondary))
                    .child(sort.label(game))
                    .child(icon(glyph::CHEVRON_DOWN, 10.0).text_color(p.text_secondary))
                    .on_click(cx.listener(move |this, event: &ClickEvent, _, cx| {
                        let (current, _) = Sort::current(this.game);
                        let items = Sort::available(this.game)
                            .into_iter()
                            .map(|option| FlyoutItem {
                                icon: None,
label: option.label(this.game).into(),
                                checked: option == current,
                                action: action(move |this, _, cx| {
                                    settings::set_string(&this.filter_key("SortOrder"), option.value());
                                    this.recompute(cx);
                                }),
                            })
                            .collect();
                        this.open_flyout(event.position(), items, cx);
                    })),
            )
            .child(
                button("sort-direction", &p)
                    .w(px(32.0))
                    .px(px(0.0))
                    .child(icon(if descending { glyph::DOWN } else { glyph::UP }, 14.0))
                    .on_click(cx.listener(move |this, _, _, cx| {
                        settings::set_string(&this.filter_key("SortDirection"), if descending { "ascending" } else { "descending" });
                        this.recompute(cx);
                    })),
            )
            .child({
                let base = if self.filters_open || filter_count > 0 { accent_button("filter-toggle", &p) } else { button("filter-toggle", &p) };
                let label = if filter_count > 0 { format!("{} ({filter_count})", t("Shared.Filter")) } else { t("Shared.Filter") };
                base.child(icon(glyph::FILTER, 14.0)).child(label).on_click(cx.listener(|this, _, _, cx| {
                    this.filters_open = !this.filters_open;
                    cx.notify();
                }))
            });
        let mut top = div()
            .flex()
            .flex_col()
            .flex_shrink_0()
            .gap(px(12.0))
            .px(px(24.0))
            .pt(px(16.0))
            .pb(px(12.0))
            .child(header)
            .child(bar);
        if self.filters_open {
            top = top.child(self.filter_panel(cx, &p));
        }
        let body = if self.data.groups.is_empty() {
            empty_state(glyph::LIBRARY, t("Windows.NoData.Title"), t("Windows.NoData.Subtitle"), &p)
                .child(
                    accent_button("empty-import", &p)
                        .mt(px(8.0))
                        .child(t("Shared.Import"))
                        .on_click(cx.listener(|this, _, _, cx| this.set_page(Page::Import, cx))),
                )
                .into_any_element()
        } else if self.rows.is_empty() {
            empty_state(glyph::SEARCH, t("Shared.NoData"), "", &p).into_any_element()
        } else {
            let options = IidxRowOptions::load();
            let list = uniform_list(
                "score-list",
                self.rows.len(),
                cx.processor(move |this, range: Range<usize>, _, cx| {
                    range.map(|index| this.render_row(index, &options, cx, &p)).collect::<Vec<_>>()
                }),
            )
            .track_scroll(&self.list_scroll)
            .size_full();
            let list_card = div()
                .flex_1()
                .min_w(px(320.0))
                .h_full()
                .rounded(px(6.0))
                .bg(card_fill(&p))
                .border_1()
                .border_color(p.card_stroke)
                .overflow_hidden()
                .child(list);
            let narrow = f32::from(window.viewport_size().width) < 1040.0;
            let mut split = div().flex().flex_1().min_h_0().gap(px(12.0)).px(px(24.0)).pb(px(16.0));
            match self.selected {
                Some(selected) if narrow => split = split.child(self.render_viewer(selected, true, cx, &p)),
                Some(selected) => split = split.child(list_card).child(self.render_viewer(selected, false, cx, &p)),
                None => split = split.child(list_card),
            }
            split.into_any_element()
        };
        div().flex().flex_col().size_full().child(top).child(body).into_any_element()
    }
}

pub fn compute_rows(view: &AppView, term: &str) -> Vec<Row> {
    let game = view.game;
    let term = compact(term.trim());
    let set = |name: &str| settings::set(&view.filter_key(name));
    let (levels, difficulties, clears, grades, versions) =
        (set("LevelFilters"), set("DifficultyFilters"), set("ClearTypeFilters"), set("GradeFilters"), set("VersionFilters"));
    let dj_levels = set("DJLevelFilters");
    let score_only = settings::bool(&view.filter_key("ScoreAvailableOnlyFilter"), false);
    let (sort, descending) = Sort::current(game);
    let matches = |title: &str, artist: &str| term.is_empty() || compact(title).contains(&term) || compact(artist).contains(&term);
    match game {
        Game::IidxArcade | Game::IidxInfinitas => {
            let beginner_hidden = settings::bool("ScoresView.BeginnerLevelHidden", false);
            let mut rows: Vec<(Row, String)> = Vec::new();
            for (index, record) in view.data.iidx.iter().enumerate() {
                if !passes(&versions, &record.version) || !matches(&record.title, &record.artist) {
                    continue;
                }
                let key = compact(&record.title);
                for level in IidxLevel::ALL {
                    let score = record.level(level);
                    if score.difficulty <= 0
                        || (level == IidxLevel::Beginner && beginner_hidden)
                        || (score_only && score.score == 0)
                        || !passes(&levels, level.code())
                        || !passes(&difficulties, &score.difficulty.to_string())
                        || !passes(&clears, &score.clear_type)
                        || !passes(&dj_levels, &score.dj_level)
                    {
                        continue;
                    }
                    let rate = view
                        .data
                        .lookup
                        .as_ref()
                        .and_then(|lookup| lookup.note_count(&record.title, view.play_type, level))
                        .filter(|notes| *notes > 0)
                        .map(|notes| score.score as f32 / (notes * 2) as f32);
                    rows.push((Row::Iidx { record: index, level, rate }, key.clone()));
                }
            }
            let data = &view.data.iidx;
            rows.sort_by(|(a, title_a), (b, title_b)| {
                let (Row::Iidx { record: ra, level: la, rate: rate_a }, Row::Iidx { record: rb, level: lb, rate: rate_b }) = (a, b) else {
                    return Ordering::Equal;
                };
                let (sa, sb) = (data[*ra].level(*la), data[*rb].level(*lb));
                let primary = match sort {
                    Sort::Title => return directional(title_a.cmp(title_b), descending),
                    Sort::ClearType => {
                        let (pa, pb) = (sa.clear_type == "NO PLAY", sb.clear_type == "NO PLAY");
                        if pa != pb {
                            return pa.cmp(&pb);
                        }
                        directional(iidx::clear_rank(&sa.clear_type).cmp(&iidx::clear_rank(&sb.clear_type)), descending)
                    }
                    Sort::Grade => directional(iidx::dj_level_rank(&sa.dj_level).cmp(&iidx::dj_level_rank(&sb.dj_level)), descending),
                    Sort::Rate => directional(
                        rate_a.unwrap_or(0.0).partial_cmp(&rate_b.unwrap_or(0.0)).unwrap_or(Ordering::Equal),
                        descending,
                    ),
                    Sort::Score => directional(sa.score.cmp(&sb.score), descending),
                    Sort::Miss => directional(sa.miss.cmp(&sb.miss), descending),
                    Sort::Level => directional(sa.difficulty.cmp(&sb.difficulty), descending),
                    Sort::LastPlay => directional(data[*ra].last_play_date.cmp(&data[*rb].last_play_date), descending),
                };
                primary.then_with(|| title_a.cmp(title_b)).then_with(|| la.index().cmp(&lb.index()))
            });
            rows.into_iter().map(|row| row.0).collect()
        }
        Game::SoundVoltex => {
            let data = &view.data.sdvx;
            let mut rows: Vec<(usize, String)> = data
                .iter()
                .enumerate()
                .filter(|(_, record)| {
                    matches(&record.title, "")
                        && passes(&difficulties, &record.difficulty)
                        && passes(&levels, &record.level)
                        && passes(&clears, &record.clear_type)
                        && passes(&grades, &record.grade)
                        && !(score_only && record.high_score == 0)
                })
                .map(|(index, record)| (index, compact(&record.title)))
                .collect();
            rows.sort_by(|(a, title_a), (b, title_b)| {
                let (ra, rb) = (&data[*a], &data[*b]);
                let primary = match sort {
                    Sort::ClearType => sdvx::clear_sort_index(&rb.clear_type).cmp(&sdvx::clear_sort_index(&ra.clear_type)),
                    Sort::Grade => sdvx::grade_sort_index(&rb.grade).cmp(&sdvx::grade_sort_index(&ra.grade)),
                    Sort::Score => ra.high_score.cmp(&rb.high_score),
                    Sort::Level => ra.level_value().partial_cmp(&rb.level_value()).unwrap_or(Ordering::Equal),
                    _ => title_a.cmp(title_b),
                };
                directional(primary, descending)
                    .then_with(|| title_a.cmp(title_b))
                    .then_with(|| ra.level_value().partial_cmp(&rb.level_value()).unwrap_or(Ordering::Equal))
            });
            rows.into_iter().map(|row| Row::Index(row.0)).collect()
        }
        Game::PolarisChord => {
            let data = &view.data.polaris;
            let mut rows: Vec<(usize, String)> = data
                .iter()
                .enumerate()
                .filter(|(_, record)| {
                    matches(&record.title, "")
                        && passes(&difficulties, &record.difficulty)
                        && passes(&levels, &record.level)
                        && passes(&clears, &record.clear_type)
                        && passes(&grades, &record.grade)
                        && !(score_only && record.score == 0)
                })
                .map(|(index, record)| (index, compact(&record.title)))
                .collect();
            rows.sort_by(|(a, title_a), (b, title_b)| {
                let (ra, rb) = (&data[*a], &data[*b]);
                let primary = match sort {
                    Sort::ClearType => polaris::clear_sort_index(&rb.clear_type).cmp(&polaris::clear_sort_index(&ra.clear_type)),
                    Sort::Grade => polaris::grade_sort_index(&rb.grade).cmp(&polaris::grade_sort_index(&ra.grade)),
                    Sort::Rate => ra.rate().partial_cmp(&rb.rate()).unwrap_or(Ordering::Equal),
                    Sort::Score => ra.score.cmp(&rb.score),
                    Sort::Level => ra.level_value().partial_cmp(&rb.level_value()).unwrap_or(Ordering::Equal),
                    _ => title_a.cmp(title_b),
                };
                directional(primary, descending)
                    .then_with(|| title_a.cmp(title_b))
                    .then_with(|| ra.level_value().partial_cmp(&rb.level_value()).unwrap_or(Ordering::Equal))
            });
            rows.into_iter().map(|row| Row::Index(row.0)).collect()
        }
        Game::Popn => {
            let data = &view.data.popn;
            let mut rows: Vec<(usize, String)> = data
                .iter()
                .enumerate()
                .filter(|(_, record)| {
                    (matches(&record.title, &record.artist) || matches(&record.genre, ""))
                        && passes(&difficulties, &record.difficulty)
                        && passes(&levels, &record.level.to_string())
                        && passes(&clears, record.clear_type())
                        && passes(&grades, &record.rank)
                        && !(score_only && !record.played())
                })
                .map(|(index, record)| (index, compact(&record.title)))
                .collect();
            rows.sort_by(|(a, title_a), (b, title_b)| {
                let (ra, rb) = (&data[*a], &data[*b]);
                let primary = match sort {
                    Sort::ClearType => popn::medal_sort_index(&rb.medal).cmp(&popn::medal_sort_index(&ra.medal)),
                    Sort::Grade => popn::rank_sort_index(&rb.rank).cmp(&popn::rank_sort_index(&ra.rank)),
                    Sort::Score => ra.score.cmp(&rb.score),
                    Sort::Level => ra.level.cmp(&rb.level),
                    _ => title_a.cmp(title_b),
                };
                directional(primary, descending).then_with(|| title_a.cmp(title_b)).then_with(|| ra.level.cmp(&rb.level))
            });
            rows.into_iter().map(|row| Row::Index(row.0)).collect()
        }
        Game::Ddr => {
            let data = &view.data.ddr;
            let mut rows: Vec<(usize, String)> = data
                .iter()
                .enumerate()
                .filter(|(_, record)| {
                    matches(&record.title, "")
                        && passes(&difficulties, &record.difficulty)
                        && passes(&levels, &record.level.to_string())
                        && passes(&clears, &record.clear_kind)
                        && passes(&grades, &record.rank)
                        && !(score_only && record.score == 0)
                })
                .map(|(index, record)| (index, compact(&record.title)))
                .collect();
            rows.sort_by(|(a, title_a), (b, title_b)| {
                let (ra, rb) = (&data[*a], &data[*b]);
                let primary = match sort {
                    Sort::ClearType => ddr::clear_sort_index(&rb.clear_kind).cmp(&ddr::clear_sort_index(&ra.clear_kind)),
                    Sort::Grade => ddr::rank_sort_index(&rb.rank).cmp(&ddr::rank_sort_index(&ra.rank)),
                    Sort::Score => ra.score.cmp(&rb.score),
                    Sort::Level => ra.level.cmp(&rb.level),
                    _ => title_a.cmp(title_b),
                };
                directional(primary, descending)
                    .then_with(|| title_a.cmp(title_b))
                    .then_with(|| ddr::difficulty_index(&ra.difficulty).cmp(&ddr::difficulty_index(&rb.difficulty)))
            });
            rows.into_iter().map(|row| Row::Index(row.0)).collect()
        }
    }
}
