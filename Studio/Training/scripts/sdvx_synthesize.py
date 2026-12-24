"""Render SOUND VOLTEX training scenes from labelled result-screen photos."""
import argparse
import os
import random
import shutil
import sys
from multiprocessing import Pool
from pathlib import Path

import cv2
import numpy as np
from _common import IMAGE_SUFFIXES, OUTPUT_DIR, load_schema, load_upright
from sdvx_layout import (
    BACKGROUNDS_DIR,
    BOXES_FILE,
    NEGATIVES_DIR,
    PHOTOS_DIR,
    SLOTS,
    digits,
    homography,
    load_labels,
    project,
    quad,
    split,
    styles,
)

RESULTS_DATASET = OUTPUT_DIR / "sdvx_dataset"
DIGITS_DATASET = OUTPUT_DIR / "sdvx_digits"
CANVAS = (-90, -1130, 1260, 2020)
TABLE = (20, -310, 1040, 550)
TABLE_SCALE = 2.0
BLANK = 10

LABELS_VARIABLE = "SDVX_LABELS"
BOXES, NUMBERS = load_labels(Path(os.environ.get(LABELS_VARIABLE, BOXES_FILE)))
TRAIN, VALIDATION = split(BOXES)
_photos, _tables, _patches = {}, {}, {}


def files(folder):
    if not folder.exists():
        return []
    return sorted(p for p in folder.iterdir() if p.suffix.lower() in IMAGE_SUFFIXES)


BACKGROUNDS, NEGATIVES = files(BACKGROUNDS_DIR), files(NEGATIVES_DIR)


def read(path, limit=1600):
    image = cv2.cvtColor(np.asarray(load_upright(path)), cv2.COLOR_RGB2BGR)
    scale = limit / max(image.shape[:2])
    if scale >= 1:
        return image
    return cv2.resize(image, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA)


def warp(image, matrix, area, scale, flags):
    x, y, w, h = area
    shift = np.array([[scale, 0, -x * scale], [0, scale, -y * scale], [0, 0, 1.0]])
    size = (int(w * scale), int(h * scale))
    return cv2.warpPerspective(image, shift @ np.linalg.inv(matrix), size, flags=flags)


def photo(name):
    if name not in _photos:
        image = read(PHOTOS_DIR / name, limit=100_000)
        matrix, layout = homography(BOXES[name], image.shape[1::-1])
        flat = warp(image, matrix, CANVAS, 1.0, cv2.INTER_CUBIC)
        mask = warp(np.full(image.shape[:2], 255, np.uint8), matrix, CANVAS, 1.0, cv2.INTER_NEAREST)
        _photos[name] = (layout, flat, mask)
    return _photos[name]


def background(rng, w, h):
    if not BACKGROUNDS:
        return np.full((int(h), int(w), 3), rng.randrange(90), np.uint8)
    image = read(rng.choice(BACKGROUNDS))
    height, width = image.shape[:2]
    crop_w = min(width, height * w / h) * rng.uniform(0.4, 1.0)
    crop_h = crop_w * h / w
    x, y = rng.uniform(0, width - crop_w), rng.uniform(0, height - crop_h)
    crop = image[int(y):int(y + crop_h) + 1, int(x):int(x + crop_w) + 1]
    return cv2.resize(crop, (int(w), int(h)))


def region(x, y, w, h):
    left, top = int(x - CANVAS[0]), int(y - CANVAS[1])
    return slice(top, top + int(h)), slice(left, left + int(w))


def relight(patch, target):
    gain = (target.reshape(-1, 3).mean(0) + 8) / (patch.reshape(-1, 3).mean(0) + 8)
    return np.clip(patch * np.clip(gain, 0.6, 1.6), 0, 255).astype(np.uint8)


