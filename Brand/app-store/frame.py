"""Frames simulator screenshots for the App Store: caption on top, the screen below with
rounded corners. Output keeps the input size (1320x2868 from a 6.9-inch simulator).

Run: python3 Brand/app-store/frame.py <raw-dir> <out-dir>
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
FONT = ROOT / "Brand/fonts/Nunito-Black.ttf"
NIGHT = (11, 11, 15)
DAWN = (255, 243, 229)
SUN = (255, 106, 43)
INK = (255, 255, 255)
DAWN_INK = (28, 23, 18)

# Order is the App Store order. (scene, headline, small line, background)
SHOTS = [
    ("dawn", "Time how fast\nyou get up", "From the first ring to your feet on the floor", DAWN),
    ("mission", "The alarm stops\nwhen you're up", "Walk, scan or photograph. No snooze button", NIGHT),
    ("home", "Watch the\nnumber drop", "Your week, your usual, your best", NIGHT),
    ("cost", "See what lying\nin bed costs", "Estimated from your own answer", NIGHT),
    ("target", "Set a target.\nBeat it.", "One to ten minutes, your call", NIGHT),
    ("plan", "Your mornings,\nplanned", "Mission, sound and wake check per alarm", NIGHT),
]


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, img.size[0], img.size[1]], radius=radius, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def frame(raw: Path, headline: str, small: str, background):
    shot = Image.open(raw).convert("RGB")
    width, height = shot.size
    canvas = Image.new("RGB", (width, height), background)
    draw = ImageDraw.Draw(canvas)
    dark = background == NIGHT
    big = ImageFont.truetype(str(FONT), int(width * 0.092))
    little = ImageFont.truetype(str(FONT), int(width * 0.036))
    top = int(height * 0.055)
    draw.multiline_text((width / 2, top), headline, font=big, fill=INK if dark else DAWN_INK,
                        anchor="ma", align="center", spacing=int(width * 0.012))
    box = draw.multiline_textbbox((width / 2, top), headline, font=big, anchor="ma", align="center",
                                  spacing=int(width * 0.012))
    draw.text((width / 2, box[3] + int(height * 0.018)), small, font=little, fill=SUN if dark else DAWN_INK, anchor="ma")
    # The screen, scaled to fit under the caption, with a thin border.
    space_top = box[3] + int(height * 0.06)
    scale = (height - space_top - int(height * 0.03)) / height
    screen = shot.resize((int(width * scale), int(height * scale)), Image.LANCZOS)
    radius = int(screen.size[0] * 0.09)
    border = Image.new("RGB", (screen.size[0] + 12, screen.size[1] + 12), (60, 60, 70) if dark else (220, 200, 185))
    canvas.paste(rounded(border, radius + 6), ((width - border.size[0]) // 2, space_top - 6), rounded(border, radius + 6))
    canvas.paste(rounded(screen, radius), ((width - screen.size[0]) // 2, space_top), rounded(screen, radius))
    return canvas


if __name__ == "__main__":
    raw_dir, out_dir = Path(sys.argv[1]), Path(sys.argv[2])
    out_dir.mkdir(parents=True, exist_ok=True)
    for index, (scene, headline, small, background) in enumerate(SHOTS, start=1):
        path = raw_dir / f"{scene}.png"
        if not path.exists():
            print(f"missing {path}")
            continue
        frame(path, headline, small, background).save(out_dir / f"{index:02d}-{scene}.png", optimize=True)
        print(f"framed {scene}")
