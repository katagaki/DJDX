use super::app::*;
use super::charts::*;
use super::glyphs::*;
use super::rows::*;
use super::theme::*;
use super::widgets::*;
use crate::data::db::{self, DdrRecord, IidxRecord, ImportGroup, PolarisRecord, PopnRecord, SdvxRecord};
use crate::data::import::DdrMetaIndex;
use crate::data::profile;
use crate::data::text::compact;
use crate::data::types::*;
use crate::l10n::t;
use gpui_kit::*;
use std::collections::HashMap;

pub enum SummaryRow {
    Iidx(IidxRecord, IidxLevel, Option<i32>),
    Sdvx(SdvxRecord),
    Polaris(PolarisRecord),
    Popn(PopnRecord),
    Ddr(DdrRecord),
}

pub struct Rating {
    pub name: String,
    pub previous: Option<f64>,
    pub value: f64,
    pub digits: usize,
}

pub struct Summary {
    pub game: Game,
    pub group_id: String,
    pub import_date: i64,
    pub previous_date: Option<i64>,
    pub ratings: Vec<Rating>,
    pub rows: Vec<SummaryRow>,
    pub counts: [usize; 3],
    pub radars: Vec<(String, [f64; 6], Option<[f64; 6]>)>,
    earlier: Vec<String>,
}

fn better(previous: Option<usize>, latest: usize, limit: usize) -> bool {
    latest < limit && latest < previous.unwrap_or(limit)
}

fn sort_rows(rows: &mut Vec<(f64, String, SummaryRow)>) {
    rows.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap_or(std::cmp::Ordering::Equal).then_with(|| a.1.cmp(&b.1)));
}

impl Summary {
    pub fn reload_radars(&mut self) {
        self.radars.clear();
        if self.game != Game::IidxArcade {
            return;
        }
        for play_type in ["SP", "DP"] {
            let Some(radar) = profile::group_radar(&self.group_id, play_type) else { continue };
            let previous = self.earlier.iter().find_map(|id| profile::group_radar(id, play_type));
            self.radars.push((play_type.to_string(), radar, previous));
        }
    }

