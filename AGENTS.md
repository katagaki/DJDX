# Repository Layout

- `Apple/` — DJDX for iOS, iPadOS and watchOS (Xcode project, SwiftUI).
- `Android/` — DJDXGo, the Android port of the iOS app (Gradle, Kotlin, Jetpack Compose).
- `Studio/` — DJDX PEAK Studio, a macOS tool for labeling IIDX result screens and
  training/exporting the Core ML models used by the iOS app (SwiftPM + Python).
- `Lamp/` — the opt-in community score server (Cloudflare Workers + D1 + R2) at
  `djdx.ktgk.app`.
- `Windows/` — DJDX for Windows, a standalone port of the iOS app (Cargo, Rust, GPUI).

Run build commands from inside the relevant folder.

# Code Style

- Do not add explanatory/verbose comments. No doc-comment blocks describing what a
  type does, no inline comments narrating what the next line does, no rationale prose.
  Write code that reads on its own. `// MARK:` section markers are fine.
- Match the comment density of the surrounding file, which is essentially none.

# Apple

- The Xcode project uses synchronized root groups (Xcode 16). New source files added
  under the source folders are picked up automatically — do not edit `project.pbxproj`.
- `Apple/Shared/Localizable.xcstrings` is a JSON string catalog (source language `ja`,
  locales `en`/`ja`). Edit it by hand to preserve Xcode's formatting (2-space indent,
  spaces around colons, raw unicode, alphabetically sorted keys). Do not rewrite it via
  a JSON serializer — that reorders/re-escapes the whole file into a massive diff.
- Build/verify from `Apple/` with:
  `xcodebuild build -project DJDX.xcodeproj -scheme DJDX -destination 'generic/platform=iOS Simulator' -configuration Debug`
- The four web importers (DDR, SDVX, Polaris Chord, IIDX) share one structure: a
  SwiftUI wrapper over a `UIViewRepresentable` `WKWebView` + a `WKNavigationDelegate`
  coordinator. Changes to import behavior usually need applying to all four.
- `Apple/DJDX.xcodeproj/xcshareddata/xcodecloud/` is gitignored and must never be staged.
- The Lamp server URL comes from the Xcode Cloud environment variable `LAMP_SERVER_URL`,
  written into `LampServerURL` in `DJDX/Info.plist` by `ci_scripts/ci_pre_xcodebuild.sh`.
  Keep the committed value empty.
- Game data must always be styled exactly as the Play Data rows style it
  (`Views/*/Scores/*ScoreRow.swift`) on every screen, never with ad-hoc colors or fonts:
  - Song titles: IIDX uses the version-tinted title (`IIDXVersion.rowTitleTextColor` /
    `rowTitleStrokeColor`, heavy compressed); other games use `.bold()` titles.
  - Scores: IIDX `Color.iidxScore` with `.iidxScoreOutline` stroke, SDVX `.sdvxScoreText()`,
    DDR the cyan→blue gradient; new-score deltas use `Analytics.NewHighScore` in orange.
  - Clear types and DJ levels (IIDX): `IIDXMetallicText.clearType` / `.djLevel`.
    Other games: their clear type/grade colors (`clearTypeEnum.color`, `.sdvxGradeText()`,
    `PolarisChordGrade.style`, `DDRSongRecord.clearColor` / `rankColor`).
  - Clear lamps: the leading lamp bar in each game's lamp color (rainbow for IIDX full combo).
  - Levels and difficulties: `LevelBadge` (or `IIDXLevelLabel` for IIDX), never a custom label.

# Android

- Package versions and SDK targets follow the sibling CirclesGo repository (AGP, Kotlin,
  Compose BOM, SDK 37, minSdk 26).
- No system Java is installed; build from `Android/` with the Android Studio bundled JDK:
  `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew :app:assembleDebug`
- Signing config is read from the gitignored `Android/local.properties`. Never commit it
  or any keystore.
- Strings are localized in EN (default) and JA, split across per-module files
  (`strings.xml`, `strings_iidx.xml`, `strings_games.xml`, `strings_import.xml`,
  `strings_analytics.xml`, `strings_external.xml`, `strings_sessions.xml`) in `values/` and `values-ja/`.
- All four web importers share one WebView structure (`ui/importer` + `importer/ImporterJavaScript.kt`).
  Changes to import behavior usually need applying to all four, and usually mirror the
  iOS importers in `Apple/`.
