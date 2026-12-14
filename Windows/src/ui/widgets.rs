use super::glyphs::*;
use super::theme::*;
use crate::data::types::Metallic;
use gpui_kit::*;

pub const GAP: f32 = 4.0;
pub const SECTION_GAP: f32 = 10.0;
pub const CARD_PADDING: f32 = 6.0;
pub const RAIL_WIDTH: f32 = 3.0;

pub fn icon(glyph: &'static str, size: f32) -> Div {
    div().flex_shrink_0().font_family(ICON_FONT).text_size(px(size)).line_height(px(size)).child(glyph)
}

pub fn text(value: impl Into<SharedString>, size: f32, color: Hsla) -> Div {
    div().text_size(px(size)).line_height(px((size * 1.35).round())).text_color(color).child(value.into())
}

pub fn button(id: impl Into<ElementId>, p: &Pal) -> Stateful<Div> {
    let (hover, pressed) = (p.control_hover, p.subtle_pressed);
    div()
        .id(id)
        .flex()
        .flex_shrink_0()
        .items_center()
        .justify_center()
        .gap(px(8.0))
        .h(px(32.0))
        .px(px(12.0))
        .rounded(px(4.0))
        .bg(p.control)
        .border_1()
        .border_color(p.control_stroke)
        .text_size(px(14.0))
        .text_color(p.text)
        .hover(move |style| style.bg(hover))
        .active(move |style| style.bg(pressed))
}

pub fn accent_button(id: impl Into<ElementId>, p: &Pal) -> Stateful<Div> {
    let hover = p.accent.opacity(0.9);
    let pressed = p.accent.opacity(0.8);
    div()
        .id(id)
        .flex()
        .flex_shrink_0()
        .items_center()
        .justify_center()
        .gap(px(8.0))
        .h(px(32.0))
        .px(px(12.0))
        .rounded(px(4.0))
        .bg(p.accent)
        .border_1()
        .border_color(p.accent.opacity(0.0))
        .text_size(px(14.0))
        .text_color(p.on_accent)
        .hover(move |style| style.bg(hover))
        .active(move |style| style.bg(pressed))
}

pub fn subtle_button(id: impl Into<ElementId>, p: &Pal) -> Stateful<Div> {
    let (hover, pressed) = (p.subtle_hover, p.subtle_pressed);
    div()
        .id(id)
        .flex()
        .flex_shrink_0()
        .items_center()
        .justify_center()
        .gap(px(8.0))
        .h(px(32.0))
        .px(px(10.0))
        .rounded(px(4.0))
        .text_size(px(14.0))
        .text_color(p.text)
        .hover(move |style| style.bg(hover))
        .active(move |style| style.bg(pressed))
}

pub fn segmented(id: &'static str, options: &[(SharedString, bool)], p: &Pal) -> Vec<Stateful<Div>> {
    options
        .iter()
        .enumerate()
        .map(|(index, (label, selected))| {
            let hover = p.subtle_hover;
            let base = div()
                .id((id, index))
                .flex()
                .items_center()
                .justify_center()
                .h(px(28.0))
                .px(px(12.0))
                .rounded(px(4.0))
                .text_size(px(13.0))
                .child(label.clone());
            if *selected {
                base.bg(p.accent).text_color(p.on_accent).font_weight(FontWeight::SEMIBOLD)
            } else {
                base.text_color(p.text).hover(move |style| style.bg(hover))
            }
        })
        .collect()
}

pub fn segmented_frame(p: &Pal) -> Div {
    div().flex().flex_shrink_0().items_center().gap(px(2.0)).p(px(2.0)).rounded(px(6.0)).bg(p.control).border_1().border_color(p.control_stroke)
}

pub fn card_fill(p: &Pal) -> Hsla {
    if p.dark { hexa(0xFFFFFF, 0.06) } else { hexa(0xFFFFFF, 0.75) }
}

pub fn rail_card(rail: Option<Hsla>, p: &Pal) -> Div {
    div().flex().flex_col().bg(card_fill(p)).border_l(px(RAIL_WIDTH)).border_color(rail.unwrap_or(p.rail))
}

pub fn card_label(value: impl Into<SharedString>, p: &Pal) -> Div {
    let value: SharedString = value.into();
    div()
        .text_size(px(11.0))
        .line_height(px(14.0))
        .font_weight(FontWeight::BOLD)
        .text_color(p.text_secondary)
        .whitespace_nowrap()
        .overflow_hidden()
        .child(SharedString::from(value.to_uppercase()))
}

pub fn section_header(title: impl Into<SharedString>, p: &Pal) -> Div {
    let title: SharedString = title.into();
    div()
        .flex()
        .items_center()
        .gap(px(10.0))
        .pt(px(8.0))
        .pb(px(6.0))
        .min_h(px(32.0))
        .child(glyph_text(SharedString::from(title.to_uppercase()), PLAYLINE, 14.0, p.text))
        .child(div().flex_1().h(px(1.0)).bg(p.hairline))
}

