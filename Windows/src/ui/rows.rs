use super::glyphs::*;
use super::theme::*;
use super::widgets::*;
use crate::data::db::{DdrRecord, IidxRecord, LevelScore, PolarisRecord, PopnRecord, SdvxRecord};
use crate::data::types::*;
use crate::l10n::tf;
use crate::settings;
use gpui_kit::*;

const CAPTION: f32 = 12.0;

#[derive(Clone, Copy)]
pub struct IidxRowOptions {
    pub genre: bool,
    pub artist: bool,
    pub level: bool,
    pub dj_level: bool,
    pub score_rate: bool,
    pub score: bool,
    pub last_play: bool,
}

impl IidxRowOptions {
    pub fn load() -> Self {
        Self {
            genre: settings::bool("ScoresView.GenreVisible", false),
            artist: settings::bool("ScoresView.ArtistVisible", false),
            level: settings::bool("ScoresView.LevelVisible", true),
            dj_level: settings::bool("ScoresView.DJLevelVisible", true),
            score_rate: settings::bool("ScoresView.ScoreRateVisible", true),
            score: settings::bool("ScoresView.ScoreVisible", true),
            last_play: settings::bool("ScoresView.LastPlayDateVisible", false),
        }
    }

    pub fn height(&self) -> f32 {
        let mut height = 16.0 + 22.0 + 2.0 + 16.0;
        if self.genre {
            height += 16.0;
        }
        if self.artist {
            height += 17.0;
        }
        height
    }
}

pub const GAME_ROW_HEIGHT: f32 = 58.0;

pub fn format_date(epoch: i64) -> String {
    if epoch <= 0 {
        return String::new();
    }
    crate::data::db::local_date(epoch).format("%Y/%m/%d").to_string()
}

pub fn iidx_title(title: &str, version: &str, level: IidxLevel, size: f32, p: &Pal) -> GlyphText {
    let current = version == iidx::version(iidx::CURRENT).name;
    let (fill, stroke) = if level == IidxLevel::Leggendaria {
        (GlyphFill::vertical(hex(0xFFECF8), hex(0xFF5CB6)), hex(0x700C48))
    } else if current {
        (GlyphFill::vertical(hex(0xFEFBFF), hex(0xD6A9FC)), hex(0x3C126C))
    } else if p.dark {
        (GlyphFill::vertical(solid_white(), hex(0xB4B4BC)), hex(0x202020))
    } else {
        (GlyphFill::vertical(solid_white(), hex(0xDBDBE0)), hex(0x38383D))
    };
    glyph_text(title.to_string(), SYSTEM_HEAVY, size, fill)
        .stroke(stroke, if p.dark { size * 0.05 } else { size * 0.065 })
        .squash(0.9)
        .fallback_weight(FontWeight::BLACK)
}

pub fn small_outlined(value: &str, size: f32) -> GlyphText {
    glyph_text(value.to_string(), SYSTEM_HEAVY, size, solid_white()).stroke(hexa(0x000000, 0.7), 0.6).squash(0.92)
}

pub fn iidx_score_text(score: i32, size: f32, p: &Pal) -> GlyphText {
    let outline = if p.dark { iidx::SCORE_OUTLINE_DARK } else { iidx::SCORE_OUTLINE_LIGHT };
    glyph_text(score.to_string(), SCORELINE, size, hex(iidx::SCORE)).stroke(hex(outline), (size * 0.045).max(0.5))
}

pub fn iidx_dj_level(dj_level: &str, size: f32, p: &Pal) -> GlyphText {
    metallic_text(dj_level.to_string(), iidx::dj_level_metallic(dj_level), size, p)
}

pub fn iidx_clear_type(clear_type: &str, size: f32, p: &Pal) -> GlyphText {
    metallic_text(clear_type.to_string(), iidx::clear_metallic(clear_type), size, p)
}

pub fn score_rate_text(rate: f32, size: f32, p: &Pal) -> GlyphText {
    glyph_text(format!("{:.1}%", rate * 100.0), SCORELINE, size, GlyphFill::vertical(p.text.opacity(0.62), p.text.opacity(0.36)))
}

pub fn iidx_lamp(clear_type: &str, p: &Pal) -> Div {
    if clear_type == "FULLCOMBO CLEAR" {
        return lamp(None, true);
    }
    lamp(iidx::lamp_color(clear_type, p.dark).map(hex), false)
}

pub fn iidx_level_badge(level: IidxLevel, difficulty: i32, layout: BadgeLayout) -> Div {
    let name: String = if layout == BadgeLayout::Compact { level.name().chars().take(1).collect() } else { level.name().into() };
    level_badge(name, &difficulty.to_string(), hex(level.color()), layout)
}

