"""Add or replace strings in a String Catalog without reordering or reformatting it.

Usage: python3 scripts/add_strings.py Upright/Localizable.xcstrings strings.json
strings.json: {"English key": {"tr": "...", "de": "...", "fr": "...", "es": "...", "ja": "..."}}
A key that exists gets its translations replaced; a new key is placed in alphabetical position.
"""
import json
import sys
from pathlib import Path

catalog_path, new_path = Path(sys.argv[1]), Path(sys.argv[2])
catalog = json.loads(catalog_path.read_text())
new = json.loads(new_path.read_text())
items = list(catalog["strings"].items())
keys = [k for k, _ in items]
for key, langs in new.items():
    entry = {"localizations": {lang: {"stringUnit": {"state": "translated", "value": text}}
                               for lang, text in sorted(langs.items())}}
    if key in keys:
        items[keys.index(key)] = (key, entry)
    else:
        index = next((i for i, (k, _) in enumerate(items) if k.lower() > key.lower()), len(items))
        items.insert(index, (key, entry))
        keys.insert(index, key)
catalog["strings"] = dict(items)
catalog_path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2, separators=(",", ": ")) + "\n")
print(f"{len(new)} strings written")
