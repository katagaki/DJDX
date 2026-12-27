use super::theme::*;
use super::widgets::*;
use crate::data::catalog;
use crate::data::db::{self, DdrRecord, IidxRecord, ImportGroup, PolarisRecord, SdvxRecord};
use crate::data::import::{ChartLookup, DdrMetaIndex};
use crate::data::types::*;
use crate::l10n::t;
use crate::settings;
use gpui_kit::component::input::{InputEvent, InputState};
use gpui_kit::component::{Theme, ThemeMode};
use gpui_kit::*;
use std::rc::Rc;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Page {
    Scores,
    Analytics,
    Tower,
    TierList,
    Import,
    Settings,
}

pub type Action = Rc<dyn Fn(&mut AppView, &mut Window, &mut Context<AppView>)>;

pub fn action(f: impl Fn(&mut AppView, &mut Window, &mut Context<AppView>) + 'static) -> Action {
    Rc::new(f)
}

pub struct FlyoutItem {
    pub icon: Option<SharedString>,
    pub label: SharedString,
    pub checked: bool,
    pub action: Action,
}

pub struct Flyout {
    pub position: Point<Pixels>,
    pub items: Vec<FlyoutItem>,
    pub radar: Option<[f64; 6]>,
}

pub struct Dialog {
    pub title: SharedString,
    pub message: SharedString,
    pub confirm: Option<(SharedString, Action)>,
    pub destructive: bool,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Sheet {
    Summary,
    Goal,
    Share,
    TierImage,
    RadarMaker,
}

#[derive(Clone, Copy, PartialEq)]
pub enum Row {
    Iidx { record: usize, level: IidxLevel, rate: Option<f32> },
    Index(usize),
}

#[derive(Default)]
pub struct Loaded {
    pub groups: Vec<ImportGroup>,
    pub group: usize,
    pub iidx: Vec<IidxRecord>,
    pub sdvx: Vec<SdvxRecord>,
    pub polaris: Vec<PolarisRecord>,
    pub ddr: Vec<DdrRecord>,
    pub lookup: Option<ChartLookup>,
    pub ddr_meta: Option<DdrMetaIndex>,
    pub played: usize,
}

pub struct AppView {
    pub page: Page,
    pub game: Game,
    pub play_type: PlayType,
    pub iidx_version: i32,
    pub sdvx_version: i32,
    pub search: Entity<InputState>,
    pub flyout: Option<Flyout>,
    pub dialog: Option<Dialog>,
    pub data: Loaded,
    pub rows: Vec<Row>,
    pub selected: Option<usize>,
    pub filters_open: bool,
    pub list_scroll: UniformListScrollHandle,
    pub web: Option<super::web_import::WebImport>,
    pub external: super::settings_page::ExternalState,
    pub note: Entity<InputState>,
    pub note_key: String,
    pub viewer: Option<super::viewer::ViewerData>,
    pub analytics: Option<super::analytics::AnalyticsData>,
    pub focus: FocusHandle,
    pub konami_email: Entity<InputState>,
    pub goals: Option<Vec<super::goals::GoalProgress>>,
    pub goal_draft: Option<super::goals::GoalDraft>,
    pub goal_target: Entity<InputState>,
    pub goal_deadline: Entity<InputState>,
    pub share: super::share::ShareState,
    pub share_color: Entity<InputState>,
    pub tier: super::tiers::TierState,
    pub radar: super::radar::RadarState,
    pub textage: Option<super::textage::TextageView>,
    pub onboarding: Option<usize>,
    pub sheet: Option<Sheet>,
    pub summary: Option<super::summary::Summary>,
}

impl AppView {
    pub fn new(window: &mut Window, cx: &mut Context<Self>) -> Self {
        let search = cx.new(|cx| InputState::new(window, cx).placeholder(t("Scores.Search.Prompt")));
        cx.subscribe_in(&search, window, |this, _, event: &InputEvent, _, cx| {
            if matches!(event, InputEvent::Change) {
                this.recompute(cx);
            }
        })
        .detach();
        let note = cx.new(|cx| InputState::new(window, cx).placeholder(t("Scores.Notes.Placeholder")));
        cx.subscribe_in(&note, window, |this, note, event: &InputEvent, _, cx| {
            if matches!(event, InputEvent::Change) && !this.note_key.is_empty() {
                db::set_chart_note(&this.note_key, &note.read(cx).value());
            }
        })
        .detach();
        let konami_email = cx.new(|cx| {
            let mut state = InputState::new(window, cx).placeholder(t("Alert.KonamiIDEmail.Placeholder"));
            state.set_value(settings::string("Global.KonamiID.Email", ""), window, cx);
            state
        });
        cx.subscribe_in(&konami_email, window, |_, email, event: &InputEvent, _, cx| {
            if matches!(event, InputEvent::Change) {
                settings::set_string("Global.KonamiID.Email", email.read(cx).value().trim());
            }
        })
        .detach();
        cx.observe_window_appearance(window, |this, window, cx| {
            this.apply_theme(window, cx);
            cx.notify();
        })
        .detach();
        let tier = Self::new_tier_state(window, cx);
        let mut view = Self {
            page: Page::Scores,
            game: Game::from_id(settings::int("Global.SelectedGame", 0)),
            play_type: PlayType::from_value(&settings::string("ScoresView.PlayTypeFilter", "single")),
            iidx_version: settings::int("Global.IIDX.Version", iidx::CURRENT as i64) as i32,
            sdvx_version: settings::int("Global.SDVX.Version", 7) as i32,
            search,
            flyout: None,
            dialog: None,
            data: Loaded::default(),
            rows: Vec::new(),
            selected: None,
            filters_open: false,
            list_scroll: UniformListScrollHandle::new(),
            web: None,
            external: Default::default(),
            note,
            note_key: String::new(),
            viewer: None,
            analytics: None,
            focus: cx.focus_handle(),
            konami_email,
            goals: None,
            goal_draft: None,
            goal_target: cx.new(|cx| InputState::new(window, cx)),
            goal_deadline: cx.new(|cx| InputState::new(window, cx).placeholder("YYYY-MM-DD")),
            share: Default::default(),
            share_color: cx.new(|cx| InputState::new(window, cx).placeholder("#7A4DFF")),
            tier,
            textage: None,
            radar: Default::default(),
            onboarding: super::onboarding::should_show().then_some(0),
            sheet: None,
            summary: None,
        };
        view.apply_theme(window, cx);
        view.reload(cx);
        if view.data.groups.is_empty() {
            view.page = Page::Import;
        }
        view
    }