pub fn iidx_row(
    record: &IidxRecord,
    level: IidxLevel,
    score: &LevelScore,
    rate: Option<f32>,
    delta: Option<i32>,
    options: &IidxRowOptions,
    p: &Pal,
) -> Div {
    let mut column = div().flex().flex_col().flex_1().min_w_0().overflow_hidden().justify_center().gap(px(2.0)).py(px(8.0));
    if options.genre && !record.genre.is_empty() {
        column = column.child(small_outlined(&record.genre, 10.5));
    }
    column = column.child(iidx_title(&record.title, &record.version, level, 16.5, p));
    if options.artist && !record.artist.is_empty() {
        column = column.child(small_outlined(&record.artist, 11.5));
    }
    if score.score != 0 && (options.dj_level || options.score_rate || options.score || options.last_play) {
        let mut meta = div().flex().items_center().gap(px(6.0)).h(px(16.0));
        let mut any = false;
        if options.dj_level {
            meta = meta.child(iidx_dj_level(&score.dj_level, CAPTION, p));
            any = true;
        }
        if options.score_rate {
            if let Some(rate) = rate {
                if any {
                    meta = meta.child(meta_divider(p));
                }
                meta = meta.child(score_rate_text(rate, CAPTION, p));
                any = true;
            }
        }
        if options.score {
            if any {
                meta = meta.child(meta_divider(p));
            }
            meta = meta.child(iidx_score_text(score.score, CAPTION, p));
            if let Some(delta) = delta.filter(|delta| *delta > 0) {
                meta = meta.child(glyph_text(
                    tf("Analytics.NewHighScore.%lld", &[&delta.to_string()]),
                    SCORELINE,
                    CAPTION,
                    hex(palette::ORANGE),
                ));
            }
            any = true;
        }
        if options.last_play && record.last_play_date != 0 {
            if any {
                meta = meta.child(meta_divider(p));
            }
            meta = meta.child(text(format_date(record.last_play_date), 12.0, p.text_secondary));
        }
        column = column.child(meta);
    }
    let mut row = div().flex().items_center().size_full().gap(px(8.0)).pr(px(16.0)).child(iidx_lamp(&score.clear_type, p)).child(column);
    if options.level {
        row = row.child(iidx_level_badge(level, score.difficulty, BadgeLayout::Horizontal));
    }
    row
}

pub fn game_title(title: &str, size: f32, p: &Pal) -> Div {
    div()
        .text_size(px(size))
        .line_height(px((size * 1.3).round()))
        .font_weight(FontWeight::BOLD)
        .text_color(p.text)
        .whitespace_nowrap()
        .overflow_hidden()
        .text_ellipsis()
        .child(title.to_string())
}

fn game_row(title: &str, lamp_color: Option<Hsla>, badge: Div, meta: Option<Div>, p: &Pal) -> Div {
    let mut column = div()
        .flex()
        .flex_col()
        .flex_1()
        .min_w_0()
        .overflow_hidden()
        .justify_center()
        .gap(px(2.0))
        .py(px(8.0))
        .child(game_title(title, 15.5, p));
    if let Some(meta) = meta {
        column = column.child(meta);
    }
    div().flex().items_center().size_full().gap(px(8.0)).pr(px(16.0)).child(lamp(lamp_color, false)).child(column).child(badge)
}

fn meta_row() -> Div {
    div().flex().items_center().gap(px(6.0)).h(px(16.0))
}

pub fn clear_label(value: &str, color: Hsla, size: f32) -> GlyphText {
    glyph_text(value.to_string(), FontSpec::new(Family::Playline, Weight::Regular, Width::Standard), size, color)
}

pub fn gradient_score(value: String, size: f32) -> GlyphText {
    glyph_text(value, SCORELINE, size, GlyphFill::vertical(hex(palette::CYAN), hex(palette::BLUE)))
}

pub fn sdvx_score_text(score: i32, size: f32) -> GlyphText {
    glyph_text(score.to_string(), SCORELINE, size, GlyphFill::vertical(hex(sdvx::SCORE_TOP), hex(sdvx::SCORE_BOTTOM)))
        .stroke(hex(sdvx::SCORE_OUTLINE), (size * 0.045).max(0.5))
}

pub fn sdvx_grade_text(grade: &str, size: f32) -> GlyphText {
    glyph_text(grade.to_string(), PLAYLINE, size, GlyphFill::vertical(hex(sdvx::GRADE_TOP), hex(sdvx::GRADE_BOTTOM)))
        .stroke(hex(sdvx::GRADE_OUTLINE), (size * 0.045).max(0.5))
}