def screen(rng, names):
    layout, flat, mask = photo(rng.choice(names))
    flat, mask = flat.copy(), mask.copy()
    if rng.random() >= 0.75:
        return layout, flat, mask
    donors = [name for name in names if photo(name)[0].keys() == layout.keys()]

    def swap(rect, chance):
        if rng.random() >= chance:
            return
        _, other, other_mask = photo(rng.choice(donors))
        area = region(*rect)
        if (other_mask[area] > 0).all():
            flat[area] = relight(other[area], flat[area])
            mask[area] = 255

    def cover(rect):
        area = region(*rect)
        flat[area] = background(rng, rect[2], rect[3])
        mask[area] = 255

    for name, rect in layout.items():
        if name in ("score_now", "ex_score", "max_chain", "rate_value") or name.split("_")[0] in (
            "chip", "long", "tsumami", "early", "late", "total"
        ):
            swap(rect, 0.6)
    swap((250, -246, 560, 44), 0.6)
    swap((320, -206, 480, 84), 0.6)
    swap((30, -300, 190, 58), 0.4)
    swap((740, -16, 275, 30), 0.5)
    swap((830, -260, 240, 240), 0.4)
    if rng.random() < 0.8:
        cover((42, -245, 204, 228))
    if rng.random() < 0.7:
        cover((0, -1130, 1080, 826))
    if rng.random() < 0.6:
        cover((0, 235, 1080, 620))
    elif rng.random() < 0.3:
        mask[region(0, 235, 1080, 650)] = 0
    return layout, flat, mask


