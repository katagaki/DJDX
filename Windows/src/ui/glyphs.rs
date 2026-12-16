use super::font_data::FONTS;
use gpui_kit::*;
use std::collections::HashMap;
use std::sync::OnceLock;
use std::path::PathBuf;
use ttf_parser::{Face, OutlineBuilder};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Family {
    Playline,
    Scoreline,
    Radarline,
    Hitline,
    System,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Weight {
    Regular,
    Medium,
    Bold,
    Heavy,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Width {
    Condensed,
    Standard,
    Expanded,
}

#[derive(Clone, Copy, Debug)]
pub struct FontSpec {
    pub family: Family,
    pub weight: Weight,
    pub width: Width,
}

impl FontSpec {
    pub const fn new(family: Family, weight: Weight, width: Width) -> Self {
        Self { family, weight, width }
    }

    fn name(self) -> String {
        if self.family == Family::Hitline {
            return "Hitline-Black".into();
        }
        let family = match self.family {
            Family::Playline => "Playline",
            Family::Scoreline => "Scoreline",
            Family::Radarline => "Radarline",
            Family::Hitline | Family::System => "Hitline",
        };
        let width = match self.width {
            Width::Condensed => "Condensed",
            Width::Standard => "",
            Width::Expanded => "Expanded",
        };
        let weight = match self.weight {
            Weight::Regular => "Regular",
            Weight::Medium => "Medium",
            Weight::Bold => "Bold",
            Weight::Heavy => "Heavy",
        };
        format!("{family}-{width}{weight}")
    }
}

pub const PLAYLINE: FontSpec = FontSpec::new(Family::Playline, Weight::Heavy, Width::Standard);
pub const PLAYLINE_BOLD: FontSpec = FontSpec::new(Family::Playline, Weight::Bold, Width::Standard);
pub const PLAYLINE_EXPANDED: FontSpec = FontSpec::new(Family::Playline, Weight::Bold, Width::Expanded);
pub const PLAYLINE_CONDENSED: FontSpec = FontSpec::new(Family::Playline, Weight::Heavy, Width::Condensed);
pub const SCORELINE: FontSpec = FontSpec::new(Family::Scoreline, Weight::Heavy, Width::Standard);
pub const SCORELINE_BOLD: FontSpec = FontSpec::new(Family::Scoreline, Weight::Bold, Width::Standard);
pub const RADARLINE: FontSpec = FontSpec::new(Family::Radarline, Weight::Heavy, Width::Standard);
pub const HITLINE: FontSpec = FontSpec::new(Family::Hitline, Weight::Heavy, Width::Standard);
pub const SYSTEM_HEAVY: FontSpec = FontSpec::new(Family::System, Weight::Heavy, Width::Standard);
pub const SYSTEM_BOLD: FontSpec = FontSpec::new(Family::System, Weight::Bold, Width::Standard);

type Chain = Vec<&'static Face<'static>>;

fn embedded() -> &'static HashMap<&'static str, Face<'static>> {
    static FACES: OnceLock<HashMap<&'static str, Face<'static>>> = OnceLock::new();
    FACES.get_or_init(|| {
        FONTS.iter().filter_map(|(name, data)| Face::parse(data, 0).ok().map(|face| (*name, face))).collect()
    })
}

fn system_face(file: &str, index: u32) -> Option<&'static Face<'static>> {
    let directory = std::env::var_os("WINDIR").map(PathBuf::from).unwrap_or_else(|| PathBuf::from("C:\\Windows"));
    let data: &'static [u8] = Box::leak(std::fs::read(directory.join("Fonts").join(file)).ok()?.into_boxed_slice());
    let face = Face::parse(data, index).or_else(|_| Face::parse(data, 0)).ok()?;
    Some(Box::leak(Box::new(face)))
}

fn system_chain(heavy: bool) -> &'static Chain {
    static HEAVY: OnceLock<Chain> = OnceLock::new();
    static BOLD: OnceLock<Chain> = OnceLock::new();
    let build = move || {
        let latin = if heavy { ("seguibl.ttf", 0) } else { ("segoeuib.ttf", 0) };
        [latin, ("YuGothB.ttc", 1), ("meiryob.ttc", 2), ("malgunbd.ttf", 0), ("msjhbd.ttc", 0), ("msyhbd.ttc", 0), ("seguisym.ttf", 0)]
            .into_iter()
            .filter_map(|(file, index)| system_face(file, index))
            .collect()
    };
    if heavy { HEAVY.get_or_init(build) } else { BOLD.get_or_init(build) }
}

