#!/usr/bin/env python3
import json
import pathlib

root = pathlib.Path(__file__).resolve().parent.parent
catalog = json.loads((root.parent / "Apple/Shared/Localizable.xcstrings").read_text(encoding="utf-8"))
extra = json.loads((root / "tools/strings-extra.json").read_text(encoding="utf-8"))
excluded = ("Sessions.", "Lamp.", "Rewind.", "Intents.", "Widget.", "ICloudBackup.", "Alert.ICloudBackup.", "Tips.",
            "Backup.", "Alert.Backup.", "Activity.", "Migration.", "Calendar.")
locales = ["en", "ja", "zh-Hant"]


def value(entry, locale):
    localization = entry.get("localizations", {}).get(locale)
    if not localization:
        return None
    if "stringUnit" in localization:
        return localization["stringUnit"]["value"]
    plural = localization.get("variations", {}).get("plural", {})
    unit = plural.get("other") or next(iter(plural.values()), None)
    return unit["stringUnit"]["value"] if unit else None


for locale in locales:
    strings = {}
    for key, entry in catalog["strings"].items():
        if not key.strip() or key.startswith(excluded):
            continue
        text = value(entry, locale)
        if text is not None:
            strings[key] = text
    for key, entry in extra.items():
        if locale in entry:
            strings[key] = entry[locale]
    path = root / "assets/strings" / f"{locale}.json"
    path.write_text(json.dumps(dict(sorted(strings.items())), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(locale, len(strings))
