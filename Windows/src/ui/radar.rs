use super::app::*;
use super::charts::*;
use super::share::{export_buttons, preview_height};
use super::theme::*;
use super::widgets::*;
use crate::data::types::palette;
use crate::l10n::t;
use gpui_kit::*;
use std::cell::Cell;
use std::rc::Rc;

const MAXIMUM: f64 = 200.0;
const NOTES_PALETTE: [u32; 5] = [palette::CYAN, palette::YELLOW, palette::RED, palette::PURPLE, palette::GREEN];
const EXPORT_WIDTH: f32 = 400.0;

pub struct RadarState {
    pub values: [f64; 6],
    pub palette: usize,
    pub color: usize,
    pub dragging: Option<usize>,
    pub tracks: [Rc<Cell<Bounds<Pixels>>>; 6],
    pub scroll: ScrollHandle,
}

impl Default for RadarState {
    fn default() -> Self {
        Self {
            values: [100.0, 80.0, 120.0, 60.0, 90.0, 70.0],
            palette: 0,
            color: 0,
            dragging: None,
            tracks: Default::default(),
            scroll: ScrollHandle::new(),
        }
    }
}

impl RadarState {
    fn colors(&self) -> &'static [u32] {
        if self.palette == 0 { &RADAR_COLORS } else { &NOTES_PALETTE }
    }

    fn selected(&self) -> Hsla {
        let colors = self.colors();
        hex(colors[self.color.min(colors.len() - 1)])
    }

    fn drag_to(&mut self, axis: usize, x: Pixels) {
        let bounds = self.tracks[axis].get();
        let width = f32::from(bounds.size.width);
        if width > 0.0 {
            let fraction = ((f32::from(x) - f32::from(bounds.origin.x)) / width).clamp(0.0, 1.0) as f64;
            self.values[axis] = (fraction * MAXIMUM * 100.0).round() / 100.0;
        }
    }
}

impl AppView {
    pub fn open_radar_maker(&mut self, cx: &mut Context<Self>) {
        self.share.exporting = false;
        self.radar.dragging = None;
        self.sheet = Some(Sheet::RadarMaker);
        cx.notify();
    }

    fn radar_slider(&self, axis: usize, cx: &mut Context<Self>, p: &Pal) -> Div {
        let color = hex(RADAR_COLORS[axis]);
        let value = self.radar.values[axis];
        let fraction = (value / MAXIMUM).clamp(0.0, 1.0) as f32;
        let track = self.radar.tracks[axis].clone();
        div()
            .flex()
            .flex_col()
            .gap(px(2.0))
            .child(
                div()
                    .flex()
                    .items_center()
                    .child(div().text_size(px(12.0)).font_weight(FontWeight::BOLD).text_color(color).child(RADAR_LABELS[axis]))
                    .child(div().flex_1())
                    .child(text(format!("{value:.2}"), 12.0, p.text).font_weight(FontWeight::SEMIBOLD)),
            )
            .child(
                div()
                    .id(("radar-slider", axis))
                    .relative()
                    .h(px(22.0))
                    .child(canvas(move |bounds, _, _| track.set(bounds), |_, _, _, _| ()).absolute().top_0().left_0().size_full())
                    .child(div().absolute().left_0().right_0().top(px(9.0)).h(px(4.0)).rounded(px(2.0)).bg(p.control_stroke_bottom))
                    .child(div().absolute().left_0().top(px(9.0)).h(px(4.0)).rounded(px(2.0)).bg(color).w(relative(fraction)))
                    .child(
                        div().absolute().top(px(2.0)).left(relative(fraction)).ml(px(-9.0)).size(px(18.0)).rounded(px(9.0)).bg(p.flyout).border_1().border_color(p.control_stroke_bottom).child(
                            div().absolute().top(px(3.0)).left(px(3.0)).size(px(10.0)).rounded(px(5.0)).bg(color),
                        ),
                    )
                    .on_mouse_down(
                        MouseButton::Left,
                        cx.listener(move |this, event: &MouseDownEvent, _, cx| {
                            this.radar.dragging = Some(axis);
                            this.radar.drag_to(axis, event.position.x);
                            cx.notify();
                        }),
                    ),
            )
    }

