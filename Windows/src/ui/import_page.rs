use super::app::*;
use super::theme::*;
use super::widgets::*;
use crate::data::db;
use crate::data::import;
use crate::data::types::*;
use crate::l10n::{t, tf};
use gpui_kit::*;
use std::path::Path;

const SAMPLE_IIDX: &str = include_str!("../../assets/samples/SampleData.csv");
const SAMPLE_INFINITAS: &str = include_str!("../../assets/samples/SampleDataInfinitas.csv");
const SAMPLE_SDVX: &str = include_str!("../../assets/samples/SampleDataSDVX.csv");

pub fn read_text(path: &Path) -> Option<String> {
    let bytes = std::fs::read(path).ok()?;
    match String::from_utf8(bytes) {
        Ok(text) => Some(text),
        Err(error) => Some(encoding_rs::SHIFT_JIS.decode(error.as_bytes()).0.into_owned()),
    }
}

impl AppView {
    pub fn import_csv_text(&mut self, csv: &str, window: &mut Window, cx: &mut Context<Self>) -> Option<usize> {
        let now = db::now();
        let count = if import::is_tower_csv(csv) {
            self.game = Game::IidxArcade;
            import::import_tower_csv(csv)
        } else if import::is_sdvx_csv(csv) {
            self.game = Game::SoundVoltex;
            import::import_sdvx_csv(csv, now, self.sdvx_version)
        } else if import::is_iidx_csv(csv) {
            if !self.game.is_iidx() {
                self.game = Game::IidxArcade;
            }
            import::import_iidx_csv(self.game, csv, now, self.play_type, self.iidx_version)
        } else {
            return None;
        };
        crate::settings::set_int("Global.SelectedGame", self.game.id());
        self.data.group = 0;
        self.apply_theme(window, cx);
        self.reload(cx);
        Some(count)
    }

    pub fn import_file(&mut self, path: &Path, window: &mut Window, cx: &mut Context<Self>) {
        let csv = read_text(path);
        let is_tower = csv.as_deref().is_some_and(import::is_tower_csv);
        let imported = csv.and_then(|csv| self.import_csv_text(&csv, window, cx));
        match imported {
            Some(count) if count > 0 && is_tower => {
                self.page = Page::Tower;
                cx.notify();
            }
            Some(count) if count > 0 => {
                self.page = Page::Scores;
                self.open_summary(0, cx);
            }
            _ => self.alert(t("Alert.Import.Error.Title"), t("Windows.Import.UnknownFile"), cx),
        }
    }

    fn load_sample(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        let csv = match self.game {
            Game::IidxArcade => SAMPLE_IIDX,
            Game::IidxInfinitas => SAMPLE_INFINITAS,
            Game::SoundVoltex => SAMPLE_SDVX,
            _ => return,
        };
        let version = match self.game {
            Game::SoundVoltex => Some(self.sdvx_version),
            _ => self.group_version(),
        };
        if db::has_group_on_day(self.game, version, db::now()) {
            self.alert(t("Alert.Import.Error.Title"), t("Alert.Import.Error.Subtitle.ScoresAlreadyImported"), cx);
            return;
        }
        if self.import_csv_text(csv, window, cx).is_some() {
            self.page = Page::Scores;
            cx.notify();
        }
    }

    fn open_csv(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        let paths = cx.prompt_for_paths(PathPromptOptions { files: true, directories: false, multiple: false, prompt: None });
        cx.spawn_in(window, async move |this, cx| {
            if let Ok(Ok(Some(paths))) = paths.await {
                if let Some(path) = paths.into_iter().next() {
                    this.update_in(cx, |this, window, cx| this.import_file(&path, window, cx)).ok();
                }
            }
        })
        .detach();
    }

    pub fn csv_download_url(&self) -> Option<String> {
        let style = self.play_type.code();
        match self.game {
            Game::IidxArcade => Some(iidx::download_page_url(self.iidx_version, style)),
            Game::IidxInfinitas => Some(iidx::INFINITAS_DOWNLOAD_PAGE.to_string()),
            Game::SoundVoltex => Some(sdvx::download_page_url(sdvx::version(self.sdvx_version).slug)),
            _ => None,
        }
    }

    pub fn import_card(&self, glyph: &'static str, title: String, description: String, action: Stateful<Div>, p: &Pal) -> Div {
        div()
            .flex()
            .items_center()
            .gap(px(16.0))
            .min_h(px(68.0))
            .px(px(16.0))
            .py(px(12.0))
            .rounded(px(4.0))
            .bg(card_fill(p))
            .border_1()
            .border_color(p.card_stroke)
            .child(icon(glyph, 20.0).text_color(p.text))
            .child(
                div()
                    .flex()
                    .flex_col()
                    .flex_1()
                    .min_w_0()
                    .child(text(title, 14.0, p.text))
                    .child(text(description, 12.0, p.text_secondary)),
            )
            .child(action)
    }

    pub fn render_import(&mut self, _: &mut Window, cx: &mut Context<Self>, p: &Pal) -> AnyElement {
        let header = div().flex().items_center().gap(px(8.0)).child(self.page_title(t("Shared.Import"), p)).child(div().flex_1());
        let mut column = div().id("import-scroll").flex().flex_col().size_full().overflow_y_scroll().gap(px(4.0)).px(px(24.0)).pt(px(16.0)).pb(px(24.0)).child(header);
        column = column.child(section_header(t("ViewTitle.Importer.Web"), p)).child(self.import_card(
            glyph::GLOBE,
            tf("Windows.Import.Web.Title.%@", &[self.game.display_name()]),
            t("Windows.Import.Web.Description"),
            accent_button("import-web", p).child(t("Shared.Import")).on_click(cx.listener(|this, _, window, cx| this.start_web_import(window, cx))),
            p,
        ));
        if let Some(url) = self.csv_download_url() {
            column = column
                .child(section_header(t("ViewTitle.Importer.CSV"), p))
                .child(self.import_card(
                    glyph::LINK,
                    t("Importer.CSV.Download.Button"),
                    t("Windows.Import.CSV.Download.Description"),
                    button("import-csv-download", p).child(t("Windows.OpenInBrowser")).on_click(move |_, _, cx| cx.open_url(&url)),
                    p,
                ))
                .child(self.import_card(
                    glyph::OPEN_FILE,
                    t("Importer.CSV.Load.Button"),
                    t("Importer.CSV.Load.Description"),
                    button("import-csv-open", p).child(t("Importer.CSV.Load.Button")).on_click(cx.listener(|this, _, window, cx| this.open_csv(window, cx))),
                    p,
                ))
                .child(section_header(t("Windows.Import.Sample"), p))
                .child(self.import_card(
                    glyph::SAMPLE,
                    t("Windows.Import.Sample.Title"),
                    t("Windows.Import.Sample.Description"),
                    button("import-sample", p).child(t("Windows.Import.Sample.Button")).on_click(cx.listener(|this, _, window, cx| this.load_sample(window, cx))),
                    p,
                ));
        }
        column.into_any_element()
    }

}