    pub fn build(game: Game, groups: &[ImportGroup], index: usize) -> Option<Summary> {
        let group = groups.get(index)?;
        let earlier: Vec<&ImportGroup> = groups[index + 1..].iter().filter(|candidate| candidate.version == group.version).collect();
        let mut summary = Summary {
            game,
            group_id: group.id.clone(),
            import_date: group.import_date,
            previous_date: None,
            ratings: Vec::new(),
            rows: Vec::new(),
            counts: [0; 3],
            radars: Vec::new(),
            earlier: earlier.iter().map(|group| group.id.clone()).collect(),
        };
        let mut rows: Vec<(f64, String, SummaryRow)> = Vec::new();
        match game {
            Game::IidxArcade | Game::IidxInfinitas => {
                for play_type in [PlayType::Single, PlayType::Double] {
                    let latest = db::iidx_records(&group.id, play_type);
                    if latest.is_empty() {
                        continue;
                    }
                    let Some((date, previous)) = earlier.iter().find_map(|candidate| {
                        let records = db::iidx_records(&candidate.id, play_type);
                        (!records.is_empty()).then_some((candidate.import_date, records))
                    }) else {
                        continue;
                    };
                    summary.previous_date = Some(summary.previous_date.map_or(date, |current| current.max(date)));
                    let previous: HashMap<String, IidxRecord> =
                        previous.into_iter().map(|record| (compact(&record.title), record)).collect();
                    for record in latest {
                        let old = previous.get(&compact(&record.title));
                        for level in IidxLevel::ALL {
                            let score = record.level(level);
                            if score.difficulty <= 0 {
                                continue;
                            }
                            let old_score = old.map(|old| old.level(level).score).unwrap_or(0);
                            let old_clear = old.map(|old| iidx::clear_rank(&old.level(level).clear_type)).unwrap_or(0);
                            let old_grade = old.map(|old| iidx::dj_level_rank(&old.level(level).dj_level)).unwrap_or(-1);
                            let new_score = score.score > old_score;
                            let new_lamp = !matches!(score.clear_type.as_str(), "NO PLAY" | "FAILED")
                                && iidx::clear_rank(&score.clear_type) > old_clear;
                            let new_grade = iidx::dj_level_rank(&score.dj_level) > old_grade;
                            if !(new_score || new_lamp || new_grade) {
                                continue;
                            }
                            summary.counts[0] += new_score as usize;
                            summary.counts[1] += new_lamp as usize;
                            summary.counts[2] += new_grade as usize;
                            let delta = (new_score && old_score > 0).then_some(score.score - old_score);
                            rows.push((score.difficulty as f64, record.title.clone(), SummaryRow::Iidx(record.clone(), level, delta)));
                        }
                    }
                }
            }
            Game::SoundVoltex => {
                let latest = db::sdvx_records(&group.id);
                let previous_group = earlier.first();
                let previous = previous_group.map(|group| db::sdvx_records(&group.id)).unwrap_or_default();
                summary.previous_date = previous_group.map(|group| group.import_date);
                summary.ratings.push(Rating {
                    name: "VOLFORCE".into(),
                    previous: previous_group.map(|_| sdvx::volforce_total(previous.iter().map(SdvxRecord::force))),
                    value: sdvx::volforce_total(latest.iter().map(SdvxRecord::force)),
                    digits: 3,
                });
                if previous_group.is_some() {
                    let key = |record: &SdvxRecord| format!("{}|{}", compact(&record.title), record.difficulty);
                    let previous: HashMap<String, SdvxRecord> = previous.into_iter().map(|record| (key(&record), record)).collect();
                    let (lamps, grades) = (sdvx::CLEAR_TYPES.len() - 2, sdvx::GRADES.len() - 1);
                    for record in latest {
                        let old = previous.get(&key(&record));
                        let new_score = record.high_score > old.map(|old| old.high_score).unwrap_or(0);
                        let new_lamp =
                            better(old.map(|old| sdvx::clear_sort_index(&old.clear_type)), sdvx::clear_sort_index(&record.clear_type), lamps);
                        let new_grade =
                            better(old.map(|old| sdvx::grade_sort_index(&old.grade)), sdvx::grade_sort_index(&record.grade), grades);
                        if new_score || new_lamp || new_grade {
                            summary.counts[0] += new_score as usize;
                            summary.counts[1] += new_lamp as usize;
                            summary.counts[2] += new_grade as usize;
                            rows.push((record.level_value(), record.title.clone(), SummaryRow::Sdvx(record)));
                        }
                    }
                }
            }
            Game::PolarisChord => {
                let latest = db::polaris_records(&group.id);
                if let Some(previous_group) = earlier.first() {
                    summary.previous_date = Some(previous_group.import_date);
                    let key = |record: &PolarisRecord| format!("{}|{}", compact(&record.title), record.difficulty);
                    let previous: HashMap<String, PolarisRecord> =
                        db::polaris_records(&previous_group.id).into_iter().map(|record| (key(&record), record)).collect();
                    let (lamps, grades) = (polaris::CLEAR_TYPES.len().saturating_sub(2), polaris::GRADES.len() - 1);
                    for record in latest {
                        let old = previous.get(&key(&record));
                        let new_score = record.score > old.map(|old| old.score).unwrap_or(0);
                        let new_lamp = better(
                            old.map(|old| polaris::clear_sort_index(&old.clear_type)),
                            polaris::clear_sort_index(&record.clear_type),
                            lamps,
                        );
                        let new_grade =
                            better(old.map(|old| polaris::grade_sort_index(&old.grade)), polaris::grade_sort_index(&record.grade), grades);
                        if new_score || new_lamp || new_grade {
                            summary.counts[0] += new_score as usize;
                            summary.counts[1] += new_lamp as usize;
                            summary.counts[2] += new_grade as usize;
                            rows.push((record.level_value(), record.title.clone(), SummaryRow::Polaris(record)));
                        }
                    }
                }
            }
            Game::Popn => {
                let latest = db::popn_records(&group.id);
                let previous_group = earlier.first();
                let previous = previous_group.map(|group| db::popn_records(&group.id)).unwrap_or_default();
                summary.previous_date = previous_group.map(|group| group.import_date);
                summary.ratings.push(Rating {
                    name: t("Shared.Popn.PopnClass"),
                    previous: previous_group.map(|_| popn::class_value(previous.iter().map(PopnRecord::class_point))),
                    value: popn::class_value(latest.iter().map(PopnRecord::class_point)),
                    digits: 2,
                });
                if previous_group.is_some() {
                    let key = |record: &PopnRecord| format!("{}|{}|{}|{}", compact(&record.title), record.genre, record.difficulty, record.level);
                    let previous: HashMap<String, PopnRecord> = previous.into_iter().map(|record| (key(&record), record)).collect();
                    let grades = popn::RANKS.len() - 1;
                    for record in latest {
                        let old = previous.get(&key(&record));
                        let new_score = record.score > old.map(|old| old.score).unwrap_or(0);
                        let new_lamp =
                            better(old.map(|old| popn::medal_sort_index(&old.medal)), popn::medal_sort_index(&record.medal), 9);
                        let new_grade =
                            better(old.map(|old| popn::rank_sort_index(&old.rank)), popn::rank_sort_index(&record.rank), grades);
                        if new_score || new_lamp || new_grade {
                            summary.counts[0] += new_score as usize;
                            summary.counts[1] += new_lamp as usize;
                            summary.counts[2] += new_grade as usize;
                            rows.push((record.level as f64, record.title.clone(), SummaryRow::Popn(record)));
                        }
                    }
                }
            }
            Game::Ddr => {
                let meta = DdrMetaIndex::load();
                for (style, short) in [("SINGLE", "SP"), ("DOUBLE", "DP")] {
                    let mut latest = db::ddr_records(&group.id, style);
                    if latest.is_empty() {
                        continue;
                    }
                    meta.apply(&mut latest);
                    let found = earlier.iter().find_map(|candidate| {
                        let records = db::ddr_records(&candidate.id, style);
                        (!records.is_empty()).then_some((candidate.import_date, records))
                    });
                    let total = |records: &[DdrRecord]| {
                        ddr::flare_total(records.iter().map(|record| (record.flare_skill, meta.version(&record.title)))) as f64
                    };
                    summary.ratings.push(Rating {
                        name: format!("FLARE SKILL ({short})"),
                        previous: found.as_ref().map(|(_, records)| total(records)),
                        value: total(&latest),
                        digits: 0,
                    });
                    let Some((date, previous)) = found else { continue };
                    summary.previous_date = Some(summary.previous_date.map_or(date, |current| current.max(date)));
                    let key = |record: &DdrRecord| format!("{}|{}", record.song_index, record.difficulty);
                    let previous: HashMap<String, DdrRecord> = previous.into_iter().map(|record| (key(&record), record)).collect();
                    let (lamps, ranks) = (ddr::CLEAR_ORDER.len() - 1, ddr::RANK_ORDER.len());
                    for record in latest {
                        let old = previous.get(&key(&record));
                        let new_score = record.score > old.map(|old| old.score).unwrap_or(0);
                        let new_lamp =
                            better(old.map(|old| ddr::clear_sort_index(&old.clear_kind)), ddr::clear_sort_index(&record.clear_kind), lamps);
                        let new_rank = better(old.map(|old| ddr::rank_sort_index(&old.rank)), ddr::rank_sort_index(&record.rank), ranks);
                        if new_score || new_lamp || new_rank {
                            summary.counts[0] += new_score as usize;
                            summary.counts[1] += new_lamp as usize;
                            summary.counts[2] += new_rank as usize;
                            rows.push((record.level as f64, record.title.clone(), SummaryRow::Ddr(record)));
                        }
                    }
                }
            }
        }
        sort_rows(&mut rows);
        summary.rows = rows.into_iter().map(|row| row.2).collect();
        summary.reload_radars();
        Some(summary)
    }
}