    pub fn render_radar_sheet(&mut self, window: &mut Window, cx: &mut Context<Self>, p: &Pal) -> (SharedString, f32, AnyElement) {
        let dark = pal_for(AppTheme { dark: true, accent: 0xFFFFFF });
        let height = (preview_height(window) - 8.0).min(380.0);
        let scale = (height / 600.0).min(EXPORT_WIDTH / 640.0);
        let preview = div()
            .id("radar-preview")
            .flex_shrink_0()
            .w(px(EXPORT_WIDTH))
            .h(px(height))
            .overflow_y_scroll()
            .track_scroll(&self.radar.scroll)
            .child(
                div()
                    .flex()
                    .items_center()
                    .justify_center()
                    .w(px(EXPORT_WIDTH))
                    .h(px(height))
                    .bg(solid_black())
                    .child(radar_chart_styled(self.radar.values, 175.0 * scale, 20.0 * scale, 2.5 * scale, self.radar.selected(), &dark)),
            );
        let options = [(t("More.RadarMaker.Palette.Player").into(), self.radar.palette == 0), (t("More.RadarMaker.Palette.Notes").into(), self.radar.palette == 1)];
        let mut palettes = segmented_frame(p);
        for (index, segment) in segmented("radar-palette", &options, p).into_iter().enumerate() {
            palettes = palettes.child(segment.on_click(cx.listener(move |this, _, _, cx| {
                this.radar.palette = index;
                this.radar.color = 0;
                cx.notify();
            })));
        }
        let mut swatches = div().flex().flex_wrap().gap(px(6.0));
        for (index, color) in self.radar.colors().iter().enumerate() {
            let selected = index == self.radar.color.min(self.radar.colors().len() - 1);
            swatches = swatches.child(
                div()
                    .id(("radar-color", index))
                    .p(px(3.0))
                    .rounded(px(18.0))
                    .border_2()
                    .border_color(if selected { p.text } else { p.text.opacity(0.0) })
                    .child(div().size(px(26.0)).rounded(px(13.0)).bg(hex(*color)))
                    .on_click(cx.listener(move |this, _, _, cx| {
                        this.radar.color = index;
                        cx.notify();
                    })),
            );
        }
        let total: f64 = self.radar.values.iter().sum();
        let mut controls = div()
            .flex()
            .flex_col()
            .flex_1()
            .min_w(px(260.0))
            .gap(px(8.0))
            .child(div().flex().items_center().child(card_label(t("More.RadarMaker.Color"), p)).child(div().flex_1()).child(palettes))
            .child(swatches)
            .child(card_label(t("More.RadarMaker.Values"), p));
        for axis in 0..6 {
            controls = controls.child(self.radar_slider(axis, cx, p));
        }
        controls = controls
            .child(
                div()
                    .flex()
                    .items_center()
                    .child(card_label(t("More.NotesRadar.Total"), p))
                    .child(div().flex_1())
                    .child(text(format!("{total:.2}"), 12.0, p.text).font_weight(FontWeight::BOLD)),
            )
            .child(div().flex().pt(px(6.0)).child(div().flex_1()).child(export_buttons("radar-export", &self.radar.scroll, EXPORT_WIDTH, "NotesRadar.png", cx, p)));
        let body = div()
            .id("radar-body")
            .flex()
            .items_start()
            .gap(px(24.0))
            .on_mouse_move(cx.listener(|this, event: &MouseMoveEvent, _, cx| {
                if let Some(axis) = this.radar.dragging {
                    if event.pressed_button == Some(MouseButton::Left) {
                        this.radar.drag_to(axis, event.position.x);
                    } else {
                        this.radar.dragging = None;
                    }
                    cx.notify();
                }
            }))
            .on_mouse_up(
                MouseButton::Left,
                cx.listener(|this, _, _, cx| {
                    this.radar.dragging = None;
                    cx.notify();
                }),
            )
            .child(preview)
            .child(controls);
        (t("More.RadarMaker.Header").into(), 780.0, body.into_any_element())
    }
}
