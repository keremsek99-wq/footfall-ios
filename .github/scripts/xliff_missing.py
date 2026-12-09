"""Lists the trans-units in an Xcode XLIFF export that have no target text.

Usage: python3 xliff_missing.py <folder with .xcloc or .xliff files>
Prints "language<TAB>file<TAB>source" per missing unit and a count per file.
"""
import pathlib
import sys
import xml.etree.ElementTree as ET

NS = {"x": "urn:oasis:names:tc:xliff:document:1.2"}


def main(root: str) -> None:
    total = 0
    for path in sorted(pathlib.Path(root).rglob("*.xliff")):
        tree = ET.parse(path)
        for file in tree.getroot().findall("x:file", NS):
            original = file.get("original", "")
            language = file.get("target-language", "?")
            missing = 0
            for unit in file.iter("{urn:oasis:names:tc:xliff:document:1.2}trans-unit"):
                source = unit.find("x:source", NS)
                target = unit.find("x:target", NS)
                if target is None or not (target.text or "").strip():
                    missing += 1
                    print(f"{language}\t{original}\t{(source.text or '') if source is not None else ''}")
            total += missing
            print(f"# {language} {original}: {missing} without a translation", file=sys.stderr)
    print(f"# total without a translation: {total}", file=sys.stderr)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
