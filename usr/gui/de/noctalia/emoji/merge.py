import json
import sys


def load(path):
    with open(path, encoding="utf-8") as file:
        return json.load(file)


native, emojis, glyphs = map(load, sys.argv[1:])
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
for name, info in glyphs.items():
    if name == "METADATA":
        continue
    char = info["char"]
    if char not in entries:
        entries[char] = {"emoji": char, "name": name, "category": "symbols"}
    elif name != entries[char]["name"]:
        entries[char].setdefault("keywords", []).append(name)

json.dump(list(entries.values()), sys.stdout, ensure_ascii=False, separators=(",", ":"))
