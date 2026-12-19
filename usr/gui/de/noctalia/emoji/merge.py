import json
import sys


def load(path):
    with open(path, encoding="utf-8") as file:
        return json.load(file)


native, emojis, glyphs, latex = map(load, sys.argv[1:])
entries = {row["emoji"]: row for row in native}
categories = {
    "Smileys & Emotion": "people", "People & Body": "people",
    "Animals & Nature": "animals", "Food & Drink": "food",
    "Travel & Places": "travel", "Activities": "activity", "Objects": "objects",
    "Symbols": "symbols", "Flags": "flags",
}
for char, info in emojis.items():
    if char not in entries:
        entries[char] = {"emoji": char, "name": info["name"], "category": categories[info["group"]]}

# Keep the first display name; index other Nerd Font names for the same glyph as aliases.
for name, char in [(k, v["char"]) for k, v in glyphs.items() if k != "METADATA"]:
    if char not in entries:
        entries[char] = {"emoji": char, "name": name, "category": "symbols"}
    elif name != entries[char]["name"]:
        entries[char].setdefault("keywords", []).append(name)

# Separate TeX names let an exact command outrank longer commands in Noctalia.
rows = list(entries.values())
rows += [
    {"emoji": row["icon"], "name": row["name"], "category": "symbols"}
    for row in latex
]
json.dump(rows, sys.stdout, ensure_ascii=False, separators=(",", ":"))
