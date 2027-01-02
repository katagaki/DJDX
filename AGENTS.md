# Repository Layout

- `Apple/` — DJDX for iOS, iPadOS, and watchOS (Xcode project, SwiftUI).
- `Android/` — DJDXGo, the Android port (Gradle, Kotlin, Jetpack Compose).
- `Windows/` — DJDX for Windows, a standalone port (Cargo, Rust, GPUI).
- `Studio/` — DJDX PEAK Studio, a macOS tool for labeling IIDX and SDVX result screens and training/exporting Core ML models (SwiftPM + Python).
- `Lamp/` — Opt-in community score server at `djdx.ktgk.app` (Cloudflare Workers, D1, R2).
- `Lamp.xcconfig` — Lamp server host (`LAMP_HOST`) read by the Apple and Android builds. Keep it in step with the route in `Lamp/wrangler.jsonc`.

Run build commands from inside the relevant folder.

# Code Style

- Do not add explanatory or verbose comments: no doc-comment blocks describing what a type does, no inline comments narrating the next line, and no rationale prose. Write self-explanatory code.
- `// MARK:` section markers are fine. Match the comment density of the surrounding file, which is essentially none.

# Apple

- **Build:** `xcodebuild build -project DJDX.xcodeproj -scheme DJDX -destination 'generic/platform=iOS Simulator' -configuration Debug ARCHS=arm64` (from `Apple/`).
- **Project structure:** Uses Xcode 16 synchronized root groups. New files under source folders are picked up automatically — do not edit `project.pbxproj`.
- **Localization:** `Apple/Shared/Localizable.xcstrings` (source `ja`, locales `en`/`ja`). Edit by hand to preserve Xcode's formatting (2-space indent, spaces around colons, raw unicode, alphabetically sorted keys); never rewrite via a JSON serializer.
- **Web importers:** DDR, SDVX, Polaris Chord, and IIDX share one structure (SwiftUI wrapper over a `UIViewRepresentable` `WKWebView` + `WKNavigationDelegate` coordinator). Changes to import behavior usually apply to all four.
- **Game data styling:** Always match the Play Data rows (`Apple/DJDX/Views/*/Scores/*ScoreRow.swift`) on every screen, never with ad-hoc colors or fonts:
  - Titles: IIDX uses version-tinted `IIDXVersion.rowTitleTextColor` / `rowTitleStrokeColor` (heavy compressed); other games use `.bold()`.
  - Scores: `IIDXScoreText` (or `Color.iidxScore` + `.iidxScoreOutline`), `.sdvxScoreText()`, DDR cyan→blue gradient; new-score deltas use `Analytics.NewHighScore` in orange.
  - Clear types & grades: `IIDXMetallicText.clearType` / `.djLevel`; other games use `clearTypeEnum.color`, `.sdvxGradeText()`, `PolarisChordGrade.style`, or `DDRSongRecord.clearColor` / `rankColor`.
  - Clear lamps & levels: leading lamp bar (`IIDXClearLamp`, rainbow for full combo) and `LevelBadge` / `IIDXLevelLabel`, never custom labels.
- **Lamp & gitignored files:** `LampServerURL` in `DJDX/Info.plist` is built from `LAMP_HOST` in the root `Lamp.xcconfig`. Never stage `Apple/DJDX.xcodeproj/xcshareddata/xcodecloud/`.

# Android

- **Build:** No system Java is installed; use the Android Studio bundled JDK from `Android/`:
  `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew :app:assembleDebug`
