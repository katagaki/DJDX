use super::app::*;
use super::theme::*;
use super::widgets::*;
use crate::data::db;
use crate::data::import;
use crate::data::types::*;
use crate::l10n::{t, tf};
use crate::settings;
use gpui_kit::*;
use gpui_webview::WebView;
use std::sync::mpsc::{Receiver, channel};
use std::time::{Duration, Instant};
use wry::{PageLoadEvent, WebContext, WebViewBuilder};

const CLEANUP: &str = include_str!("../../assets/js/cleanup.js");
const LOGIN_DARK: &str = include_str!("../../assets/js/login.js");
const IIDX_BODY: &str = include_str!("../../assets/js/iidx.js");
const SDVX_BODY: &str = include_str!("../../assets/js/sdvx.js");
const POLARIS_BODY: &str = include_str!("../../assets/js/polaris.js");
const POPN_BODY: &str = include_str!("../../assets/js/popn.js");
const KONAMI_ID: &str = include_str!("../../assets/js/konami_id.js");
const DDR_BODY: &str = include_str!("../../assets/js/ddr.js");

enum WebEvent {
    Started,
    Finished(String),
    Message(String),
}

pub struct WebImport {
    view: Entity<WebView>,
    events: Receiver<WebEvent>,
    game: Game,
    play_type: PlayType,
    version: i32,
    token: String,
    importing: bool,
    started: bool,
    awaiting_tower: bool,
    started_tower: bool,
    score_payload: Option<String>,
    deadline: Option<Instant>,
    pages: i64,
    dark: bool,
    _context: Box<WebContext>,
}

fn extraction(body: &str, token: &str) -> String {
    format!(
        "(async function() {{\n{body}\n}})().then(function(result) {{\n    window.ipc.postMessage(JSON.stringify({{type: 'result', token: '{token}', result: String(result)}}));\n}}).catch(function(error) {{\n    window.ipc.postMessage(JSON.stringify({{type: 'result', token: '{token}', result: 'ERR:network'}}));\n}});"
    )
}

fn failure_key(game: Game, sentinel: &str) -> &'static str {
    let premium = "Alert.Import.Error.Subtitle.NoPremiumCourse";
    let pass = "Alert.Import.Error.Subtitle.NoEAmusementPass";
    let data = "Alert.Import.Error.Subtitle.NoPlayData";
    match (sentinel, game) {
        ("maintenance", _) => "Alert.Import.Error.Subtitle.Maintenance",
        ("empty", _) => data,
        ("1", _) | ("5", Game::IidxArcade | Game::IidxInfinitas | Game::PolarisChord) => premium,
        ("2", Game::IidxArcade | Game::IidxInfinitas | Game::PolarisChord) | ("3", Game::SoundVoltex | Game::Ddr | Game::Popn) => pass,
        ("3", Game::IidxArcade | Game::IidxInfinitas | Game::PolarisChord) | ("4", Game::SoundVoltex | Game::Ddr | Game::Popn) => data,
        _ => "Alert.Import.Error.Subtitle.ServerError",
    }
}

impl WebImport {
    fn start_url(&self) -> String {
        let style = self.play_type.code();
        match self.game {
            Game::IidxArcade => iidx::login_redirect_url(self.version, style),
            Game::IidxInfinitas => iidx::infinitas_login_redirect_url(if self.play_type == PlayType::Double { "1" } else { "0" }),
            Game::SoundVoltex => sdvx::login_redirect_url(sdvx::version(self.version).slug),
            Game::PolarisChord => polaris::login_redirect_url(),
            Game::Ddr => ddr::login_redirect_url(),
            Game::Popn => popn::login_redirect_url(),
        }
    }

    fn is_target(&self, url: &str) -> bool {
        url.contains(match self.game {
            Game::IidxArcade | Game::IidxInfinitas => "/djdata/score_download.html",
            Game::SoundVoltex => "/playdata/download/index.html",
            Game::PolarisChord => "/playdata/music_data.html",
            Game::Ddr => "/playdata/music_data_single.html",
            Game::Popn => "/game/popn/popn29/playdata/index.html",
        })
    }

    fn is_error(&self, url: &str) -> bool {
        match self.game {
            Game::IidxArcade => url.starts_with(&iidx::error_page_url(self.version)),
            Game::IidxInfinitas => url.starts_with(iidx::INFINITAS_ERROR_PAGE),
            Game::SoundVoltex => url.starts_with(&sdvx::error_page_url(sdvx::version(self.version).slug)),
            Game::PolarisChord => false,
            Game::Ddr => url.contains("/error/"),
            Game::Popn => url.starts_with(&popn::error_page_prefix()),
        }
    }