fn signed(value: f64, digits: usize) -> String {
    format!("{value:+.digits$}")
}

impl AppView {
    pub fn open_summary(&mut self, index: usize, cx: &mut Context<Self>) {
        self.summary = Summary::build(self.game, &self.data.groups, index);
        self.sheet = Some(Sheet::Summary);
        cx.notify();
    }

    fn summary_radar(&self, name: &str, radar: [f64; 6], previous: Option<[f64; 6]>, p: &Pal) -> Div {
        let total: f64 = radar.iter().sum();
        let mut header = div().flex().items_center().gap(px(8.0)).child(card_label(format!("NOTES RADAR ({name})"), p)).child(div().flex_1());
        if let Some(previous) = previous {
            let delta = total - previous.iter().sum::<f64>();
            header = header.child(glyph_text(signed(delta, 2), SCORELINE, 11.0, p.text_secondary));
        }
        header = header.child(glyph_text(format!("{total:.2}"), SCORELINE, 18.0, radar_color(&radar)));
        rail_card(Some(radar_color(&radar)), p)
            .flex_1()
            .min_w(px(360.0))
            .p(px(CARD_PADDING + 2.0))
            .gap(px(4.0))
            .child(header)
            .child(div().flex().items_center().gap(px(12.0)).child(radar_chart(radar, 150.0, p)).child(radar_values(radar, p)))
    }