pub fn badge_gradient() -> Background {
    linear_gradient(180.0, linear_color_stop(hex(0x2A2D33), 0.0), linear_color_stop(hex(0x111215), 1.0))
}

pub fn playline_badge(value: impl Into<SharedString>, color: Hsla, size: f32) -> Div {
    div()
        .flex()
        .flex_shrink_0()
        .items_center()
        .justify_center()
        .min_h(px(size * 2.5))
        .px(px(size * 0.8))
        .rounded(px(if size >= 13.0 { 6.0 } else { 4.0 }))
        .bg(badge_gradient())
        .border_1()
        .border_color(hexa(0xFFFFFF, 0.25))
        .child(glyph_text(value, PLAYLINE, size, color))
}

pub fn metallic_fill(metal: Metallic) -> GlyphFill {
    let (highlight, base, shade) = (hex(metal.highlight), hex(metal.base), hex(metal.shade));
    GlyphFill::Vertical(vec![(0.0, highlight), (0.2, highlight), (0.48, base), (0.52, shade), (0.85, base), (1.0, highlight)])
}

pub fn metallic_text(value: impl Into<SharedString>, metal: Metallic, size: f32, p: &Pal) -> GlyphText {
    let stroke = mix(hex(metal.shade), solid_black(), if p.dark { 0.6 } else { 0.45 });
    glyph_text(value, PLAYLINE, size, metallic_fill(metal)).stroke(stroke, (size * 0.05).max(0.6))
}

pub fn level_number(level: &str, size: f32, tint: Hsla, glow: bool) -> Div {
    let plus = level.ends_with('+');
    let digits = level.trim_end_matches('+').to_string();
    let top = solid_white();
    let middle = mix(tint, solid_white(), 0.7);
    let bottom = mix(tint, solid_white(), 0.35);
    let mut number = glyph_text(digits, HITLINE, size, GlyphFill::Vertical(vec![(0.0, top), (0.52, top), (0.56, middle), (1.0, bottom)]));
    if glow {
        number = number.glow(tint.opacity(0.8), size * 0.14);
    }
    let row = div().flex().flex_shrink_0().items_center().gap(px(1.0)).child(number);
    if !plus {
        return row;
    }
    let side = size * 0.4;
    let bar = size * 0.12;
    row.child(
        div()
            .relative()
            .w(px(side))
            .h(px(side))
            .child(div().absolute().left(px(side / 2.0 - bar / 2.0)).top_0().w(px(bar)).h(px(side)).bg(top))
            .child(div().absolute().top(px(side / 2.0 - bar / 2.0)).left_0().w(px(side)).h(px(bar)).bg(top)),
    )
}

#[derive(Clone, Copy, PartialEq)]
pub enum BadgeLayout {
    Horizontal,
    Compact,
}

pub fn level_badge(name: impl Into<SharedString>, level: &str, tint: Hsla, layout: BadgeLayout) -> Div {
    let (height, radius, lean, name_size, name_start, name_end, number_size, number_start, number_end) = match layout {
        BadgeLayout::Horizontal => (32.0, 6.0, 5.0, 10.0, 9.0, 9.0, 20.0, 9.0, 10.0),
        BadgeLayout::Compact => (20.0, 4.0, 3.0, 7.5, 5.0, 5.5, 13.0, 5.5, 6.0),
    };
    let slash_top = mix(tint, solid_white(), 0.35);
    let name: SharedString = name.into();
    div()
        .flex()
        .flex_shrink_0()
        .items_center()
        .h(px(height))
        .rounded(px(radius))
        .bg(badge_gradient())
        .border_1()
        .border_color(tint.opacity(0.6))
        .overflow_hidden()
        .child(
            div()
                .relative()
                .flex()
                .items_center()
                .justify_center()
                .h_full()
                .pl(px(name_start))
                .pr(px(name_end))
                .child(
                    canvas(
                        |_, _, _| (),
                        move |bounds, _, window, _| {
                            let (x, y) = (f32::from(bounds.origin.x), f32::from(bounds.origin.y));
                            let (w, h) = (f32::from(bounds.size.width), f32::from(bounds.size.height));
                            let corner = radius - 1.0;
                            let mut builder = PathBuilder::fill();
                            builder.move_to(point(px(x + corner), px(y)));
                            builder.line_to(point(px(x + w + lean), px(y)));
                            builder.line_to(point(px(x + w - lean), px(y + h)));
                            builder.line_to(point(px(x + corner), px(y + h)));
                            builder.curve_to(point(px(x), px(y + h - corner)), point(px(x), px(y + h)));
                            builder.line_to(point(px(x), px(y + corner)));
                            builder.curve_to(point(px(x + corner), px(y)), point(px(x), px(y)));
                            builder.close();
                            if let Ok(path) = builder.build() {
                                window.paint_path(
                                    path,
                                    linear_gradient(135.0, linear_color_stop(slash_top, 0.0), linear_color_stop(tint, 1.0)),
                                );
                            }
                        },
                    )
                    .absolute()
                    .top_0()
                    .left_0()
                    .size_full(),
                )
                .child(
                    glyph_text(name, SYSTEM_HEAVY, name_size * 1.05, solid_white())
                        .stroke(mix(tint, solid_black(), 0.55), (name_size * 0.06).max(0.5))
                        .fallback_weight(FontWeight::BLACK),
                ),
        )
        .child(div().pl(px(number_start)).pr(px(number_end)).child(level_number(level, number_size, tint, true)))
}

