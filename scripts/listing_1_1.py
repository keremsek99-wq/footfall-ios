"""Turns the 1.0 store descriptions into the 1.1 Yorgan ones (de, fr, es, ja).

Prints the result; with --write it changes Brand/app-store/<locale>/description.txt.
Only run --write once Kerem has approved Brand/app-store/LISTING-1.1.md.
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

EDITS = {
    "de-DE": {
        "intro": ("Footfall ist ein Wecker, der erst endet, wenn deine Füße auf dem Boden stehen.",
                  "Yorgan ist dein Bett, und er will dich zurück. Jeden Morgen heißt es du gegen ihn, und der Wecker hört erst auf, wenn deine Füße auf dem Boden stehen."),
        "win": ("• Wenn du fertig bist, wird der Bildschirm zur Morgendämmerung, ein Akkord klingt aus und ein Schritt landet spürbar in deiner Hand.",
                "• Gewinnst du, sackt Yorgan in sich zusammen. Deine Zeit bis zum Boden steht auf dem Bildschirm."),
        "missions": [("AUFGABEN, DIE DICH AUFSTEHEN LASSEN", "AUFGABEN, DIE ER HASST"),
                     ("• Losgehen: 40 Schritte.", "• Losgehen: 40 Schritte aus dem Schlafzimmer. Er greift nach dir und kann nicht folgen."),
                     ("• Licht an: Licht einschalten oder Vorhänge öffnen.", "• Licht an: Licht einschalten oder Vorhänge öffnen. Er faucht.")],
        "lost_before": "SIEH DIE ZAHL SINKEN",
        "lost": "FUNDBÜRO\nAn jedem gewonnenen Morgen verliert Yorgan auf der Flucht etwas: eine gestreifte Socke, eine Feder, eine Glücksmünze. 30 Dinge zu finden. Das letzte ist die andere Socke.\n\n",
        "siri": ("„Ist Footfall bereit?\"", "„Ist Yorgan bereit?\""),
    },
    "fr-FR": {
        "intro": ("Footfall est un réveil qui ne s’arrête que lorsque vos pieds touchent le sol.",
                  "Yorgan, c’est votre lit, et il veut vous garder. Chaque matin, c’est vous contre lui, et l’alarme ne s’arrête que lorsque vos pieds touchent le sol."),
        "win": ("• À la fin, l’écran passe à l’aube, un accord se pose et un pas se fait sentir dans votre main.",
                "• Si vous gagnez, Yorgan se dégonfle. Votre temps jusqu’au sol s’affiche à l’écran."),
        "missions": [("DES MISSIONS QUI VOUS LÈVENT", "DES MISSIONS QU’IL DÉTESTE"),
                     ("• En marche : 40 pas.", "• En marche : 40 pas hors de la chambre. Il tend le bras et ne peut pas suivre."),
                     ("• Lumière allumée : allumez la lumière ou ouvrez les rideaux.", "• Lumière allumée : allumez la lumière ou ouvrez les rideaux. Il siffle.")],
        "lost_before": None,
        "lost": "OBJETS TROUVÉS\nÀ chaque matin gagné, Yorgan perd quelque chose en s’enfuyant : une chaussette rayée, une plume, une pièce porte-bonheur. 30 objets à trouver. Le dernier, c’est l’autre chaussette.\n\n",
        "siri": None,
    },
    "es-ES": {
        "intro": ("Footfall es un despertador que solo se apaga cuando tus pies tocan el suelo.",
                  "Yorgan es tu cama, y te quiere de vuelta. Cada mañana eres tú contra él, y la alarma solo se apaga cuando tus pies tocan el suelo."),
        "win": ("• Al terminar, la pantalla se vuelve amanecer, suena un acorde y sientes un paso en la mano.",
                "• Si ganas, Yorgan se desinfla. Tu tiempo hasta el suelo aparece en pantalla."),
        "missions": [("MISIONES QUE TE LEVANTAN", "MISIONES QUE ODIA"),
                     ("• A caminar: 40 pasos.", "• A caminar: 40 pasos fuera del dormitorio. Él estira el brazo y no puede seguirte."),
                     ("• Luz encendida: enciende la luz o abre las cortinas.", "• Luz encendida: enciende la luz o abre las cortinas. Él bufa.")],
        "lost_before": None,
        "lost": "OBJETOS PERDIDOS\nCada mañana que ganas, a Yorgan se le cae algo al huir: un calcetín de rayas, una pluma, una moneda de la suerte. 30 cosas por encontrar. La última es el otro calcetín.\n\n",
        "siri": None,
    },
    "ja": {
        "intro": ("Footfallは、足が床についたときにはじめて止まる目覚ましです。",
                  "ヨルガンはあなたのベッド。あなたを引き戻したがっています。毎朝あなたとヨルガンの勝負。アラームは、足が床についたときにはじめて止まります。"),
        "win": ("• 終わると画面が夜明けに変わり、和音が響き、手の中に足音が伝わります。",
                "• 勝つとヨルガンがしぼみます。床までの時間が画面に出ます。"),
        "missions": [("起き上がるためのミッション", "ヨルガンが嫌がるミッション"),
                     ("• 歩いて目を覚ます：40歩。", "• 歩いて目を覚ます：寝室から40歩。ヨルガンは手を伸ばしても追いつけません。"),
                     ("• 明かりをつける：照明をつけるかカーテンを開ける。", "• 明かりをつける：照明をつけるかカーテンを開ける。ヨルガンは怒ります。")],
        "lost_before": None,
        "lost": "落とし物\n朝に勝つたび、逃げるヨルガンが何かを落とします。しましまの靴下、羽根、幸運のコイン。見つけるものは30個。最後はもう片方の靴下です。\n\n",
        "siri": None,
    },
}


def rewrite(locale):
    path = ROOT / f"Brand/app-store/{locale}/description.txt"
    text = path.read_text()
    e = EDITS[locale]
    old, new = e["intro"]
    assert old in text, (locale, "intro")
    text = text.replace(old, new, 1)
    old, new = e["win"]
    assert old in text, (locale, "win")
    text = text.replace(old, new, 1)
    for old, new in e["missions"]:
        assert old in text, (locale, old)
        text = text.replace(old, new, 1)
    # Lost and found goes in front of the section after the missions.
    blocks = text.split("\n\n")
    missions_end = next(i for i, b in enumerate(blocks) if e["missions"][0][1] in b)
    blocks.insert(missions_end + 1, e["lost"].rstrip("\n"))
    text = "\n\n".join(blocks)
    if e["siri"]:
        text = text.replace(*e["siri"])
    text = text.replace("FOOTFALL", "YORGAN").replace("Footfall", "Yorgan")
    return path, text


if __name__ == "__main__":
    for locale in EDITS:
        path, text = rewrite(locale)
        if "--write" in sys.argv:
            path.write_text(text)
        else:
            print(f"===== {locale} ({len(text)} characters)\n{text}\n")
