"""Art layers for the App Store screenshots (compose.py), rendered once to PNG with rsvg-convert.

The mascot drawing is the same as in Shared/Yorgan.swift and on the design canvas.
Run from the repo root: python3 Brand/app-store/art.py   (needs rsvg-convert; writes Brand/app-store/art/)
"""
import importlib.util
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "Brand/app-store/art"
# Store images are 1320 x 2868; the layout is drawn on a 430-wide grid.
S = 1320 / 430

NIGHT, NIGHT2, CARD, LINE = "#17142E", "#120F26", "#241F45", "#3A3463"
LAV, LAVD, PILLOW = "#8E86E0", "#7067CC", "#F4F1FF"
TXT, DIM, MUTE = "#F4F1FF", "#C9C4F2", "#9A94CC"
ORANGE, ORANGEL = "#FF7A3D", "#FFB37A"
CREAM, BROWN, BROWND = "#FFF4E2", "#2B2118", "#6B5A48"
GOOD_BG, GOOD = "#1E3B2E", "#8EE3B5"
PINK = "#F48FB1"

BODY = ("M20 120 C18 80 44 56 100 54 C156 52 184 78 182 120 C184 134 170 142 156 138 "
        "C146 150 126 150 116 142 C106 150 86 150 76 142 C66 150 46 150 38 138 C24 142 18 132 20 120 Z")
PUDDLE = ("M8 146 C20 124 60 118 100 120 C146 122 186 126 194 146 C186 152 16 152 8 146 Z")


