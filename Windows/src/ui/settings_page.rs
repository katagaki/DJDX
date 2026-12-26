use super::app::*;
use super::theme::*;
use super::widgets::*;
use crate::data::db;
use crate::data::external::{self, Source};
use crate::l10n::{t, tf};
use crate::settings;
use gpui_kit::component::input::Input;
use gpui_kit::component::switch::Switch;
use gpui_kit::*;

#[derive(Default)]
pub struct ExternalState {
    pub running: Option<Source>,
    pub error: Option<(Source, String)>,
}

pub fn setting_card(glyph: &'static str, title: String, description: String, trailing: impl IntoElement, p: &Pal) -> Div {
    let mut labels = div().flex().flex_col().flex_1().min_w_0().child(text(title, 14.0, p.text));
    if !description.is_empty() {
        labels = labels.child(text(description, 12.0, p.text_secondary));
    }
    div()
        .flex()
        .items_center()
        .gap(px(16.0))
        .min_h(px(60.0))
        .px(px(16.0))
        .py(px(10.0))
        .rounded(px(4.0))
        .bg(card_fill(p))
        .border_1()
        .border_color(p.card_stroke)
        .child(icon(glyph, 18.0).w(px(20.0)).text_color(p.text))
        .child(labels)
        .child(trailing)
}

impl AppView {
    fn toggle_card(&self, glyph: &'static str, title: String, key: &'static str, default: bool, cx: &mut Context<Self>, p: &Pal) -> Div {
        let value = settings::bool(key, default);
        let entity = cx.entity().downgrade();
        setting_card(
            glyph,
            title,
            String::new(),
            Switch::new(key).checked(value).on_click(move |checked, _, cx| {
                settings::set_bool(key, *checked);
                entity.update(cx, |this, cx| this.recompute(cx)).ok();
            }),
            p,
        )
    }

    fn external_card(&self, source: Source, cx: &mut Context<Self>, p: &Pal) -> Div {
        let count = db::table_count(source.table());
        let running = self.external.running == Some(source);
        let mut description = format!("{} · {}", t(source.description_key()), tf("Windows.External.Entries.%lld", &[&count.to_string()]));
        if let Some((failed, message)) = &self.external.error {
            if *failed == source {
                description = format!("{description} · {message}");
            }
        }
        let mut actions = div().flex().items_center().gap(px(8.0));
        if running {
            actions = actions.child(text(t("Alert.ExternalData.Downloading.Title"), 12.0, p.text_secondary));
        } else {
            let url = source.site();
            actions = actions.child(
                subtle_button((source.table(), 0usize), p).child(t("More.ExternalData.ViewSource")).on_click(move |_, _, cx| cx.open_url(url)),
            );
            if count > 0 {
                actions = actions.child(button((source.table(), 1usize), p).child(t("More.ExternalData.DeleteData")).on_click(cx.listener(
                    move |this, _, _, cx| {
                        this.confirm(
                            t("More.ExternalData.DeleteData"),
                            tf("More.ExternalData.DeleteData.Message.%@", &[&t(source.name_key())]),
                            t("Shared.Delete"),
                            true,
                            action(move |this, _, cx| {
                                db::clear_table(source.table());
                                this.reload(cx);
                            }),
                            cx,
                        );
                    },
                )));
            }
            let label = if count > 0 { t("More.ExternalData.UpdateData") } else { t("More.ExternalData.DownloadData") };
            actions = actions.child(
                accent_button((source.table(), 2usize), p).child(label).on_click(cx.listener(move |this, _, _, cx| this.download_external(source, cx))),
            );
        }
        setting_card(glyph::DATABASE, t(source.name_key()), description, actions, p)
    }

    pub fn download_external(&mut self, source: Source, cx: &mut Context<Self>) {
        if self.external.running.is_some() {
            return;
        }
        self.external.running = Some(source);
        self.external.error = None;
        cx.notify();
        let task = cx.background_spawn(async move {
            let result = external::download(source);
            if result.is_ok() && matches!(source, Source::BemaniWiki | Source::Textage) {
                crate::data::import::refresh_infinitas_chart_data();
            }
            result
        });
        cx.spawn(async move |this, cx| {
            let result = task.await;
            this.update(cx, |this, cx| {
                this.external.running = None;
                if let Err(error) = result {
                    this.external.error = Some((source, error.to_string()));
                }
                this.reload(cx);
            })
            .ok();
        })
        .detach();
    }

