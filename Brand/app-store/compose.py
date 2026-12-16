"""The App Store screenshots: six images that read left to right as one strip.

Yorgan is the opponent. A duvet wave runs along the bottom of every image so the strip joins
up, Yorgan spills off the right edge of the first and his arm comes into the second. Phones hold
real simulator captures. Layout is drawn on a 430 x 932 grid and scaled to 1320 x 2868 (6.9-inch).
Art layers come from art.py (rendered once, kept in art/). Matches the "App Store and icon" page
of the design canvas "Footfall redesign — Yorgan".

Run: python3 Brand/app-store/compose.py <raw-dir> <out-dir> [en|tr|de|fr|es|ja]
Raw scenes used: mission, light, dawn, lost, widgets (see .github/workflows/screenshots.yml).
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "Brand/app-store/art"
FONTS = ROOT / "Brand/fonts"
W, H = 1320, 2868
S = W / 430

NIGHT = "#17142E"
CREAM = "#FFF4E2"
BROWN = "#2B2118"
WHITE = "#FFFFFF"
ORANGE = "#FF7A3D"
PILLOW = "#F4F1FF"

# Japanese has no Latin display face; the macOS runner has Hiragino, Linux has Noto CJK.
JAPANESE = {
    "heavy": [("/System/Library/Fonts/ヒラギノ角ゴシック W8.ttc", 0), ("/usr/share/fonts/opentype/noto/NotoSansCJK-Black.ttc", 0)],
    "bold": [("/System/Library/Fonts/ヒラギノ角ゴシック W6.ttc", 0), ("/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc", 0)],
}


def px(v):
    return round(v * S)


def font(kind, size, language):
    if language == "ja":
        for path, index in JAPANESE[kind]:
            if Path(path).exists():
                return ImageFont.truetype(path, size, index=index)
        sys.exit("No Japanese font found")
    if kind == "heavy":
        f = ImageFont.truetype(str(FONTS / "BricolageGrotesque.ttf"), size)
        f.set_variation_by_axes([96, 800, 100])  # opsz, wght, wdth
    else:
        f = ImageFont.truetype(str(FONTS / "DMSans.ttf"), size)
        f.set_variation_by_axes([14, 700])  # opsz, wght
    return f


def rgb(hex_color, alpha=255):
    h = hex_color.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), alpha)


# Copy per language. Keep claims to what the app does; no ratings, ranks or awards.
COPY = {
    "en": {
        "hero": ("Your bed\nis the enemy.", "An alarm that stops when you're up. Not when you tap.",
                 ["Rings through Silent and Focus", "No snooze to hide in"]),
        "mission": ("Walk out.\nHe can't follow.", "Every step counted live", "Nooo, come back. It's cold out there."),
        "light": ("Let the light in.\nHe hates it.", None, "Aaargh! The light! Turn it off!"),
        "dawn": ("Yorgan lost.\nAgain.", "Feet on the floor in 1:42. Day 7.", "Timed from the first ring"),
        "lost": ("Every win, he\ndrops something.", "30 things to find. The last one is the other sock."),
        "widgets": ("Ten backups.\nNo way back to bed.", ["One every 3 minutes", "Lock Screen and StandBy", "Rings even if you close the app"]),
    },
    "tr": {
        "hero": ("Yatağın\nsenin düşmanın.", "Dokununca değil, kalkınca susan alarm.",
                 ["Sessiz ve Odak'ta da çalar", "Saklanacak erteleme yok"]),
        "mission": ("Çık git.\nPeşinden gelemez.", "Her adım canlı sayılır", None),
        "light": ("Işığı aç.\nNefret eder.", None, None),
        "dawn": ("Yorgan kaybetti.\nYine.", "1:42'de ayaktasın. 7. gün.", "İlk çalıştan itibaren ölçülür"),
        "lost": ("Her galibiyette\nbir şey düşürür.", "Bulunacak 30 eşya. Sonuncusu öbür çorap."),
        "widgets": ("10 yedek alarm.\nYatağa dönüş yok.", ["3 dakikada bir", "Kilit Ekranı ve StandBy", "Uygulamayı kapatsan da çalar"]),
    },
    "de": {
        "hero": ("Dein Bett\nist der Feind.", "Ein Wecker, der aufhört, wenn du aufstehst. Nicht, wenn du tippst.",
                 ["Klingelt auch bei Stumm und Fokus", "Keine Schlummertaste"]),
        "mission": ("Raus hier.\nEr kann nicht folgen.", "Jeder Schritt live gezählt", None),
        "light": ("Lass Licht rein.\nEr hasst es.", None, None),
        "dawn": ("Yorgan hat verloren.\nSchon wieder.", "In 1:42 auf den Beinen. Tag 7.", "Gemessen ab dem ersten Klingeln"),
        "lost": ("Jeder Sieg,\nein Fundstück.", "30 Dinge zu finden. Das letzte ist die andere Socke."),
        "widgets": ("Zehn Backups.\nKein Zurück ins Bett.", ["Alle 3 Minuten", "Sperrbildschirm und StandBy", "Klingelt auch bei geschlossener App"]),
    },
    "fr": {
        "hero": ("Votre lit\nest l'ennemi.", "Une alarme qui s'arrête quand vous êtes debout. Pas quand vous touchez l'écran.",
                 ["Sonne même en Silencieux et Concentration", "Pas de répétition où se cacher"]),
        "mission": ("Sortez.\nIl ne peut pas suivre.", "Chaque pas compté en direct", None),
        "light": ("Allumez.\nIl déteste ça.", None, None),
        "dawn": ("Yorgan a perdu.\nEncore.", "Debout en 1:42. Jour 7.", "Chronométré dès la première sonnerie"),
        "lost": ("À chaque victoire,\nil perd un objet.", "30 objets à trouver. Le dernier, c'est l'autre chaussette."),
        "widgets": ("Dix rappels.\nPas de retour au lit.", ["Toutes les 3 minutes", "Écran verrouillé et En veille", "Sonne même si l'app est fermée"]),
    },
    "es": {
        "hero": ("Tu cama\nes el enemigo.", "Una alarma que se apaga cuando te levantas. No cuando tocas.",
                 ["Suena en Silencio y Concentración", "Sin posponer"]),
        "mission": ("Sal de ahí.\nNo puede seguirte.", "Cada paso, contado en vivo", None),
        "light": ("Deja entrar la luz.\nLa odia.", None, None),
        "dawn": ("Yorgan perdió.\nOtra vez.", "De pie en 1:42. Día 7.", "Cronometrado desde el primer sonido"),
        "lost": ("Con cada victoria,\nse le cae algo.", "30 cosas por encontrar. La última es el otro calcetín."),
        "widgets": ("Diez alarmas extra.\nSin volver a la cama.", ["Cada 3 minutos", "Pantalla bloqueada y StandBy", "Suena aunque cierres la app"]),
    },
    "ja": {
        "hero": ("ベッドは\n君の敵だ。", "タップでは止まらない。起きたら止まるアラーム。",
                 ["サイレントや集中モードでも鳴る", "スヌーズに逃げられない"]),
        "mission": ("部屋を出よう。\nヨルガンは追えない。", "一歩ずつリアルタイムで計測", None),
        "light": ("光を入れよう。\nヨルガンは大嫌い。", None, None),
        "dawn": ("ヨルガン、\nまた負けた。", "1:42で床に足。7日目。", "最初のアラームから計測"),
        "lost": ("勝つたびに、\n何かを落とす。", "見つけるものは30個。最後はもう片方の靴下。"),
        "widgets": ("バックアップ10回。\nベッドには戻れない。", ["3分ごと", "ロック画面とスタンバイ", "アプリを閉じても鳴る"]),
    },
}

# Yorgan's lines, the same strings as in the app (Localizable.xcstrings).
LINES = {
    "en": {"mission": "Nooo, come back. It's cold out there.", "light": "Aaargh! The light! Turn it off!"},
}


def app_line(key, language):
    """Yorgan's own words from the app's string catalog, so the store says what the app says."""
    import json
    english = LINES["en"][key]
    if language == "en":
        return english
    catalog = json.loads((ROOT / "Upright/Localizable.xcstrings").read_text())
    entry = catalog["strings"].get(english, {}).get("localizations", {}).get(language)
    return entry["stringUnit"]["value"] if entry else english


# ---- drawing helpers -------------------------------------------------------------------------

def gradient(stops, radial=None):
    """Vertical linear gradient, or radial around (cx, cy) as fractions with radius r (fraction of height)."""
    small_w, small_h = 66, 144
    img = Image.new("RGB", (small_w, small_h))
    pixels = img.load()
    cols = [(pos, rgb(c)) for pos, c in stops]

    def at(t):
        t = max(0.0, min(1.0, t))
        for (p0, c0), (p1, c1) in zip(cols, cols[1:]):
            if t <= p1:
                k = 0 if p1 == p0 else (t - p0) / (p1 - p0)
                return tuple(round(c0[i] + (c1[i] - c0[i]) * k) for i in range(3))
        return cols[-1][1][:3]

    for y in range(small_h):
        for x in range(small_w):
            if radial:
                cx, cy, r = radial
                dx = (x / small_w - cx) * small_w / small_h
                dy = y / small_h - cy
                t = (dx * dx + dy * dy) ** 0.5 / r
            else:
                t = y / (small_h - 1)
            pixels[x, y] = at(t)
    return img.resize((W, H), Image.BICUBIC).convert("RGBA")


def shadow_of(layer, offset, blur, opacity):
    alpha = layer.getchannel("A").point(lambda a: round(a * opacity))
    pad = blur * 3
    base = Image.new("RGBA", (layer.width + pad * 2, layer.height + pad * 2), (0, 0, 0, 0))
    black = Image.new("RGBA", layer.size, (0, 0, 0, 255))
    black.putalpha(alpha)
    base.alpha_composite(black, (pad, pad))
    base = base.filter(ImageFilter.GaussianBlur(blur))
    return base, (offset[0] - pad, offset[1] - pad)


def place(canvas, layer, x, y, rotate=0, shadow=None):
    """Paste layer with its top-left at (x, y) before rotation; rotation is about its centre, like CSS."""
    cx, cy = x + layer.width / 2, y + layer.height / 2
    if shadow:
        offset, blur, opacity = shadow
        sh, (ox, oy) = shadow_of(layer, offset, blur, opacity)
        if rotate:
            sh = sh.rotate(-rotate, resample=Image.BICUBIC, expand=True)
        canvas.alpha_composite(sh, (round(cx + offset[0] - sh.width / 2), round(cy + offset[1] - sh.height / 2)))
    if rotate:
        layer = layer.rotate(-rotate, resample=Image.BICUBIC, expand=True)
    canvas.alpha_composite(layer, (round(cx - layer.width / 2), round(cy - layer.height / 2)))


def art(name, flip=False):
    img = Image.open(ART / f"{name}.png").convert("RGBA")
    return img.transpose(Image.FLIP_LEFT_RIGHT) if flip else img


def tracked(draw, xy, text, fnt, fill, tracking):
    """Text with letter spacing that keeps the font's kerning."""
    x, y = xy
    for i, ch in enumerate(text):
        draw.text((x, y), ch, font=fnt, fill=fill)
        nxt = text[i + 1] if i + 1 < len(text) else ""
        x += (fnt.getlength(ch + nxt) - fnt.getlength(nxt)) + tracking


