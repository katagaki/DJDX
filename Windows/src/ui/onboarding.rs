use super::app::*;
use super::glyphs::*;
use super::goals::{Goal, GoalKind, GoalProgress, goal_card};
use super::rows::*;
use super::share::{ShareCard, ShareItem, gradient_colors, share_card};
use super::theme::*;
use super::widgets::*;
use crate::data::db::{self, IidxRecord, LevelScore};
use crate::data::types::*;
use crate::l10n::t;
use crate::settings;
use gpui_kit::*;

const SEEN_KEY: &str = "Onboarding.LastSeenVersion";
const PAGES: usize = 3;
const DAY: i64 = 86_400;

fn major_minor(version: &str) -> Option<(i32, i32)> {
    let mut parts = version.split('.');
    let major = parts.next()?.parse().ok()?;
    Some((major, parts.next().and_then(|minor| minor.parse().ok()).unwrap_or(0)))
}

pub fn should_show() -> bool {
    let Some(current) = major_minor(env!("CARGO_PKG_VERSION")) else { return false };
    match major_minor(&settings::string(SEEN_KEY, "")) {
        Some(last) => current > last,
        None => true,
    }
}

struct Sample {
    record: IidxRecord,
    rate: f32,
    target: &'static str,
    delta: i32,
}

fn sample(title: &str, artist: &str, version: &str, score: i32, rate: f32, clear: &str, dj_level: &str, target: &'static str, delta: i32) -> Sample {
    let mut record = IidxRecord { title: title.into(), artist: artist.into(), version: version.into(), last_play_date: db::now(), ..Default::default() };
    record.levels[IidxLevel::Another.index()] =
        LevelScore { difficulty: 12, score, pgreat: 0, great: 0, miss: 0, clear_type: clear.into(), dj_level: dj_level.into() };
    Sample { record, rate, target, delta }
}

fn suggestions() -> [Sample; 2] {
    [
        sample("禊", "Nhato", "CastHour", 2893, 0.887, "HARD CLEAR", "AA", "AAA", 7),
        sample("灼熱Beach Side Bunny", "DJ Mass MAD Izm*", "Resort Anthem", 2662, 0.774, "CLEAR", "A", "AA", 12),
    ]
}

fn results() -> [Sample; 3] {
    [
        sample("灼熱Beach Side Bunny", "DJ Mass MAD Izm*", "Resort Anthem", 2718, 0.791, "HARD CLEAR", "AA", "", 0),
        sample("禊", "Nhato", "CastHour", 2924, 0.896, "EX HARD CLEAR", "AAA", "", 31),
        sample("BEAT PRISONER", "AJURIKA", "HEROIC VERSE", 3194, 0.866, "CLEAR", "AA", "", 46),
    ]
}

fn sample_goal() -> GoalProgress {
    let now = db::now();
    let start = now - 30 * DAY;
    GoalProgress {
        goal: Goal {
            id: String::new(),
            game: Game::IidxArcade.id(),
            kind: GoalKind::ClearCount,
            play_style: "single".into(),
            level: 12,
            threshold: "HARD CLEAR".into(),
            target: 120.0,
            start_date: start,
            start_value: Some(96.0),
            deadline: now + 24 * DAY + DAY / 2,
        },
        history: vec![(start, 96.0), (now - 2 * DAY, 111.0)],
        now,
    }
}

fn preview_header(title: String, p: &Pal) -> Div {
    div().pt(px(6.0)).child(glyph_text(title.to_uppercase(), PLAYLINE, 12.0, p.text_secondary))
}

fn preview_rows(rows: Vec<Div>, height: f32, p: &Pal) -> Div {
    let mut list = div().flex().flex_col().border_t_1().border_color(p.hairline);
    for row in rows {
        list = list.child(div().flex().items_center().h(px(height)).border_b_1().border_color(p.hairline).child(row));
    }
    list
}

impl AppView {
    fn finish_onboarding(&mut self, cx: &mut Context<Self>) {
        settings::set_string(SEEN_KEY, env!("CARGO_PKG_VERSION"));
        self.onboarding = None;
        cx.notify();
    }

    fn onboarding_preview(&self, page: usize, p: &Pal) -> Div {
        let mut options = IidxRowOptions::load();
        options.genre = false;
        options.last_play = false;
        options.level = true;
        let column = div().flex().flex_col().gap(px(8.0));
        match page {
            0 => {
                options.score = false;
                let rows = suggestions()
                    .iter()
                    .map(|sample| {
                        let level = IidxLevel::Another;
                        div()
                            .flex()
                            .items_center()
                            .size_full()
                            .child(div().flex_1().min_w_0().h_full().child(iidx_row(&sample.record, level, sample.record.level(level), Some(sample.rate), None, &options, p)))
                            .child(
                                div()
                                    .flex()
                                    .flex_shrink_0()
                                    .items_center()
                                    .gap(px(6.0))
                                    .pr(px(10.0))
                                    .child(icon(glyph::CHEVRON_RIGHT, 9.0).text_color(p.text_tertiary))
                                    .child(iidx_dj_level(sample.target, 14.0, p))
                                    .child(glyph_text(format!("-{}", sample.delta), SCORELINE, 12.0, hex(palette::ORANGE))),
                            )
                    })
                    .collect();
                column
                    .child(preview_header(t("Goals.Title"), p))
                    .child(goal_card(&sample_goal(), p))
                    .child(preview_header(t("Analytics.Suggestions.NextDJLevel"), p))
                    .child(preview_rows(rows, options.height(), p))
            }
            1 => {
                let rows = results()
                    .iter()
                    .map(|sample| {
                        let level = IidxLevel::Another;
                        let delta = (sample.delta > 0).then_some(sample.delta);
                        iidx_row(&sample.record, level, sample.record.level(level), Some(sample.rate), delta, &options, p)
                    })
                    .collect();
                column.child(preview_header(t("ImportSummary.PersonalBests"), p)).child(preview_rows(rows, options.height(), p))
            }
            _ => {
                let items: Vec<ShareItem> =
                    results().into_iter().map(|sample| ShareItem::Iidx(sample.record, IidxLevel::Another, Some(sample.rate))).collect();
                let accent = iidx::version(self.iidx_version).dark;
                column.items_center().child(
                    share_card(ShareCard {
                        game: Game::IidxArcade,
                        profile: None,
                        items: &items,
                        play_style: Some("SP"),
                        title: None,
                        colors: gradient_colors(0, accent),
                        photo: None,
                    })
                    .rounded(px(16.0)),
                )
            }
        }
    }