fn chain(spec: FontSpec) -> Chain {
    if spec.family == Family::System {
        return system_chain(spec.weight == Weight::Heavy).clone();
    }
    embedded().get(spec.name().as_str()).into_iter().collect()
}

pub fn font_bytes() -> Vec<std::borrow::Cow<'static, [u8]>> {
    FONTS.iter().map(|(_, data)| std::borrow::Cow::Borrowed(*data)).collect()
}

#[derive(Clone, Debug)]
pub enum GlyphFill {
    Solid(Hsla),
    Vertical(Vec<(f32, Hsla)>),
    Horizontal(Vec<Hsla>),
}

impl From<Hsla> for GlyphFill {
    fn from(color: Hsla) -> Self {
        GlyphFill::Solid(color)
    }
}

impl GlyphFill {
    pub fn vertical(top: Hsla, bottom: Hsla) -> GlyphFill {
        GlyphFill::Vertical(vec![(0.0, top), (1.0, bottom)])
    }

    pub fn middle(&self) -> Hsla {
        match self {
            GlyphFill::Solid(color) => *color,
            GlyphFill::Vertical(stops) => stops.get(stops.len() / 2).map(|stop| stop.1).unwrap_or_default(),
            GlyphFill::Horizontal(colors) => colors.get(colors.len() / 2).copied().unwrap_or_default(),
        }
    }
}

struct Run {
    glyphs: Vec<(&'static Face<'static>, ttf_parser::GlyphId, f32)>,
    width: f32,
    cap_height: f32,
}

fn shape(spec: FontSpec, text: &str, size: f32, squash: f32) -> Option<Run> {
    let faces = chain(spec);
    let first = faces.first()?;
    let mut glyphs = Vec::with_capacity(text.len());
    let mut width = 0.0;
    for ch in text.chars() {
        let (face, glyph) = faces.iter().find_map(|face| face.glyph_index(ch).map(|glyph| (*face, glyph)))?;
        let scale = size / face.units_per_em() as f32;
        glyphs.push((face, glyph, scale));
        width += face.glyph_hor_advance(glyph).unwrap_or(0) as f32 * scale * squash;
    }
    let scale = size / first.units_per_em() as f32;
    let cap_height = first.capital_height().filter(|height| *height > 0).map(|height| height as f32 * scale).unwrap_or(size * 0.7);
    Some(Run { glyphs, width, cap_height })
}

pub fn supports(spec: FontSpec, text: &str) -> bool {
    shape(spec, text, 10.0, 1.0).is_some()
}

pub fn width(spec: FontSpec, text: &str, size: f32) -> f32 {
    shape(spec, text, size, 1.0).map(|run| run.width).unwrap_or(0.0)
}

struct Sink {
    builder: PathBuilder,
    scale: f32,
    squash: f32,
    x: f32,
    baseline: f32,
    top: f32,
    bottom: f32,
    left: f32,
    right: f32,
}

impl Sink {
    fn point(&mut self, x: f32, y: f32, on_curve: bool) -> Point<Pixels> {
        let px_x = self.x + x * self.scale * self.squash;
        let px_y = self.baseline - y * self.scale;
        if on_curve {
            self.top = self.top.min(px_y);
            self.bottom = self.bottom.max(px_y);
            self.left = self.left.min(px_x);
            self.right = self.right.max(px_x);
        }
        point(px(px_x), px(px_y))
    }
}

impl OutlineBuilder for Sink {
    fn move_to(&mut self, x: f32, y: f32) {
        let to = self.point(x, y, true);
        self.builder.move_to(to);
    }

