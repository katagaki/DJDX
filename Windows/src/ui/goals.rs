use super::app::*;
use super::charts::*;
use super::glyphs::*;
use super::rows::*;
use super::theme::*;
use super::widgets::*;
use crate::data::db::{self, DdrRecord, SdvxRecord};
use crate::data::import::DdrMetaIndex;
use crate::data::types::*;
use crate::l10n::{t, tf};
use crate::settings;
use gpui_kit::component::input::Input;
use gpui_kit::*;
use serde::{Deserialize, Serialize};

const STORE_KEY: &str = "Analytics.Goals";
const DAY: i64 = 86_400;

#[derive(Clone, Copy, PartialEq, Eq, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum GoalKind {
    Rating,
    ClearCount,
    GradeCount,
}

impl GoalKind {
    pub fn available(game: Game) -> &'static [GoalKind] {
        match game {
            Game::SoundVoltex | Game::Ddr => &[GoalKind::Rating, GoalKind::ClearCount, GoalKind::GradeCount],
            Game::IidxArcade | Game::IidxInfinitas => &[GoalKind::ClearCount, GoalKind::GradeCount],
            Game::PolarisChord | Game::Popn => &[],
        }
    }

    fn title(self, game: Game) -> String {
        t(match self {
            GoalKind::Rating if game == Game::Ddr => "Goals.Kind.FlareSkill",
            GoalKind::Rating => "Goals.Kind.Volforce",
            GoalKind::ClearCount => "Goals.Kind.ClearCount",
            GoalKind::GradeCount if game.is_iidx() => "Goals.Kind.DJLevelCount",
            GoalKind::GradeCount => "Goals.Kind.GradeCount",
        })
    }
}

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Goal {
    pub id: String,
    pub game: i64,
    pub kind: GoalKind,
    #[serde(default)]
    pub play_style: String,
    #[serde(default)]
    pub level: i32,
    #[serde(default)]
    pub threshold: String,
    pub target: f64,
    pub start_date: i64,
    #[serde(default)]
    pub start_value: Option<f64>,
    pub deadline: i64,
}

fn ranking(kind: GoalKind, game: Game) -> Vec<&'static str> {
    match (kind, game) {
        (GoalKind::ClearCount, Game::IidxArcade | Game::IidxInfinitas) => IIDX_CLEAR_ASCENDING.iter().rev().copied().collect(),
        (GoalKind::GradeCount, Game::IidxArcade | Game::IidxInfinitas) => iidx::DJ_LEVELS_ASCENDING.iter().rev().copied().collect(),
        (GoalKind::ClearCount, Game::SoundVoltex) => sdvx::CLEAR_TYPES[..sdvx::CLEAR_TYPES.len() - 1].to_vec(),
        (GoalKind::GradeCount, Game::SoundVoltex) => sdvx::GRADES[..sdvx::GRADES.len() - 1].to_vec(),
        (GoalKind::ClearCount, Game::Ddr) => ddr::CLEAR_ORDER.to_vec(),
        (GoalKind::GradeCount, Game::Ddr) => ddr::RANK_ORDER.to_vec(),
        _ => Vec::new(),
    }
}

pub fn threshold_options(kind: GoalKind, game: Game) -> Vec<&'static str> {
    let order = ranking(kind, game);
    match (kind, game) {
        (GoalKind::ClearCount, Game::IidxArcade | Game::IidxInfinitas) => order[..order.len().saturating_sub(2)].to_vec(),
        (GoalKind::ClearCount, Game::SoundVoltex) => order.into_iter().filter(|value| *value != "PLAYED").collect(),
        (GoalKind::ClearCount, Game::Ddr) => order.into_iter().filter(|value| *value != "fail").collect(),
        _ => order,
    }
}

fn default_threshold(kind: GoalKind, game: Game) -> String {
    match (kind, game.is_iidx()) {
        (GoalKind::ClearCount, true) => "HARD CLEAR".into(),
        (GoalKind::GradeCount, true) => "AA".into(),
        _ => threshold_options(kind, game).first().map(|value| value.to_string()).unwrap_or_default(),
    }
}