def tracked_width(text, fnt, tracking):
    return fnt.getlength(text) + tracking * max(len(text) - 1, 0)


# Japanese line breaking: these never start a line, so they stay on the line before.
NO_LINE_START = set("、。，．・：；？！!?）」』〕】ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮーー〜…")


def wrap(text, fnt, max_width, language):
    if language == "ja":
        lines, line = [], ""
        for ch in text:
            if fnt.getlength(line + ch) > max_width and line and ch not in NO_LINE_START:
                lines.append(line)
                line = ch
            else:
                line += ch
        return lines + ([line] if line else [])
    lines, line = [], ""
    for word in text.split():
        trial = f"{line} {word}".strip()
        if fnt.getlength(trial) > max_width and line:
            lines.append(line)
            line = word
        else:
            line = trial
    return lines + ([line] if line else [])


def headline(canvas, text, color, language, size=50, top=64, sub=None, sub_color=None):
    draw = ImageDraw.Draw(canvas)
    lines = text.split("\n")
    max_w = px(370)
    size_px = px(size)
    while True:
        f = font("heavy", size_px, language)
        tracking = 0 if language == "ja" else -0.03 * size_px
        if max(tracked_width(line, f, tracking) for line in lines) <= max_w or size_px < px(30):
            break
        size_px -= 4
    y = px(top)
    for line in lines:
        if language == "ja":
            draw.text((px(30), y), line, font=f, fill=color)
        else:
            tracked(draw, (px(30), y), line, f, color, tracking)
        y += round(size_px * (1.12 if language == "ja" else 0.98))
    if sub:
        y += px(14)
        sf = font("bold", px(18), language)
        for line in wrap(sub, sf, px(340), language):
            draw.text((px(30), y), line, font=sf, fill=sub_color or color)
            y += round(px(18) * 1.4)
    return y


