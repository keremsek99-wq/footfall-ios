"""The 30 things Yorgan drops in Lost and found. One source for the preview SVG and the Swift file.

Parts, in a 44 x 44 box:
  ("f", d, color)              filled path
  ("s", d, color, width)       stroked path (round caps and joins)
  ("c", cx, cy, r, color)      filled circle
  ("r", cx, cy, r, color, w)   ring
Paths use M L H V C Q Z only (the app's parser has no arcs).
"""

COLORS = {
    "sun": "#FF7A3D", "brown": "#5A3E2B", "pillow": "#F4F1FF", "lav": "#8E86E0", "lavd": "#7067CC",
    "pink": "#F48FB1", "gold": "#FFC94D", "goldd": "#C99A1E", "cream": "#E8C9A0", "sky": "#9ED8FF",
    "mint": "#8EE3B5", "red": "#E85A5A", "yellow": "#FFD27A", "night": "#17142E", "grey": "#B8B3D9",
}

# key (English), tr, de, fr, es, ja, parts
ITEMS = [
    ("Striped sock", "Çizgili çorap", "Gestreifte Socke", "Chaussette rayée", "Calcetín de rayas", "しましまの靴下", [
        ("f", "M14 4 H26 V24 C33 24 37 28 37 33 C37 38 32 40 26 40 H19 C12 40 10 35 10 31 V4 Z", "sun"),
        ("s", "M10 11 H26 M10 17 H26", "brown", 2.4)]),
    ("Feather", "Tüy", "Feder", "Plume", "Pluma", "羽根", [
        ("f", "M30 4 C10 10 8 28 12 40 C24 34 34 22 30 4 Z", "pillow"),
        ("s", "M12 40 L26 14", "lavd", 2.4)]),
    ("Crumbs", "Kırıntılar", "Krümel", "Miettes", "Migas", "パンくず", [
        ("c", 14, 28, 5, "cream"), ("c", 27, 21, 4, "cream"), ("c", 25, 33, 3, "cream"), ("c", 33, 30, 2, "cream")]),
    ("Hair tie", "Saç lastiği", "Haargummi", "Élastique à cheveux", "Goma del pelo", "ヘアゴム", [
        ("r", 22, 22, 12, "pink", 6), ("s", "M30 12 C33 15 34 18 34 22", "pillow", 1.6)]),
    ("Earplug", "Kulak tıkacı", "Ohrstöpsel", "Bouchon d'oreille", "Tapón para los oídos", "耳栓", [
        ("f", "M12 30 C12 20 18 12 26 12 C32 12 34 18 30 22 C26 26 26 32 20 34 C16 35 12 34 12 30 Z", "yellow")]),
    ("Lucky coin", "Şans parası", "Glücksmünze", "Pièce porte-bonheur", "Moneda de la suerte", "幸運のコイン", [
        ("c", 22, 22, 14, "gold"), ("r", 22, 22, 9, "goldd", 2.4), ("s", "M22 17 V27", "goldd", 2.4)]),
    ("Sleep mask", "Uyku maskesi", "Schlafmaske", "Masque de nuit", "Antifaz para dormir", "アイマスク", [
        ("s", "M2 20 C8 12 36 12 42 20", "grey", 2),
        ("f", "M5 21 C11 15 33 15 39 21 C37 29 29 31 22 27 C15 31 7 29 5 21 Z", "lavd"),
        ("s", "M12 22 C14 24 17 24 19 22 M25 22 C27 24 30 24 32 22", "pillow", 1.8)]),
    ("Lost button", "Kayıp düğme", "Verlorener Knopf", "Bouton perdu", "Botón perdido", "取れたボタン", [
        ("c", 22, 22, 13, "sky"), ("r", 22, 22, 10, "lavd", 1.6),
        ("c", 18.5, 18.5, 2, "night"), ("c", 25.5, 18.5, 2, "night"), ("c", 18.5, 25.5, 2, "night"), ("c", 25.5, 25.5, 2, "night")]),
    ("Bobby pin", "Firkete", "Haarklammer", "Pince à cheveux", "Horquilla", "ヘアピン", [
        ("s", "M6 16 H33 C38 16 38 23 33 23 H10 L8 25 L6 23", "grey", 2.6)]),
    ("Battery", "Pil", "Batterie", "Pile", "Pila", "電池", [
        ("f", "M8 15 H33 V29 H8 Z", "mint"), ("f", "M33 19 H37 V25 H33 Z", "mint"),
        ("s", "M14 22 H20 M17 19 V25 M25 22 H29", "night", 2.2)]),
    ("Lip balm", "Dudak kremi", "Lippenbalsam", "Baume à lèvres", "Bálsamo labial", "リップクリーム", [
        ("f", "M17 9 C17 4 27 4 27 9 V18 H17 Z", "pink"), ("f", "M15 18 H29 V39 H15 Z", "pillow"),
        ("s", "M15 23 H29", "lav", 2)]),
    ("Pen cap", "Kalem kapağı", "Stiftkappe", "Capuchon de stylo", "Capuchón de bolígrafo", "ペンのキャップ", [
        ("f", "M17 7 C17 3 27 3 27 7 V33 L22 40 L17 33 Z", "sky"), ("s", "M28 9 V27", "lavd", 2.6)]),
    ("Candy wrapper", "Şeker ambalajı", "Bonbonpapier", "Papier de bonbon", "Envoltorio de caramelo", "飴の包み紙", [
        ("f", "M14 15 L5 10 V34 L14 29 Z", "yellow"), ("f", "M30 15 L39 10 V34 L30 29 Z", "yellow"),
        ("f", "M14 15 H30 V29 H14 Z", "sun"), ("s", "M18 19 L26 25", "yellow", 2)]),
    ("Charging cable", "Şarj kablosu", "Ladekabel", "Câble de charge", "Cable de carga", "充電ケーブル", [
        ("s", "M6 38 C14 38 12 24 22 24 C30 24 28 14 33 12", "pillow", 3),
        ("f", "M29 4 H38 V13 H29 Z", "pillow"), ("f", "M31.5 1 H35.5 V4 H31.5 Z", "grey")]),
    ("Paperclip", "Ataş", "Büroklammer", "Trombone", "Clip", "クリップ", [
        ("s", "M16 34 V12 C16 6 27 6 27 12 V31 C27 36 20 36 20 31 V15", "grey", 2.6)]),
    ("Toy dinosaur", "Oyuncak dinozor", "Spielzeugdino", "Dinosaure en plastique", "Dinosaurio de juguete", "恐竜のおもちゃ", [
        ("f", "M6 33 C8 26 14 22 22 22 C26 22 28 16 30 12 C32 8 39 8 39 12 C39 15 36 16 34 16 C33 22 35 27 34 34 H30 V29 H24 V34 H20 V29 C15 31 10 33 6 33 Z", "mint"),
        ("c", 35.5, 11.5, 1.3, "night"), ("s", "M17 22 L19 19 L21 22 M23 21 L25 18 L27 21", "lavd", 1.8)]),
    ("Earring", "Küpe", "Ohrring", "Boucle d'oreille", "Pendiente", "イヤリング", [
        ("r", 22, 10, 5, "gold", 2.4), ("f", "M22 18 C29 27 29 35 22 38 C15 35 15 27 22 18 Z", "pink"),
        ("c", 20, 30, 2, "pillow")]),
    ("Popcorn", "Patlamış mısır", "Popcorn", "Pop-corn", "Palomita", "ポップコーン", [
        ("c", 17, 22, 7, "pillow"), ("c", 27, 19, 7, "pillow"), ("c", 23, 29, 7, "pillow"), ("c", 22, 23, 2.4, "yellow")]),
    ("Sticky note", "Yapışkan not", "Haftnotiz", "Post-it", "Nota adhesiva", "付箋", [
        ("f", "M8 8 H36 V28 L28 36 H8 Z", "yellow"), ("f", "M28 36 V28 H36 Z", "goldd"),
        ("s", "M13 15 H30 M13 21 H25", "brown", 2)]),
    ("Bit of a dream", "Bir rüya parçası", "Ein Stück Traum", "Un bout de rêve", "Un trozo de sueño", "夢のかけら", [
        ("f", "M28 5 C17 7 11 16 13 26 C15 34 24 39 33 36 C24 34 19 28 19 20 C19 13 23 8 28 5 Z", "yellow"),
        ("c", 32, 13, 1.8, "pillow"), ("c", 37, 23, 1.4, "pillow"), ("c", 28, 21, 1, "pillow")]),
    ("Marble", "Bilye", "Murmel", "Bille", "Canica", "ビー玉", [
        ("c", 22, 22, 13, "sky"), ("f", "M11 24 C15 16 25 15 33 21 C26 20 18 21 11 24 Z", "lavd"),
        ("c", 17, 16, 2.6, "pillow")]),
    ("Receipt", "Fiş", "Kassenbon", "Ticket de caisse", "Recibo", "レシート", [
        ("f", "M11 4 H33 V40 L30 37 L27 40 L24 37 L21 40 L18 37 L15 40 L11 38 Z", "pillow"),
        ("s", "M16 11 H28 M16 17 H28 M16 23 H23 M24 30 H28", "grey", 2)]),
    ("Bookmark", "Kitap ayracı", "Lesezeichen", "Marque-page", "Marcapáginas", "しおり", [
        ("f", "M14 4 H30 V40 L22 32 L14 40 Z", "sun"), ("s", "M18 10 H26", "yellow", 2.2)]),
    ("Spare key", "Yedek anahtar", "Ersatzschlüssel", "Clé de secours", "Llave de repuesto", "合鍵", [
        ("r", 13, 22, 7, "gold", 4), ("s", "M20 22 H39 M33 22 V28 M38 22 V27", "gold", 4)]),
    ("Glitter", "Sim", "Glitzer", "Paillettes", "Purpurina", "ラメ", [
        ("f", "M22 6 L25 19 L38 22 L25 25 L22 38 L19 25 L6 22 L19 19 Z", "yellow"),
        ("c", 35, 9, 2, "pink"), ("c", 9, 35, 2, "sky"), ("c", 36, 35, 1.4, "pillow"), ("c", 9, 9, 1.4, "mint")]),
    ("Mitten", "Eldiven", "Fäustling", "Moufle", "Manopla", "ミトン", [
        ("f", "M12 38 V16 C12 7 28 7 28 16 V21 L31 18 C34 15 39 19 36 23 L28 31 V38 Z", "red"),
        ("s", "M12 34 H28", "pillow", 3.2)]),
    ("Dice", "Zar", "Würfel", "Dé", "Dado", "サイコロ", [
        ("f", "M12 8 H32 C35 8 36 9 36 12 V32 C36 35 35 36 32 36 H12 C9 36 8 35 8 32 V12 C8 9 9 8 12 8 Z", "pillow"),
        ("c", 15, 15, 2.6, "night"), ("c", 22, 22, 2.6, "night"), ("c", 29, 29, 2.6, "night")]),
    ("Seashell", "Deniz kabuğu", "Muschel", "Coquillage", "Concha", "貝がら", [
        ("f", "M22 7 C34 7 40 19 36 31 H8 C4 19 10 7 22 7 Z", "pink"), ("f", "M18 31 H26 V36 H18 Z", "pink"),
        ("s", "M22 31 V11 M15 31 L13 14 M29 31 L31 14", "lavd", 1.8)]),
    ("Glow star", "Fosforlu yıldız", "Leuchtstern", "Étoile phosphorescente", "Estrella fluorescente", "蓄光の星", [
        ("f", "M22 4 L27 16 L40 17 L30 26 L33 39 L22 32 L11 39 L14 26 L4 17 L17 16 Z", "mint")]),
    ("The other sock", "Öbür çorap", "Die andere Socke", "L'autre chaussette", "El otro calcetín", "もう片方の靴下", [
        ("f", "M30 4 H18 V24 C11 24 7 28 7 33 C7 38 12 40 18 40 H25 C32 40 34 35 34 31 V4 Z", "sun"),
        ("s", "M18 11 H34 M18 17 H34", "brown", 2.4)]),
]