    pub fn accent(&self, dark: bool) -> u32 {
        match self.game {
            Game::IidxArcade | Game::IidxInfinitas => {
                let version = iidx::version(self.iidx_version);
                if dark { version.dark } else { version.light }
            }
            Game::SoundVoltex => {
                let version = sdvx::version(self.sdvx_version);
                if dark { version.dark } else { version.light }
            }
            Game::PolarisChord => {
                if dark { polaris::ACCENT_DARK } else { polaris::ACCENT_LIGHT }
            }
            Game::Ddr => ddr::ACCENT,
        }
    }

    pub fn apply_theme(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        let dark = matches!(window.appearance(), WindowAppearance::Dark | WindowAppearance::VibrantDark);
        let accent = self.accent(dark);
        self.analytics = None;
        cx.set_global(AppTheme { dark, accent });
        Theme::change(if dark { ThemeMode::Dark } else { ThemeMode::Light }, Some(window), cx);
        let p = pal(cx);
        Theme::update(cx, |theme| {
            theme.font_family = UI_FONT.into();
            theme.font_size = px(14.0);
            theme.radius = px(4.0);
            theme.colors.primary = p.accent;
            theme.colors.ring = p.accent;
            theme.colors.caret = p.text;
            theme.colors.input = p.control_stroke_bottom;
            theme.colors.background = if p.dark { hex(0x2B2B2B) } else { hex(0xFBFBFB) };
            theme.colors.foreground = p.text;
            theme.colors.muted_foreground = p.text_tertiary;
            theme.colors.border = p.control_stroke;
            theme.colors.switch = p.control_stroke_bottom;
        });
        window.refresh();
    }

    pub fn group_version(&self) -> Option<i32> {
        (self.game == Game::IidxArcade).then_some(self.iidx_version)
    }

    pub fn ddr_style(&self) -> &'static str {
        if self.play_type == PlayType::Double { "DOUBLE" } else { "SINGLE" }
    }