    fn line_to(&mut self, x: f32, y: f32) {
        let to = self.point(x, y, true);
        self.builder.line_to(to);
    }

    fn quad_to(&mut self, x1: f32, y1: f32, x: f32, y: f32) {
        let control = self.point(x1, y1, false);
        let to = self.point(x, y, true);
        self.builder.curve_to(to, control);
    }

    fn curve_to(&mut self, x1: f32, y1: f32, x2: f32, y2: f32, x: f32, y: f32) {
        let control_a = self.point(x1, y1, false);
        let control_b = self.point(x2, y2, false);
        let to = self.point(x, y, true);
        self.builder.cubic_bezier_to(to, control_a, control_b);
    }

    fn close(&mut self) {
        self.builder.close();
    }
}

struct Outlined {
    path: Path,
    top: f32,
    bottom: f32,
    left: f32,
    right: f32,
}

fn outline(run: &Run, origin: Point<Pixels>, stroke: Option<f32>, squash: f32) -> Option<Outlined> {
    let builder = match stroke {
        Some(width) => PathBuilder::default().with_style(PathStyle::Stroke(StrokeOptions {
            line_width: width,
            line_join: LineJoin::Round,
            ..Default::default()
        })),
        None => PathBuilder::default().with_style(PathStyle::Fill(FillOptions { fill_rule: FillRule::NonZero })),
    };
    let mut sink = Sink {
        builder,
        scale: 1.0,
        squash,
        x: f32::from(origin.x),
        baseline: f32::from(origin.y) + run.cap_height,
        top: f32::MAX,
        bottom: f32::MIN,
        left: f32::MAX,
        right: f32::MIN,
    };
    for (face, glyph, scale) in &run.glyphs {
        sink.scale = *scale;
        face.outline_glyph(*glyph, &mut sink);
        sink.x += face.glyph_hor_advance(*glyph).unwrap_or(0) as f32 * scale * squash;
    }
    if sink.top > sink.bottom {
        return None;
    }
    let (top, bottom, left, right) = (sink.top, sink.bottom, sink.left, sink.right);
    sink.builder.build().ok().map(|path| Outlined { path, top, bottom, left, right })
}

#[derive(IntoElement)]
pub struct GlyphText {
    text: SharedString,
    spec: FontSpec,
    size: f32,
    fill: GlyphFill,
    stroke: Option<(Hsla, f32)>,
    glow: Option<(Hsla, f32)>,
    squash: f32,
    fallback_weight: FontWeight,
}

pub fn glyph_text(text: impl Into<SharedString>, spec: FontSpec, size: f32, fill: impl Into<GlyphFill>) -> GlyphText {
    GlyphText {
        text: text.into(),
        spec,
        size,
        fill: fill.into(),
        stroke: None,
        glow: None,
        squash: 1.0,
        fallback_weight: FontWeight::BOLD,
    }
}

impl GlyphText {
    pub fn stroke(mut self, color: Hsla, width: f32) -> Self {
        self.stroke = Some((color, width));
        self
    }

    pub fn glow(mut self, color: Hsla, radius: f32) -> Self {
        self.glow = Some((color, radius));
        self
    }

    pub fn squash(mut self, squash: f32) -> Self {
        self.squash = squash;
        self
    }

    pub fn fallback_weight(mut self, weight: FontWeight) -> Self {
        self.fallback_weight = weight;
        self
    }
}