- Play data, analytics and score screens follow the iOS Playline design: square rail
  cards, hairline section headers, slash level badges and the Playline, Scoreline and
  Radarline fonts (`ui/common/Design.kt`, `ui/common/LevelBadge.kt`,
  `ui/theme/DesignFonts.kt`). App chrome, sheets and settings-style screens stay
  Material You with dynamic color. Game-semantic colors (clear lamps, difficulties)
  are fixed in `ui/theme/GameColors.kt`.
- Game data is styled through the shared row and text components (`IIDXScoreRow`,
  `ui/games/GameScoreRows.kt`, `LevelBadge`), never with ad-hoc colors or fonts.
- The Lamp server URL comes from the `LAMP_SERVER_URL` environment variable (or
  `lamp.serverUrl` in `local.properties`) as `BuildConfig.LAMP_SERVER_URL`. Android only
  reads community snapshots; uploads and reports need App Attest and are iOS-only.
- Sessions (IIDX only) is in `data/sessions` and `ui/sessions`, a port of `Apple/DJDX/Games/beatmania IIDX/Sessions`.
  It runs ONNX exports of the same models from `assets/sessions` and reads text with ML Kit.
- `.github/workflows/android-deploy.yml` deploys to the Play Store internal track on
  pushes to `main` that touch `Android/**`.

# Windows

- Rust with GPUI through `gpui-kit` (which re-exports GPUI and `gpui-component`); never
  depend on the `gpui` crate directly. The toolchain is pinned in `Windows/rust-toolchain.toml`.
- Type-check on the Mac from `Windows/` with `CARGO_TARGET_DIR=/tmp/DJDXWinTarget cargo check`;
  build and run only in the Parallels `Windows 11` VM. Never build into `Windows/target` on the Mac.
- App chrome follows Windows 11 (Mica, custom title bar, navigation pane, Fluent controls in
  `ui/widgets.rs` and `ui/theme.rs`); play data, analytics and score screens keep the Playline
  design shared with iOS and Android.
- Interactive elements never use the hand cursor (`cursor_pointer`); hover states show what is clickable.
- Game data is styled through `ui/rows.rs` and `ui/widgets.rs` (`iidx_row`, `level_badge`,
  `metallic_text`, lamps), never with ad-hoc colors or fonts. Playline, Scoreline, Radarline and
  Hitline text is drawn from glyph outlines by `ui/glyphs.rs`, because GPUI cannot select font widths.
- Strings come from `Apple/Shared/Localizable.xcstrings` plus `Windows/tools/strings-extra.json`;
  regenerate `Windows/assets/strings` with `python3 tools/sync-strings.py` instead of editing them.
- The web importers share one WebView2 flow (`ui/web_import.rs`) and the extraction scripts in
  `Windows/assets/js`, which mirror `Android/.../importer/ImporterJavaScript.kt`.
- Every WebView is built through `platform::plain_webview`, which turns off the right-click menu
  and DevTools.
- Image export (share card, Tier List, radar maker) captures the window with Win32 in
  `platform.rs` and stitches a scrolled preview in `ui/share.rs`, because GPUI cannot render
  an element to an image.
- Sessions, community features (Lamp), Rewind and iCloud Backup are intentionally not ported.

# Studio

- SwiftPM package with no Xcode project. Build from `Studio/` with `swift build`, or
  `./bundle.sh` to assemble `Outputs/DJDX PEAK Studio.app`.
- Training scripts live in `Studio/Training` and are run with `uv`.
- `Studio/Inputs/` (source photos) and `Studio/Outputs/` (models, crops, previews, the
  app bundle) are gitignored and must never be committed. Only labels are tracked.
- Exported `.mlpackage` models are copied into
  `Apple/DJDX/Games/beatmania IIDX/Sessions/Models/` for the iOS app's result detection.

# Lamp

- Run from `Lamp/`: `npm run db:migrate:local`, `npm run dev`, `npm test`, `npm run e2e`.
  The client protocol is documented in the Lamp section of `README.md`.
- Never deploy (`wrangler deploy`, remote D1 migrations) unless explicitly asked.
- The admin page (`Lamp/public/admin/`) is protected by Cloudflare Access in production.
- `Lamp/.dev.vars`, `Lamp/.wrangler/` and `Lamp/node_modules/` are gitignored and must never be staged.
