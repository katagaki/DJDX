use super::app::*;
use super::charts::*;
use super::glyphs::*;
use super::theme::*;
use super::widgets::*;
use crate::data::profile;
use crate::data::types::*;
use crate::l10n::t;
use crate::settings;
use gpui_kit::*;

const AVATAR: f32 = 96.0;

fn stored(key: &str) -> Option<String> {
    Some(settings::string(key, "")).filter(|value| !value.is_empty())
}

fn picture(name: &str, height: f32) -> Option<Img> {
    profile::image(name).map(|path| img(path).h(px(height)).flex_shrink_0().object_fit(ObjectFit::Contain))
}

fn name_block(name: Option<String>, caption: Option<String>, p: &Pal) -> Div {
    let mut block = div().flex().flex_col().items_center().gap(px(3.0)).max_w_full().overflow_hidden();
    if let Some(name) = name {
        block = block.child(glyph_text(name, PLAYLINE, 17.0, p.text));
    }
    if let Some(caption) = caption {
        block = block.child(text(caption, 12.0, p.text_secondary).whitespace_nowrap());
    }
    block
}

fn stat_block(label: String, value: String, icon_name: &str, p: &Pal) -> Div {
    div().flex().flex_col().items_center().gap(px(4.0)).min_w(px(72.0)).child(card_label(label, p)).child(
        div()
            .flex()
            .items_center()
            .gap(px(5.0))
            .h(px(24.0))
            .children(picture(icon_name, 22.0))
            .child(glyph_text(value, SCORELINE, 16.0, p.text)),
    )
}

impl AppView {
    pub fn profile_card(&self, cx: &mut Context<Self>, p: &Pal) -> Option<Div> {
        let mut column = div().flex().flex_col().items_center().gap(px(10.0)).p(px(12.0));
        match self.game {
            Game::IidxArcade => {
                let name = stored("Profile.IIDX.DJName");
                let rank = stored(if self.play_type == PlayType::Double { "Profile.IIDX.DPRank" } else { "Profile.IIDX.SPRank" })
                    .filter(|rank| rank != "--");
                let radar = profile::radar(self.play_type.code());
                let avatar = picture("Qpro", AVATAR);
                if name.is_none() && radar.is_none() && avatar.is_none() {
                    return None;
                }
                column = column.children(avatar).child(name_block(name, rank, p));
                if let Some(values) = radar {
                    let hover = p.subtle_hover;
                    column = column.child(
                        div()
                            .id("profile-radar")
                            .flex_shrink_0()
                            .rounded(px(6.0))
                            .hover(move |style| style.bg(hover))
                            .child(radar_chart_styled(values, 38.0, 8.0, 1.5, player_radar_color(&values), p))
                            .on_click(cx.listener(move |this, event: &ClickEvent, _, cx| this.open_radar_flyout(event.position(), values, cx))),
                    );
                }
            }
            Game::IidxInfinitas => return None,
            Game::SoundVoltex => {
                let name = stored("SDVXProfile.PlayerName");
                let force = stored("SDVXProfile.Volforce");
                let card = picture("APCard", AVATAR);
                if name.is_none() && force.is_none() && card.is_none() {
                    return None;
                }
                let lines: Vec<String> = name.unwrap_or_default().lines().map(str::to_string).collect();
                let caption = (lines.len() > 1).then(|| lines[..lines.len() - 1].join(" "));
                column = column.children(card).child(name_block(lines.last().cloned(), caption, p));
                if let Some(force) = force {
                    column = column.child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(8.0))
                            .children(picture("VolforceIcon", 36.0))
                            .child(glyph_text(force, SCORELINE, 16.0, p.text)),
                    );
                }
            }
            Game::PolarisChord => {
                let name = stored("PolarisChordProfile.PlayerName");
                let (class, skill) = (stored("PolarisChordProfile.PAClass"), stored("PolarisChordProfile.PASkill"));
                if name.is_none() && class.is_none() && skill.is_none() {
                    return None;
                }
                column = column.child(name_block(name, stored("PolarisChordProfile.Title"), p));
                let mut stats = div().flex().justify_center().gap(px(8.0));
                if let Some(class) = class {
                    stats = stats.child(stat_block(t("Shared.PolarisChord.PAClass"), class, "PolarisChordPAClassIcon", p));
                }
                if let Some(skill) = skill {
                    stats = stats.child(stat_block(t("Shared.PolarisChord.PASkill"), skill, "PolarisChordPASkillIcon", p));
                }
                column = column.child(stats);
            }
            Game::Popn => {
                let name = stored("PopnProfile.PlayerName");
                let class = stored("PopnProfile.PopnClass");
                if name.is_none() && class.is_none() {
                    return None;
                }
                column = column.child(name_block(name, None, p));
                if let Some(class) = class {
                    column = column.child(stat_block(t("Shared.Popn.PopnClass"), class, "PopnClassIcon", p));
                }
            }
            Game::Ddr => {
                let name = stored("DDRProfile.DancerName");
                let style = self.ddr_style();
                let skill = stored(&format!("DDRProfile.FlareSkill.{style}"));
                if name.is_none() && skill.is_none() {
                    return None;
                }
                column = column.child(name_block(name, None, p)).child(
                    div()
                        .flex()
                        .items_center()
                        .gap(px(5.0))
                        .children(picture(&format!("DDRFlareIcon{style}"), 22.0))
                        .child(glyph_text(skill.unwrap_or_else(|| "0".into()), SCORELINE, 16.0, p.text)),
                );
                column = column.children(picture(&format!("DDRDanRank{style}"), 18.0));
            }
        }
        Some(column)
    }

    pub fn refresh_profile(&mut self, game: Game, version: i32, cookie: String, group_id: Option<String>, cx: &mut Context<Self>) {
        if cookie.is_empty() {
            return;
        }
        cx.spawn(async move |this, cx| {
            cx.background_spawn(async move { profile::refresh(game, version, &cookie, group_id.as_deref()).ok() }).await;
            this.update(cx, |this, cx| {
                if let Some(summary) = this.summary.as_mut() {
                    summary.reload_radars();
                }
                cx.notify();
            })
            .ok();
        })
        .detach();
    }
}