fn level_options(game: Game) -> std::ops::RangeInclusive<i32> {
    match game {
        Game::IidxArcade | Game::IidxInfinitas => 1..=12,
        Game::SoundVoltex => 1..=20,
        Game::Ddr => 1..=19,
        Game::PolarisChord | Game::Popn => 1..=0,
    }
}

impl Goal {
    fn game(&self) -> Game {
        Game::from_id(self.game)
    }

    pub fn formatted(&self, value: f64) -> String {
        if self.kind == GoalKind::Rating && self.game() == Game::SoundVoltex {
            format!("{value:.2}")
        } else {
            format!("{}", value.round() as i64)
        }
    }
}

pub fn load_goals() -> Vec<Goal> {
    serde_json::from_str(&settings::string(STORE_KEY, "[]")).unwrap_or_default()
}

fn save_goals(goals: &[Goal]) {
    if let Ok(text) = serde_json::to_string(goals) {
        settings::set_string(STORE_KEY, &text);
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum GoalStatus {
    Achieved,
    Ahead,
    OnPace,
    Behind,
    Missed,
    NotStarted,
}

impl GoalStatus {
    fn title(self) -> String {
        t(match self {
            GoalStatus::Achieved => "Goals.Status.Achieved",
            GoalStatus::Ahead => "Goals.Status.Ahead",
            GoalStatus::OnPace => "Goals.Status.OnPace",
            GoalStatus::Behind => "Goals.Status.Behind",
            GoalStatus::Missed => "Goals.Status.Missed",
            GoalStatus::NotStarted => "Goals.Status.NotStarted",
        })
    }

    fn color(self) -> u32 {
        match self {
            GoalStatus::Achieved => palette::YELLOW,
            GoalStatus::Ahead => palette::GREEN,
            GoalStatus::OnPace => palette::BLUE,
            GoalStatus::Behind => palette::ORANGE,
            GoalStatus::Missed => palette::RED,
            GoalStatus::NotStarted => palette::GRAY,
        }
    }
}

#[derive(Clone, Debug)]
pub struct GoalProgress {
    pub goal: Goal,
    pub history: Vec<(i64, f64)>,
    pub now: i64,
}

impl GoalProgress {
    fn historical_baseline(&self) -> f64 {
        self.history
            .iter()
            .rev()
            .find(|point| point.0 <= self.goal.start_date)
            .or(self.history.first())
            .map(|point| point.1)
            .unwrap_or(0.0)
    }

    pub fn baseline(&self) -> f64 {
        self.goal.start_value.unwrap_or_else(|| self.historical_baseline())
    }

    pub fn current(&self) -> f64 {
        self.history.last().map(|point| point.1).unwrap_or_else(|| self.baseline())
    }

    fn fraction_at(&self, date: i64) -> f64 {
        let total = (self.goal.deadline - self.goal.start_date) as f64;
        if total <= 0.0 { 1.0 } else { ((date - self.goal.start_date) as f64 / total).clamp(0.0, 1.0) }
    }

    pub fn time_fraction(&self) -> f64 {
        self.fraction_at(self.now)
    }

    pub fn expected_at(&self, date: i64) -> f64 {
        if self.goal.deadline <= self.goal.start_date {
            return self.goal.target;
        }
        self.baseline() + (self.goal.target - self.baseline()) * self.fraction_at(date)
    }

    pub fn progress_fraction(&self) -> f64 {
        let span = self.goal.target - self.baseline();
        if span <= 0.0 {
            return if self.current() >= self.goal.target { 1.0 } else { 0.0 };
        }
        ((self.current() - self.baseline()) / span).clamp(0.0, 1.0)
    }

    pub fn remaining(&self) -> f64 {
        (self.goal.target - self.current()).max(0.0)
    }

    pub fn days_left(&self) -> i64 {
        ((self.goal.deadline - self.now) / DAY).max(0)
    }

    pub fn status(&self) -> GoalStatus {
        if self.current() >= self.goal.target {
            return GoalStatus::Achieved;
        }
        if self.now >= self.goal.deadline {
            return GoalStatus::Missed;
        }
        let baseline = self.baseline();
        let Some(latest) = self.history.last().filter(|point| point.0 > self.goal.start_date || point.1 != baseline) else {
            return GoalStatus::NotStarted;
        };
        let gained = latest.1 - baseline;
        if gained <= 0.0 {
            return GoalStatus::Behind;
        }
        let required = self.expected_at(latest.0.max(self.goal.start_date)) - baseline;
        if required <= 0.0 {
            return GoalStatus::Ahead;
        }
        match gained / required {
            ratio if ratio >= 1.15 => GoalStatus::Ahead,
            ratio if ratio >= 0.9 => GoalStatus::OnPace,
            _ => GoalStatus::Behind,
        }
    }
}

fn count_ranked<'a>(values: impl Iterator<Item = (&'a str, i32)>, goal: &Goal) -> f64 {
    let order = ranking(goal.kind, goal.game());
    let Some(threshold) = order.iter().position(|value| *value == goal.threshold) else { return 0.0 };
    values
        .filter(|(value, level)| {
            (goal.level == 0 || *level == goal.level) && order.iter().position(|entry| entry == value).is_some_and(|rank| rank <= threshold)
        })
        .count() as f64
}