    pub fn load_groups(&mut self) {
        self.data.groups = match self.game {
            Game::IidxArcade | Game::IidxInfinitas => {
                let groups = db::iidx_groups_containing(self.game, self.group_version(), self.play_type);
                if groups.is_empty() { db::iidx_groups(self.game, self.group_version()) } else { groups }
            }
            Game::SoundVoltex => {
                db::groups("sdvx_import_group").into_iter().filter(|group| group.version == Some(self.sdvx_version)).collect()
            }
            Game::PolarisChord => db::groups("polaris_import_group"),
            Game::Ddr => db::groups("ddr_import_group"),
        };
        if self.data.group >= self.data.groups.len() {
            self.data.group = 0;
        }
    }

    pub fn reload(&mut self, cx: &mut Context<Self>) {
        self.analytics = None;
        self.goals = None;
        let keep = self.data.group;
        self.data = Loaded { group: keep, ..Default::default() };
        self.load_groups();
        if let Some(group) = self.data.groups.get(self.data.group).cloned() {
            match self.game {
                Game::IidxArcade | Game::IidxInfinitas => {
                    let mut records = db::iidx_records(&group.id, self.play_type);
                    self.data.played = records.len();
                    records.extend(catalog::iidx_unplayed(&records, self.play_type));
                    self.data.iidx = records;
                    self.data.lookup = Some(ChartLookup::load());
                }
                Game::SoundVoltex => {
                    let mut records = db::sdvx_records(&group.id);
                    self.data.played = records.len();
                    records.extend(catalog::sdvx_unplayed(&records));
                    self.data.sdvx = records;
                }
                Game::PolarisChord => {
                    self.data.polaris = db::polaris_records(&group.id);
                    self.data.played = self.data.polaris.len();
                }
                Game::Ddr => {
                    let mut records = db::ddr_records(&group.id, self.ddr_style());
                    let meta = DdrMetaIndex::load();
                    meta.apply(&mut records);
                    self.data.played = records.len();
                    let metas: Vec<_> = meta.metas().collect();
                    records.extend(catalog::ddr_unplayed(&records, &metas, self.ddr_style()));
                    self.data.ddr = records;
                    self.data.ddr_meta = Some(meta);
                }
            }
        }
        self.recompute(cx);
    }

    pub fn recompute(&mut self, cx: &mut Context<Self>) {
        let term = self.search.read(cx).value().to_string();
        self.rows = super::scores::compute_rows(self, &term);
        self.selected = None;
        self.viewer = None;
        self.note_key.clear();
        self.list_scroll.scroll_to_item(0, ScrollStrategy::Top);
        cx.notify();
    }

    pub fn set_game(&mut self, game: Game, window: &mut Window, cx: &mut Context<Self>) {
        if self.game == game {
            return;
        }
        self.cancel_web_import(cx);
        self.close_textage(cx);
        self.game = game;
        settings::set_int("Global.SelectedGame", game.id());
        self.data.group = 0;
        if self.page == Page::Tower && !game.supports_tower() {
            self.page = Page::Scores;
        }
        self.apply_theme(window, cx);
        self.reload(cx);
    }

    pub fn set_page(&mut self, page: Page, cx: &mut Context<Self>) {
        self.cancel_web_import(cx);
        self.close_textage(cx);
        self.page = page;
        self.flyout = None;
        cx.notify();
    }

    pub fn set_play_type(&mut self, play_type: PlayType, cx: &mut Context<Self>) {
        self.play_type = play_type;
        settings::set_string("ScoresView.PlayTypeFilter", play_type.value());
        if self.data.group > 0 {
            let selected_date = self.data.groups.get(self.data.group).map(|group| group.import_date);
            self.load_groups();
            self.data.group = selected_date
                .and_then(|date| self.data.groups.iter().position(|group| group.import_date <= date))
                .unwrap_or(0);
        }
        self.reload(cx);
    }

    pub fn open_flyout(&mut self, position: Point<Pixels>, items: Vec<FlyoutItem>, cx: &mut Context<Self>) {
        self.flyout = Some(Flyout { position: point(position.x - px(12.0), position.y + px(14.0)), items, radar: None });
        cx.notify();
    }

    pub fn open_radar_flyout(&mut self, position: Point<Pixels>, values: [f64; 6], cx: &mut Context<Self>) {
        self.flyout = Some(Flyout { position: point(position.x - px(12.0), position.y + px(14.0)), items: Vec::new(), radar: Some(values) });
        cx.notify();
    }

