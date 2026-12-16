use super::glyphs::*;
use super::theme::*;
use super::widgets::*;
use gpui_kit::*;

pub fn line_chart(values: Vec<f64>, min: f64, max: f64, guides: Vec<(f64, Hsla)>, color: Hsla, height: f32, p: &Pal) -> Div {
    let grid = p.hairline;
    let span = (max - min).max(0.0001);
    div().w_full().h(px(height)).child(
        canvas(
            |_, _, _| (),
            move |bounds, _, window, _| {
                let (x, y) = (f32::from(bounds.origin.x), f32::from(bounds.origin.y));
                let (w, h) = (f32::from(bounds.size.width), f32::from(bounds.size.height));
                let inset = 5.0;
                let plot_y = |value: f64| y + inset + (h - inset * 2.0) * (1.0 - ((value - min) / span).clamp(0.0, 1.0) as f32);
                let rule = |window: &mut Window, value: f64, color: Hsla| {
                    window.paint_quad(fill(Bounds { origin: point(px(x), px(plot_y(value))), size: size(px(w), px(1.0)) }, color));
                };
                rule(window, min, grid);
                rule(window, max, grid);
                for (value, color) in &guides {
                    if *value > min && *value < max {
                        rule(window, *value, color.opacity(0.55));
                    }
                }
                if values.is_empty() {
                    return;
                }
                let step = if values.len() > 1 { (w - inset * 2.0) / (values.len() - 1) as f32 } else { 0.0 };
                let plot_x = |index: usize| if values.len() > 1 { x + inset + step * index as f32 } else { x + w / 2.0 };
                if values.len() > 1 {
                    let mut builder = PathBuilder::stroke(px(2.0));
                    builder.move_to(point(px(plot_x(0)), px(plot_y(values[0]))));
                    for (index, value) in values.iter().enumerate().skip(1) {
                        builder.line_to(point(px(plot_x(index)), px(plot_y(*value))));
                    }
                    if let Ok(path) = builder.build() {
                        window.paint_path(path, color);
                    }
                }
                if values.len() <= 40 {
                    for (index, value) in values.iter().enumerate() {
                        let center = point(px(plot_x(index) - 3.0), px(plot_y(*value) - 3.0));
                        window.paint_quad(fill(Bounds { origin: center, size: size(px(6.0), px(6.0)) }, color).corner_radii(px(3.0)));
                    }
                }
            },
        )
        .size_full(),
    )
}

pub const RADAR_LABELS: [&str; 6] = ["NOTES", "CHORD", "PEAK", "CHARGE", "SCRATCH", "SOF-LAN"];
pub const RADAR_COLORS: [u32; 6] = [0xFF40EB, 0x85E100, 0xFF6C00, 0x8957DD, 0xDD0000, 0x0086E5];
const RADAR_ORDER: [usize; 6] = [0, 1, 3, 5, 4, 2];
const RADAR_ANGLES: [f32; 6] = [-90.0, 210.0, -30.0, 150.0, 30.0, 90.0];
const RADAR_MAX: f64 = 130.0;
const RADAR_BENCHMARK: f64 = 100.0;

pub fn radar_color(values: &[f64; 6]) -> Hsla {
    let sum: f64 = values.iter().sum();
    hex(if sum > 600.0 {
        0xAF52DE
    } else if sum > 400.0 {
        0xFF3B30
    } else if sum > 200.0 {
        0xFFCC00
    } else {
        0x32ADE6
    })
}

pub fn player_radar_color(values: &[f64; 6]) -> Hsla {
    let mut highest = 0;
    for axis in 1..6 {
        if values[axis] > values[highest] {
            highest = axis;
        }
    }
    hex(RADAR_COLORS[highest])
}

fn radar_label_color(color: u32, dark: bool) -> Hsla {
    let shift = if dark { 0.88 } else { -0.18 };
    let channel = |offset: u32| (((color >> offset) & 0xFF) as f32 / 255.0 + shift).clamp(0.0, 1.0);
    Rgba { r: channel(16), g: channel(8), b: channel(0), a: 1.0 }.into()
}

pub fn radar_label(axis: usize, size: f32, p: &Pal) -> GlyphText {
    let color = hex(RADAR_COLORS[axis]);
    let label = glyph_text(RADAR_LABELS[axis], RADARLINE, size, radar_label_color(RADAR_COLORS[axis], p.dark));
    if p.dark {
        label.glow(color, 3.0)
    } else {
        label.glow(color.opacity(0.35), 2.0)
    }
}

pub fn radar_chart(values: [f64; 6], height: f32, p: &Pal) -> Div {
    let font = if height < 140.0 { 8.0 } else { 10.0 };
    radar_chart_styled(values, height / 2.0 - font * 1.3 - 2.0, font, 1.5, player_radar_color(&values), p)
}

