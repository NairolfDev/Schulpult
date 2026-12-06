#!/usr/bin/env python3
"""Adds or updates strings in lib/l10n/app_de.arb and app_en.arb.

Usage: python3 tool/l10n_add.py strings.json

strings.json maps keys to {"de": "...", "en": "...", "ph": {"name": "String"|"int"|...}}.
Placeholder types are written to the German template (the English file
inherits them). Existing keys are overwritten in place, new keys appended.
"""
import json
import sys
from collections import OrderedDict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "lib" / "l10n"


def load(path: Path) -> "OrderedDict[str, object]":
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=OrderedDict)


def save(path: Path, data: "OrderedDict[str, object]") -> None:
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> None:
    entries = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    de_path, en_path = ROOT / "app_de.arb", ROOT / "app_en.arb"
    de, en = load(de_path), load(en_path)
    for key, value in entries.items():
        de[key] = value["de"]
        en[key] = value["en"]
        placeholders = value.get("ph")
        if placeholders:
            de["@" + key] = {
                "placeholders": {name: {"type": kind} for name, kind in placeholders.items()}
            }
        elif "@" + key in de and not placeholders:
            pass
    save(de_path, de)
    save(en_path, en)
    print(f"{len(entries)} strings written")


if __name__ == "__main__":
    main()
