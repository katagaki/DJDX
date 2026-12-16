use gpui_kit::*;
use rust_embed::RustEmbed;
use std::borrow::Cow;

pub const UI_FONT: &str = "Segoe UI Variable Text";
pub const ICON_FONT: &str = "Segoe Fluent Icons";

#[derive(RustEmbed)]
#[folder = "assets"]
#[include = "icons/*"]
#[include = "app/*.png"]
struct Embedded;

pub struct AppAssets;

impl AssetSource for AppAssets {
    fn load(&self, path: &str) -> Result<Option<Cow<'static, [u8]>>> {
        if let Some(file) = Embedded::get(path) {
            return Ok(Some(file.data));
        }
        gpui_kit::assets::Assets.load(path)
    }

    fn list(&self, path: &str) -> Result<Vec<SharedString>> {
        gpui_kit::assets::Assets.list(path)
    }
}

pub fn hex(value: u32) -> Hsla {
    rgb(value).into()
}

pub fn hexa(value: u32, alpha: f32) -> Hsla {
    let mut color: Hsla = rgb(value).into();
    color.a = alpha;
    color
}

pub fn mix(from: Hsla, to: Hsla, amount: f32) -> Hsla {
    let a = Rgba::from(from);
    let b = Rgba::from(to);
    Rgba {
        r: a.r + (b.r - a.r) * amount,
        g: a.g + (b.g - a.g) * amount,
        b: a.b + (b.b - a.b) * amount,
        a: a.a + (b.a - a.a) * amount,
    }
    .into()
}

pub fn solid_white() -> Hsla {
    hex(0xFFFFFF)
}

pub fn solid_black() -> Hsla {
    hex(0x000000)
}

#[derive(Clone, Copy)]
pub struct AppTheme {
    pub dark: bool,
    pub accent: u32,
}

impl Global for AppTheme {}

#[derive(Clone, Copy)]
pub struct Pal {
    pub dark: bool,
    pub accent: Hsla,
    pub on_accent: Hsla,
    pub text: Hsla,
    pub text_secondary: Hsla,
    pub text_tertiary: Hsla,
    pub base: Hsla,
    pub layer: Hsla,
    pub layer_stroke: Hsla,
    pub card: Hsla,
    pub card_stroke: Hsla,
    pub subtle_hover: Hsla,
    pub subtle_pressed: Hsla,
    pub control: Hsla,
    pub control_hover: Hsla,
    pub control_stroke: Hsla,
    pub control_stroke_bottom: Hsla,
    pub hairline: Hsla,
    pub rail: Hsla,
    pub flyout: Hsla,
    pub scrim: Hsla,
}

pub fn pal(cx: &App) -> Pal {
    pal_for(cx.try_global::<AppTheme>().copied().unwrap_or(AppTheme { dark: true, accent: 0x0078D4 }))
}

pub fn pal_for(theme: AppTheme) -> Pal {
    let accent = hex(theme.accent);
    let accent_light = Rgba::from(accent);
    let luminance = 0.299 * accent_light.r + 0.587 * accent_light.g + 0.114 * accent_light.b;
    let on_accent = if luminance > 0.6 { hex(0x000000) } else { hex(0xFFFFFF) };
    if theme.dark {
        Pal {
            dark: true,
            accent,
            on_accent,
            text: hex(0xFFFFFF),
            text_secondary: hexa(0xFFFFFF, 0.79),
            text_tertiary: hexa(0xFFFFFF, 0.54),
            base: hex(0x202020),
            layer: hexa(0x3A3A3A, 0.3),
            layer_stroke: hexa(0x000000, 0.2),
            card: hexa(0xFFFFFF, 0.051),
            card_stroke: hexa(0x000000, 0.1),
            subtle_hover: hexa(0xFFFFFF, 0.061),
            subtle_pressed: hexa(0xFFFFFF, 0.042),
            control: hexa(0xFFFFFF, 0.061),
            control_hover: hexa(0xFFFFFF, 0.084),
            control_stroke: hexa(0xFFFFFF, 0.07),
            control_stroke_bottom: hexa(0xFFFFFF, 0.07),
            hairline: hexa(0xFFFFFF, 0.14),
            rail: hexa(0xFFFFFF, 0.45),
            flyout: hex(0x2C2C2C),
            scrim: hexa(0x000000, 0.3),
        }
    } else {
        Pal {
            dark: false,
            accent,
            on_accent,
            text: hexa(0x000000, 0.9),
            text_secondary: hexa(0x000000, 0.61),
            text_tertiary: hexa(0x000000, 0.45),
            base: hex(0xF3F3F3),
            layer: hexa(0xFFFFFF, 0.5),
            layer_stroke: hexa(0x000000, 0.058),
            card: hexa(0xFFFFFF, 0.7),
            card_stroke: hexa(0x000000, 0.058),
            subtle_hover: hexa(0x000000, 0.037),
            subtle_pressed: hexa(0x000000, 0.024),
            control: hexa(0xFFFFFF, 0.7),
            control_hover: hexa(0xF9F9F9, 0.5),
            control_stroke: hexa(0x000000, 0.058),
            control_stroke_bottom: hexa(0x000000, 0.16),
            hairline: hexa(0x000000, 0.14),
            rail: hexa(0x000000, 0.45),
            flyout: hex(0xF9F9F9),
            scrim: hexa(0x000000, 0.3),
        }
    }
}

pub mod glyph {
    pub const SEARCH: &str = "\u{E721}";
    pub const SETTINGS: &str = "\u{E713}";
    pub const FILTER: &str = "\u{E71C}";
    pub const SORT: &str = "\u{E8CB}";
    pub const DOWNLOAD: &str = "\u{E896}";
    pub const CHEVRON_DOWN: &str = "\u{E70D}";
    pub const CHEVRON_RIGHT: &str = "\u{E76C}";
    pub const CHEVRON_UP: &str = "\u{E70E}";
    pub const REFRESH: &str = "\u{E72C}";
    pub const DELETE: &str = "\u{E74D}";
    pub const ADD: &str = "\u{E710}";
    pub const CANCEL: &str = "\u{E711}";
    pub const CHECK: &str = "\u{E73E}";
    pub const LIBRARY: &str = "\u{E8F1}";
    pub const CHART: &str = "\u{E9D2}";
    pub const LIST: &str = "\u{EA37}";
    pub const TOWER: &str = "\u{E9D9}";
    pub const OPEN_FILE: &str = "\u{E8E5}";
    pub const GLOBE: &str = "\u{E774}";
    pub const INFO: &str = "\u{E946}";
    pub const MORE: &str = "\u{E712}";
    pub const EDIT: &str = "\u{E70F}";
    pub const CALENDAR: &str = "\u{E787}";
    pub const UP: &str = "\u{E74A}";
    pub const DOWN: &str = "\u{E74B}";
    pub const BACK: &str = "\u{E72B}";
    pub const LINK: &str = "\u{E8A7}";
    pub const MINIMIZE: &str = "\u{E921}";
    pub const MAXIMIZE: &str = "\u{E922}";
    pub const RESTORE: &str = "\u{E923}";
    pub const CLOSE: &str = "\u{E8BB}";
    pub const TARGET: &str = "\u{E7C1}";
    pub const NOTE: &str = "\u{E70B}";
    pub const DATABASE: &str = "\u{EE94}";
    pub const SAMPLE: &str = "\u{E7C3}";
    pub const SHARE: &str = "\u{E72D}";
    pub const PICTURE: &str = "\u{E8B9}";
    pub const GRID: &str = "\u{F0E2}";
    pub const RADAR: &str = "\u{EB05}";
}
