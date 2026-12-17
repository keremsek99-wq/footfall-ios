"""Static Bricolage Grotesque cuts for the app, from the variable font in Brand/fonts (OFL).

iOS reads a variable font's default instance only, so each size range gets its own file:
Display (96 pt optical size) for clocks and hero lines, Title (32 pt) for screen titles.
Run: python3 scripts/make_fonts.py
"""
from pathlib import Path

from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

SOURCE = Path("Brand/fonts/BricolageGrotesque.ttf")
CUTS = {
    "Display": {"opsz": 96, "wght": 800, "wdth": 100},
    "Title": {"opsz": 32, "wght": 800, "wdth": 100},
}


def name_font(font: TTFont, cut: str) -> None:
    family = f"Bricolage Grotesque {cut}"
    postscript = f"BricolageGrotesque-{cut}"
    table = font["name"]
    for record in list(table.names):
        if record.nameID in (1, 2, 3, 4, 6, 16, 17, 25):
            table.removeNames(nameID=record.nameID)
    for name_id, value in ((1, family), (2, "Regular"), (3, f"{postscript};static"),
                           (4, family), (6, postscript)):
        table.setName(value, name_id, 3, 1, 0x409)
        table.setName(value, name_id, 1, 0, 0)
    font["OS/2"].usWeightClass = 800


for cut, axes in CUTS.items():
    font = TTFont(SOURCE)
    static = instantiateVariableFont(font, axes, updateFontNames=False)
    for tag in ("STAT", "MVAR", "HVAR", "avar"):
        if tag in static:
            del static[tag]
    name_font(static, cut)
    out = SOURCE.with_name(f"BricolageGrotesque-{cut}.ttf")
    static.save(out)
    print(out, out.stat().st_size)
