# DJDX PEAK — Model Training

Trains and evaluates the Core ML models used by DJDX Sessions
(`Apple/DJDX/Games/{beatmania IIDX,SOUND VOLTEX}/Sessions/Models/`) to extract
structured score data from photographs of result screens.

Inputs live in `../Inputs/` and generated artefacts (`.mlpackage` models, crops,
prediction previews) land in `../Outputs/` — both gitignored at `Studio/`, *not*
inside `Training/`.

```
../Inputs/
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

## Pipeline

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
`user_defined_metadata["classes_json"]`, and `schema.yaml` is the single source
of truth for classes, hyperparameters and dataset splits.

## Setup

Uses [uv](https://docs.astral.sh/uv/) with Python 3.13.

> Python is pinned to 3.13 because `coremltools` 9.0 only ships prebuilt wheels
> through 3.13; building from source on 3.14 omits the native blob serializers
> (`BlobWriter not loaded`).

```sh
cd Studio/Training
./setup.sh                      # runs `uv sync`
```

Run scripts with `uv run python scripts/<name>.py` and lint with
`uv run ruff check scripts/`.

## Training the YOLO models

### 1. Label

Label images in the macOS Studio app (`Studio/`), which writes to
`labels/labels.json`, `labels/djlevel_labels.json` and
`labels/digit_labels.json`.

To pre-label new photos with an existing detector:

```sh
uv run python scripts/predict.py IMG_1081.jpeg IMG_1156.jpeg
uv run python scripts/predict.py --next 5
```

This writes `../Outputs/predictions.json` in the same format as `labels.json`.

### 2. Prepare datasets

```sh
uv run python scripts/prepare_dataset.py --target results --emit-crops-to-outputs
uv run python scripts/prepare_djlevel_dataset.py
uv run python scripts/prepare_dataset.py --target digits
```

`--emit-crops-to-outputs` slices `DJLevels/` and `DigitDetector/` crops into
`../Outputs/crops/` so you can copy them into `../Inputs/` and label them in
Studio.

### 3. Train

```sh
uv run python scripts/train_detector.py --target results
uv run python scripts/train_rank_classifier.py --target rank
uv run python scripts/train_detector.py --target digits
```

Runs write to `models/<run-name>/weights/best.pt` along with loss curves and
confusion matrices. Device selection is automatic (`mps`, CUDA, or CPU) and
overridable with `--device`.

### 4. Export & promote

```sh
uv run python scripts/export_coreml.py
```

Writes `.mlpackage` files to `../Outputs/`. Pass `--only detector|rank|digits`
to export a single model, or `--{detector,rank,digits}-name <Name>` for staged
eval variants. Promote a staged `-eval` model with:

```sh
uv run python scripts/promote_coreml.py --eval-name <EvalName> --prod-name <ProdName>
```

## SOUND VOLTEX models

SOUND VOLTEX Sessions uses two models, both trained on scenes rendered from the
labelled photos, so a small set of photos covers many angles, exposures, blurs,
reflections and numbers:

* `SDVXResultDetector` (`YOLOv8n @ 640`): locates 27 fields. The app fits the known
  screen layout to them, which gives the panel's position even when some are missed.
* `SDVXDigitsClassifier` (`192 × 48` grayscale CNN): reads one straightened number as
  five right-aligned digits (`0–9` or `blank`, rightmost first).

```
../Inputs/SDVX/
    Results/      result-screen photos, named as in labels/sdvx_labels.json
    Backgrounds/  any photos without a result screen (reflections, artwork, surroundings)
    Negatives/    SOUND VOLTEX screens that are not result screens