def yorgan(mood="sweet", w=200, arm=None, extra=""):
    """The mascot in a 200x160 box (wider when an arm reaches out). mood picks the face."""
    vbw = 200
    parts = []
    if arm == "reach":
        vbw = 300
    if mood == "deflated":
        parts.append(f'<path d="{PUDDLE}" fill="{LAV}"/>')
        parts.append(f'<path d="M30 140 C70 132 120 136 176 138" fill="none" stroke="{LAVD}" stroke-width="4" stroke-linecap="round"/>')
        parts.append(f'<path d="M78 128 l10 10 m0 -10 l-10 10 M112 128 l10 10 m0 -10 l-10 10" stroke="{NIGHT}" stroke-width="4" stroke-linecap="round"/>')
        parts.append(f'<path d="M94 144 q6 -4 12 0" fill="none" stroke="{NIGHT}" stroke-width="3.5" stroke-linecap="round"/>')
        parts.append(f'<path d="M150 104 c12 -6 24 0 26 12 c-8 -3 -16 -3 -20 2 z" fill="{PILLOW}"/>')
    else:
        parts.append(f'<ellipse cx="101" cy="150" rx="84" ry="7" fill="#000000" opacity="0.18"/>')
        parts.append(f'<path d="{BODY}" fill="{LAV}"/>')
        parts.append(f'<path d="M38 96 C62 88 82 98 104 90 C128 84 148 94 170 88" fill="none" stroke="{LAVD}" stroke-width="4" stroke-linecap="round"/>')
        parts.append(f'<path d="M32 122 C58 114 84 124 110 116 C136 110 158 120 176 114" fill="none" stroke="{LAVD}" stroke-width="4" stroke-linecap="round"/>')
        parts.append(f'<path d="M60 66 C60 44 88 38 108 40 C134 42 148 50 146 62 C144 72 124 76 102 76 C78 76 60 76 60 66 Z" fill="{PILLOW}"/>')
        parts.append(f'<path d="M74 54 C92 48 118 48 136 56" fill="none" stroke="#DCD6FA" stroke-width="3" stroke-linecap="round"/>')
        cheeks = f'<ellipse cx="68" cy="114" rx="8" ry="4.5" fill="{PINK}"/><ellipse cx="134" cy="114" rx="8" ry="4.5" fill="{PINK}"/>'
        d = NIGHT
        if mood == "sweet":
            parts.append(f'<path d="M74 104 Q82 96 90 104 M112 104 Q120 96 128 104" fill="none" stroke="{d}" stroke-width="4.5" stroke-linecap="round"/>')
            parts.append(f'<path d="M88 116 Q101 126 114 116" fill="none" stroke="{d}" stroke-width="4" stroke-linecap="round"/>' + cheeks)
        elif mood == "plotting":
            parts.append(f'<path d="M72 96 L90 101 M130 96 L112 101" stroke="{d}" stroke-width="4" stroke-linecap="round"/>')
            parts.append(f'<circle cx="82" cy="106" r="4.5" fill="{d}"/><circle cx="120" cy="106" r="4.5" fill="{d}"/>')
            parts.append(f'<path d="M90 120 Q104 126 116 116" fill="none" stroke="{d}" stroke-width="4" stroke-linecap="round"/>')
        elif mood == "pleading":
            parts.append(f'<ellipse cx="82" cy="104" rx="9" ry="10" fill="{PILLOW}"/><ellipse cx="120" cy="104" rx="9" ry="10" fill="{PILLOW}"/>')
            parts.append(f'<circle cx="83" cy="106" r="6" fill="{d}"/><circle cx="121" cy="106" r="6" fill="{d}"/>')
            parts.append(f'<circle cx="85" cy="103" r="2" fill="{PILLOW}"/><circle cx="123" cy="103" r="2" fill="{PILLOW}"/>')
            parts.append(f'<path d="M90 124 Q95 118 101 124 Q107 130 112 124" fill="none" stroke="{d}" stroke-width="3.5" stroke-linecap="round"/>' + cheeks)
        elif mood == "panic":
            parts.append(f'<circle cx="82" cy="104" r="10" fill="{PILLOW}"/><circle cx="120" cy="104" r="10" fill="{PILLOW}"/>')
            parts.append(f'<circle cx="82" cy="104" r="3.5" fill="{d}"/><circle cx="120" cy="104" r="3.5" fill="{d}"/>')
            parts.append(f'<ellipse cx="101" cy="124" rx="6" ry="8" fill="{d}"/>')
            parts.append(f'<path d="M156 70 c-6 10 -6 16 0 18 c6 -2 6 -8 0 -18 z" fill="#9ED8FF"/>')
        elif mood == "smug":
            parts.append(f'<path d="M74 102 Q82 108 90 102 M112 102 Q120 108 128 102" fill="none" stroke="{d}" stroke-width="4.5" stroke-linecap="round"/>')
            parts.append(f'<path d="M84 114 Q101 134 118 114 Z" fill="{d}"/><path d="M94 124 Q101 128 108 124" fill="none" stroke="{PINK}" stroke-width="4" stroke-linecap="round"/>' + cheeks)
            parts.append(f'<path d="M86 42 l6 -14 l9 10 l9 -10 l6 14 z" fill="{ORANGE}"/>')
        elif mood == "sulk":
            parts.append(f'<path d="M72 98 L90 94 M112 94 L130 98" stroke="{d}" stroke-width="4" stroke-linecap="round"/>')
            parts.append(f'<path d="M74 104 a8 8 0 0 0 16 0 z M112 104 a8 8 0 0 0 16 0 z" fill="{PILLOW}"/>')
            parts.append(f'<circle cx="78" cy="107" r="3.5" fill="{d}"/><circle cx="116" cy="107" r="3.5" fill="{d}"/>')
            parts.append(f'<path d="M94 122 Q101 116 108 122" fill="none" stroke="{d}" stroke-width="4" stroke-linecap="round"/>')
        elif mood == "hiss":
            parts.append(f'<path d="M72 98 L88 104 L72 110 M130 98 L114 104 L130 110" fill="none" stroke="{d}" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>')
            parts.append(f'<path d="M86 120 l5 -5 l5 5 l5 -5 l5 5 l5 -5 l5 5" fill="none" stroke="{d}" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round"/>')
            parts.append(f'<path d="M24 112 C10 96 16 74 36 68" fill="none" stroke="{LAV}" stroke-width="16" stroke-linecap="round"/>')
        elif mood == "sleep":
            parts.append(f'<path d="M74 104 Q82 108 90 104 M112 104 Q120 108 128 104" fill="none" stroke="{d}" stroke-width="4" stroke-linecap="round"/>')
            parts.append(f'<ellipse cx="101" cy="120" rx="4" ry="3" fill="{d}"/>' + cheeks)
            parts.append(f'<text x="156" y="52" fill="{ORANGE}" font-family="Bricolage Grotesque, sans-serif" font-size="22" font-weight="800">z</text>'
                         f'<text x="174" y="34" fill="{ORANGE}" font-family="Bricolage Grotesque, sans-serif" font-size="16" font-weight="800">z</text>')
        elif mood == "nervous":
            parts.append(f'<circle cx="82" cy="104" r="8" fill="{PILLOW}"/><circle cx="120" cy="104" r="8" fill="{PILLOW}"/>')
            parts.append(f'<circle cx="80" cy="105" r="3.5" fill="{d}"/><circle cx="118" cy="105" r="3.5" fill="{d}"/>')
            parts.append(f'<path d="M88 122 h26" stroke="{d}" stroke-width="4" stroke-linecap="round"/><path d="M92 118 v8 M101 118 v8 M110 118 v8" stroke="{d}" stroke-width="2"/>')
            parts.append(f'<path d="M154 74 c-5 8 -5 13 0 15 c5 -2 5 -7 0 -15 z" fill="#9ED8FF"/><path d="M42 80 c-4 7 -4 11 0 13 c4 -2 4 -6 0 -13 z" fill="#9ED8FF"/>')
        if arm == "reach":
            parts.append(f'<path d="M176 112 C210 108 240 112 270 104" fill="none" stroke="{LAV}" stroke-width="15" stroke-linecap="round"/>')
            parts.append(f'<circle cx="276" cy="102" r="11" fill="{LAV}"/>')
            parts.append(f'<path d="M282 93 l9 -7 M286 101 l11 -3 M284 110 l11 2" stroke="{LAV}" stroke-width="5" stroke-linecap="round"/>')
    h = round(w * 160 / vbw)
    return (f'<svg width="{w}" height="{h}" viewBox="0 0 {vbw} 160" aria-hidden="true" style="display: block; overflow: visible">'
            + "".join(parts) + extra + "</svg>")