    pub fn onboarding_layer(&mut self, cx: &mut Context<Self>, p: &Pal) -> Option<AnyElement> {
        let page = self.onboarding?;
        let last = page + 1 == PAGES;
        let (title, blurb) = match page {
            0 => ("Onboarding.Before.Title", "Onboarding.Before.Blurb"),
            1 => ("Onboarding.After.Title", "Onboarding.After.Blurb"),
            _ => ("Onboarding.Share.Title", "Onboarding.Share.Blurb"),
        };
        let games: &[Game] = if page == 0 {
            &[Game::IidxArcade, Game::SoundVoltex, Game::Ddr]
        } else {
            &[Game::IidxArcade, Game::SoundVoltex, Game::Ddr, Game::PolarisChord, Game::Popn]
        };
        let suffix = if p.dark { "dark" } else { "light" };
        let game_row = div().flex().flex_wrap().gap(px(12.0)).children(games.iter().map(|game| {
            div()
                .flex()
                .items_center()
                .gap(px(4.0))
                .child(img(SharedString::from(format!("icons/{}-{suffix}.png", game.icon()))).size(px(16.0)))
                .child(glyph_text(game.short_name(), PLAYLINE, 11.0, p.text_secondary))
        }));
        let indicator = div().flex().items_center().justify_center().gap(px(4.0)).children((0..PAGES).map(|index| {
            let current = index == page;
            div().id(("onboarding-dot", index)).w(px(if current { 24.0 } else { 10.0 })).h(px(3.0)).bg(if current { p.accent } else { p.hairline }).on_click(
                cx.listener(move |this, _, _, cx| {
                    this.onboarding = Some(index);
                    cx.notify();
                }),
            )
        }));
        let mut top = div().flex().items_center().h(px(32.0)).child(
            glyph_text(crate::l10n::tf("Onboarding.Title", &["DJDX"]).to_uppercase(), PLAYLINE, 11.0, p.text_tertiary),
        ).child(div().flex_1());
        if !last {
            top = top.child(subtle_button("onboarding-skip", p).child(t("Onboarding.Skip")).on_click(cx.listener(|this, _, _, cx| this.finish_onboarding(cx))));
        }
        let wash = linear_gradient(180.0, linear_color_stop(p.accent.opacity(0.14), 0.0), linear_color_stop(p.accent.opacity(0.0), 0.5));
        let panel = div()
            .relative()
            .flex()
            .flex_col()
            .w(px(520.0))
            .max_w(relative(0.94))
            .max_h(relative(0.94))
            .rounded(px(8.0))
            .bg(p.flyout)
            .border_1()
            .border_color(p.control_stroke_bottom)
            .shadow_lg()
            .overflow_hidden()
            .child(div().absolute().top_0().left_0().size_full().bg(wash))
            .child(div().relative().px(px(24.0)).pt(px(12.0)).child(top))
            .child(
                div()
                    .id("onboarding-body")
                    .relative()
                    .flex()
                    .flex_col()
                    .flex_1()
                    .min_h_0()
                    .overflow_y_scroll()
                    .px(px(24.0))
                    .pb(px(12.0))
                    .child(text(t(title), 30.0, p.text).font_weight(FontWeight::BLACK).line_height(px(38.0)))
                    .child(text(t(blurb), 14.0, p.text_secondary).pt(px(6.0)))
                    .child(game_row.pt(px(12.0)))
                    .child(div().pt(px(22.0)).child(self.onboarding_preview(page, p))),
            )
            .child(
                div().relative().flex().flex_col().gap(px(14.0)).p(px(24.0)).pt(px(12.0)).child(indicator).child(
                    accent_button("onboarding-next", p)
                        .w_full()
                        .h(px(36.0))
                        .child(t(if last { "Onboarding.Continue" } else { "Onboarding.Next" }))
                        .on_click(cx.listener(move |this, _, _, cx| {
                            if last {
                                this.finish_onboarding(cx);
                            } else {
                                this.onboarding = Some(page + 1);
                                cx.notify();
                            }
                        })),
                ),
            );
        Some(
            deferred(
                div()
                    .id("onboarding-scrim")
                    .occlude()
                    .absolute()
                    .top_0()
                    .left_0()
                    .size_full()
                    .flex()
                    .items_center()
                    .justify_center()
                    .bg(p.scrim)
                    .child(panel),
            )
            .with_priority(3)
            .into_any_element(),
        )
    }
}
