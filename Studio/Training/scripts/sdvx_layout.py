import json
import statistics

import cv2
import numpy as np
from _common import LABELS_DIR, RESULTS_DIR, load_schema

SDVX_DIR = RESULTS_DIR.parent / "SDVX"
PHOTOS_DIR = SDVX_DIR / "Results"
BACKGROUNDS_DIR = SDVX_DIR / "Backgrounds"
NEGATIVES_DIR = SDVX_DIR / "Negatives"
BOXES_FILE = LABELS_DIR / "sdvx_labels.json"
NUMBERS_FILE = LABELS_DIR / "sdvx_numbers.json"

# Same coordinates as SDVXResultLayout.swift: 1/1080 of the screen width, y = 0 at the judgment table.
TEXT_FIELDS = {
    "difficulty_label": (30, -300, 190, 58),
    "clear_type": (420, -243, 360, 38),
    "song_title": (324, -206, 476, 41),
    "song_artist": (384, -166, 416, 41),
    "rate_type": (746, -13, 190, 24),
    "rate_value": (938, -12, 72, 23),
}
SCORE_FIELDS = {
    "score_now": (364, -112, 290, 54),
    "ex_score": (452, -44, 100, 29),
    "max_chain": (262, 146, 98, 24),
}
NOTE_CENTERS = (41, 70, 100, 129)
TIMING_CENTERS = (29, 57, 87, 116, 145, 174, 204)

# (centre x of the last digit, pitch, centre y) inside the field, and the digit count and height.
SLOTS = {
    "small": ((76.0, 17.5, 12.5), 4, 19),
    "ex": ((86.5, 17.6, 14.5), 5, 22),
    "high": ((151.0, 41.0, 23.0), 4, 43),
    "low": ((276.0, 29.4, 30.5), 4, 31),
}


def fields(has_scritical):
    if has_scritical:
        notes = ("scritical", "critical", "near", "error")
        timing = ("early_error", "early_near", "early_critical", "total_scritical",
                  "late_critical", "late_near", "late_error")
    else:
        notes = ("critical", "near", "error", None)
        timing = (None, "early_error", "early_near", "total_critical", "late_near", "late_error", None)
    result = TEXT_FIELDS | SCORE_FIELDS
    if not has_scritical:
        del result["ex_score"]
    for name, center in zip(notes, NOTE_CENTERS, strict=True):
        if name is None:
            continue
        result[f"chip_{name}"] = (180, center - 13, 100, 26)
        if center == NOTE_CENTERS[0] or name == "error":
            result[f"long_{name}"] = (291, center - 13, 98, 26)
            result[f"tsumami_{name}"] = (400, center - 13, 96, 26)
    for name, center in zip(timing, TIMING_CENTERS, strict=True):
        if name is not None:
            result[name] = (686, center - 13, 92, 26)
    return result


def styles(field):
    return {"score_now": ("high", "low"), "ex_score": ("ex",)}.get(field, ("small",))


def digits(style, value):
    if style == "high":
        return str(value // 10_000)
    if style == "low":
        return f"{value % 10_000:04d}"
    return str(value)


def quad(rect):
    x, y, w, h = rect
    return np.float32([[x, y], [x + w, y], [x + w, y + h], [x, y + h]])


def project(points, matrix):
    return cv2.perspectiveTransform(np.float32([points]), matrix)[0]


def homography(boxes, size):
    width, height = size
    centers = {
        box["cls"]: ((box["x"] + box["w"] / 2) * width, (box["y"] + box["h"] / 2) * height)
        for box in boxes
    }
    layout = fields("total_scritical" in centers)
    names = [name for name in centers if name in layout]
    if len(names) < 8:
        raise ValueError("label at least 8 fields")
    source = np.float64([[layout[n][0] + layout[n][2] / 2, layout[n][1] + layout[n][3] / 2] for n in names])
    target = np.float64([centers[n] for n in names])
    unit, scale = max(size), statistics.pstdev(target[:, 0]) / statistics.pstdev(source[:, 0])
    points = target.copy()
    # Boxes are upright, so on a tilted screen their centres are not the projected field centres.
    for _ in range(4):
        matrix, _ = cv2.findHomography(source / 1000, points / unit, cv2.RANSAC, 6 * scale / unit)
        matrix = np.diag([unit, unit, 1.0]) @ matrix @ np.diag([1e-3, 1e-3, 1.0])
        corners = [project(quad(layout[name]), matrix) for name in names]
        points = target + project(source, matrix) - [(c.min(0) + c.max(0)) / 2 for c in corners]
    return matrix / matrix[2, 2], layout


def load_labels(path=BOXES_FILE):
    boxes = {name: items for name, items in json.loads(path.read_text()).items() if items}
    return boxes, json.loads(NUMBERS_FILE.read_text())


def split(boxes):
    held_out = set(load_schema()["sdvx"]["validation"])
    train = [name for name in sorted(boxes) if name not in held_out]
    validation = [name for name in sorted(boxes) if name in held_out]
    return train or validation, validation or train