    pub fn alert(&mut self, title: impl Into<SharedString>, message: impl Into<SharedString>, cx: &mut Context<Self>) {
        self.dialog = Some(Dialog { title: title.into(), message: message.into(), confirm: None, destructive: false });
        cx.notify();
    }

    pub fn confirm(
        &mut self,
        title: impl Into<SharedString>,
        message: impl Into<SharedString>,
        label: impl Into<SharedString>,
        destructive: bool,
        on_confirm: Action,
        cx: &mut Context<Self>,
    ) {
        self.dialog =
            Some(Dialog { title: title.into(), message: message.into(), confirm: Some((label.into(), on_confirm)), destructive });
        cx.notify();
    }

    pub fn version_label(&self) -> Option<SharedString> {
        match self.game {
            Game::IidxArcade => Some(iidx::version(self.iidx_version).name.into()),
            Game::SoundVoltex => Some(sdvx::version(self.sdvx_version).name.into()),
            _ => None,
        }
    }

    pub fn version_menu(&self) -> Vec<FlyoutItem> {
        match self.game {
            Game::IidxArcade => iidx::SUPPORTED
                .iter()
                .map(|number| {
                    let number = *number;
                    FlyoutItem {
                        icon: None,
label: iidx::version(number).name.into(),
                        checked: number == self.iidx_version,
                        action: action(move |this, window, cx| {
                            this.iidx_version = number;
                            settings::set_int("Global.IIDX.Version", number as i64);
                            this.data.group = 0;
                            this.apply_theme(window, cx);
                            this.reload(cx);
                        }),
                    }
                })
                .collect(),
            Game::SoundVoltex => sdvx::VERSIONS
                .iter()
                .rev()
                .map(|version| {
                    let number = version.number;
                    FlyoutItem {
                        icon: None,
label: version.name.into(),
                        checked: number == self.sdvx_version,
                        action: action(move |this, window, cx| {
                            this.sdvx_version = number;
                            settings::set_int("Global.SDVX.Version", number as i64);
                            this.data.group = 0;
                            this.apply_theme(window, cx);
                            this.reload(cx);
                        }),
                    }
                })
                .collect(),
            _ => Vec::new(),
        }
    }

    // MARK: Shell

    fn title_bar(&self, window: &mut Window, cx: &mut Context<Self>, p: &Pal) -> Div {
        let caption = |id: &'static str, glyph: &'static str, area: WindowControlArea, close: bool| {
            let hover = if close { hex(0xC42B1C) } else { p.subtle_hover };
            let hover_text = if close { solid_white() } else { p.text };
            div()
                .id(id)
                .flex()
                .items_center()
                .justify_center()
                .w(px(46.0))
                .h_full()
                .font_family(ICON_FONT)
                .text_size(px(10.0))
                .text_color(p.text)
                .hover(move |style| style.bg(hover).text_color(hover_text))
                .window_control_area(area)
                .child(glyph)
        };
        let dark = p.dark;
        let game_icon = format!("icons/{}-{}.png", self.game.icon(), if p.dark { "dark" } else { "light" });
        let maximize = if window.is_maximized() { glyph::RESTORE } else { glyph::MAXIMIZE };
        div()
            .flex()
            .flex_shrink_0()
            .items_center()
            .h(px(40.0))
            .child(
                div()
                    .id("titlebar-icon")
                    .flex()
                    .items_center()
                    .h_full()
                    .pl(px(16.0))
                    .pr(px(8.0))
                    .window_control_area(WindowControlArea::Drag)
                    .child(img("app/DJDX-64.png").size(px(18.0))),
            )
            .child(
                subtle_button("game-dropdown", p)
                    .h(px(30.0))
                    .px(px(8.0))
                    .gap(px(8.0))
                    .text_size(px(13.0))
                    .child(img(SharedString::from(game_icon)).size(px(16.0)).flex_shrink_0())
                    .child(self.game.display_name())
                    .child(icon(glyph::CHEVRON_DOWN, 9.0).text_color(p.text_secondary))
                    .on_click(cx.listener(move |this, event: &ClickEvent, _, cx| {
                        let items = Game::ALL
                            .into_iter()
                            .map(|game| FlyoutItem {
                                icon: Some(format!("icons/{}-{}.png", game.icon(), if dark { "dark" } else { "light" }).into()),
label: game.display_name().into(),
                                checked: this.game == game,
                                action: action(move |this, window, cx| this.set_game(game, window, cx)),
                            })
                            .collect();
                        this.open_flyout(event.position(), items, cx);
                    })),
            )
            .children(self.version_control(cx, p).map(|control| control.ml(px(4.0))))
            .children(self.play_type_control(cx, p).map(|control| control.ml(px(4.0))))
            .child(div().id("titlebar-drag").flex_1().h_full().window_control_area(WindowControlArea::Drag))
            .child(caption("caption-min", glyph::MINIMIZE, WindowControlArea::Min, false))
            .child(caption("caption-max", maximize, WindowControlArea::Max, false))
            .child(caption("caption-close", glyph::CLOSE, WindowControlArea::Close, true))
    }