- **Dependencies & SDK:** Follow the sibling `CirclesGo` repository (AGP, Kotlin, Compose BOM, SDK 37, minSdk 26).
- **Localization:** EN (default) and JA, split across per-module `strings*.xml` files in `values/` and `values-ja/`.
- **Web importers:** All four share one WebView structure (`ui/importer` + `importer/ImporterJavaScript.kt`). Changes usually apply to all four and mirror `Apple/`.
- **Design & styling:** Play data, analytics, and score screens follow the iOS Playline design (square rail cards, hairline section headers, slash level badges, Playline/Scoreline/Radarline fonts in `ui/common/Design.kt`, `ui/common/LevelBadge.kt`, `ui/theme/DesignFonts.kt`). App chrome, sheets, and settings stay Material You with dynamic color; game-semantic colors are fixed in `ui/theme/GameColors.kt`. Style game data through `IIDXScoreRow`, `ui/games/GameScoreRows.kt`, and `LevelBadge`.
- **Lamp:** `BuildConfig.LAMP_SERVER_URL` is built from `LAMP_HOST` in the root `Lamp.xcconfig`. Android only reads community snapshots (uploads and reports require App Attest and are iOS-only).
- **Sessions:** IIDX and SDVX, in `data/sessions` and `ui/sessions` (ported from `Apple/DJDX/Games/<game>/Sessions`). Runs ONNX exports from `assets/sessions` and reads text with ML Kit.
- **Signing & CI:** Signing config is read from gitignored `Android/local.properties` — never commit it or any keystore. `.github/workflows/android-deploy.yml` uploads a draft build to the Play Store internal track on pushes to `main` touching `Android/**` or `Lamp.xcconfig`.

# Windows

- **Type-check & build:** Rust with GPUI via `gpui-kit` (re-exports GPUI and `gpui-component`; never depend on `gpui` directly). Toolchain is pinned in `Windows/rust-toolchain.toml`. Type-check on macOS from `Windows/` with `CARGO_TARGET_DIR=/tmp/DJDXWinTarget cargo check`; build and run only in the Parallels `Windows 11` VM. Never build into `Windows/target` on macOS.
- **Design & styling:** App chrome follows Windows 11 (Mica, custom title bar, navigation pane, Fluent controls in `ui/widgets.rs` and `ui/theme.rs`); play data, analytics, and score screens keep the Playline design. Never use `cursor_pointer` on interactive elements (use hover states instead). Style game data through `ui/rows.rs` and `ui/widgets.rs` (`iidx_row`, `level_badge`, `metallic_text`, lamps). Playline, Scoreline, Radarline, and Hitline text is drawn from glyph outlines in `ui/glyphs.rs` (GPUI cannot select font widths).
- **Localization:** Generated from `Apple/Shared/Localizable.xcstrings` and `Windows/tools/strings-extra.json`. Regenerate `Windows/assets/strings` with `python3 tools/sync-strings.py` instead of editing them.
- **Web importers & WebViews:** Share one WebView2 flow (`ui/web_import.rs`) and extraction scripts in `Windows/assets/js` (mirroring `Android/.../importer/ImporterJavaScript.kt`). Build every WebView through `platform::plain_webview` (disables right-click menu and DevTools).
- **Image export:** Share cards, Tier Lists, and radar maker capture the window via Win32 in `platform.rs` and stitch scrolled previews in `ui/share.rs`.
- **Scope:** Sessions, Lamp, Rewind, and iCloud Backup are intentionally not ported.

# Studio

- **Build:** SwiftPM package (no Xcode project). Build from `Studio/` with `swift build`, or `./bundle.sh` to assemble `Outputs/DJDX PEAK Studio.app`.
- **Training & models:** Training scripts live in `Studio/Training` and run with `uv`. Exported `.mlpackage` models are copied into `Apple/DJDX/Games/<game>/Sessions/Models/` (`beatmania IIDX` and `SOUND VOLTEX`).
- **Gitignored files:** `Studio/Inputs/` and `Studio/Outputs/` are gitignored and must never be committed; only labels are tracked.

# Lamp

- **Commands (from `Lamp/`):** `npm run db:migrate:local`, `npm run dev`, `npm run typecheck`, `npm test`, `npm run e2e`.
- **Protocol & admin:** Client protocol is documented in the Lamp section of `README.md`. `Lamp/public/admin/` is protected by Cloudflare Access in production.
- **Deploy & gitignored files:** Never deploy (`wrangler deploy`, remote D1 migrations) unless explicitly asked. Never stage `Lamp/.dev.vars`, `Lamp/.wrangler/`, or `Lamp/node_modules/`.