fn paint_fill(window: &mut Window, outlined: Outlined, fill: &GlyphFill, extent: Bounds<Pixels>) {
    let Outlined { path, top, bottom, left, right } = outlined;
    match fill {
        GlyphFill::Solid(color) => window.paint_path(path, *color),
        GlyphFill::Horizontal(colors) => {
            let segments = colors.len().saturating_sub(1).max(1);
            let span = (right - left).max(0.01);
            for index in 0..segments {
                let from = colors[index.min(colors.len() - 1)];
                let to = colors[(index + 1).min(colors.len() - 1)];
                let start = left + span * index as f32 / segments as f32;
                let end = left + span * (index + 1) as f32 / segments as f32;
                let band = Bounds {
                    origin: point(px(start), px(top - 2.0)),
                    size: gpui_kit::size(px(end - start + 0.5), px(bottom - top + 4.0)),
                };
                let gradient = linear_gradient(
                    90.0,
                    linear_color_stop(from, (start - left) / span),
                    linear_color_stop(to, (end - left) / span),
                );
                let path = path.clone();
                window.with_content_mask(Some(ContentMask { bounds: band }), |window| window.paint_path(path, gradient));
            }
        }
        GlyphFill::Vertical(stops) => {
            if stops.len() < 2 {
                if let Some(stop) = stops.first() {
                    window.paint_path(path, stop.1);
                }
                return;
            }
            let extent_top = f32::from(extent.origin.y);
            let extent_height = f32::from(extent.size.height).max(0.01);
            let span = (bottom - top).max(0.01);
            let last = stops.len() - 2;
            for (index, pair) in stops.windows(2).enumerate() {
                let (start, from) = pair[0];
                let (end, to) = pair[1];
                if end <= start {
                    continue;
                }
                let band_top = if index == 0 { top - 2.0 } else { extent_top + extent_height * start };
                let band_bottom = if index == last { bottom + 2.0 } else { extent_top + extent_height * end };
                let band = Bounds {
                    origin: point(px(left - 2.0), px(band_top)),
                    size: gpui_kit::size(px(right - left + 4.0), px(band_bottom - band_top + 0.5)),
                };
                let gradient = linear_gradient(
                    180.0,
                    linear_color_stop(from, (extent_top + extent_height * start - top) / span),
                    linear_color_stop(to, (extent_top + extent_height * end - top) / span),
                );
                let path = path.clone();
                window.with_content_mask(Some(ContentMask { bounds: band }), |window| window.paint_path(path, gradient));
            }
        }
    }
}

impl RenderOnce for GlyphText {
    fn render(self, _: &mut Window, _: &mut App) -> impl IntoElement {
        let Some(run) = shape(self.spec, &self.text, self.size, self.squash) else {
            return div()
                .flex_shrink_0()
                .text_size(px(self.size))
                .line_height(px(self.size * 1.25))
                .font_weight(self.fallback_weight)
                .text_color(self.fill.middle())
                .whitespace_nowrap()
                .child(self.text)
                .into_any_element();
        };
        let pad = self.stroke.map(|stroke| stroke.1).unwrap_or(0.0).max(self.glow.map(|glow| glow.1).unwrap_or(0.0)).ceil();
        let descent = if self.spec.family == Family::System { self.size * 0.24 } else { 0.0 };
        let ascent = if self.spec.family == Family::System { self.size * 0.2 } else { 0.0 };
        let (width, cap_height) = (run.width, run.cap_height);
        let GlyphText { fill, stroke, glow, squash, .. } = self;
        canvas(
            |_, _, _| (),
            move |bounds, _, window, _| {
                let origin = point(bounds.origin.x + px(pad), bounds.origin.y + px(pad + ascent));
                let extent = Bounds { origin, size: gpui_kit::size(px(width), px(cap_height)) };
                if let Some((color, radius)) = glow {
                    for step in 1..=3 {
                        if let Some(outlined) = outline(&run, origin, Some(radius * 2.0 * step as f32 / 3.0), squash) {
                            window.paint_path(outlined.path, color.opacity(0.16));
                        }
                    }
                }
                if let Some((color, width)) = stroke {
                    if let Some(outlined) = outline(&run, origin, Some(width * 2.0), squash) {
                        window.paint_path(outlined.path, color);
                    }
                }
                if let Some(outlined) = outline(&run, origin, None, squash) {
                    paint_fill(window, outlined, &fill, extent);
                }
            },
        )
        .flex_shrink_0()
        .w(px(width + pad * 2.0))
        .h(px(cap_height + ascent + descent + pad * 2.0))
        .into_any_element()
    }
}
