# DJDX

A score viewer for beatmania IIDX, SOUND VOLTEX, DanceDanceRevolution, and Polaris Chord.

| Folder | Project |
|---|---|
| [`Apple/`](Apple) | DJDX for iOS, iPadOS, and watchOS |
| [`Android/`](Android) | DJDX for Android |
| [`Windows/`](Windows) | DJDX for Windows |
| [`Lamp/`](Lamp) | Opt-in community score server (`djdx.ktgk.app`) |
| [`Studio/`](Studio) | DJDX PEAK Studio, the macOS tool for labeling and training result detection models |

## Contents

- [Apple](#apple)
- [Android](#android)
- [Windows](#windows)
- [Lamp](#lamp)
  - [Local development](#local-development)
  - [Client protocol](#client-protocol)
  - [Admin & deployment](#admin--deployment)
- [Studio](#studio)
  - [Build & run](#build--run)
  - [Original inputs](#original-inputs)
  - [Model training](#model-training)

## Apple

Built for iOS, iPadOS, and watchOS.

### Supported games

- beatmania IIDX (arcade and INFINITAS)
- SOUND VOLTEX
- DanceDanceRevolution
- Polaris Chord

### Features

- Play data browsing with search, filtering, sorting, per-chart score viewers, chart notes, and score history
- Automatic e-amusement web import (including dark mode for the KONAMI login page) and manual CSV import (beatmania IIDX and SOUND VOLTEX)
- Customizable visual analytics, progress graphs, goals, IIDX Tower, and external data sources (BEMANIWiki 2nd, Textage, bm2dx.com, SDVX譜面保管所)
- **Sessions** (beatmania IIDX and SOUND VOLTEX): live camera and photo import using on-device Core ML models to read result screens, with Live Activities and an Apple Watch workout/heart-rate companion (`DJDX CHARGE`)
- **Tier Lists** with drag-and-drop, share links, and image export
- **Share cards** and **Radar Maker**
- **Rewind** year-in-review summaries
- **Lamp** opt-in community score snapshots, uploads, and reports
- **iCloud Backup**, **Home Screen / Lock Screen Widgets**, and **Siri / Shortcuts**
- Full English and Japanese support

**Wording note:** In beatmania IIDX, **DIFFICULTY** refers to the chart category (HYPER, ANOTHER, etc.), while **LEVEL** refers to the numeric rating (1 to 12).

## Android

Based on [DJDX for iOS](#apple). Compared to the iOS app, the following features are not available:

- **Sessions extras**: merging plays into Play Data/analytics, per-chart session history, photo sharing/text overlays, and live notifications
- **Watch companion & heart rate**
- **Sharing scores with Lamp** (community stats and contributor ID transfer are available; score uploads, reports, and in-app deletion of shared data are iOS-only because the server requires App Attest)
- **Rewind**
- **Cloud backup**
- **System shortcuts**

## Windows

A standalone Windows port of [DJDX for iOS](#apple), written in Rust with [GPUI](https://www.gpui.rs) through `gpui-kit` and `gpui-component`. Compared to the iOS app, the following features are not available:

- **Sessions**
- **Community features (Lamp)**
- **Rewind**
- **Cloud backup**
- **Widgets, Watch companion, and Shortcuts**

### Building

Requires the Rust toolchain pinned in `Windows/rust-toolchain.toml`, the MSVC build tools, and the Windows SDK. The web importer needs the Microsoft Edge WebView2 Runtime, which ships with Windows 11.

Run from `Windows/`:

```sh
cargo build --release
```

The executable is written to `Windows/target/release/DJDX.exe`. Opening it with a CSV file path as an argument imports that file. Play data is stored in `%APPDATA%\DJDX`.

## Lamp

Opt-in community score server for DJDX (Cloudflare Workers + D1 + R2), served at `djdx.ktgk.app`.

### Local development

Run from `Lamp/`:

```sh
npm install
cp .dev.vars.example .dev.vars   # fill both values with `openssl rand -hex 32`
npm run db:migrate:local
npm run dev            # http://127.0.0.1:8787
npm test               # unit tests
npm run e2e            # end-to-end checks against the running dev server
npm run typecheck
```

### Client protocol

Every write consumes a one-time challenge from `POST /v1/challenge` (valid 5 minutes) and signs the canonical string with the contributor's P-256 key (ECDSA SHA-256, raw 64-byte `r‖s`, base64url):

```
LAMP1\n{METHOD}\n{path}\n{challenge}\n{base64url(SHA-256(body))}
```

Send `X-Lamp-Contributor` (omitted on enrolment), `X-Lamp-Challenge`, `X-Lamp-Signature`, and (required in production) `X-Lamp-Attest-Key` + `X-Lamp-Assertion` (`clientDataHash = SHA-256(canonical)`). Local dev allows unattested writes with `ALLOW_UNATTESTED=true` in `Lamp/.dev.vars`.

- **Identity:** `publicKey` is base64url of the 65-byte uncompressed X9.63 point; contributor ID is base64url of the first 16 bytes of `SHA-256(publicKey)`. Enrolment attestation uses `SHA-256("LAMP1-ATTEST\n{challenge}\n{publicKey}")`.
- **Rate limits & privacy:** Per-IP hourly caps (3 uploads, 3 enrolments, 10 reports; IPv6 grouped by `/64`), stored only as an HMAC (`IP_HASH_SECRET`) and purged hourly.
- **Snapshots & lifecycle:** Contributors count once 3 days old and expire after 180 days of inactivity (send `/v1/heartbeat` daily). Snapshots and stats rebuild daily at 05:00 JST (and immediately on admin actions). After updating `Apple/DJDX/SampleData.csv`, regenerate `Lamp/src/games/iidx-titles.json` with `npm run songs`.

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/` | Public dashboard backed by `/v1/stats.json` |
| `POST` | `/v1/challenge` | Issue a one-time write challenge |
| `POST` | `/v1/contributors` | Enrol or register an App Attest key |
| `DELETE` | `/v1/contributors/me` | Signed; delete contributor and all rows |
| `POST` | `/v1/heartbeat` | Signed; keep contributor active |
| `POST` | `/v1/deletions` | Delete by `deletionCode` without the key |
| `POST` | `/v1/scores` | Signed; upload IIDX score records (max 5000) |
| `POST` | `/v1/reports` | Signed; report an anomalous chart/snapshot |
| `GET` | `/v1/stats.json` | Community totals and 90-day history |
| `GET` | `/v1/snapshots/index.json` | Available snapshot list |
| `GET` | `/v1/snapshots/iidx/{source}.json` | Per-version aggregates (`arcade-{ver}` or `infinitas`) |

### Admin & deployment

The admin UI is at `/admin/` (reports, chart inspection, purge, contributor quarantine, chart rules, song aliases, manual rebuild).

- **Production:** Protect `djdx.ktgk.app/admin` with Cloudflare Access and set `ACCESS_TEAM_DOMAIN` and `ACCESS_AUD` in `Lamp/wrangler.jsonc` (admin routes return 404 when unset). Set `IP_HASH_SECRET` via `npx wrangler secret put IP_HASH_SECRET`. Wrangler creates the D1 database (`djdx-lamp`) and R2 bucket (`djdx-lamp-snapshots`) on first deploy.
- **Local:** Visit `http://127.0.0.1:8787/admin/?dev=<ADMIN_DEV_TOKEN>` once to set the local sign-in cookie.

## Studio

DJDX PEAK Studio is a native macOS tool (SwiftUI + Python) for labeling beatmania IIDX and SOUND VOLTEX result screens and training/exporting Core ML models for [DJDX](#apple).

### Build & run

Run from `Studio/`:

```sh
./bundle.sh
open "Outputs/DJDX PEAK Studio.app"
```

### Original inputs

Label files are tracked in `Studio/Training/labels/`, while source photos (`Studio/Inputs/`) and generated artifacts (`Studio/Outputs/`) are gitignored. Open a GitHub issue with your email address if you need access to the original photos.

### Model training

`Studio/Training/` uses [uv](https://docs.astral.sh/uv/) with Python 3.13 (required for `coremltools` 9.0 prebuilt wheels) and `Studio/Training/schema.yaml` as the single source of truth for classes, hyperparameters, and splits. Models export as FP16 `.mlpackage` files to `Studio/Outputs/` and are copied into `Apple/DJDX/Games/{beatmania IIDX,SOUND VOLTEX}/Sessions/Models/`.

| Model | Game | Architecture | Role |
| --- | --- | --- | --- |
| `IIDXResultDetector` | IIDX | YOLOv9t @ 1280 | Locates 22 result-screen ROIs |
| `IIDXDigitsDetector` | IIDX | YOLOv8n @ 320 | Reads numeric ROIs digit-by-digit |
| `IIDXRankClassifier` | IIDX | YOLOv8n-cls @ 128 | Classifies DJ LEVEL (`F`–`AAA`) |
| `IIDXPlayStyleClassifier` | IIDX | 40×40 CNN | Classifies `SP` / `DP` / `unknown` badge |
| `SDVXResultDetector` | SDVX | YOLOv8n @ 640 | Locates 27 fields for layout fitting |
| `SDVXDigitsClassifier` | SDVX | 192×48 CNN | Reads straightened 5-digit numbers |

Run all commands below from `Studio/Training/` after `./setup.sh` (`uv sync`):

#### IIDX models

```sh
# Optional: pre-label new photos into Studio/Outputs/predictions.json
uv run python scripts/predict.py --next 5

# Prepare datasets (and emit crops for labeling in Studio)
uv run python scripts/prepare_dataset.py --target results --emit-crops-to-outputs
uv run python scripts/prepare_djlevel_dataset.py
uv run python scripts/prepare_dataset.py --target digits

# Train detectors & classifiers
uv run python scripts/train_detector.py --target results
uv run python scripts/train_rank_classifier.py --target rank
uv run python scripts/train_detector.py --target digits
uv run python scripts/train_play_style.py ../Inputs/Sessions/train ../Outputs/IIDXPlayStyleClassifier.mlpackage

# Export YOLO weights to Core ML (use promote_coreml.py for staged -eval models)
uv run python scripts/export_coreml.py
```

#### SOUND VOLTEX models

Place photos in `Studio/Inputs/SDVX/{Results,Backgrounds,Negatives}/`, box at least 8 fields per result photo in Studio's SOUND VOLTEX workspace, and record numbers in `Studio/Training/labels/sdvx_numbers.json`:

```sh
uv run python scripts/sdvx_synthesize.py --target digits
uv run python scripts/sdvx_train.py --target digits
uv run python scripts/sdvx_synthesize.py --target results
uv run python scripts/sdvx_train.py --target results
```

#### Evaluation

Build `charts.tsv` from saved BEMANIWiki HTML pages and benchmark the production Apple reader on macOS:

```sh
uv run python scripts/build_session_catalog.py \
  --edition old-songs.html old-notes.html new-songs.html \
  ../Inputs/Sessions/charts.tsv

scripts/evaluate_sessions.sh ../Inputs/Sessions/all.tsv
```