fn sdvx_value(records: &[SdvxRecord], goal: &Goal) -> f64 {
    match goal.kind {
        GoalKind::Rating => sdvx::volforce_total(records.iter().map(SdvxRecord::force)),
        GoalKind::ClearCount => count_ranked(records.iter().map(|r| (r.clear_type.as_str(), r.level_value() as i32)), goal),
        GoalKind::GradeCount => count_ranked(records.iter().map(|r| (r.grade.as_str(), r.level_value() as i32)), goal),
    }
}

fn ddr_value(records: &[DdrRecord], goal: &Goal) -> f64 {
    match goal.kind {
        GoalKind::Rating => top_sum(records.iter().map(|record| record.flare_skill), 90) as f64,
        GoalKind::ClearCount => count_ranked(records.iter().map(|r| (r.clear_kind.as_str(), r.level)), goal),
        GoalKind::GradeCount => count_ranked(records.iter().map(|r| (r.rank.as_str(), r.level)), goal),
    }
}

fn threshold_text(goal_kind: GoalKind, game: Game, threshold: &str, size: f32, p: &Pal) -> AnyElement {
    match (game, goal_kind) {
        (Game::IidxArcade | Game::IidxInfinitas, GoalKind::ClearCount) => {
            metallic_text(iidx::clear_abbreviation(threshold).to_string(), iidx::clear_metallic(threshold), size, p).into_any_element()
        }
        (Game::IidxArcade | Game::IidxInfinitas, GoalKind::GradeCount) => iidx_dj_level(threshold, size, p).into_any_element(),
        (Game::SoundVoltex, GoalKind::ClearCount) => {
            clear_label(sdvx::clear_abbreviation(threshold), hex(sdvx::clear_color(threshold)), size).into_any_element()
        }
        (Game::SoundVoltex, GoalKind::GradeCount) => sdvx_grade_text(threshold, size).into_any_element(),
        (Game::Ddr, GoalKind::ClearCount) => {
            clear_label(&ddr::clear_display(threshold), hex(ddr::clear_color(threshold, p.dark)), size).into_any_element()
        }
        (Game::Ddr, GoalKind::GradeCount) => {
            clear_label(&ddr::rank_display(threshold), hex(ddr::rank_color(threshold, p.dark)), size).into_any_element()
        }
        _ => text(threshold.to_string(), size, p.text).into_any_element(),
    }
}