def degrade(rng, image):
    h, w = image.shape[:2]
    out = image.astype(np.float32)
    if rng.random() < 0.5:
        reflection = cv2.GaussianBlur(background(rng, w, h), (0, 0), rng.uniform(2, 14))
        out += reflection.astype(np.float32) * rng.uniform(0.05, 0.4)
    for _ in range(rng.choice([0, 0, 1, 2, 3])):
        glare = np.zeros((h // 4, w // 4), np.float32)
        center = (rng.randrange(w // 4), rng.randrange(h // 4))
        axes = (rng.randint(4, max(5, w // 14)), rng.randint(3, max(4, w // 20)))
        cv2.ellipse(glare, center, axes, rng.uniform(0, 180), 0, 360, 1, -1)
        glare = cv2.resize(cv2.GaussianBlur(glare, (0, 0), rng.uniform(3, 20)), (w, h))
        tint = np.array([rng.uniform(0.8, 1) for _ in range(3)], np.float32)
        out += glare[..., None] * rng.uniform(80, 320) * tint
    out *= rng.uniform(0.45, 1.45) * np.array([rng.uniform(0.8, 1.2) for _ in range(3)], np.float32)
    out = 255 * np.power(np.clip(out / 255, 0, 1), rng.uniform(0.65, 1.5))
    if rng.random() < 0.2:
        ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
        angle, frequency = rng.uniform(0, 3.14), rng.uniform(0.3, 1.8)
        moire = np.sin((xs * np.cos(angle) + ys * np.sin(angle)) * frequency)
        out += moire[..., None] * rng.uniform(3, 14)
    image = np.clip(out, 0, 255).astype(np.uint8)
    blur = rng.random()
    if blur < 0.35:
        image = cv2.GaussianBlur(image, (0, 0), rng.uniform(0.4, 1.8))
    elif blur < 0.55:
        size = rng.randint(3, 11)
        kernel = np.zeros((size, size), np.float32)
        kernel[size // 2] = 1 / size
        turn = cv2.getRotationMatrix2D((size / 2 - 0.5, size / 2 - 0.5), rng.uniform(0, 180), 1)
        kernel = cv2.warpAffine(kernel, turn, (size, size))
        image = cv2.filter2D(image, -1, kernel / max(kernel.sum(), 1e-3))
    if rng.random() < 0.45:
        scale = rng.uniform(0.4, 0.9)
        small = cv2.resize(image, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA)
        image = cv2.resize(small, (w, h), interpolation=cv2.INTER_LINEAR)
    if rng.random() < 0.4:
        noise = np.random.default_rng(rng.randrange(1 << 30)).normal(0, rng.uniform(2, 14), image.shape)
        image = np.clip(image + noise, 0, 255).astype(np.uint8)
    return image


def negative(rng):
    pool = NEGATIVES if NEGATIVES and (rng.random() < 0.6 or not BACKGROUNDS) else BACKGROUNDS
    image = read(rng.choice(pool))
    scale = 1280 / max(image.shape[:2])
    image = cv2.resize(image, None, fx=scale, fy=scale)
    return degrade(rng, image) if rng.random() < 0.6 else image


def scene(rng, names, classes):
    layout, flat, mask = screen(rng, names)
    width, height = (960, 1280) if rng.random() < 0.8 else rng.choice([(1280, 960), (720, 1280), (1100, 1280)])
    if rng.random() < 0.75:
        screen_w = min(width, height * rng.uniform(0.5, 0.95)) * rng.uniform(0.55, 1.15)
    else:
        screen_w = width * rng.uniform(0.35, 1.5)
    scale = screen_w / 1080
    angle = np.deg2rad(rng.gauss(0, 4) if rng.random() < 0.8 else rng.uniform(-14, 14))
    turn = np.array([[np.cos(angle), -np.sin(angle)], [np.sin(angle), np.cos(angle)]]) * scale
    center = (width / 2 + rng.gauss(0, 0.07) * width, height / 2 + rng.gauss(0, 0.08) * height)
    source = quad((0, -300, 1080, 530))
    stretched = (source - np.float32([540, rng.uniform(-250, 60)])) * [1, rng.uniform(0.92, 1.1)]
    jitter = rng.choice([0.01, 0.025, 0.05]) * screen_w
    target = np.float32([[x + rng.uniform(-jitter, jitter), y + rng.uniform(-jitter, jitter) * 0.7]
                         for x, y in stretched @ turn.T + center])
    matrix = cv2.getPerspectiveTransform(source, target)
    place = matrix @ np.array([[1, 0, CANVAS[0]], [0, 1, CANVAS[1]], [0, 0, 1.0]])
    flags = cv2.INTER_AREA if scale < 0.7 else cv2.INTER_LINEAR
    image = cv2.warpPerspective(flat, place, (width, height), flags=flags)
    alpha = cv2.warpPerspective(mask, place, (width, height), flags=cv2.INTER_LINEAR)[..., None] / 255.0
    behind = cv2.GaussianBlur(background(rng, width, height), (0, 0), rng.uniform(1, 8)) * rng.uniform(0.05, 0.8)
    image = degrade(rng, (image * alpha + behind * (1 - alpha)).astype(np.uint8))
    lines = []
    for name, rect in layout.items():
        corners = project(quad(rect), matrix)
        (left, top), (right, bottom) = corners.min(0), corners.max(0)
        x0, y0, x1, y1 = max(left, 0), max(top, 0), min(right, width), min(bottom, height)
        if x1 <= x0 or y1 <= y0 or (x1 - x0) * (y1 - y0) < 0.6 * (right - left) * (bottom - top):
            continue
        lines.append(f"{classes.index(name)} {(x0 + x1) / 2 / width:.6f} {(y0 + y1) / 2 / height:.6f} "
                     f"{(x1 - x0) / width:.6f} {(y1 - y0) / height:.6f}")
    return image, lines


def write_scene(job):
    index, part, classes = job
    cv2.setNumThreads(1)
    rng = random.Random(index * 7919 + (part == "val"))
    if (BACKGROUNDS or NEGATIVES) and rng.random() < 0.14:
        image, lines = negative(rng), []
    else:
        image, lines = scene(rng, TRAIN if part == "train" else VALIDATION, classes)
    quality = [cv2.IMWRITE_JPEG_QUALITY, rng.randint(35, 95)]
    cv2.imwrite(str(RESULTS_DATASET / "images" / part / f"{index:05d}.jpg"), image, quality)
    (RESULTS_DATASET / "labels" / part / f"{index:05d}.txt").write_text("\n".join(lines))


def slots(name, value, rect):
    for style in styles(name):
        (x, pitch, y), count, _ = SLOTS[style]
        text = digits(style, value)
        for index in range(count):
            digit = int(text[-1 - index]) if index < len(text) else BLANK
            yield style, index, digit, rect[0] + x - pitch * index, rect[1] + y


def glyph_area(style, x, y):
    (_, pitch, _), _, height = SLOTS[style]
    left = round((x - pitch / 2 - TABLE[0]) * TABLE_SCALE)
    top = round((y - height / 2 - TABLE[1]) * TABLE_SCALE)
    return (slice(top, top + int(height * TABLE_SCALE)), slice(left, left + int(pitch * TABLE_SCALE)))


def table(name):
    if name not in _tables:
        image = read(PHOTOS_DIR / name, limit=100_000)
        matrix, layout = homography(BOXES[name], image.shape[1::-1])
        flat = warp(image, matrix, TABLE, TABLE_SCALE, cv2.INTER_CUBIC)
        _tables[name] = (flat, {key: (value, layout[key]) for key, value in NUMBERS[name].items()})
    return _tables[name]


def patches(names):
    if not _patches:
        for name in names:
            flat, numbers = table(name)
            for key, (value, rect) in numbers.items():
                for style, _, digit, x, y in slots(key, value, rect):
                    _patches.setdefault((style, digit), []).append(flat[glyph_area(style, x, y)].copy())
    return _patches


def shuffle_digits(rng, flat, numbers, bank):
    truth = {}
    mix = rng.random() < 0.8
    for key, (value, rect) in numbers.items():
        lengths = {style: len(digits(style, value)) for style in styles(key)}
        if mix and "small" in lengths:
            lengths["small"] = rng.choices([1, 2, 3, 4], [0.3, 0.25, 0.25, 0.2])[0]
        elif mix and "ex" in lengths:
            lengths["ex"] = rng.choice([4, 4, 5])
        for style, index, digit, x, y in slots(key, value, rect):
            wanted = rng.randrange(10) if index < lengths[style] else BLANK
            if mix and (style, wanted) in bank:
                patch = rng.choice(bank[style, wanted])
                area = glyph_area(style, x, y)
                if patch.shape == flat[area].shape:
                    flat[area] = np.clip(patch * rng.uniform(0.85, 1.15), 0, 255)
                    digit = wanted
            truth.setdefault((key, style), [BLANK] * 5)[index] = digit
    return truth


def digit_crops(job):
    index, part = job
    cv2.setNumThreads(1)
    rng = random.Random(index * 104729 + (part == "val"))
    names = [name for name in (TRAIN if part == "train" else VALIDATION) if NUMBERS.get(name)]
    flat, numbers = table(rng.choice(names))
    flat = flat.copy()
    truth = shuffle_digits(rng, flat, numbers, patches(names))
    _, _, width, height = TABLE
    scale = np.exp(rng.uniform(np.log(0.42), np.log(1.7)))
    size = (int(width * scale * 1.08) + 40, int(height * scale * 1.1) + 40)
    jitter = rng.choice([0.01, 0.03, 0.06]) * width * scale
    angle = np.deg2rad(rng.gauss(0, 4))
    turn = np.float32([[np.cos(angle), -np.sin(angle)], [np.sin(angle), np.cos(angle)]])
    target = quad((20, 20, width * scale, height * scale))
    center = target.mean(0)
    target = np.float32((target - center) @ turn.T + center + [
        [rng.uniform(-jitter, jitter), rng.uniform(-jitter, jitter) * 0.6] for _ in range(4)
    ])
    matrix = cv2.getPerspectiveTransform(quad(TABLE), target)
    place = cv2.getPerspectiveTransform(quad((0, 0, width * TABLE_SCALE, height * TABLE_SCALE)), target)
    flags = cv2.INTER_AREA if scale < TABLE_SCALE * 0.6 else cv2.INTER_LINEAR
    image = cv2.warpPerspective(flat, place, size, flags=flags)
    if rng.random() < 0.8:
        image = degrade(rng, image)
    if rng.random() < 0.6:
        quality = [cv2.IMWRITE_JPEG_QUALITY, rng.randint(40, 92)]
        image = cv2.imdecode(cv2.imencode(".jpg", image, quality)[1], cv2.IMREAD_COLOR)
    error = rng.choice([1.5, 3, 5])
    shift_x, shift_y = rng.gauss(0, error), rng.gauss(0, error * 0.6)
    crops, targets = [], []
    for (key, style), digit_truth in truth.items():
        (x, pitch, y), count, _ = SLOTS[style]
        left = numbers[key][1][0] + x - 5 * pitch + shift_x + rng.gauss(0, 1.2)
        top = numbers[key][1][1] + y - 0.75 * pitch + shift_y + rng.gauss(0, 0.8)
        grow = rng.uniform(-0.025, 0.025) * 6 * pitch
        area = (left - grow, top - grow / 4, 6 * pitch + 2 * grow, 1.5 * pitch + grow / 2)
        crop = cv2.getPerspectiveTransform(project(quad(area), matrix), quad((0, 0, 192, 48)))
        crop = cv2.warpPerspective(image, crop, (192, 48), flags=cv2.INTER_LINEAR)
        crops.append(cv2.cvtColor(crop, cv2.COLOR_BGR2GRAY))
        targets.append(digit_truth[:count] + [-1 if style in ("high", "low") else BLANK] * (5 - count))
    return np.stack(crops), np.array(targets, np.int64)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target", choices=["results", "digits"], required=True)
    parser.add_argument("--train", type=int)
    parser.add_argument("--val", type=int)
    parser.add_argument("--workers", type=int, default=max(1, (os.cpu_count() or 2) - 2))
    parser.add_argument("--labels", type=Path, help="use another boxes file, such as a subset staged by Studio")
    args = parser.parse_args()
    if args.labels and os.environ.get(LABELS_VARIABLE) != str(args.labels):
        os.environ[LABELS_VARIABLE] = str(args.labels)
        os.execv(sys.executable, [sys.executable, *sys.argv])
    schema = load_schema()["sdvx"]
    counts = schema["scenes"][args.target]
    jobs = {"train": args.train or counts["train"], "val": args.val or counts["val"]}
    print(f"{len(TRAIN)} training and {len(VALIDATION)} validation photos, "
          f"{len(BACKGROUNDS)} backgrounds, {len(NEGATIVES)} negatives")

    if args.target == "digits":
        DIGITS_DATASET.mkdir(parents=True, exist_ok=True)
        with Pool(args.workers) as pool:
            for part, count in jobs.items():
                parts = pool.map(digit_crops, [(index, part) for index in range(count)], chunksize=10)
                crops = np.concatenate([crop for crop, _ in parts])
                np.savez(DIGITS_DATASET / f"{part}.npz", crops=crops,
                         digits=np.concatenate([truth for _, truth in parts]))
                print(f"{part}: {len(crops)} number crops")
        return

    classes = schema["classes"]
    shutil.rmtree(RESULTS_DATASET, ignore_errors=True)
    for part in jobs:
        for kind in ("images", "labels"):
            (RESULTS_DATASET / kind / part).mkdir(parents=True)
    with Pool(args.workers) as pool:
        work = [(index, part, classes) for part, count in jobs.items() for index in range(count)]
        for _ in pool.imap_unordered(write_scene, work, chunksize=20):
            pass
    names = "".join(f"  {index}: {name}\n" for index, name in enumerate(classes))
    (RESULTS_DATASET / "dataset.yaml").write_text(
        f"path: {RESULTS_DATASET}\ntrain: images/train\nval: images/val\nnames:\n{names}"
    )
    print(f"{len(work)} scenes in {RESULTS_DATASET}")


if __name__ == "__main__":
    main()
