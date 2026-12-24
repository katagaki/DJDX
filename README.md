# DJDX

A score viewer for beatmania IIDX, SOUND VOLTEX, DDR, and Polaris Chord.

| Folder | Project |
|---|---|
| [`Apple/`](Apple) | DJDX for iOS, iPadOS and watchOS |
| [`Android/`](Android) | DJDXGo, DJDX for Android |
| [`Windows/`](Windows) | DJDX for Windows |
| [`Lamp/`](Lamp) | Opt-in community score server (`djdx.ktgk.app`) |
| [`Studio/`](Studio) | DJDX PEAK Studio, the macOS tool for training the result detection models |

## Contents

- [Apple](#apple)
- [Android](#android)
- [Windows](#windows)
- [Lamp](#lamp)
  - [Local development](#local-development)
  - [Observability](#observability)
  - [Client protocol](#client-protocol)
- [Studio](#studio)
  - [Build & run](#build--run)
  - [Original inputs](#original-inputs)
  - [Model training](#model-training)

## Apple

Built for iOS, iPadOS and watchOS.

Features:
- Full English and Japanese support
- Beautifully crafted UI built for iOS devices
- Sort, filter, search, and go back in time
- Customizable visual analytics
- Automatic import using WKWebView, including dark mode support for the KONAMI login page
- Manual import using CSVs (for beatmania IIDX and SOUND VOLTEX only)

Wording Clarifications:
- In beatmania IIDX, **DIFFICULTY** refers to the top level category (HYPER, ANOTHER, etc), while **LEVEL** refers to the lower level difficulty number (1 to 12).

## Android

**DJDXGo** — DJDX for Android, based on [DJDX for iOS](#apple).

## Windows

A standalone Windows port of DJDX, written in Rust with [GPUI](https://www.gpui.rs) through
`gpui-kit` and `gpui-component`.

### Features

- Play data for beatmania IIDX (arcade and INFINITAS), SOUND VOLTEX, Polaris Chord and
  DanceDanceRevolution, with search, filters, sorting and per-chart score viewers.
- Import from the e-amusement website through WebView2, from CSV files, or from sample data.
- Play analysis with goals, IIDX Tower, chart notes and external data sources (BEMANIWiki 2nd,
  Textage, Textage Chart Viewer, bm2dx.com, SDVX譜面保管所), with an in-app Textage chart viewer.
- Tier Lists with drag and drop, share links and image export.
- Share cards and the radar maker, saved as PNG or copied to the clipboard.
- English, Japanese and Traditional Chinese.

Sessions, community features, Rewind and iCloud Backup are not part of the Windows app.

### Building

Requires the Rust toolchain pinned in `Windows/rust-toolchain.toml`, the MSVC build tools and the
Windows SDK. The web importer needs the Microsoft Edge WebView2 Runtime, which ships with
Windows 11.

Run from `Windows/`:

```sh
cargo build --release
```

The executable is written to `Windows/target/release/DJDX.exe`. Opening it with a CSV file path as an
argument imports that file.

Play data is stored in `%APPDATA%\DJDX`.

### Layout

- `Windows/src/data` — database, importers, external data downloads and game definitions.
- `Windows/src/ui` — the window shell, pages and the shared DJDX components.
- `Windows/assets/fonts` — the Playline, Scoreline, Radarline and Hitline fonts shared with the mobile apps.
- `Windows/assets/strings` — generated from `Apple/Shared/Localizable.xcstrings` and
  `Windows/tools/strings-extra.json` with `python3 tools/sync-strings.py` (run from `Windows/`).
- `Windows/assets/js` — the e-amusement extraction scripts shared with the mobile importers.

## Lamp

Opt-in community score server for DJDX (Cloudflare Workers + D1 + R2), served at `djdx.ktgk.app`.

### Local development

Run from `Lamp/`:

```sh
npm install
cp .dev.vars.example .dev.vars   # fill both values with `openssl rand -hex 32`
npm run db:migrate:local
npm run dev            # http://127.0.0.1:8787
npm test               # unit tests (App Attest verifier, IIDX validation)
npm run e2e            # end-to-end checks against the running dev server
npm run typecheck
```

### Observability

Workers Logs and Traces are enabled in `Lamp/wrangler.jsonc` (100% sampling). Each request logs one JSON line
(`event: "request"` with `ray`, `method`, `path`, `status`, `code`, `durationMs`) and each cron run logs
`event: "scheduled"`. Errors include `error` and `stack`. Query them in the dashboard under
Workers & Pages → djdx → Observability, or stream live from `Lamp/` with `npx wrangler tail djdx --format pretty`.

### Client protocol

Every write uses a one-time challenge from `POST /v1/challenge` (valid 5 minutes).

Canonical request string, signed with the contributor's P-256 key (ECDSA SHA-256, raw 64-byte `r‖s`, base64url):

```
LAMP1\n{METHOD}\n{path}\n{challenge}\n{base64url(SHA-256(body))}
```

| Header | Value |
| --- | --- |
| `X-Lamp-Contributor` | contributor ID (not sent on enrolment) |
| `X-Lamp-Challenge` | challenge |
| `X-Lamp-Signature` | contributor signature over the canonical string |
| `X-Lamp-Attest-Key` | App Attest key ID (optional) |
| `X-Lamp-Assertion` | App Attest assertion, base64, with `clientDataHash = SHA-256(canonical string)` (optional) |

Production requires App Attest: without an assertion, writes are rejected with `403 attestation_required`. Local development allows `unattested` requests (with lower daily limits) through `ALLOW_UNATTESTED=true` in `Lamp/.dev.vars`.

Per IP (IPv6 grouped by /64), each hour allows 3 uploads, 3 enrolments and 10 reports; going over returns `429` with `Retry-After`. Only an HMAC of the IP (keyed with the `IP_HASH_SECRET` secret) is stored, and each row is deleted when its hour ends (checked on every request and by the 5-minute cron).

Contributors count towards snapshots only once they are 3 days old. Snapshots rebuild once a day at 05:00 JST; admin actions rebuild the affected versions immediately. Contributors inactive for 180 days are deleted, so the app should send a heartbeat about once every 24 hours while contribution is on.

#### Endpoints

| Method | Path | Notes |
| --- | --- | --- |
| `GET` | `/` | Public dashboard (`Lamp/public/index.html`), drawn from `/v1/stats.json`, in English and Japanese (follows the browser language) |
| `POST` | `/v1/challenge` | `{ challenge, expiresAt }` |
| `POST` | `/v1/contributors` | Enrol or add an App Attest key: `{ publicKey, deletionCodeHash, attestation?: { keyId, object } }` |
| `DELETE` | `/v1/contributors/me` | Signed; deletes the contributor and all their rows |
| `POST` | `/v1/heartbeat` | Signed, empty body; keeps the contributor active (at most 3 per day) |
| `POST` | `/v1/deletions` | `{ deletionCode }`; deletes without the key |
| `POST` | `/v1/scores` | Signed; `{ game: "iidx", source, records: [...] }`, at most 5000 records |
| `POST` | `/v1/reports` | Signed; `{ game, source, title, playType, difficulty, reason, note?, snapshotAt? }` |
| `GET` | `/v1/stats.json` | Community totals, breakdowns, top charts and 90 days of daily history |
| `GET` | `/v1/snapshots/index.json` | Available snapshots |
| `GET` | `/v1/snapshots/iidx/{source}.json` | Per-version aggregates, no authentication |

- `publicKey`: base64url of the uncompressed X9.63 point (65 bytes, `P256.Signing.PublicKey.x963Representation`).
- Contributor ID: base64url of the first 16 bytes of `SHA-256(publicKey)`.
- Enrolment attestation: `clientDataHash = SHA-256("LAMP1-ATTEST\n{challenge}\n{publicKey}")`.
- Deletion code: uppercase it and strip everything except `0-9A-Z`; `deletionCodeHash` is the hex SHA-256 of that string.
- `source`: `arcade-{version}` (e.g. `arcade-33`) or `infinitas`.
- Score record: `{ title, playType: "SP"|"DP", difficulty, clearType, exScore, pgreat?, great?, missCount? }`, with `clearType` using `IIDXClearType` raw values except `NO PLAY`.
- Snapshot song keys: title → NFKC → lowercase → whitespace removed.
- Stats are rebuilt together with the snapshots and hold aggregates only, never per-contributor rows. Rebuilding twice on the same day (JST) replaces that day's history entry. Display titles and SP levels come from `Lamp/src/games/iidx-titles.json`; after updating `Apple/DJDX/SampleData.csv`, regenerate it from `Lamp/` with `npm run songs`. Songs missing from it show their song key.
- Snapshot charts: `lamps` holds the player count per lamp and `rates` the share of players with that lamp or better, both in `lampOrder` (so `rates[3]` is CLEAR+ and `rates[6]` is FC).
- Snapshot `scores`: `[start, count]` pairs in ascending order. Each bucket covers EX scores from `start` up to the next bucket's `start` (the last is open-ended), and holds at least 3 players.

#### Admin

The admin page is at `/admin/` (locally http://127.0.0.1:8787/admin/). In production it is protected by Cloudflare Access:

1. Create a self-hosted Access application for `djdx.ktgk.app/admin` with a policy allowing your email.
2. Set `ACCESS_TEAM_DOMAIN` (e.g. `<team>.cloudflareaccess.com`) and `ACCESS_AUD` (the application's AUD tag) in `Lamp/wrangler.jsonc`.

The Worker verifies the `Cf-Access-Jwt-Assertion` token on every admin request, and admin routes return 404 while those values are empty. Locally, open `http://127.0.0.1:8787/admin/?dev=<ADMIN_DEV_TOKEN>` once to get a sign-in cookie; this only works on `localhost`/`127.0.0.1` while Access is not configured, so `Lamp/.dev.vars` leaves both Access values empty. Admin writes must be same-origin JSON requests.

Set the IP hashing secret from `Lamp/` with `npx wrangler secret put IP_HASH_SECRET` (generate it with `openssl rand -hex 32`); uploads return `503` without it.

The D1 database `djdx-lamp` and R2 bucket `djdx-lamp-snapshots` are created by Wrangler on the first deploy, which then writes the database ID into `Lamp/wrangler.jsonc`.

| Method | Path | Body / query |
| --- | --- | --- |
| `GET` | `/admin/reports` | `?status=open\|resolved\|dismissed` |
| `PATCH` | `/admin/reports/{id}` | `{ status }` |
| `GET` | `/admin/charts` | `?game&source&title&playType&difficulty` |
| `POST` | `/admin/purge` | `{ game, source, contributorId?, title?+playType+difficulty, minExScore? }` |
| `POST` | `/admin/contributors/{id}/quarantine` | `{ excluded }` |
| `PUT` | `/admin/chart-rules` | `{ game, title, playType, difficulty, maxNotes?, hidden? }` |
| `PUT` | `/admin/song-aliases` | `{ game, alias, canonical }` |
| `POST` | `/admin/rebuild` | `{ game?, source? }` |

## Studio

DJDX PEAK Studio is a native macOS tool for building and labeling IIDX result screens, and exporting the final model using Core ML. Uses Swift, SwiftUI, Vision framework, Core Graphics, paired with Python scripts.

The models generated by this tool will be used in [DJDX](#apple).

### Build & run

Run from `Studio/`:

```sh
./bundle.sh
open "Outputs/DJDX PEAK Studio.app"
```

### Original inputs

Label bounding box coordinates and sizes are included with the repository. However, the original input photos are not included.
If you would like access to the original input photos, please open a GitHub issue with your email address and I will get in touch as soon as possible.

### Model training

`Studio/Training/` trains and evaluates the Core ML models used by DJDX Sessions
(`Apple/DJDX/Games/{beatmania IIDX,SOUND VOLTEX}/Sessions/Models/`) to extract
structured score data from photographs of result screens.

Inputs live in `Studio/Inputs/` and generated artefacts (`.mlpackage` models, crops,
prediction previews) land in `Studio/Outputs/` — both gitignored at `Studio/`, *not*
inside `Studio/Training/`.

```
Studio/Inputs/
    Results/        full result-screen photos  → DJDXResultDetector      (object detector)
    DJLevels/       cropped rank glyphs        → DJDXRankClassifier      (image classifier)
    DigitDetector/  cropped numeric fields     → DJDXDigitsDetector      (per-digit detector)
    Sessions/       play-style crops & eval    → IIDXPlayStyleClassifier (badge classifier)
    SDVX/           SOUND VOLTEX photos        → SDVXResultDetector, SDVXDigitsClassifier
```

Exported YOLO models (`DJDXResultDetector`, `DJDXRankClassifier`,
`DJDXDigitsDetector`) are copied into the Apple app as `IIDXResultDetector`,
`IIDXRankClassifier` and `IIDXDigitsDetector`, alongside
`IIDXPlayStyleClassifier`.

#### Pipeline

1. **Result detector** (`YOLOv9t @ 1280` → Core ML): locates 22 ROI classes on a
   full photo (`score_now`, `dj_level_now`, `notes_count`, `song_title`, …).
2. **Digit detector** (`YOLOv8n @ 320` → Core ML): reads numeric ROIs
   digit-by-digit (`0–9`, `plus`, `minus`), with Apple Vision OCR as fallback.
3. **Rank classifier** (`YOLOv8n-cls @ 128` → Core ML): classifies `dj_level_*`
   crops into `F…AAA`.
4. **Play-style classifier** (`40 × 40` grayscale CNN → Core ML): reads the
   badge immediately left of `notes_count` (`SP`, `DP`, `unknown`). `DP` is
   valid on either side; for `SP`, the score panel's position relative to the
   badge distinguishes `SP 1P` from `SP 2P`.
5. **Text & assembly**: Apple Vision OCR reads text ROIs (`song_title`,
   `clear_type_*`, `difficulty_label`, …) and the Swift reader/parser reconciles
   scores, judgments and chart metadata.

All models ship as `.mlpackage` files (ML Program, FP16, iOS 17+ deployment
target). Class names for YOLO models are baked into
`user_defined_metadata["classes_json"]`, and `Studio/Training/schema.yaml` is the single source
of truth for classes, hyperparameters and dataset splits.

#### Setup

Uses [uv](https://docs.astral.sh/uv/) with Python 3.13.

> Python is pinned to 3.13 because `coremltools` 9.0 only ships prebuilt wheels
> through 3.13; building from source on 3.14 omits the native blob serializers
> (`BlobWriter not loaded`).

```sh
cd Studio/Training
./setup.sh                      # runs `uv sync`
```

All training commands below are run from `Studio/Training/`. Run scripts with
`uv run python scripts/<name>.py` and lint with `uv run ruff check scripts/`.

#### Training the YOLO models

##### 1. Label

Label images in the macOS Studio app (`Studio/`), which writes to
`Studio/Training/labels/labels.json`, `Studio/Training/labels/djlevel_labels.json` and
`Studio/Training/labels/digit_labels.json`.

To pre-label new photos with an existing detector (run from `Studio/Training/`):

```sh
uv run python scripts/predict.py IMG_1081.jpeg IMG_1156.jpeg
uv run python scripts/predict.py --next 5
```

This writes `Studio/Outputs/predictions.json` in the same format as `labels.json`.

##### 2. Prepare datasets

Run from `Studio/Training/`:

```sh
uv run python scripts/prepare_dataset.py --target results --emit-crops-to-outputs
uv run python scripts/prepare_djlevel_dataset.py
uv run python scripts/prepare_dataset.py --target digits
```

`--emit-crops-to-outputs` slices `DJLevels/` and `DigitDetector/` crops into
`Studio/Outputs/crops/` so you can copy them into `Studio/Inputs/` and label them in
Studio.

##### 3. Train

Run from `Studio/Training/`:

```sh
uv run python scripts/train_detector.py --target results
uv run python scripts/train_rank_classifier.py --target rank
uv run python scripts/train_detector.py --target digits
```

Runs write to `Studio/Training/models/<run-name>/weights/best.pt` along with loss curves and
confusion matrices. Device selection is automatic (`mps`, CUDA, or CPU) and
overridable with `--device`.

##### 4. Export & promote

Run from `Studio/Training/`:

```sh
uv run python scripts/export_coreml.py
```

Writes `.mlpackage` files to `Studio/Outputs/`. Pass `--only detector|rank|digits`
to export a single model, or `--{detector,rank,digits}-name <Name>` for staged
eval variants. Promote a staged `-eval` model with:

```sh
uv run python scripts/promote_coreml.py --eval-name <EvalName> --prod-name <ProdName>
```

#### SOUND VOLTEX models

SOUND VOLTEX Sessions uses two models, both trained on scenes rendered from the
labelled photos, so a small set of photos covers many angles, exposures, blurs,
reflections and numbers:

* `SDVXResultDetector` (`YOLOv8n @ 640`): locates 27 fields. The app fits the known
  screen layout to them, which gives the panel's position even when some are missed.
* `SDVXDigitsClassifier` (`192 × 48` grayscale CNN): reads one straightened number as
  five right-aligned digits (`0–9` or `blank`, rightmost first).

```
Studio/Inputs/SDVX/
    Results/      result-screen photos, named as in Studio/Training/labels/sdvx_labels.json
    Backgrounds/  any photos without a result screen (reflections, artwork, surroundings)
    Negatives/    SOUND VOLTEX screens that are not result screens
```

To add photos, put them in `Studio/Inputs/SDVX/Results/`, box the fields in Studio's SOUND VOLTEX
workspace (at least 8 per photo, drawn like the existing labels), and
add their numbers to `Studio/Training/labels/sdvx_numbers.json`. The boxes only serve to fit the
layout in `Studio/Training/scripts/sdvx_layout.py`, which mirrors `SDVXResultLayout.swift`. Photos
without numbers still train the detector. Photos listed under `sdvx.validation` in
`Studio/Training/schema.yaml` are kept out of training.

Run from `Studio/Training/`:

```sh
uv run python scripts/sdvx_synthesize.py --target digits
uv run python scripts/sdvx_train.py --target digits
uv run python scripts/sdvx_synthesize.py --target results
uv run python scripts/sdvx_train.py --target results
```

`sdvx_train.py` exports to `Studio/Outputs/`; copy both packages into
`Apple/DJDX/Games/SOUND VOLTEX/Sessions/Models/`.

#### Play-style classifier & Sessions evaluation

Photos, source URLs, manifests and crops stay under the gitignored
`Studio/Inputs/Sessions/` folder. All scripts run offline once dependencies are
installed.

##### Train `IIDXPlayStyleClassifier`

Place upright PNG crops in `Studio/Inputs/Sessions/train/{SP,DP,unknown}/`. With the
`notes_count` box height as 1 unit, take a square 1.8 units wide centered 0.5
units left of the box's left edge at its vertical midpoint. Use adjacent text,
numbers and background for `unknown`. Keep all crops from a given photo in the
same split.

Run from `Studio/Training/`:

```sh
uv run python scripts/train_play_style.py \
  ../Inputs/Sessions/train \
  ../Outputs/IIDXPlayStyleClassifier.mlpackage
```

##### Build the local song catalog

Generate `charts.tsv` from saved BEMANIWiki HTML pages. Each `--edition` takes
the returning song list, returning note counts and new song list in that order.
Pass the newest edition first; additional editions supply fallback titles for
historical results. No artist metadata is required.

Run from `Studio/Training/`:

```sh
uv run python scripts/build_session_catalog.py \
  --edition old-songs.html old-notes.html new-songs.html \
  ../Inputs/Sessions/charts.tsv
```

##### Evaluate the Apple reader

Run the local benchmark on macOS from `Studio/Training/` with Xcode installed:

```sh
scripts/evaluate_sessions.sh ../Inputs/Sessions/all.tsv
```

The script compiles all four Apple `.mlpackage` models into a temporary
directory and runs the production Swift reader, parser and recovery logic.

The manifest is headerless TSV with four columns per photo: `split`, image path
relative to the manifest, layout (`SP 1P`, `SP 2P`, `DP` or `-`) and integer EX
score (or `-` to count an unreadable field as a miss). Keep these sibling files
beside the manifest:

* `charts.tsv` — song title followed by 9 difficulty numbers (SP B/N/H/A/L,
  DP N/H/A/L) and 9 note counts in the same order (`0` when unavailable).
* `records.json` — maps image paths to arrays of
  `[layout, title, level, difficulty, clear, grade, EX, miss, PGREAT, GREAT, GOOD, BAD, POOR]`
  (JSON numbers for counts, `null` for obscured fields, or `{}` for layout + EX
  evaluation only).
* `artists.json` *(optional)* — maps titles to artist strings to simulate
  imported play data.

Layout and EX must both match, including the parsed SP/DP mode. Complete records
also require a matched song and every labeled field to agree (partial records
are counted separately). Keep training and development splits separate from
unseen photos. Live frame accumulation is outside this test.

#### Files

| Path | Purpose |
|---|---|
| `Studio/Training/schema.yaml` | Classes, training hyperparameters, splits and Core ML export config. |
| `Studio/Training/pyproject.toml` / `setup.sh` / `uv.lock` | Python 3.13 environment managed by `uv`. |
| `Studio/Training/scripts/_common.py` | Shared paths, schema loading, EXIF-upright image loading, device selection. |
| `Studio/Training/scripts/predict.py` | Pre-label photos with a trained detector → `Studio/Outputs/predictions.json`. |
| `Studio/Training/scripts/prepare_dataset.py` | Build YOLO datasets (`--target results\|digits`) and optional crops. |
| `Studio/Training/scripts/prepare_djlevel_dataset.py` | Build `rank_classifier_data/` from `Studio/Training/labels/djlevel_labels.json`. |
| `Studio/Training/scripts/train_detector.py` | Train the result or digit detector (`--target results\|digits`). |
| `Studio/Training/scripts/train_rank_classifier.py` | Train the rank classifier (`--target rank`). |
| `Studio/Training/scripts/train_play_style.py` | Train and export `IIDXPlayStyleClassifier.mlpackage`. |
| `Studio/Training/scripts/export_coreml.py` | Export YOLO `.pt` weights to `.mlpackage` in `Studio/Outputs/`. |
| `Studio/Training/scripts/promote_coreml.py` | Promote a staged `-eval` `.mlpackage` to its production name. |
| `Studio/Training/scripts/sdvx_layout.py` | SOUND VOLTEX field positions, digit slots and photo alignment. |
| `Studio/Training/scripts/sdvx_synthesize.py` | Render SOUND VOLTEX training scenes (`--target results\|digits`). |
| `Studio/Training/scripts/sdvx_train.py` | Train and export the SOUND VOLTEX models (`--target results\|digits`). |
| `Studio/Training/scripts/build_session_catalog.py` | Parse local BEMANIWiki HTML into `charts.tsv`. |
| `Studio/Training/scripts/evaluate_sessions.sh` / `.swift` | Compile Apple models and benchmark the production Swift reader. |
| `Studio/Training/scripts/utilities/` | Legacy and one-off helpers (tkinter labeller, OCR seeders, eval tools). |
| `Studio/Training/labels/` | Tracked JSON label files (`labels.json`, `djlevel_labels.json`, `digit_labels.json`, `sdvx_labels.json`, `sdvx_numbers.json`, `exclude.json`). |
| `Studio/Inputs/` | Gitignored source photos, crops and evaluation sets. |
| `Studio/Outputs/` | Gitignored `.mlpackage` artefacts, crops, previews and Studio app. |
