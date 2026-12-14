use super::app::*;
use super::theme::*;
use super::widgets::*;
use crate::l10n::{t, tf};
use crate::settings;
use gpui_kit::*;
use gpui_webview::WebView;
use wry::{WebContext, WebViewBuilder};

const FALLBACK: &str = "https://textage.cc/";
const CHART_VIEWER_SCRIPT: &str = r#"
if (location.hostname === "textage-chart-viewer.vercel.app") {
    try { localStorage.setItem("hideWelcomeDialog", "true"); } catch (error) {}
    const style = document.createElement("style");
    style.textContent = "header { display: none !important; }";
    document.documentElement.appendChild(style);
}
"#;

pub struct TextageView {
    view: Entity<WebView>,
    legacy: Option<String>,
    chart_viewer: Option<String>,
    uses_chart_viewer: bool,
    _context: Box<WebContext>,
}

impl TextageView {
    fn url(&self) -> String {
        let (first, second) = if self.uses_chart_viewer { (&self.chart_viewer, &self.legacy) } else { (&self.legacy, &self.chart_viewer) };
        first.clone().or_else(|| second.clone()).unwrap_or_else(|| FALLBACK.to_string())
    }
}

impl AppView {
    pub fn open_textage(&mut self, legacy: Option<String>, chart_viewer: Option<String>, window: &mut Window, cx: &mut Context<Self>) {
        self.cancel_web_import(cx);
        self.close_textage(cx);
        let directory = settings::data_dir().join("WebView");
        std::fs::create_dir_all(&directory).ok();
        let mut context = Box::new(WebContext::new(Some(directory)));
        let builder = crate::platform::plain_webview(WebViewBuilder::new_with_web_context(&mut context)).with_initialization_script(CHART_VIEWER_SCRIPT);
        let view = match WebView::build(builder, window, cx) {
            Ok(view) => cx.new(|_| view),
            Err(error) => {
                self.alert(t("ViewTitle.TextageViewer"), tf("Windows.Import.WebViewUnavailable.%@", &[&error.to_string()]), cx);
                return;
            }
        };
        let textage = TextageView { view, uses_chart_viewer: chart_viewer.is_some(), legacy, chart_viewer, _context: context };
        let url = textage.url();
        textage.view.update(cx, |view, _| view.load_url(&url));
        self.textage = Some(textage);
        cx.notify();
    }

    pub fn close_textage(&mut self, cx: &mut Context<Self>) {
        if let Some(textage) = self.textage.take() {
            textage.view.update(cx, |view, _| view.hide());
        }
        cx.notify();
    }

    fn reload_textage(&mut self, cx: &mut Context<Self>) {
        if let Some(textage) = &self.textage {
            let url = textage.url();
            textage.view.update(cx, |view, _| view.load_url(&url));
        }
    }

    pub fn render_textage(&mut self, cx: &mut Context<Self>, p: &Pal) -> Option<AnyElement> {
        let textage = self.textage.as_ref()?;
        let url = textage.url();
        let mut header = div()
            .flex()
            .flex_shrink_0()
            .items_center()
            .gap(px(12.0))
            .h(px(56.0))
            .px(px(16.0))
            .child(subtle_button("textage-back", p).w(px(36.0)).px(px(0.0)).child(icon(glyph::BACK, 14.0)).on_click(cx.listener(|this, _, _, cx| this.close_textage(cx))))
            .child(text(t("ViewTitle.TextageViewer"), 20.0, p.text).font_weight(FontWeight::SEMIBOLD));
        if textage.legacy.is_some() && textage.chart_viewer.is_some() {
            let options = [
                (t("TextageViewer.Source.ChartViewer").into(), textage.uses_chart_viewer),
                (t("TextageViewer.Source.Legacy").into(), !textage.uses_chart_viewer),
            ];
            let mut frame = segmented_frame(p);
            for (index, segment) in segmented("textage-source", &options, p).into_iter().enumerate() {
                frame = frame.child(segment.on_click(cx.listener(move |this, _, _, cx| {
                    if let Some(textage) = this.textage.as_mut() {
                        textage.uses_chart_viewer = index == 0;
                    }
                    this.reload_textage(cx);
                    cx.notify();
                })));
            }
            header = header.child(frame);
        }
        header = header
            .child(div().flex_1())
            .child(button("textage-refresh", p).child(icon(glyph::REFRESH, 13.0)).child(t("Shared.Refresh")).on_click(cx.listener(|this, _, _, cx| this.reload_textage(cx))))
            .child(button("textage-browser", p).child(icon(glyph::GLOBE, 13.0)).child(t("Windows.OpenInBrowser")).on_click(move |_, _, cx| cx.open_url(&url)));
        let body = div().flex_1().min_h_0().child(textage.view.clone());
        Some(div().flex().flex_col().size_full().child(header).child(body).into_any_element())
    }
}
