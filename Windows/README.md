# DJDX for Windows

A standalone Windows port of DJDX, written in Rust with [GPUI](https://www.gpui.rs) through
`gpui-kit` and `gpui-component`.

## Features

- Play data for beatmania IIDX (arcade and INFINITAS), SOUND VOLTEX, Polaris Chord,
  DanceDanceRevolution and pop'n music, with search, filters, sorting and per-chart score viewers.
- Import from the e-amusement website through WebView2, from CSV files, or from sample data.
- Play analysis with goals, IIDX Tower, chart notes and external data sources (BEMANIWiki 2nd,
  Textage, Textage Chart Viewer, bm2dx.com, SDVX譜面保管所), with an in-app Textage chart viewer.
- Tier Lists with drag and drop, share links and image export.
- Share cards and the radar maker, saved as PNG or copied to the clipboard.
- English, Japanese and Traditional Chinese.

Sessions, community features, Rewind and iCloud Backup are not part of the Windows app.

## Building

Requires the Rust toolchain pinned in `rust-toolchain.toml`, the MSVC build tools and the
Windows SDK. The web importer needs the Microsoft Edge WebView2 Runtime, which ships with
Windows 11.

```
cargo build --release
```

The executable is written to `target/release/DJDX.exe`. Opening it with a CSV file path as an
argument imports that file.

Play data is stored in `%APPDATA%\DJDX`.

## Layout

- `src/data` — database, importers, external data downloads and game definitions.
- `src/ui` — the window shell, pages and the shared DJDX components.
- `assets/fonts` — the Playline, Scoreline, Radarline and Hitline fonts shared with the mobile apps.
- `assets/strings` — generated from `Apple/Shared/Localizable.xcstrings` and
  `tools/strings-extra.json` with `python3 tools/sync-strings.py`.
- `assets/js` — the e-amusement extraction scripts shared with the mobile importers.