fn goal_title(goal: &Goal, size: f32, p: &Pal) -> Div {
    let game = goal.game();
    let mut row = div().flex().items_center().gap(px(6.0)).min_w_0();
    if goal.kind == GoalKind::Rating {
        row = row.child(glyph_text(if game == Game::Ddr { "FLARE SKILL" } else { "VOLFORCE" }, PLAYLINE, size, p.text));
    } else {
        if goal.level > 0 {
            row = row.child(level_number_badge(&goal.level.to_string(), true));
        }
        row = row.child(threshold_text(goal.kind, game, &goal.threshold, size, p));
    }
    let style = match (game, goal.play_style.as_str()) {
        (Game::IidxArcade | Game::IidxInfinitas, "double") | (Game::Ddr, "DOUBLE") => Some("DP"),
        (Game::IidxArcade | Game::IidxInfinitas, _) | (Game::Ddr, _) => Some("SP"),
        _ => None,
    };
    row.children(style.map(|style| text(style, 11.0, p.text_tertiary).font_weight(FontWeight::BOLD)))
}

fn status_badge(status: GoalStatus) -> Div {
    let color = hex(status.color());
    let (top, bottom) = (mix(color, hex(0x2A2D33), 0.72), mix(color, hex(0x111215), 0.82));
    div()
        .flex()
        .flex_shrink_0()
        .items_center()
        .h(px(20.0))
        .px(px(7.0))
        .rounded(px(4.0))
        .border_1()
        .border_color(color.opacity(0.6))
        .bg(linear_gradient(180.0, linear_color_stop(top, 0.0), linear_color_stop(bottom, 1.0)))
        .child(glyph_text(status.title().to_uppercase(), PLAYLINE_EXPANDED, 9.5, mix(color, solid_white(), 0.35)))
}

fn progress_bar(progress: f64, pace: f64, color: Hsla, p: &Pal) -> Div {
    div().relative().flex_1().min_w(px(60.0)).h(px(17.0)).child(
        div().absolute().left_0().right_0().top(px(3.0)).h(px(11.0)).bg(p.hairline).child(
            div().h_full().bg(color).w(relative(progress.clamp(0.0, 1.0) as f32)),
        ),
    )
    .child(div().absolute().top_0().h_full().w(px(2.0)).bg(p.text).left(relative(pace.clamp(0.0, 0.995) as f32)))
}

pub fn goal_card(progress: &GoalProgress, p: &Pal) -> Div {
    let status = progress.status();
    let rail = (status != GoalStatus::NotStarted).then(|| hex(status.color()));
    let goal = &progress.goal;
    rail_card(rail, p).px(px(10.0)).py(px(8.0)).gap(px(6.0)).child(
        div().flex().items_center().gap(px(6.0)).child(goal_title(goal, 12.0, p)).child(div().flex_1()).child(status_badge(status)),
    )
    .child(
        div()
            .flex()
            .items_center()
            .gap(px(8.0))
            .child(glyph_text(goal.formatted(progress.current()), SCORELINE, 13.0, p.text))
            .child(glyph_text(format!("/ {}", goal.formatted(goal.target)), SCORELINE, 13.0, p.text_secondary))
            .child(progress_bar(progress.progress_fraction(), progress.time_fraction(), hex(status.color()), p))
            .child(glyph_text(tf("Goals.Days.%lld", &[&progress.days_left().to_string()]), SCORELINE, 13.0, p.text_secondary)),
    )
}

pub struct GoalDraft {
    pub existing: Option<String>,
    pub kind: GoalKind,
    pub level: i32,
    pub threshold: String,
    pub play_style: String,
}

fn parse_date(value: &str) -> Option<i64> {
    let value = value.trim().replace('/', "-");
    chrono::NaiveDate::parse_from_str(&value, "%Y-%m-%d").ok().map(db::start_of_day)
}

