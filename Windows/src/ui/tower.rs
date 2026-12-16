use super::app::*;
use super::charts::*;
use super::glyphs::*;
use super::rows::format_date;
use super::theme::*;
use super::widgets::*;
use crate::data::db;
use crate::l10n::{t, tf};
use gpui_kit::*;

impl AppView {
    pub fn render_tower(&mut self, _: &mut Window, cx: &mut Context<Self>, p: &Pal) -> AnyElement {
        let entries = db::iidx_tower_entries();
        let mut column = div()
            .id("tower-scroll")
            .flex()
            .flex_col()
            .size_full()
            .overflow_y_scroll()
            .gap(px(GAP))
            .px(px(24.0))
            .pt(px(16.0))
            .pb(px(24.0))
            .child(self.page_title(t("Shared.IIDX.Tower"), p));
        if entries.is_empty() {
            return column
                .child(
                    empty_state(glyph::TOWER, t("Shared.IIDX.NoEntries"), t("Windows.Tower.Empty"), p).h(px(360.0)).child(
                        accent_button("tower-import", p)
                            .mt(px(8.0))
                            .child(t("Shared.Import"))
                            .on_click(cx.listener(|this, _, _, cx| this.set_page(Page::Import, cx))),
                    ),
                )
                .into_any_element();
        }
        let keys: i64 = entries.iter().map(|entry| entry.key_count as i64).sum();
        let scratches: i64 = entries.iter().map(|entry| entry.scratch_count as i64).sum();
        let (key_color, scratch_color) = (hex(0x32ADE6), hex(0xFF3B30));
        let (key_tower, scratch_tower) = (keys / 100 / 7, scratches / 100);
        column = column.child(section_header(t("Analytics.Section.Overview"), p)).child(
            div()
                .flex()
                .flex_wrap()
                .gap(px(GAP))
                .child(count_tile(tf("Tower.Totals.HeightValue.%lld", &[&(key_tower + scratch_tower).to_string()]), t("Tower.Totals.Height"), None, p))
                .child(count_tile(tf("Tower.Totals.HeightValue.%lld", &[&key_tower.to_string()]), t("Tower.Totals.Keys"), Some(key_color), p))
                .child(count_tile(tf("Tower.Totals.HeightValue.%lld", &[&scratch_tower.to_string()]), t("Tower.Totals.Scratch"), Some(scratch_color), p))
                .child(count_tile(keys.to_string(), t("Shared.IIDX.Keys"), Some(key_color), p))
                .child(count_tile(scratches.to_string(), t("Shared.IIDX.Scratch"), Some(scratch_color), p)),
        );
        let recent: Vec<_> = entries.iter().take(30).rev().collect();
        let peak = recent.iter().map(|entry| entry.key_count + entry.scratch_count).max().unwrap_or(1).max(1) as f32;
        column = column.child(section_header(t("Tower.ChartMode.Recent"), p)).child(
            chart_card(t("Tower.ChartMode.Recent"), p).child(div().flex().items_end().gap(px(3.0)).h(px(150.0)).children(recent.iter().map(|entry| {
                div()
                    .flex()
                    .flex_col()
                    .flex_1()
                    .justify_end()
                    .h_full()
                    .child(div().w_full().h(relative(entry.scratch_count as f32 / peak)).bg(scratch_color))
                    .child(div().w_full().h(relative(entry.key_count as f32 / peak)).bg(key_color))
            }))),
        );
        column = column.child(section_header(t("Tower.Header.PlayDate"), p));
        let mut table = rail_card(None, p);
        for (index, entry) in entries.iter().take(120).enumerate() {
            let mut row = div()
                .flex()
                .items_center()
                .gap(px(16.0))
                .h(px(34.0))
                .px(px(10.0))
                .child(div().flex_1().child(text(format_date(entry.play_date), 13.0, p.text)))
                .child(div().w(px(8.0)).h(px(8.0)).bg(key_color))
                .child(div().w(px(72.0)).flex().justify_end().child(glyph_text(entry.key_count.to_string(), SCORELINE, 14.0, p.text)))
                .child(div().w(px(8.0)).h(px(8.0)).bg(scratch_color))
                .child(div().w(px(72.0)).flex().justify_end().child(glyph_text(entry.scratch_count.to_string(), SCORELINE, 14.0, p.text)));
            if index > 0 {
                row = row.border_t_1().border_color(p.hairline.opacity(0.08));
            }
            table = table.child(row);
        }
        column.child(table).into_any_element()
    }
}