    fn body(&self) -> &'static str {
        match self.game {
            Game::IidxArcade | Game::IidxInfinitas => IIDX_BODY,
            Game::SoundVoltex => SDVX_BODY,
            Game::PolarisChord => POLARIS_BODY,
            Game::Ddr => DDR_BODY,
            Game::Popn => POPN_BODY,
        }
    }

    fn watchdog(&self) -> Duration {
        Duration::from_secs(if matches!(self.game, Game::Ddr | Game::Popn) { 120 } else { 25 })
    }

    fn evaluate(&self, script: &str, cx: &App) {
        self.view.read(cx).raw().evaluate_script(script).ok();
    }

    fn extract(&mut self, cx: &App) {
        self.token = uuid::Uuid::new_v4().to_string();
        self.evaluate(&extraction(self.body(), &self.token), cx);
        self.deadline = Some(Instant::now() + self.watchdog());
    }
}

enum Outcome {
    Success(String, Option<String>),
    Failure(&'static str),
}

impl AppView {
    pub fn start_web_import(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        let directory = settings::data_dir().join("WebView");
        std::fs::create_dir_all(&directory).ok();
        let mut context = Box::new(WebContext::new(Some(directory)));
        let (sender, events) = channel();
        let (load_sender, message_sender) = (sender.clone(), sender);
        let builder = crate::platform::plain_webview(WebViewBuilder::new_with_web_context(&mut context))
            .with_on_page_load_handler(move |event, url| {
                let event = match event {
                    PageLoadEvent::Started => WebEvent::Started,
                    PageLoadEvent::Finished => WebEvent::Finished(url),
                };
                load_sender.send(event).ok();
            })
            .with_ipc_handler(move |request| {
                message_sender.send(WebEvent::Message(request.body().clone())).ok();
            });
        let email = settings::string("Global.KonamiID.Email", "");
        let builder = match serde_json::to_string(email.trim()) {
            Ok(literal) if !email.trim().is_empty() => {
                builder.with_initialization_script(KONAMI_ID.replace("DJDX_KONAMI_ID_EMAIL", &literal))
            }
            _ => builder,
        };
        let view = match WebView::build(builder, window, cx) {
            Ok(view) => cx.new(|_| view),
            Err(error) => {
                self.alert(t("Alert.Import.Error.Title"), tf("Windows.Import.WebViewUnavailable.%@", &[&error.to_string()]), cx);
                return;
            }
        };
        let version = match self.game {
            Game::SoundVoltex => self.sdvx_version,
            _ => self.iidx_version,
        };
        let import = WebImport {
            view,
            events,
            game: self.game,
            play_type: self.play_type,
            version,
            token: String::new(),
            importing: false,
            started: false,
            awaiting_tower: false,
            started_tower: false,
            score_payload: None,
            deadline: None,
            pages: 0,
            dark: pal(cx).dark,
            _context: context,
        };
        let url = import.start_url();
        import.view.update(cx, |view, _| view.load_url(&url));
        self.web = Some(import);
        cx.spawn_in(window, async move |this, cx| {
            loop {
                cx.background_executor().timer(Duration::from_millis(100)).await;
                let alive = this.update_in(cx, |this, window, cx| this.pump_web_import(window, cx)).unwrap_or(false);
                if !alive {
                    break;
                }
            }
        })
        .detach();
        cx.notify();
    }