impl AppView {
    fn goal_play_style(&self) -> String {
        match self.game {
            Game::IidxArcade | Game::IidxInfinitas => self.play_type.value().to_string(),
            Game::Ddr => self.ddr_style().to_string(),
            _ => String::new(),
        }
    }

    pub fn goal_progresses(&mut self) -> &[GoalProgress] {
        if self.goals.is_none() {
            self.goals = Some(self.compute_goals());
        }
        self.goals.as_deref().unwrap_or(&[])
    }

    fn compute_goals(&self) -> Vec<GoalProgress> {
        let style = self.goal_play_style();
        let mut goals: Vec<Goal> = load_goals()
            .into_iter()
            .filter(|goal| goal.game == self.game.id() && (style.is_empty() || goal.play_style.is_empty() || goal.play_style == style))
            .collect();
        if goals.is_empty() {
            return Vec::new();
        }
        goals.sort_by_key(|goal| goal.deadline);
        let groups: Vec<_> = self.data.groups.iter().take(60).rev().collect();
        let mut histories: Vec<Vec<(i64, f64)>> = vec![Vec::new(); goals.len()];
        let meta = (self.game == Game::Ddr).then(DdrMetaIndex::load);
        for group in groups {
            match self.game {
                Game::IidxArcade | Game::IidxInfinitas => {
                    let records = db::iidx_records(&group.id, self.play_type);
                    if records.is_empty() {
                        continue;
                    }
                    for (index, goal) in goals.iter().enumerate() {
                        let values = records.iter().flat_map(|record| {
                            record.levels.iter().filter(|score| score.difficulty > 0).map(|score| {
                                let value = if goal.kind == GoalKind::ClearCount { score.clear_type.as_str() } else { score.dj_level.as_str() };
                                (value, score.difficulty)
                            })
                        });
                        histories[index].push((group.import_date, count_ranked(values, goal)));
                    }
                }
                Game::SoundVoltex => {
                    let records = db::sdvx_records(&group.id);
                    if records.is_empty() {
                        continue;
                    }
                    for (index, goal) in goals.iter().enumerate() {
                        histories[index].push((group.import_date, sdvx_value(&records, goal)));
                    }
                }
                Game::Ddr => {
                    let mut records = db::ddr_records(&group.id, self.ddr_style());
                    if records.is_empty() {
                        continue;
                    }
                    if let Some(meta) = &meta {
                        meta.apply(&mut records);
                    }
                    for (index, goal) in goals.iter().enumerate() {
                        histories[index].push((group.import_date, ddr_value(&records, goal)));
                    }
                }
                Game::PolarisChord | Game::Popn => {}
            }
        }
        let now = db::now();
        let progresses: Vec<GoalProgress> =
            goals.into_iter().zip(histories).map(|(goal, history)| GoalProgress { goal, history, now }).collect();
        let mut stored = load_goals();
        let mut changed = false;
        for progress in progresses.iter().filter(|progress| progress.goal.start_value.is_none() && !progress.history.is_empty()) {
            if let Some(goal) = stored.iter_mut().find(|goal| goal.id == progress.goal.id) {
                goal.start_value = Some(progress.historical_baseline());
                changed = true;
            }
        }
        if changed {
            save_goals(&stored);
        }
        progresses
    }

    pub fn open_goal_editor(&mut self, existing: Option<Goal>, window: &mut Window, cx: &mut Context<Self>) {
        let game = self.game;
        let Some(first) = GoalKind::available(game).first().copied() else { return };
        let kind = existing.as_ref().map(|goal| goal.kind).unwrap_or(first);
        let target = existing.as_ref().map(|goal| goal.formatted(goal.target)).unwrap_or_else(|| if kind == GoalKind::Rating { String::new() } else { "10".into() });
        let deadline = existing.as_ref().map(|goal| goal.deadline).unwrap_or_else(|| db::now() + 30 * DAY);
        self.goal_target.update(cx, |input, cx| input.set_value(target, window, cx));
        self.goal_deadline.update(cx, |input, cx| input.set_value(db::local_date(deadline).format("%Y-%m-%d").to_string(), window, cx));
        self.goal_draft = Some(GoalDraft {
            existing: existing.as_ref().map(|goal| goal.id.clone()),
            kind,
            level: existing.as_ref().map(|goal| goal.level).unwrap_or(*level_options(game).end()),
            threshold: existing.as_ref().map(|goal| goal.threshold.clone()).unwrap_or_else(|| default_threshold(kind, game)),
            play_style: existing.map(|goal| goal.play_style).unwrap_or_else(|| self.goal_play_style()),
        });
        self.sheet = Some(Sheet::Goal);
        cx.notify();
    }