def pill(text, bg, fg, language, size=15):
    f = font("bold", px(size), language)
    pad_x, pad_y = px(16), px(10)
    w = round(f.getlength(text)) + pad_x * 2
    ascent, descent = f.getmetrics()
    h = ascent + descent + pad_y * 2
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((0, 0, w - 1, h - 1), radius=h // 2, fill=rgb(bg))
    d.text((pad_x, pad_y), text, font=f, fill=rgb(fg))
    return img


def bubble(text, language, max_w=190, tail="left"):
    f = font("bold", px(17), language)
    pad_x, pad_y = px(16), px(12)
    lines = wrap(text, f, px(max_w) - pad_x * 2, language)
    line_h = round(px(17) * 1.3)
    w = max(round(f.getlength(line)) for line in lines) + pad_x * 2
    h = line_h * len(lines) + pad_y * 2
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r, small = px(22), px(6)
    d.rounded_rectangle((0, 0, w - 1, h - 1), radius=r, fill=rgb(PILLOW))
    corner = (0, h - r * 2, r * 2, h - 1) if tail == "left" else (w - r * 2, h - r * 2, w - 1, h - 1)
    d.rounded_rectangle(corner, radius=small, fill=rgb(PILLOW))
    y = pad_y
    for line in lines:
        d.text((pad_x, y), line, font=f, fill=rgb(NIGHT))
        y += line_h
    return img


def phone(raw_path, width=290):
    """A phone body around a simulator capture, with the Dynamic Island the capture leaves out."""
    w = px(width)
    bezel = px(8)
    inner_w = w - bezel * 2
    inner_h = round(844 * (width - 16) / 390 * S)
    h = inner_h + bezel * 2
    body = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(body)
    d.rounded_rectangle((0, 0, w - 1, h - 1), radius=px(46), fill=rgb("#0D0B1C"), outline=rgb("#3A3463"), width=px(2))
    shot = Image.open(raw_path).convert("RGBA")
    shot = shot.resize((inner_w, round(shot.height * inner_w / shot.width)), Image.LANCZOS).crop((0, 0, inner_w, inner_h))
    mask = Image.new("L", (inner_w, inner_h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, inner_w - 1, inner_h - 1), radius=px(38), fill=255)
    body.paste(shot, (bezel, bezel), mask)
    island_w, island_h = round(inner_w * 126 / 440), round(inner_w * 37 / 440)
    top = bezel + round(inner_w * 11 / 440)
    d.rounded_rectangle(((w - island_w) // 2, top, (w + island_w) // 2, top + island_h), radius=island_h // 2, fill=(0, 0, 0, 255))
    return body


def sun(canvas, x, y, r, color=CREAM, glow=True):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    if glow:
        g = r * 1.6
        d.ellipse((px(x - g), px(y - g), px(x + g), px(y + g)), fill=rgb(color, 41))
    d.ellipse((px(x - r), px(y - r), px(x + r), px(y + r)), fill=rgb(color))
    canvas.alpha_composite(layer)


def sticker(index, size=78):
    s = px(size)
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((0, 0, s - 1, s - 1), radius=px(26), fill=(255, 255, 255, 255))
    inset = px(9)
    d.rounded_rectangle((inset, inset, s - inset - 1, s - inset - 1), radius=px(20), fill=rgb("#241F45"))
    item = art(f"item-{index}")
    target = s - px(30)
    item = item.resize((target, target), Image.LANCZOS)
    img.alpha_composite(item, ((s - target) // 2, (s - target) // 2))
    return img


def wave(canvas, name, top=820):
    layer = art(name)
    canvas.alpha_composite(layer, (0, px(top)))
    if px(top) + layer.height < H:  # fill below the art down to the edge
        fill = layer.getpixel((layer.width // 2, layer.height - 2))
        ImageDraw.Draw(canvas).rectangle((0, px(top) + layer.height - 2, W, H), fill=fill)


SOFT = ((0, px(18)), px(13), 0.30)
PHONE_SHADOW = ((0, px(30)), px(26), 0.45)
CHIP_SHADOW = ((0, px(10)), px(10), 0.25)


# ---- the six images --------------------------------------------------------------------------

def hero(raw, language):
    title, sub, chips = COPY[language]["hero"]
    c = gradient([(0, "#FFB15C"), (0.55, "#FF6B3D"), (1, "#E8436A")])
    sun(c, 300, 470, 92)
    place(c, art("yorgan-plotting"), px(-150), px(430), shadow=SOFT)
    wave(c, "wave-lav")
    y = headline(c, title, rgb(WHITE), language, size=60, top=70, sub=sub, sub_color=rgb(CREAM))
    first = pill(chips[0], CREAM, BROWN, language)
    place(c, first, px(30), y + px(22), rotate=-3, shadow=CHIP_SHADOW)
    place(c, pill(chips[1], NIGHT, WHITE, language), px(56), y + px(22) + first.height + px(14), rotate=2, shadow=CHIP_SHADOW)
    return c


def mission(raw, language):
    title, chip, _ = COPY[language]["mission"]
    c = gradient([(0, "#2E2768"), (0.7, NIGHT), (1, NIGHT)], radial=(0.5, 0.3, 0.75))
    place(c, phone(raw / "mission.png"), px(108), px(236), rotate=5, shadow=PHONE_SHADOW)
    place(c, art("arm"), px(-30), px(520))
    wave(c, "wave-lav")
    place(c, bubble(app_line("mission", language), language, max_w=200), px(20), px(650), shadow=CHIP_SHADOW)
    headline(c, title, rgb(WHITE), language)
    place(c, pill(chip, ORANGE, NIGHT, language), px(26), px(186), rotate=-4, shadow=CHIP_SHADOW)
    return c


def light(raw, language):
    title, _, _ = COPY[language]["light"]
    c = gradient([(0, "#B9B3F7"), (1, "#8E86E0")])
    sun(c, 370, 250, 60)
    place(c, phone(raw / "light.png"), px(30), px(230), rotate=-5, shadow=PHONE_SHADOW)
    wave(c, "wave-deep")
    place(c, art("yorgan-hiss"), px(210), px(600), rotate=-6, shadow=SOFT)
    b = bubble(app_line("light", language), language, max_w=180, tail="right")
    place(c, b, px(410) - b.width, px(560) - b.height // 2, shadow=CHIP_SHADOW)
    headline(c, title, rgb(NIGHT), language)
    return c


def dawn(raw, language):
    title, sub, chip = COPY[language]["dawn"]
    c = gradient([(0, CREAM), (1, "#FFE2BF")])
    place(c, phone(raw / "dawn.png"), px(70), px(268), rotate=4, shadow=((0, px(30)), px(26), 0.25))
    wave(c, "wave-cream")
    place(c, art("yorgan-deflated"), px(150), px(712))
    y = headline(c, title, rgb(BROWN), language, sub=sub, sub_color=rgb("#6B5A48"))
    place(c, pill(chip, WHITE, BROWN, language), px(24), y + px(14), rotate=-2, shadow=CHIP_SHADOW)
    return c


def lost(raw, language):
    title, sub = COPY[language]["lost"]
    c = gradient([(0, "#3B2F86"), (0.7, NIGHT), (1, NIGHT)], radial=(0.5, 0.3, 0.75))
    y = px(270)
    place(c, phone(raw / "lost.png"), px(70), y + px(20), rotate=-3, shadow=PHONE_SHADOW)
    # Stickers stay off the phone's left edge, where the screen's title and grid start.
    for index, x, top, size, rot in [(0, -16, 400, 78, -12), (29, 336, 330, 78, 10), (19, 346, 580, 70, -8), (5, -14, 640, 70, 8), (15, 306, 770, 64, 14)]:
        place(c, sticker(index, size), px(x), px(top), rotate=rot, shadow=CHIP_SHADOW)
    wave(c, "wave-lav")
    place(c, art("yorgan-sulk"), px(-30), px(752), shadow=SOFT)
    headline(c, title, rgb(WHITE), language, sub=sub, sub_color=rgb("#C9C4F2"))
    return c


def widgets(raw, language):
    title, chips = COPY[language]["widgets"]
    c = gradient([(0, "#FFB15C"), (1, "#FF7A3D")])
    place(c, phone(raw / "widgets.png"), px(120), px(330), rotate=4, shadow=PHONE_SHADOW)
    wave(c, "wave-lav")
    place(c, art("yorgan-nervous"), px(-20), px(660), shadow=SOFT)
    y = headline(c, title, rgb(NIGHT), language)
    styles = [(NIGHT, WHITE, -4), (WHITE, NIGHT, 2), (CREAM, BROWN, -2)]
    y += px(20)
    for text, (bg, fg, rot) in zip(chips, styles):
        p = pill(text, bg, fg, language)
        place(c, p, px(22), y, rotate=rot, shadow=CHIP_SHADOW)
        y += p.height + px(12)
    return c


ORDER = [("hero", hero), ("mission", mission), ("light", light), ("dawn", dawn), ("lost", lost), ("widgets", widgets)]


def main():
    raw, out = Path(sys.argv[1]), Path(sys.argv[2])
    language = sys.argv[3] if len(sys.argv) > 3 else "en"
    out.mkdir(parents=True, exist_ok=True)
    for index, (name, build) in enumerate(ORDER, start=1):
        image = build(raw, language).convert("RGB")
        assert image.size == (W, H), image.size
        image.save(out / f"{index:02d}-{name}.png", optimize=True)
        print("wrote", out / f"{index:02d}-{name}.png")


if __name__ == "__main__":
    main()
