#![allow(dead_code)]
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod data;
mod l10n;
mod platform;
mod settings;
mod ui;

use gpui_kit::*;
use std::path::PathBuf;

fn main() {
    settings::init();
    l10n::init(&sys_locale::get_locale().unwrap_or_default());
    let directory = settings::data_dir();
    std::fs::create_dir_all(&directory).ok();
    data::db::open(&directory.join("PlayData.db")).expect("failed to open database");
    let files: Vec<PathBuf> = std::env::args_os().skip(1).map(PathBuf::from).filter(|path| path.is_file()).collect();

    gpui_kit::application().with_assets(ui::theme::AppAssets).run(move |cx| {
        gpui_kit::init(cx);
        cx.text_system().add_fonts(ui::glyphs::font_bytes()).ok();
        let options = WindowOptions {
            window_bounds: Some(WindowBounds::Windowed(Bounds::centered(None, size(px(1280.0), px(820.0)), cx))),
            titlebar: Some(TitlebarOptions { title: Some("DJDX".into()), appears_transparent: true, traffic_light_position: None }),
            window_background: WindowBackgroundAppearance::MicaBackdrop,
            window_min_size: Some(size(px(900.0), px(600.0))),
            app_id: Some("com.tsubuzaki.DJDX".into()),
            ..Default::default()
        };
        gpui_kit::open_window(options, cx, move |window, cx| {
            cx.new(|cx| {
                let mut view = ui::app::AppView::new(window, cx);
                for file in &files {
                    view.import_file(file, window, cx);
                }
                view
            })
        })
        .detach();
        cx.on_window_closed(|cx, _| {
            if cx.windows().is_empty() {
                cx.quit();
            }
        })
        .detach();
        cx.activate(true);
    });
}