    fn save_goal(&mut self, cx: &mut Context<Self>) {
        let Some(draft) = self.goal_draft.as_ref() else { return };
        let target: f64 = self.goal_target.read(cx).value().trim().parse().unwrap_or(0.0);
        let deadline = parse_date(&self.goal_deadline.read(cx).value()).map(|start| start + DAY - 1);
        let Some(deadline) = deadline.filter(|deadline| *deadline > db::now() && target > 0.0) else {
            self.alert(t("Goals.Edit"), t("Windows.Goals.Invalid"), cx);
            return;
        };
        let mut goals = load_goals();
        let rating = draft.kind == GoalKind::Rating;
        let (level, threshold) = if rating { (0, String::new()) } else { (draft.level, draft.threshold.clone()) };
        match draft.existing.as_ref().and_then(|id| goals.iter_mut().find(|goal| &goal.id == id)) {
            Some(goal) => {
                if goal.kind != draft.kind || goal.level != level || goal.threshold != threshold {
                    goal.start_value = None;
                    goal.start_date = db::now();
                }
                goal.kind = draft.kind;
                goal.level = level;
                goal.threshold = threshold;
                goal.target = target;
                goal.deadline = deadline;
            }
            None => goals.push(Goal {
                id: uuid::Uuid::new_v4().to_string(),
                game: self.game.id(),
                kind: draft.kind,
                play_style: draft.play_style.clone(),
                level,
                threshold,
                target,
                start_date: db::now(),
                start_value: None,
                deadline,
            }),
        }
        save_goals(&goals);
        self.goals = None;
        self.goal_draft = None;
        self.close_sheet(cx);
    }

    pub fn goals_section(&mut self, cx: &mut Context<Self>, p: &Pal) -> Option<Div> {
        if GoalKind::available(self.game).is_empty() {
            return None;
        }
        let progresses = self.goal_progresses().to_vec();
        let mut wrap = div().flex().flex_wrap().gap(px(GAP));
        let hover = p.subtle_hover;
        for (index, progress) in progresses.iter().enumerate() {
            let goal = progress.goal.clone();
            wrap = wrap.child(
                div()
                    .id(("goal-card", index))
                    .flex_1()
                    .min_w(px(340.0))
                    .hover(move |style| style.bg(hover))
                    .child(goal_card(progress, p))
                    .on_click(cx.listener(move |this, _, window, cx| this.open_goal_editor(Some(goal.clone()), window, cx))),
            );
        }
        if progresses.is_empty() {
            wrap = wrap.child(
                div()
                    .id("goal-empty")
                    .flex_1()
                    .hover(move |style| style.bg(hover))
                    .child(
                        rail_card(None, p)
                            .items_center()
                            .gap(px(4.0))
                            .p(px(16.0))
                            .child(text(t("Goals.Empty.Title"), 14.0, p.text).font_weight(FontWeight::BOLD))
                            .child(text(t("Goals.Empty.Message"), 12.0, p.text_secondary)),
                    )
                    .on_click(cx.listener(|this, _, window, cx| this.open_goal_editor(None, window, cx))),
            );
        }
        let header = section_header(t("Goals.Title"), p).child(
            subtle_button("goal-add", p)
                .child(icon(glyph::ADD, 12.0))
                .child(t("Goals.Add"))
                .on_click(cx.listener(|this, _, window, cx| this.open_goal_editor(None, window, cx))),
        );
        Some(div().flex().flex_col().child(header).child(wrap))
    }