    fn pump_web_import(&mut self, window: &mut Window, cx: &mut Context<Self>) -> bool {
        let mut outcome = None;
        {
            let Some(web) = self.web.as_mut() else { return false };
            let events: Vec<WebEvent> = web.events.try_iter().collect();
            for event in events {
                match event {
                    WebEvent::Started => {
                        if web.dark {
                            web.evaluate(LOGIN_DARK, cx);
                        }
                    }
                    WebEvent::Finished(url) => {
                        web.evaluate(CLEANUP, cx);
                        if web.is_error(&url) {
                            let code = url.split(['?', '&']).find_map(|part| part.strip_prefix("err=")).unwrap_or("server").to_string();
                            outcome = Some(Outcome::Failure(failure_key(web.game, &code)));
                        } else if web.awaiting_tower && url.contains("style=tower") {
                            if !web.started_tower {
                                web.started_tower = true;
                                web.extract(cx);
                            }
                        } else if web.is_target(&url) && !web.awaiting_tower {
                            if !web.started {
                                web.started = true;
                                web.importing = true;
                                web.view.update(cx, |view, _| view.hide());
                                web.extract(cx);
                                cx.notify();
                            }
                        }
                    }
                    WebEvent::Message(body) => {
                        let Ok(message) = serde_json::from_str::<serde_json::Value>(&body) else { continue };
                        match message["type"].as_str() {
                            Some("progress") => {
                                web.pages = message["pages"].as_i64().unwrap_or(0);
                                web.deadline = Some(Instant::now() + web.watchdog());
                                cx.notify();
                            }
                            Some("result") if message["token"].as_str() == Some(web.token.as_str()) && !web.token.is_empty() => {
                                let result = message["result"].as_str().unwrap_or("ERR:server").to_string();
                                web.token.clear();
                                web.deadline = None;
                                let error = result.strip_prefix("ERR:").map(str::to_string);
                                if web.started_tower {
                                    outcome = Some(Outcome::Success(
                                        web.score_payload.take().unwrap_or_default(),
                                        if error.is_some() { None } else { Some(result) },
                                    ));
                                } else if let Some(code) = error {
                                    outcome = Some(Outcome::Failure(failure_key(web.game, &code)));
                                } else if web.game == Game::IidxArcade {
                                    web.score_payload = Some(result);
                                    web.awaiting_tower = true;
                                    web.deadline = Some(Instant::now() + web.watchdog());
                                    let url = iidx::download_page_url(web.version, "tower");
                                    web.view.update(cx, |view, _| view.load_url(&url));
                                } else {
                                    outcome = Some(Outcome::Success(result, None));
                                }
                            }
                            _ => {}
                        }
                    }
                }
                if outcome.is_some() {
                    break;
                }
            }
            if outcome.is_none() && web.deadline.is_some_and(|deadline| Instant::now() > deadline) {
                outcome = Some(if web.awaiting_tower {
                    Outcome::Success(web.score_payload.take().unwrap_or_default(), None)
                } else {
                    Outcome::Failure("Alert.Import.Error.Subtitle.ServerError")
                });
            }
        }
        let Some(outcome) = outcome else { return true };
        let Some(web) = self.web.take() else { return false };
        let cookie = web
            .view
            .read(cx)
            .raw()
            .cookies_for_url(EAGATE)
            .map(|cookies| cookies.iter().map(|cookie| format!("{}={}", cookie.name(), cookie.value())).collect::<Vec<_>>().join("; "))
            .unwrap_or_default();
        web.view.update(cx, |view, _| view.hide());
        match outcome {
            Outcome::Failure(key) => self.alert(t("Alert.Import.Error.Title"), t(key), cx),
            Outcome::Success(payload, tower) => {
                let now = db::now();
                let count = match web.game {
                    Game::IidxArcade | Game::IidxInfinitas => import::import_iidx_csv(web.game, &payload, now, web.play_type, web.version),
                    Game::SoundVoltex => import::import_sdvx_csv(&payload, now, web.version),
                    Game::PolarisChord => import::import_polaris_json(&payload, now),
                    Game::Ddr => import::import_ddr_json(&payload, now),
                    Game::Popn => import::import_popn_json(&payload, now),
                };
                if let Some(tower) = tower {
                    import::import_tower_csv(&tower);
                }
                self.data.group = 0;
                self.reload(cx);
                if count == 0 {
                    self.alert(t("Alert.Import.Error.Title"), t("Alert.Import.Error.Subtitle.NoPlayData"), cx);
                } else {
                    self.page = Page::Scores;
                    let group_id = self.data.groups.first().map(|group| group.id.clone());
                    self.refresh_profile(web.game, web.version, cookie, group_id, cx);
                    self.open_summary(0, cx);
                }
            }
        }
        window.refresh();
        cx.notify();
        false
    }

    pub fn cancel_web_import(&mut self, cx: &mut Context<Self>) {
        if let Some(web) = self.web.take() {
            web.view.update(cx, |view, _| view.hide());
        }
        cx.notify();
    }

    pub fn render_web_import(&mut self, cx: &mut Context<Self>, p: &Pal) -> Option<AnyElement> {
        let web = self.web.as_ref()?;
        let status = if web.importing {
            if web.pages > 0 { format!("{} ({})", t("Alert.Importing.Title"), web.pages) } else { t("Alert.Importing.Title") }
        } else {
            t("Windows.Import.Web.LoginHint")
        };
        let header = div()
            .flex()
            .flex_shrink_0()
            .items_center()
            .gap(px(12.0))
            .h(px(56.0))
            .px(px(24.0))
            .child(text(t("ViewTitle.Importer.Web"), 20.0, p.text).font_weight(FontWeight::SEMIBOLD))
            .child(text(status.clone(), 13.0, p.text_secondary))
            .child(div().flex_1())
            .child(button("web-cancel", p).child(t("Shared.Cancel")).on_click(cx.listener(|this, _, _, cx| this.cancel_web_import(cx))));
        let body = if web.importing {
            empty_state(glyph::DOWNLOAD, status, t("Windows.Import.Web.Importing"), p)
        } else {
            div().flex_1().min_h_0().child(web.view.clone())
        };
        Some(div().flex().flex_col().size_full().child(header).child(body).into_any_element())
    }
}
