import argparse
import html
import re
import unicodedata
from pathlib import Path


def rows(path):
    document = path.read_text(encoding="utf-8")
    document = re.sub(r'<a\b[^>]*class="note_super"[^>]*>.*?</a>', "", document, flags=re.S)
    for row in re.findall(r"<tr\b[^>]*>(.*?)</tr>", document, re.S | re.I):
        cells = re.findall(r"<td\b[^>]*>(.*?)</td>", row, re.S | re.I)
        if 10 <= len(cells) <= 13:
            yield [" ".join(html.unescape(re.sub("<[^>]*>", "", cell)).split()) for cell in cells]


def numbers(cells):
    return [int(match[0]) if (match := re.search(r"[0-9]+", cell)) else 0 for cell in cells]


def catalog(levels, notes, latest):
    new_rows = list(rows(latest))
    new_levels = [row for row in new_rows if len(row) == 13 and 0 < max(numbers(row[:9])) <= 12]
    counts = {unicodedata.normalize("NFKC", row[0]): numbers(row[1:10]) for row in rows(notes)}
    titles = {row[11] for row in new_levels}
    new_counts = {row[0]: numbers(row[1:10]) for row in new_rows if row[0] in titles}
    if not counts or not new_counts:
        raise ValueError("Missing chart or note-count tables")
    counts.update(new_counts)
    songs = {}
    for row in [*rows(levels), *new_levels]:
        if len(row) != 13:
            continue
        difficulty = numbers(row[:9])
        title = re.split(r"\[(?:SP|DP)?[BNHAL]\]", row[11])[0].strip()
        if title and 0 < max(difficulty) <= 12:
            key = unicodedata.normalize("NFKC", title)
            songs[title] = difficulty + counts.get(title, counts.get(key, [0] * 9))
    if not songs.keys() - titles:
        raise ValueError("Missing returning songs")
    return songs


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--edition", nargs=3, action="append", type=Path, required=True,
                        metavar=("OLD_SONGS", "OLD_NOTES", "NEW_SONGS"))
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    songs = {}
    for edition in args.edition:
        for title, chart in catalog(*edition).items():
            songs.setdefault(unicodedata.normalize("NFKC", title), (title, chart))
    with args.output.open("w", encoding="utf-8") as output:
        for title, values in songs.values():
            print(title, *values, sep="\t", file=output)


if __name__ == "__main__":
    main()