pub fn radar_chart_styled(values: [f64; 6], radius: f32, font: f32, line: f32, color: Hsla, p: &Pal) -> Div {
    let widths: Vec<f32> = RADAR_LABELS.iter().map(|label| width(RADARLINE, label, font)).collect();
    let label_height = font * 1.3;
    let pad_x = widths.iter().cloned().fold(0.0, f32::max) + 4.0;
    let pad_y = label_height + 2.0;
    let (w, h) = (2.0 * (radius * 0.866 + pad_x), 2.0 * (radius + pad_y));
    let (cx, cy) = (w / 2.0, h / 2.0);
    let tip = move |axis: usize, amount: f32| {
        let angle = RADAR_ANGLES[axis].to_radians();
        (cx + radius * amount * angle.cos(), cy + radius * amount * angle.sin())
    };
    let gray = hex(0x8E8E93);
    let mut chart = div().relative().flex_shrink_0().w(px(w)).h(px(h)).child(
        canvas(
            |_, _, _| (),
            move |bounds, _, window, _| {
                let (x, y) = (f32::from(bounds.origin.x), f32::from(bounds.origin.y));
                let circle = radius * (RADAR_BENCHMARK / RADAR_MAX) as f32;
                window.paint_quad(
                    fill(Bounds { origin: point(px(x + cx - circle), px(y + cy - circle)), size: size(px(circle * 2.0), px(circle * 2.0)) }, gray.opacity(0.5))
                        .corner_radii(px(circle))
                        .border_widths(px(line.min(2.0)))
                        .border_color(gray.opacity(0.8)),
                );
                let (axis_width, dash) = if line < 1.5 { (0.5, 2.0) } else { (1.0, 4.0) };
                for axis in 0..6 {
                    let angle = RADAR_ANGLES[axis].to_radians();
                    let mut start = 0.0;
                    while start < radius {
                        let end = (start + dash).min(radius);
                        let mut builder = PathBuilder::stroke(px(axis_width));
                        builder.move_to(point(px(x + cx + start * angle.cos()), px(y + cy + start * angle.sin())));
                        builder.line_to(point(px(x + cx + end * angle.cos()), px(y + cy + end * angle.sin())));
                        if let Ok(path) = builder.build() {
                            window.paint_path(path, gray.opacity(0.4));
                        }
                        start += dash * 2.0;
                    }
                }
                let polygon = |stroke: Option<f32>| {
                    let mut builder = match stroke {
                        Some(width) => PathBuilder::stroke(px(width)),
                        None => PathBuilder::fill(),
                    };
                    for (index, axis) in RADAR_ORDER.into_iter().enumerate() {
                        let (vx, vy) = tip(axis, (values[axis] / RADAR_MAX).max(0.0) as f32);
                        let to = point(px(x + vx), px(y + vy));
                        if index == 0 {
                            builder.move_to(to);
                        } else {
                            builder.line_to(to);
                        }
                    }
                    builder.close();
                    builder.build().ok()
                };
                if let Some(path) = polygon(None) {
                    window.paint_path(path, color.opacity(0.5));
                }
                if let Some(path) = polygon(Some(line)) {
                    window.paint_path(path, color);
                }
            },
        )
        .absolute()
        .top_0()
        .left_0()
        .size_full(),
    );
    for axis in 0..6 {
        let (tx, ty) = tip(axis, 1.0);
        let angle = RADAR_ANGLES[axis].to_radians();
        let left = if angle.cos() > 0.1 {
            tx
        } else if angle.cos() < -0.1 {
            tx - widths[axis]
        } else {
            tx - widths[axis] / 2.0
        };
        let top = if angle.sin() < 0.0 { ty - label_height } else { ty };
        chart = chart.child(
            div()
                .absolute()
                .left(px(left))
                .top(px(top))
                .w(px(widths[axis]))
                .h(px(label_height))
                .flex()
                .items_center()
                .justify_center()
                .child(radar_label(axis, font, p)),
        );
    }
    chart
}

pub fn radar_values(values: [f64; 6], p: &Pal) -> Div {
    let label_width = RADAR_LABELS.iter().map(|label| width(RADARLINE, label, 10.0)).fold(0.0, f32::max) + 2.0;
    let value_width = width(SCORELINE_BOLD, "000.00", 11.0) + 2.0;
    div().flex().flex_col().flex_1().justify_center().gap(px(3.0)).children((0..6).map(move |axis| {
        div()
            .flex()
            .items_center()
            .gap(px(8.0))
            .child(div().w(px(label_width)).flex_shrink_0().flex().child(glyph_text(RADAR_LABELS[axis], RADARLINE, 10.0, if p.dark { hex(RADAR_COLORS[axis]) } else { radar_label_color(RADAR_COLORS[axis], false) })))
            .child(div().flex_1().h(px(4.0)).bg(p.hairline).child(
                div().h_full().bg(hex(RADAR_COLORS[axis])).w(relative((values[axis] / 200.0).clamp(0.0, 1.0) as f32)),
            ))
            .child(div().w(px(value_width)).flex_shrink_0().flex().justify_end().child(glyph_text(format!("{:.2}", values[axis]), SCORELINE_BOLD, 11.0, p.text_secondary)))
    }))
}

pub fn count_tile(count: String, title: impl Into<SharedString>, rail: Option<Hsla>, p: &Pal) -> Div {
    let split = count.char_indices().find(|(_, ch)| !supports(SCORELINE, &ch.to_string())).map(|(index, _)| index).unwrap_or(count.len());
    let (number, unit) = count.split_at(split);
    let mut value = div().flex().items_end().gap(px(2.0)).child(glyph_text(number.to_string(), SCORELINE, 20.0, p.text));
    if !unit.is_empty() {
        value = value.child(div().text_size(px(13.0)).line_height(px(13.0)).font_weight(FontWeight::BOLD).text_color(p.text_secondary).child(unit.to_string()));
    }
    rail_card(rail, p).flex_1().min_w(px(72.0)).px(px(CARD_PADDING)).py(px(5.0)).gap(px(3.0)).child(value).child(card_label(title, p))
}

pub fn chart_card(title: impl Into<SharedString>, p: &Pal) -> Div {
    rail_card(Some(hex(0x8E8E93)), p).w_full().p(px(CARD_PADDING)).gap(px(8.0)).child(card_label(title, p))
}