    pub fn render_settings(&mut self, _: &mut Window, cx: &mut Context<Self>, p: &Pal) -> AnyElement {
        let mut column = div()
            .id("settings-scroll")
            .flex()
            .flex_col()
            .size_full()
            .overflow_y_scroll()
            .gap(px(GAP))
            .px(px(24.0))
            .pt(px(16.0))
            .pb(px(24.0))
            .child(self.page_title(t("Windows.Settings"), p));
        column = column
            .child(section_header(t("Windows.Settings.Tools"), p))
            .child(setting_card(
                glyph::RADAR,
                t("More.RadarMaker.Header"),
                t("Windows.RadarMaker.Description"),
                button("open-radar-maker", p).child(t("Windows.Settings.Open")).on_click(cx.listener(|this, _, _, cx| this.open_radar_maker(cx))),
                p,
            ))
            .child(setting_card(
                glyph::INFO,
                t("Windows.Onboarding.Show"),
                t("Windows.Onboarding.Description"),
                button("open-onboarding", p).child(t("Windows.Settings.Open")).on_click(cx.listener(|this, _, _, cx| {
                    this.onboarding = Some(0);
                    cx.notify();
                })),
                p,
            ));
        column = column
            .child(section_header(t("More.PlayDataDisplay.Header"), p))
            .child(self.toggle_card(glyph::LIST, t("More.PlayDataDisplay.ShowGenre"), "ScoresView.GenreVisible", false, cx, p))
            .child(self.toggle_card(glyph::LIST, t("More.PlayDataDisplay.ShowArtist"), "ScoresView.ArtistVisible", false, cx, p))
            .child(self.toggle_card(glyph::LIST, t("More.PlayDataDisplay.ShowLevel"), "ScoresView.LevelVisible", true, cx, p))
            .child(self.toggle_card(glyph::LIST, t("Shared.IIDX.DJLevel"), "ScoresView.DJLevelVisible", true, cx, p))
            .child(self.toggle_card(glyph::LIST, t("Shared.ScoreRate"), "ScoresView.ScoreRateVisible", true, cx, p))
            .child(self.toggle_card(glyph::LIST, t("Shared.Score"), "ScoresView.ScoreVisible", true, cx, p))
            .child(self.toggle_card(glyph::LIST, t("Shared.Sort.LastPlayDate"), "ScoresView.LastPlayDateVisible", false, cx, p))
            .child(self.toggle_card(glyph::LIST, t("More.PlayDataDisplay.HideBeginnerLevel"), "ScoresView.BeginnerLevelHidden", false, cx, p));
        column = column.child(section_header(t("ViewTitle.Importer.Web"), p)).child(setting_card(
            glyph::GLOBE,
            t("More.KonamiIDEmail"),
            t("Alert.KonamiIDEmail.Subtitle"),
            div().w(px(280.0)).flex_shrink_0().child(Input::new(&self.konami_email).cleanable(true)),
            p,
        ));
        column = column.child(section_header(t("More.ExternalData.Header"), p));
        for source in Source::ALL {
            column = column.child(self.external_card(source, cx, p));
        }
        column = column.child(text(t("More.ExternalData.Disclaimer"), 12.0, p.text_tertiary).pt(px(4.0)));
        let game = self.game;
        column = column.child(section_header(t("More.ManageData.Header"), p)).child(setting_card(
            glyph::DELETE,
            format!("{} ({})", t("More.ManageData.DeleteScoreData"), game.display_name()),
            t("Alert.DeleteData.Score.Subtitle"),
            button("delete-score-data", p).child(t("Shared.Delete")).on_click(cx.listener(move |this, _, _, cx| {
                this.confirm(
                    t("Alert.DeleteData.Score.Title"),
                    t("Alert.DeleteData.Score.Subtitle"),
                    t("Alert.DeleteData.Score.Confirm"),
                    true,
                    action(move |this, _, cx| {
                        db::delete_all(game);
                        this.data.group = 0;
                        this.reload(cx);
                    }),
                    cx,
                );
            })),
            p,
        ));
        column = column.child(setting_card(
            glyph::GLOBE,
            t("More.ManageData.DeleteWebData"),
            t("Alert.DeleteData.Web.Subtitle"),
            button("delete-web-data", p).child(t("Shared.Delete")).on_click(cx.listener(|this, _, _, cx| {
                this.confirm(
                    t("Alert.DeleteData.Web.Title"),
                    t("Alert.DeleteData.Web.Subtitle"),
                    t("Alert.DeleteData.Web.Confirm"),
                    true,
                    action(|this, _, cx| {
                        this.web = None;
                        if let Err(error) = std::fs::remove_dir_all(settings::data_dir().join("WebView"))
                            && error.kind() != std::io::ErrorKind::NotFound
                        {
                            this.alert(t("Alert.DeleteData.Web.Title"), t("Windows.DeleteWebData.Failed"), cx);
                        }
                        cx.notify();
                    }),
                    cx,
                );
            })),
            p,
        ));
        column = column
            .child(section_header(t("Windows.Settings.About"), p))
            .child(setting_card(
                glyph::INFO,
                format!("DJDX {}", env!("CARGO_PKG_VERSION")),
                t("More.Disclaimer.NotAffiliated"),
                button("about-github", p).child(t("More.GitHub")).on_click(|_, _, cx| cx.open_url("https://github.com/katagaki/DJDX")),
                p,
            ));
        column.into_any_element()
    }
}