pub fn level_number_badge(level: &str, compact: bool) -> Div {
    div()
        .flex()
        .flex_shrink_0()
        .items_center()
        .gap(px(if compact { 5.0 } else { 7.0 }))
        .h(px(if compact { 20.0 } else { 32.0 }))
        .px(px(if compact { 6.0 } else { 9.0 }))
        .rounded(px(if compact { 4.0 } else { 6.0 }))
        .bg(badge_gradient())
        .border_1()
        .border_color(hexa(0xFFFFFF, 0.25))
        .child(
            div()
                .text_size(px(if compact { 7.5 } else { 10.0 }))
                .font_weight(FontWeight::BLACK)
                .text_color(hexa(0xFFFFFF, 0.7))
                .child("LEVEL"),
        )
        .child(level_number(level, if compact { 13.0 } else { 20.0 }, hex(0x9AA3B2), false))
}

pub fn lamp(color: Option<Hsla>, rainbow: bool) -> Div {
    let bar = div().flex_shrink_0().w(px(10.0)).h_full();
    if rainbow {
        let colors = crate::data::types::iidx::RAINBOW;
        return bar.flex().flex_col().children(colors.windows(2).map(|pair| {
            div().flex_1().bg(linear_gradient(
                180.0,
                linear_color_stop(hex(pair[0]), 0.0),
                linear_color_stop(hex(pair[1]), 1.0),
            ))
        }));
    }
    match color {
        Some(color) => bar.bg(color),
        None => bar,
    }
}

pub fn meta_divider(p: &Pal) -> Div {
    div().flex_shrink_0().w(px(1.0)).h(px(10.0)).bg(p.hairline)
}

pub fn chip(id: impl Into<ElementId>, label: impl Into<SharedString>, selected: bool, p: &Pal) -> Stateful<Div> {
    let ink = p.text;
    let paper = if p.dark { solid_black() } else { solid_white() };
    let base = div()
        .id(id)
        .flex()
        .flex_shrink_0()
        .items_center()
        .justify_center()
        .min_w(px(32.0))
        .h(px(30.0))
        .px(px(9.0))
        .rounded(px(6.0))
        .text_size(px(13.0))
        .font_weight(FontWeight::BOLD)
        .child(label.into());
    if selected {
        base.bg(ink).text_color(paper)
    } else {
        base.bg(ink.opacity(0.08)).text_color(ink).hover(move |style| style.bg(ink.opacity(0.14)))
    }
}

pub fn badge_chip(id: impl Into<ElementId>, fill: Option<Hsla>, selected: bool, dimmed: bool, p: &Pal) -> Stateful<Div> {
    let base = div()
        .id(id)
        .flex()
        .flex_shrink_0()
        .items_center()
        .justify_center()
        .min_w(px(32.0))
        .h(px(30.0))
        .rounded(px(6.0))
        .opacity(if dimmed { 0.35 } else { 1.0 })
        .hover(|style| style.opacity(0.8));
    let base = match fill {
        Some(fill) => base.bg(fill),
        None => base.bg(badge_gradient()),
    };
    if selected {
        base.px(px(8.0)).border_2().border_color(p.text)
    } else {
        base.px(px(9.0)).border_1().border_color(hexa(0xFFFFFF, 0.25))
    }
}

pub fn tint_chip_label(value: impl Into<SharedString>, tint: Hsla) -> GlyphText {
    glyph_text(value, SYSTEM_HEAVY, 12.0, solid_white()).stroke(mix(tint, solid_black(), 0.55), 0.55)
}

pub fn empty_state(glyph: &'static str, title: impl Into<SharedString>, message: impl Into<SharedString>, p: &Pal) -> Div {
    div()
        .flex()
        .flex_col()
        .flex_1()
        .items_center()
        .justify_center()
        .gap(px(8.0))
        .p(px(32.0))
        .child(icon(glyph, 40.0).text_color(p.text_tertiary))
        .child(text(title, 18.0, p.text).font_weight(FontWeight::SEMIBOLD))
        .child(text(message, 13.0, p.text_secondary))
}

pub fn stacked_bar(parts: &[(i64, Hsla)], height: f32, p: &Pal) -> Div {
    let total: i64 = parts.iter().map(|part| part.0).sum();
    let bar = div().flex().w_full().h(px(height)).gap(px(1.0)).overflow_hidden();
    if total <= 0 {
        return bar.bg(p.hairline);
    }
    bar.children(parts.iter().filter(|part| part.0 > 0).map(|(value, color)| {
        div().h_full().bg(*color).w(relative(*value as f32 / total as f32))
    }))
}
