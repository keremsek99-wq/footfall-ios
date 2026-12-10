"""Frames simulator screenshots for the App Store: caption on top, the screen below with
rounded corners. Output keeps the input size (1320x2868 from a 6.9-inch simulator).

Run: python3 Brand/app-store/frame.py <raw-dir> <out-dir> [en|tr|de|fr|es|ja]
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
FONT = ROOT / "Brand/fonts/Nunito-Black.ttf"
# Nunito has no Japanese. The macOS runner has Hiragino Sans; (file, face index).
JAPANESE_FONTS = [
    ("/System/Library/Fonts/ヒラギノ角ゴシック W8.ttc", 0),
    ("/System/Library/Fonts/Hiragino Sans GB.ttc", 0),
    ("/System/Library/Fonts/Supplemental/Arial Unicode.ttf", 0),
    ("/usr/share/fonts/opentype/noto/NotoSansCJK-Black.ttc", 0),  # Linux, face 0 is JP
]


def font(language: str, size: int):
    if language == "ja":
        for path, index in JAPANESE_FONTS:
            if Path(path).exists():
                return ImageFont.truetype(path, size, index=index)
        sys.exit("No Japanese font found for the captions")
    return ImageFont.truetype(str(FONT), size)
NIGHT = (11, 11, 15)
DAWN = (255, 243, 229)
SUN = (255, 106, 43)
INK = (255, 255, 255)
DAWN_INK = (28, 23, 18)

# Order is the App Store order. (scene, background)
ORDER = [
    ("dawn", DAWN),
    ("mission", NIGHT),
    ("home", NIGHT),
    ("sleep", NIGHT),
    ("widgets", NIGHT),
    ("ritual", NIGHT),
    ("trial", NIGHT),
]

# (headline, small line) per language and scene.
CAPTIONS = {
    "en": {
        "dawn": ("Time how fast\nyou get up", "From the first ring to your feet on the floor"),
        "mission": ("The alarm stops\nwhen you're up", "Walk, scan or photograph to stop it"),
        "home": ("Watch the\nnumber drop", "Your week, your usual, your best"),
        "sleep": ("See what your\nsleep does", "Short nights against your mornings, from Health"),
        "widgets": ("Ready on your\nLock Screen", "And on your nightstand in StandBy"),
        "ritual": ("Pick what\ngets you up", "Walk, light, an anchor or sums"),
        "trial": ("Ten steps.\nThe sun is up.", "Try it before tomorrow morning"),
    },
    "tr": {
        "dawn": ("Ne kadar hızlı\nkalktığını ölç", "İlk çalıştan ayakların yere basana kadar"),
        "mission": ("Alarm sen\nkalkınca susar", "Susturmak için yürü, tara ya da fotoğrafla"),
        "home": ("Sayının\ndüşüşünü izle", "Haftan, alışkanlığın, en iyin"),
        "sleep": ("Uykunun sabaha\netkisini gör", "Sağlık'tan uyku, sabahlarınla yan yana"),
        "widgets": ("Kilit ekranında\nhazır", "StandBy ile komodinde de"),
        "ritual": ("Seni neyin\nkaldıracağını seç", "Yürüyüş, ışık, çapa ya da toplama"),
        "trial": ("On adım.\nGüneş doğdu.", "Yarın sabahtan önce dene"),
    },
    "de": {
        "dawn": ("Miss, wie schnell\ndu aufstehst", "Vom ersten Klingeln bis zu den Füßen am Boden"),
        "mission": ("Der Wecker endet,\nwenn du stehst", "Gehen, scannen oder fotografieren"),
        "home": ("Sieh die Zahl\nsinken", "Deine Woche, dein Schnitt, dein Bestwert"),
        "sleep": ("Sieh, was dein\nSchlaf bewirkt", "Kurze Nächte und deine Morgen, aus Health"),
        "widgets": ("Bereit auf dem\nSperrbildschirm", "Und auf dem Nachttisch mit StandBy"),
        "ritual": ("Wähle, was dich\naufstehen lässt", "Gehen, Licht, ein Anker oder Rechnen"),
        "trial": ("Zehn Schritte.\nDie Sonne geht auf.", "Probier es vor morgen früh"),
    },
    "fr": {
        "dawn": ("Mesurez la vitesse\nde votre lever", "De la première sonnerie aux pieds sur le sol"),
        "mission": ("L’alarme s’arrête\nune fois debout", "Marchez, scannez ou photographiez"),
        "home": ("Regardez le\nchiffre baisser", "Votre semaine, votre moyenne, votre record"),
        "sleep": ("Voyez l’effet\nde votre sommeil", "Les nuits courtes face à vos matins, avec Santé"),
        "widgets": ("Prêt sur l’écran\nverrouillé", "Et sur la table de nuit avec StandBy"),
        "ritual": ("Choisissez ce qui\nvous fait lever", "Marche, lumière, ancre ou calcul"),
        "trial": ("Dix pas.\nLe soleil est levé.", "Essayez avant demain matin"),
    },
    "es": {
        "dawn": ("Mide lo rápido\nque te levantas", "Del primer aviso a los pies en el suelo"),
        "mission": ("La alarma para\ncuando te levantas", "Camina, escanea o fotografía"),
        "home": ("Mira cómo\nbaja el número", "Tu semana, tu media, tu mejor marca"),
        "sleep": ("Mira lo que\nhace tu sueño", "Noches cortas frente a tus mañanas, con Salud"),
        "widgets": ("Lista en la\npantalla bloqueada", "Y en la mesita de noche con StandBy"),
        "ritual": ("Elige lo que\nte levanta", "Caminar, luz, un ancla o sumas"),
        "trial": ("Diez pasos.\nSale el sol.", "Pruébalo antes de mañana"),
    },
    "ja": {
        "dawn": ("起き上がる速さを\n計ろう", "最初のアラームから足が床につくまで"),
        "mission": ("起き上がると\nアラームが止まる", "歩く、スキャン、撮影で止める"),
        "home": ("数字が下がるのを\n見よう", "今週、いつもの時間、ベスト"),
        "sleep": ("睡眠が朝に\n与える影響", "ヘルスケアの睡眠と朝を比べる"),
        "widgets": ("ロック画面で\nいつでも確認", "スタンバイでナイトテーブルにも"),
        "ritual": ("起きる方法を\n選ぼう", "歩数、明かり、アンカー、計算"),
        "trial": ("10歩。\n太陽がのぼる。", "明日の朝の前に試そう"),
    },
}


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, img.size[0], img.size[1]], radius=radius, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def frame(raw: Path, headline: str, small: str, background, language: str = "en"):
    shot = Image.open(raw).convert("RGB")
    width, height = shot.size
    canvas = Image.new("RGB", (width, height), background)
    draw = ImageDraw.Draw(canvas)
    dark = background == NIGHT
    big = font(language, int(width * (0.082 if language == "ja" else 0.092)))
    little = font(language, int(width * 0.036))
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
    language = sys.argv[3] if len(sys.argv) > 3 else "en"
    captions = CAPTIONS[language]
    out_dir.mkdir(parents=True, exist_ok=True)
    index = 0
    for scene, background in ORDER:
        path = raw_dir / f"{scene}.png"
        if not path.exists():
            print(f"missing {path}")
            continue
        index += 1
        headline, small = captions[scene]
        frame(path, headline, small, background, language).save(out_dir / f"{index:02d}-{scene}.png", optimize=True)
        print(f"framed {language} {scene}")