    pub fn render_summary_sheet(&mut self, _: &mut Window, _: &mut Context<Self>, p: &Pal) -> (SharedString, f32, AnyElement) {
        let Some(summary) = self.summary.as_ref() else {
            return (t("ImportSummary.Title").into(), 560.0, empty_state(glyph::LIBRARY, t("ImportSummary.Unavailable"), "", p).h(px(240.0)).into_any_element());
        };
        let title: SharedString = format_date(summary.import_date).into();
        if summary.previous_date.is_none() && summary.radars.is_empty() && summary.ratings.is_empty() {
            let body = empty_state(glyph::CHECK, t("ImportSummary.FirstImport"), t("ImportSummary.FirstImport.Description"), p).h(px(280.0));
            return (title, 560.0, body.into_any_element());
        }
        let mut column = div().flex().flex_col().gap(px(GAP));
        if !summary.radars.is_empty() || !summary.ratings.is_empty() {
            let mut top = div().flex().flex_wrap().gap(px(GAP));
            for (name, radar, previous) in &summary.radars {
                top = top.child(self.summary_radar(name, *radar, *previous, p));
            }
            for rating in &summary.ratings {
                let value = format!("{:.*}", rating.digits, rating.value);
                let fill = if summary.game == Game::SoundVoltex {
                    GlyphFill::vertical(hex(sdvx::GRADE_TOP), hex(sdvx::GRADE_BOTTOM))
                } else {
                    GlyphFill::vertical(hex(palette::CYAN), hex(palette::BLUE))
                };
                let mut header = div().flex().items_center().child(card_label(rating.name.clone(), p)).child(div().flex_1());
                if let Some(previous) = rating.previous {
                    header = header.child(glyph_text(signed(rating.value - previous, rating.digits), SCORELINE, 11.0, p.text_secondary));
                }
                top = top.child(
                    rail_card(Some(p.accent), p)
                        .flex_1()
                        .min_w(px(240.0))
                        .p(px(CARD_PADDING + 2.0))
                        .gap(px(6.0))
                        .child(header)
                        .child(div().flex().justify_end().child(glyph_text(value, SCORELINE, 30.0, fill))),
                );
            }
            column = column.child(top);
        }
        if summary.previous_date.is_some() {
            let grade_title = match summary.game {
                Game::IidxArcade | Game::IidxInfinitas => "DJ LEVEL",
                Game::Ddr | Game::Popn => "RANK",
                _ => "GRADE",
            };
            let tiles = [("SCORE", palette::CYAN), ("CLEAR TYPE", palette::GREEN), (grade_title, palette::YELLOW)];
            column = column.child(section_header(t("ImportSummary.PersonalBests"), p)).child(div().flex().gap(px(GAP)).children(
                tiles.iter().enumerate().map(|(index, (label, color))| count_tile(summary.counts[index].to_string(), *label, Some(hex(*color)), p)),
            ));
            column = column.child(section_header(t("ViewTitle.Scores"), p));
            if summary.rows.is_empty() {
                column = column.child(text(t("ImportSummary.NoPersonalBests"), 13.0, p.text_secondary).p(px(8.0)));
            } else {
                let options = IidxRowOptions::load();
                let mut list = div().flex().flex_col().rounded(px(6.0)).bg(card_fill(p)).border_1().border_color(p.card_stroke).overflow_hidden();
                for row in summary.rows.iter().take(200) {
                    let element = match row {
                        SummaryRow::Iidx(record, level, delta) => {
                            div().h(px(options.height())).child(iidx_row(record, *level, record.level(*level), None, *delta, &options, p))
                        }
                        SummaryRow::Sdvx(record) => div().h(px(GAME_ROW_HEIGHT)).child(sdvx_row(record, p)),
                        SummaryRow::Polaris(record) => div().h(px(GAME_ROW_HEIGHT)).child(polaris_row(record, p)),
                        SummaryRow::Popn(record) => div().h(px(GAME_ROW_HEIGHT)).child(popn_row(record, p)),
                        SummaryRow::Ddr(record) => div().h(px(GAME_ROW_HEIGHT)).child(ddr_row(record, p)),
                    };
                    list = list.child(element.border_b_1().border_color(p.hairline.opacity(0.08)));
                }
                column = column.child(list);
            }
        }
        (title, 760.0, column.into_any_element())
    }
}