    fn nav_item(
        &self,
        id: impl Into<ElementId>,
        leading: AnyElement,
        label: SharedString,
        selected: bool,
        p: &Pal,
    ) -> Stateful<Div> {
        let (hover, pressed) = (p.subtle_hover, p.subtle_pressed);
        let item = div()
            .id(id)
            .relative()
            .flex()
            .flex_shrink_0()
            .items_center()
            .gap(px(14.0))
            .h(px(36.0))
            .mx(px(4.0))
            .px(px(12.0))
            .rounded(px(4.0))
            .text_size(px(14.0))
            .text_color(p.text)
            .hover(move |style| style.bg(hover))
            .active(move |style| style.bg(pressed))
            .child(leading)
            .child(div().flex_1().overflow_hidden().whitespace_nowrap().child(label));
        if selected {
            item.bg(p.subtle_hover)
                .child(div().absolute().left_0().top(px(10.0)).w(px(3.0)).h(px(16.0)).rounded(px(1.5)).bg(p.accent))
        } else {
            item
        }
    }

    fn nav_pane(&self, cx: &mut Context<Self>, p: &Pal) -> Div {
        let mut pane = div().flex().flex_col().flex_shrink_0().w(px(232.0)).h_full().pb(px(4.0)).gap(px(2.0));
        pane = pane.child(div().px(px(8.0)).pt(px(4.0)).pb(px(6.0)).children(self.profile_card(cx, p)));
        let mut pages = vec![
            (Page::Scores, glyph::LIBRARY, t("ViewTitle.Scores")),
            (Page::Analytics, glyph::CHART, t("ViewTitle.Analytics")),
        ];
        if self.game.supports_tower() {
            pages.push((Page::Tower, glyph::TOWER, t("Shared.IIDX.Tower")));
        }
        pages.push((Page::TierList, glyph::GRID, t("TierList.Title")));
        pages.push((Page::Import, glyph::DOWNLOAD, t("Shared.Import")));
        for (page, glyph, label) in pages {
            pane = pane.child(
                self.nav_item(
                    ("page", page as usize),
                    icon(glyph, 16.0).w(px(18.0)).into_any_element(),
                    label.into(),
                    self.page == page,
                    p,
                )
                .on_click(cx.listener(move |this, _, _, cx| this.set_page(page, cx))),
            );
        }
        pane.child(div().flex_1()).child(
            self.nav_item(
                "page-settings",
                icon(glyph::SETTINGS, 16.0).w(px(18.0)).into_any_element(),
                t("Windows.Settings").into(),
                self.page == Page::Settings,
                p,
            )
            .on_click(cx.listener(|this, _, _, cx| this.set_page(Page::Settings, cx))),
        )
    }