pub fn sdvx_row(record: &SdvxRecord, p: &Pal) -> Div {
    let played = record.clear_type != "NO PLAY" && !record.clear_type.is_empty();
    let has_grade = !record.grade.is_empty() && record.grade != "---";
    let meta = (record.high_score != 0).then(|| {
        let mut meta = meta_row();
        if has_grade {
            meta = meta.child(sdvx_grade_text(&record.grade, CAPTION)).child(meta_divider(p));
        }
        meta.child(sdvx_score_text(record.high_score, CAPTION)).child(meta_divider(p)).child(clear_label(
            sdvx::clear_abbreviation(&record.clear_type),
            hex(sdvx::clear_color(&record.clear_type)),
            CAPTION,
        ))
    });
    game_row(
        &record.title,
        played.then(|| hex(sdvx::clear_color(&record.clear_type))),
        level_badge(record.difficulty.clone(), &record.level, hex(sdvx::difficulty_color(&record.difficulty)), BadgeLayout::Horizontal),
        meta,
        p,
    )
}

pub fn polaris_grade_text(grade: &str, size: f32, p: &Pal) -> GlyphText {
    let colors: Vec<Hsla> = polaris::grade_gradient(grade, p.dark).into_iter().map(hex).collect();
    glyph_text(grade.to_string(), PLAYLINE, size, GlyphFill::Horizontal(colors))
}

pub fn polaris_row(record: &PolarisRecord, p: &Pal) -> Div {
    let played = record.clear_type != "NO PLAY" && !record.clear_type.is_empty();
    let meta = (record.score != 0).then(|| {
        let mut meta = meta_row();
        if !record.achievement_rate.is_empty() {
            meta = meta.child(gradient_score(format!("{}%", record.achievement_rate), CAPTION)).child(meta_divider(p));
        }
        if !record.grade.is_empty() && record.grade != "---" {
            meta = meta.child(polaris_grade_text(&record.grade, CAPTION, p)).child(meta_divider(p));
        }
        meta.child(clear_label(polaris::clear_abbreviation(&record.clear_type), hex(polaris::clear_color(&record.clear_type)), CAPTION))
            .child(meta_divider(p))
            .child(glyph_text(
                record.score.to_string(),
                FontSpec::new(Family::Scoreline, Weight::Medium, Width::Standard),
                CAPTION,
                p.text_secondary,
            ))
    });
    game_row(
        &record.title,
        played.then(|| hex(polaris::clear_color(&record.clear_type))),
        level_badge(record.difficulty.clone(), &record.level, hex(polaris::difficulty_color(&record.difficulty)), BadgeLayout::Horizontal),
        meta,
        p,
    )
}

pub fn popn_rank_text(rank: &str, size: f32, p: &Pal) -> GlyphText {
    let colors: Vec<Hsla> = popn::rank_gradient(rank, p.dark).into_iter().map(hex).collect();
    glyph_text(rank.to_string(), PLAYLINE, size, GlyphFill::Horizontal(colors))
}

pub fn popn_level(record: &PopnRecord) -> String {
    if record.level > 0 { record.level.to_string() } else { "-".to_string() }
}

pub fn popn_row(record: &PopnRecord, p: &Pal) -> Div {
    let color = hex(popn::clear_color(record.clear_type()));
    let meta = record.played().then(|| {
        let mut meta = meta_row().child(gradient_score(record.score.to_string(), CAPTION));
        if record.rank != "---" {
            meta = meta.child(meta_divider(p)).child(popn_rank_text(&record.rank, CAPTION, p));
        }
        meta.child(meta_divider(p)).child(clear_label(&popn::medal_abbreviation(&record.medal), color, CAPTION))
    });
    game_row(
        &record.title,
        record.played().then_some(color),
        level_badge(record.difficulty.clone(), &popn_level(record), hex(popn::difficulty_color(&record.difficulty)), BadgeLayout::Horizontal),
        meta,
        p,
    )
}

pub fn ddr_row(record: &DdrRecord, p: &Pal) -> Div {
    let meta = (record.score != 0).then(|| {
        let mut meta = meta_row().child(gradient_score(record.score.to_string(), CAPTION));
        if !record.rank.is_empty() {
            meta = meta.child(meta_divider(p)).child(glyph_text(
                ddr::rank_display(&record.rank),
                PLAYLINE,
                CAPTION,
                hex(ddr::rank_color(&record.rank, p.dark)),
            ));
        }
        if !record.clear_kind.is_empty() {
            meta = meta.child(meta_divider(p)).child(clear_label(
                &ddr::clear_display(&record.clear_kind),
                hex(ddr::clear_color(&record.clear_kind, p.dark)),
                CAPTION,
            ));
        }
        meta
    });
    let level = if record.level > 0 { record.level.to_string() } else { "-".to_string() };
    game_row(
        &record.title,
        (!record.clear_kind.is_empty()).then(|| hex(ddr::clear_color(&record.clear_kind, p.dark))),
        level_badge(record.difficulty.clone(), &level, hex(ddr::difficulty_color(&record.difficulty)), BadgeLayout::Horizontal),
        meta,
        p,
    )
}