    fn goal_chip_group(&self, title: String, chips: Vec<AnyElement>, p: &Pal) -> Div {
        div()
            .flex()
            .flex_col()
            .gap(px(6.0))
            .child(card_label(title, p))
            .child(div().flex().flex_wrap().items_center().gap(px(6.0)).children(chips))
    }

    pub fn render_goal_sheet(&mut self, _: &mut Window, cx: &mut Context<Self>, p: &Pal) -> (SharedString, f32, AnyElement) {
        let game = self.game;
        let Some(draft) = self.goal_draft.as_ref() else { return (t("Goals.Title").into(), 560.0, div().into_any_element()) };
        let existing = draft.existing.clone();
        let title = if existing.is_some() { t("Goals.Edit") } else { t("Goals.New") };
        let mut column = div().flex().flex_col().gap(px(16.0));
        let progress = existing.as_ref().and_then(|id| self.goals.as_ref()?.iter().find(|progress| &progress.goal.id == id)).cloned();
        if let Some(progress) = &progress {
            let goal = &progress.goal;
            let mut values: Vec<f64> = progress.history.iter().map(|point| point.1).collect();
            if values.is_empty() {
                values.push(progress.baseline());
            }
            let low = values.iter().cloned().fold(progress.baseline(), f64::min);
            let high = values.iter().cloned().fold(goal.target, f64::max);
            let pad = ((high - low) * 0.1).max(0.5);
            let status = progress.status();
            column = column.child(goal_card(progress, p)).child(
                chart_card(t("Goals.Chart.Progress"), p)
                    .child(line_chart(values, low - pad, high + pad, vec![(goal.target, hex(palette::YELLOW))], hex(status.color()), 140.0, p)),
            );
            column = column.child(div().flex().gap(px(GAP)).children(
                [
                    (t("Goals.Start"), goal.formatted(progress.baseline())),
                    (t("Goals.Expected"), goal.formatted(progress.expected_at(progress.now))),
                    (t("Goals.Remaining"), goal.formatted(progress.remaining())),
                    (t("Goals.TimeLeft"), tf("Goals.Days.%lld", &[&progress.days_left().to_string()])),
                ]
                .into_iter()
                .map(|(label, value)| count_tile(value, label, None, p)),
            ));
        }
        let kinds = GoalKind::available(game);
        if kinds.len() > 1 {
            let chips = kinds
                .iter()
                .enumerate()
                .map(|(index, kind)| {
                    let kind = *kind;
                    chip(("goal-kind", index), kind.title(game), draft.kind == kind, p)
                        .on_click(cx.listener(move |this, _, window, cx| {
                            if let Some(draft) = this.goal_draft.as_mut() {
                                draft.kind = kind;
                                draft.threshold = default_threshold(kind, this.game);
                                if draft.existing.is_none() {
                                    let target = if kind == GoalKind::Rating { "" } else { "10" };
                                    this.goal_target.update(cx, |input, cx| input.set_value(target, window, cx));
                                }
                            }
                            cx.notify();
                        }))
                        .into_any_element()
                })
                .collect();
            column = column.child(self.goal_chip_group(t("Goals.Kind"), chips, p));
        }
        if draft.kind != GoalKind::Rating {
            let mut levels = vec![
                chip("goal-level-all", t("Goals.Level.All"), draft.level == 0, p)
                    .on_click(cx.listener(|this, _, _, cx| {
                        if let Some(draft) = this.goal_draft.as_mut() {
                            draft.level = 0;
                        }
                        cx.notify();
                    }))
                    .into_any_element(),
            ];
            for level in level_options(game) {
                levels.push(
                    chip(("goal-level", level as usize), level.to_string(), draft.level == level, p)
                        .on_click(cx.listener(move |this, _, _, cx| {
                            if let Some(draft) = this.goal_draft.as_mut() {
                                draft.level = if draft.level == level { 0 } else { level };
                            }
                            cx.notify();
                        }))
                        .into_any_element(),
                );
            }
            column = column.child(self.goal_chip_group(t("Goals.Level"), levels, p));
            let hover = p.subtle_hover;
            let thresholds = threshold_options(draft.kind, game)
                .into_iter()
                .enumerate()
                .map(|(index, option)| {
                    let selected = draft.threshold == option;
                    div()
                        .id(("goal-threshold", index))
                        .flex()
                        .items_center()
                        .h(px(30.0))
                        .px(px(10.0))
                        .rounded(px(15.0))
                        .border_1()
                        .border_color(if selected { p.accent } else { p.control_stroke })
                        .bg(if selected { p.accent.opacity(0.22) } else { p.control })
                        .hover(move |style| style.bg(hover))
                        .child(threshold_text(draft.kind, game, option, 12.0, p))
                        .on_click(cx.listener(move |this, _, _, cx| {
                            if let Some(draft) = this.goal_draft.as_mut() {
                                draft.threshold = option.to_string();
                            }
                            cx.notify();
                        }))
                        .into_any_element()
                })
                .collect();
            let label = if draft.kind == GoalKind::ClearCount { t("Goals.ClearType") } else { t("Goals.Grade") };
            column = column.child(self.goal_chip_group(label, thresholds, p)).child(text(t("Goals.Threshold.Footer"), 12.0, p.text_tertiary));
        } else if game == Game::Ddr {
            column = column.child(text(t("Goals.FlareSkill.Footer"), 12.0, p.text_tertiary));
        }
        let presets = [(7, "Windows.Goals.Preset.Week"), (30, "Windows.Goals.Preset.Month"), (90, "Windows.Goals.Preset.Quarter")];
        let mut deadline_row = div().flex().items_center().gap(px(8.0)).child(div().w(px(140.0)).child(Input::new(&self.goal_deadline)));
        for (days, key) in presets {
            deadline_row = deadline_row.child(button(("goal-preset", days as usize), p).child(t(key)).on_click(cx.listener(
                move |this, _, window, cx| {
                    let date = db::local_date(db::now() + days * DAY).format("%Y-%m-%d").to_string();
                    this.goal_deadline.update(cx, |input, cx| input.set_value(date, window, cx));
                },
            )));
        }
        column = column
            .child(div().flex().flex_col().gap(px(6.0)).child(card_label(t("Goals.Target"), p)).child(div().w(px(140.0)).child(Input::new(&self.goal_target))))
            .child(div().flex().flex_col().gap(px(6.0)).child(card_label(t("Goals.Deadline"), p)).child(deadline_row));
        let mut footer = div().flex().items_center().gap(px(8.0)).pt(px(4.0));
        if let Some(id) = existing {
            footer = footer.child(button("goal-delete", p).child(t("Goals.Delete")).on_click(cx.listener(move |this, _, _, cx| {
                let id = id.clone();
                this.confirm(
                    t("Goals.Delete"),
                    t("Goals.Delete.Confirm"),
                    t("Shared.Delete"),
                    true,
                    action(move |this, _, cx| {
                        save_goals(&load_goals().into_iter().filter(|goal| goal.id != id).collect::<Vec<_>>());
                        this.goals = None;
                        this.goal_draft = None;
                        this.close_sheet(cx);
                    }),
                    cx,
                );
            })));
        }
        footer = footer
            .child(div().flex_1())
            .child(button("goal-cancel", p).child(t("Shared.Cancel")).on_click(cx.listener(|this, _, _, cx| this.close_sheet(cx))))
            .child(accent_button("goal-save", p).child(t("Goals.Save")).on_click(cx.listener(|this, _, _, cx| this.save_goal(cx))));
        (title.into(), 640.0, column.child(footer).into_any_element())
    }
}