assert len(ITEMS) == 30, len(ITEMS)


def svg_parts(parts):
    out = []
    for p in parts:
        kind = p[0]
        if kind == "f":
            out.append(f'<path d="{p[1]}" fill="{COLORS[p[2]]}"/>')
        elif kind == "s":
            out.append(f'<path d="{p[1]}" fill="none" stroke="{COLORS[p[2]]}" stroke-width="{p[3]}" stroke-linecap="round" stroke-linejoin="round"/>')
        elif kind == "c":
            out.append(f'<circle cx="{p[1]}" cy="{p[2]}" r="{p[3]}" fill="{COLORS[p[4]]}"/>')
        elif kind == "r":
            out.append(f'<circle cx="{p[1]}" cy="{p[2]}" r="{p[3]}" fill="none" stroke="{COLORS[p[4]]}" stroke-width="{p[5]}"/>')
    return "".join(out)


def preview(path):
    cells = []
    for i, item in enumerate(ITEMS):
        x, y = (i % 6) * 110 + 10, (i // 6) * 120 + 10
        cells.append(f'<rect x="{x}" y="{y}" width="100" height="110" rx="18" fill="#241F45"/>'
                     f'<g transform="translate({x + 17},{y + 10}) scale(1.5)">{svg_parts(item[6])}</g>'
                     f'<text x="{x + 50}" y="{y + 98}" font-family="sans-serif" font-size="11" fill="#C9C4F2" text-anchor="middle">{item[0]}</text>')
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="670" height="610" viewBox="0 0 670 610"><rect width="670" height="610" fill="#17142E"/>{"".join(cells)}</svg>'
    open(path, "w").write(svg)


def swift_color(name):
    return f".hex(0x{COLORS[name][1:]})"


def swift(path):
    lines = []
    for item in ITEMS:
        parts = []
        for p in item[6]:
            kind = p[0]
            if kind == "f":
                parts.append(f'.fill("{p[1]}", {swift_color(p[2])})')
            elif kind == "s":
                parts.append(f'.stroke("{p[1]}", {swift_color(p[2])}, {p[3]})')
            elif kind == "c":
                parts.append(f'.circle({p[1]}, {p[2]}, {p[3]}, {swift_color(p[4])})')
            elif kind == "r":
                parts.append(f'.ring({p[1]}, {p[2]}, {p[3]}, {swift_color(p[4])}, {p[5]})')
        body = ",\n            ".join(parts)
        lines.append(f'        LostItem(name: "{item[0]}", parts: [\n            {body}\n        ])')
    items = ",\n".join(lines)
    src = f'''// Generated by scripts/lost_items.py. Edit there, then run: python3 scripts/lost_items.py preview.svg Upright/LostItems.swift
import SwiftUI

extension LostItem {{
    /// In the order they are found: one per won morning. The last one is the payoff.
    static let all: [LostItem] = [
{items}
    ]
}}
'''
    open(path, "w").write(src)


if __name__ == "__main__":
    import sys
    preview(sys.argv[1])
    if len(sys.argv) > 2:
        swift(sys.argv[2])