    fn flyout_layer(&self, cx: &mut Context<Self>, p: &Pal) -> Option<AnyElement> {
        let flyout = self.flyout.as_ref()?;
        let hover = p.subtle_hover;
        let menu = div()
            .id("flyout-menu")
            .occlude()
            .flex()
            .flex_col()
            .min_w(px(180.0))
            .max_h(px(520.0))
            .overflow_y_scroll()
            .p(px(4.0))
            .gap(px(2.0))
            .rounded(px(8.0))
            .bg(p.flyout)
            .border_1()
            .border_color(p.control_stroke_bottom)
            .shadow_lg()
            .children(flyout.radar.map(|values| {
                div()
                    .flex()
                    .flex_col()
                    .gap(px(8.0))
                    .w(px(260.0))
                    .p(px(8.0))
                    .child(card_label(t("Shared.IIDX.NotesRadar"), p))
                    .child(super::charts::radar_values(values, p))
            }))
            .children(flyout.items.iter().enumerate().map(|(index, item)| {
                let run = item.action.clone();
                div()
                    .id(("flyout-item", index))
                    .flex()
                    .flex_shrink_0()
                    .items_center()
                    .gap(px(10.0))
                    .h(px(32.0))
                    .px(px(10.0))
                    .rounded(px(4.0))
                    .text_size(px(14.0))
                    .text_color(p.text)
                    .hover(move |style| style.bg(hover))
                    .child(icon(if item.checked { glyph::CHECK } else { "" }, 12.0).w(px(12.0)).text_color(p.accent))
                    .children(item.icon.clone().map(|path| img(path).size(px(16.0)).flex_shrink_0()))
                    .child(div().whitespace_nowrap().child(item.label.clone()))
                    .on_click(cx.listener(move |this, _, window, cx| {
                        this.flyout = None;
                        run(this, window, cx);
                        cx.stop_propagation();
                        cx.notify();
                    }))
            }));
        Some(
            deferred(
                div()
                    .id("flyout-scrim")
                    .occlude()
                    .absolute()
                    .top_0()
                    .left_0()
                    .size_full()
                    .on_click(cx.listener(|this, _, _, cx| {
                        this.flyout = None;
                        cx.notify();
                    }))
                    .child(anchored().position(flyout.position).snap_to_window().child(menu)),
            )
            .with_priority(1)
            .into_any_element(),
        )
    }

    fn dialog_layer(&self, cx: &mut Context<Self>, p: &Pal) -> Option<AnyElement> {
        let dialog = self.dialog.as_ref()?;
        let mut buttons = div().flex().gap(px(8.0)).p(px(24.0)).border_t_1().border_color(p.card_stroke).bg(p.subtle_pressed);
        if let Some((label, run)) = &dialog.confirm {
            let run = run.clone();
            let confirm = if dialog.destructive {
                accent_button("dialog-confirm", p).bg(hex(0xC42B1C)).text_color(solid_white())
            } else {
                accent_button("dialog-confirm", p)
            };
            buttons = buttons.child(confirm.flex_1().child(label.clone()).on_click(cx.listener(move |this, _, window, cx| {
                this.dialog = None;
                run(this, window, cx);
                cx.notify();
            })));
        }
        let dismiss = if dialog.confirm.is_some() { t("Shared.Cancel") } else { t("Shared.OK") };
        buttons = buttons.child(button("dialog-dismiss", p).flex_1().child(dismiss).on_click(cx.listener(|this, _, _, cx| {
            this.dialog = None;
            cx.notify();
        })));
        Some(
            deferred(
                div()
                    .id("dialog-scrim")
                    .occlude()
                    .absolute()
                    .top_0()
                    .left_0()
                    .size_full()
                    .flex()
                    .items_center()
                    .justify_center()
                    .bg(p.scrim)
                    .child(
                        div()
                            .flex()
                            .flex_col()
                            .w(px(420.0))
                            .rounded(px(8.0))
                            .bg(p.flyout)
                            .border_1()
                            .border_color(p.control_stroke_bottom)
                            .shadow_lg()
                            .overflow_hidden()
                            .child(
                                div()
                                    .flex()
                                    .flex_col()
                                    .gap(px(12.0))
                                    .p(px(24.0))
                                    .child(text(dialog.title.clone(), 20.0, p.text).font_weight(FontWeight::SEMIBOLD))
                                    .child(text(dialog.message.clone(), 14.0, p.text)),
                            )
                            .child(buttons),
                    ),
            )
            .with_priority(2)
            .into_any_element(),
        )
    }

    pub fn close_sheet(&mut self, cx: &mut Context<Self>) {
        self.sheet = None;
        cx.notify();
    }