def arm_in_left():
    """Yorgan's arm coming into the second shot from the left edge, reaching for the phone."""
    return (f'<svg width="150" height="120" viewBox="-30 0 180 120">'
            f'<path d="M-30 44 C30 46 60 40 96 30" fill="none" stroke="{LAV}" stroke-width="30" stroke-linecap="round"/>'
            f'<circle cx="104" cy="28" r="22" fill="{LAV}"/>'
            f'<path d="M114 10 l18 -12 M120 26 l22 -4 M116 42 l20 8" stroke="{LAV}" stroke-width="11" stroke-linecap="round"/></svg>')


def wave(color, shade, height=114):
    """The duvet band along the bottom; the same curve on every shot so the strip joins up."""
    return (f'<svg width="430" height="{height}" viewBox="0 0 430 {height}">'
            f'<path d="M0 22 C70 4 140 30 215 18 C290 6 360 30 430 22 V{height} H0 Z" fill="{color}"/>'
            f'<path d="M0 58 C80 44 150 66 215 56 C290 44 360 64 430 58" fill="none" stroke="{shade}" stroke-width="5" stroke-linecap="round"/></svg>')


def lost_item(index):
    spec = importlib.util.spec_from_file_location("lost_items", ROOT / "scripts/lost_items.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return f'<svg width="44" height="44" viewBox="0 0 44 44">{module.svg_parts(module.ITEMS[index][6])}</svg>'


# name -> (svg, width on the 430 grid)
LAYERS = {
    "yorgan-plotting": (yorgan("plotting", 200), 640),
    "yorgan-hiss": (yorgan("hiss", 200), 250),
    "yorgan-deflated": (yorgan("deflated", 200), 260),
    "yorgan-sulk": (yorgan("sulk", 200), 190),
    "yorgan-nervous": (yorgan("nervous", 200), 220),
    "arm": (arm_in_left(), 150),
    "wave-lav": (wave(LAV, LAVD), 430),
    "wave-deep": (wave("#6E66C9", "#5A51B8"), 430),
    "wave-cream": (wave("#E9DCC4", "#D6C5A6"), 430),
}
for i in (0, 5, 15, 19, 29):
    LAYERS[f"item-{i}"] = (lost_item(i), 48)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        for name, (svg, width) in LAYERS.items():
            svg = svg.replace('<svg ', '<svg xmlns="http://www.w3.org/2000/svg" ', 1)
            source = Path(tmp) / f"{name}.svg"
            source.write_text(svg)
            subprocess.run(["rsvg-convert", "-w", str(round(width * S)), str(source), "-o", str(OUT / f"{name}.png")], check=True)
            print("wrote", name)


if __name__ == "__main__":
    main()