```

To add photos, put them in `Results/`, box the fields in Studio's SOUND VOLTEX
workspace (at least 8 per photo, drawn like the existing labels), and
add their numbers to `labels/sdvx_numbers.json`. The boxes only serve to fit the
layout in `scripts/sdvx_layout.py`, which mirrors `SDVXResultLayout.swift`. Photos
without numbers still train the detector. Photos listed under `sdvx.validation` in
`schema.yaml` are kept out of training.

```sh
uv run python scripts/sdvx_synthesize.py --target digits
uv run python scripts/sdvx_train.py --target digits
uv run python scripts/sdvx_synthesize.py --target results
uv run python scripts/sdvx_train.py --target results
```

`sdvx_train.py` exports to `../Outputs/`; copy both packages into
`Apple/DJDX/Games/SOUND VOLTEX/Sessions/Models/`.

## Play-style classifier & Sessions evaluation

Photos, source URLs, manifests and crops stay under the gitignored
`../Inputs/Sessions/` folder. All scripts run offline once dependencies are
installed.

### Train `IIDXPlayStyleClassifier`

Place upright PNG crops in `../Inputs/Sessions/train/{SP,DP,unknown}/`. With the
`notes_count` box height as 1 unit, take a square 1.8 units wide centered 0.5
units left of the box's left edge at its vertical midpoint. Use adjacent text,
numbers and background for `unknown`. Keep all crops from a given photo in the
same split.

```sh
uv run python scripts/train_play_style.py \
  ../Inputs/Sessions/train \
  ../Outputs/IIDXPlayStyleClassifier.mlpackage
```

### Build the local song catalog

Generate `charts.tsv` from saved BEMANIWiki HTML pages. Each `--edition` takes
the returning song list, returning note counts and new song list in that order.
Pass the newest edition first; additional editions supply fallback titles for
historical results. No artist metadata is required.

```sh
uv run python scripts/build_session_catalog.py \
  --edition old-songs.html old-notes.html new-songs.html \
  ../Inputs/Sessions/charts.tsv
```

### Evaluate the Apple reader

Run the local benchmark on macOS from `Studio/Training` with Xcode installed:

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

## Files

| Path | Purpose |
|---|---|
| `schema.yaml` | Classes, training hyperparameters, splits and Core ML export config. |
| `pyproject.toml` / `setup.sh` / `uv.lock` | Python 3.13 environment managed by `uv`. |
| `scripts/_common.py` | Shared paths, schema loading, EXIF-upright image loading, device selection. |
| `scripts/predict.py` | Pre-label photos with a trained detector → `../Outputs/predictions.json`. |
| `scripts/prepare_dataset.py` | Build YOLO datasets (`--target results\|digits`) and optional crops. |
| `scripts/prepare_djlevel_dataset.py` | Build `rank_classifier_data/` from `labels/djlevel_labels.json`. |
| `scripts/train_detector.py` | Train the result or digit detector (`--target results\|digits`). |
| `scripts/train_rank_classifier.py` | Train the rank classifier (`--target rank`). |
| `scripts/train_play_style.py` | Train and export `IIDXPlayStyleClassifier.mlpackage`. |
| `scripts/export_coreml.py` | Export YOLO `.pt` weights to `.mlpackage` in `../Outputs/`. |
| `scripts/promote_coreml.py` | Promote a staged `-eval` `.mlpackage` to its production name. |
| `scripts/sdvx_layout.py` | SOUND VOLTEX field positions, digit slots and photo alignment. |
| `scripts/sdvx_synthesize.py` | Render SOUND VOLTEX training scenes (`--target results\|digits`). |
| `scripts/sdvx_train.py` | Train and export the SOUND VOLTEX models (`--target results\|digits`). |
| `scripts/build_session_catalog.py` | Parse local BEMANIWiki HTML into `charts.tsv`. |
| `scripts/evaluate_sessions.sh` / `.swift` | Compile Apple models and benchmark the production Swift reader. |
| `scripts/utilities/` | Legacy and one-off helpers (tkinter labeller, OCR seeders, eval tools). |
| `labels/` | Tracked JSON label files (`labels.json`, `djlevel_labels.json`, `digit_labels.json`, `sdvx_labels.json`, `sdvx_numbers.json`, `exclude.json`). |
| `../Inputs/` | Gitignored source photos, crops and evaluation sets. |
| `../Outputs/` | Gitignored `.mlpackage` artefacts, crops, previews and Studio app. |