    fn sheet_layer(&mut self, window: &mut Window, cx: &mut Context<Self>, p: &Pal) -> Option<AnyElement> {
        let (title, width, body) = match self.sheet? {
            Sheet::Summary => self.render_summary_sheet(window, cx, p),
            Sheet::Goal => self.render_goal_sheet(window, cx, p),
            Sheet::Share => self.render_share_sheet(window, cx, p),
            Sheet::TierImage => self.render_tier_image_sheet(window, cx, p),
            Sheet::RadarMaker => self.render_radar_sheet(window, cx, p),
        };
        let header = div()
            .flex()
            .flex_shrink_0()
            .items_center()
            .gap(px(12.0))
            .h(px(52.0))
            .pl(px(24.0))
            .pr(px(12.0))
            .child(text(title, 18.0, p.text).font_weight(FontWeight::SEMIBOLD))
            .child(div().flex_1())
            .child(subtle_button("sheet-close", p).w(px(32.0)).px(px(0.0)).child(icon(glyph::CLOSE, 11.0)).on_click(cx.listener(|this, _, _, cx| this.close_sheet(cx))));
        Some(
            deferred(
                div().id("sheet-scrim").occlude().absolute().top_0().left_0().size_full().flex().items_center().justify_center().bg(p.scrim).child(
                    div()
                        .flex()
                        .flex_col()
                        .w(px(width))
                        .max_w(relative(0.94))
                        .max_h(relative(0.9))
                        .rounded(px(8.0))
                        .bg(p.flyout)
                        .border_1()
                        .border_color(p.control_stroke_bottom)
                        .shadow_lg()
                        .overflow_hidden()
                        .child(header)
                        .child(div().id("sheet-body").flex_1().min_h_0().overflow_y_scroll().px(px(24.0)).pb(px(24.0)).child(body)),
                ),
            )
            .with_priority(0)
            .into_any_element(),
        )
    }

    pub fn page_title(&self, title: impl Into<SharedString>, p: &Pal) -> Div {
        text(title, 28.0, p.text).font_weight(FontWeight::SEMIBOLD).line_height(px(36.0))
    }
}

impl Render for AppView {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let p = pal(cx);
        let web = self.render_web_import(cx, &p);
        let textage = self.render_textage(cx, &p);
        let content = if let Some(web) = web { web } else if let Some(textage) = textage { textage } else { match self.page {
            Page::Scores => self.render_scores(window, cx, &p),
            Page::Analytics => self.render_analytics(window, cx, &p),
            Page::Tower => self.render_tower(window, cx, &p),
            Page::TierList => self.render_tiers(window, cx, &p),
            Page::Import => self.render_import(window, cx, &p),
            Page::Settings => self.render_settings(window, cx, &p),
        } };
        let sheet = self.sheet_layer(window, cx, &p);
        let onboarding = self.onboarding_layer(cx, &p);
        let wash = if p.dark {
            linear_gradient(180.0, linear_color_stop(p.accent.opacity(0.0), 0.35), linear_color_stop(p.accent.opacity(0.16), 1.0))
        } else {
            linear_gradient(180.0, linear_color_stop(p.accent.opacity(0.18), 0.0), linear_color_stop(p.accent.opacity(0.0), 0.65))
        };
        div()
            .relative()
            .flex()
            .flex_col()
            .size_full()
            .track_focus(&self.focus)
            .on_key_down(cx.listener(|this, event: &KeyDownEvent, window, cx| {
                let key = event.keystroke.key.as_str();
                if key == "escape" {
                    if this.dialog.take().is_none() && this.flyout.take().is_none() && this.sheet.take().is_none() && this.selected.take().is_some() {
                        this.viewer = None;
                        this.note_key.clear();
                    }
                    cx.notify();
                } else if key == "f" && event.keystroke.modifiers.control && this.page == Page::Scores {
                    this.search.update(cx, |search, cx| search.focus(window, cx));
                }
            }))
            .font_family(UI_FONT)
            .text_size(px(14.0))
            .text_color(p.text)
            .child(self.title_bar(window, cx, &p))
            .child(
                div().flex().flex_1().min_h_0().child(self.nav_pane(cx, &p)).child(
                    div()
                        .relative()
                        .flex()
                        .flex_col()
                        .flex_1()
                        .min_w_0()
                        .h_full()
                        .rounded_tl(px(8.0))
                        .border_t_1()
                        .border_l_1()
                        .border_color(p.layer_stroke)
                        .bg(p.layer)
                        .overflow_hidden()
                        .child(div().absolute().top_0().left_0().size_full().bg(wash))
                        .child(div().relative().flex().flex_col().size_full().child(content)),
                ),
            )
            .children(sheet)
            .children(self.flyout_layer(cx, &p))
            .children(self.dialog_layer(cx, &p))
            .children(onboarding)
    }
}
