#!/usr/bin/env python3
"""Il foglio per giudicare un video a colpo d'occhio: a meta' di ogni frase il fotogramma, con la frase sotto. E quello che si puo' contare da solo.
  foglio.py CARTELLA_DEL_CASO [FUORI.jpg]      esce con 1 se una frase ha un difetto (il foglio si scrive lo stesso, col bordo rosso)
I fotogrammi li fa percorso.swift con la pagina vera, all'istante giusto: nel video a pochi fotogrammi a meta' frase puo' esserci ancora quello di prima."""
import json, sys, textwrap
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

UGUALI = 0.55      # somiglianza dei contorni oltre cui due frasi vicine hanno lo stesso disegno: provato, le coppie uguali a occhio stanno a 0.62 o piu', le altre a 0.41 o meno


def contorni(foto):
    """Le linee del disegno in mezzo allo schermo: il colore dello sfondo cambia da solo e non conta."""
    a = np.asarray(Image.open(foto).convert("RGB").resize((90, 160), Image.LANCZOS)).astype(float).mean(2)[25:135, 4:86]
    return np.hypot(*np.gradient(a))


def somiglia(x, y):
    """La correlazione piu' alta spostando un po' un'immagine sull'altra: la camera che scivola non fa un'immagine nuova."""
    meglio, (h, w) = -1.0, x.shape
    for dy in range(-12, 13, 2):
        for dx in range(-8, 9, 2):
            a = x[max(0, dy):h + min(0, dy), max(0, dx):w + min(0, dx)]
            b = y[max(0, -dy):h + min(0, -dy), max(0, -dx):w + min(0, -dx)]
            if a.std() > 0 and b.std() > 0:
                meglio = max(meglio, np.corrcoef(a.ravel(), b.ravel())[0, 1])
    return meglio


def difetti(D, F):
    """Frase -> che cosa non va."""
    male = {f["id"]: [] for f in F}
    prima = None
    for f in F:
        linee = contorni(D / f"frase-{f['id']}-senza.png")
        if not f["grande"]:
            male[f["id"]].append(f"figura piccola: copre il {f['copertura'] * 100:.0f}% dello schermo")
        male[f["id"]] += f["difetti"]
        if f["parole"]:
            male[f["id"]].append("cartello con una parola: " + ", ".join(f["parole"]))
        if prima and (s := somiglia(prima[1], linee)) >= UGUALI:
            male[f["id"]].append(f"stesso disegno di {prima[0]} ({s:.2f})")
        prima = f["id"], linee
    return male


def carattere(n):
    try:
        return ImageFont.truetype("DejaVuSans.ttf", n)
    except OSError:
        return ImageFont.load_default(n)      # senza lettere accentate


def foglio(D, F, male, fuori, colonne=6, w=270):
    h, sotto = w * 16 // 9, 150
    righe = -(-len(F) // colonne)
    o = Image.new("RGB", (colonne * (w + 10) + 10, righe * (h + sotto + 10) + 10), "white")
    d, c, p = ImageDraw.Draw(o), carattere(15), carattere(12)
    for k, f in enumerate(F):
        x, y = 10 + k % colonne * (w + 10), 10 + k // colonne * (h + sotto + 10)
        if male[f["id"]]:
            d.rectangle((x - 5, y - 5, x + w + 4, y + h + 4), fill=(220, 30, 30))
        o.paste(Image.open(D / f"frase-{f['id']}.png").convert("RGB").resize((w, h), Image.LANCZOS), (x, y))
        d.multiline_text((x, y + h + 8), "\n".join(textwrap.wrap(f"{f['id']}  {f['testo']}", 31)[:4]), "black", c, spacing=2)
        d.multiline_text((x, y + h + 86), "\n".join(textwrap.wrap(f"{f['parte']} {f['evento']} {f['copertura'] * 100:.0f}%" + "".join(" - " + m for m in male[f["id"]]), 40)[:4]), (200, 20, 20) if male[f["id"]] else (110, 110, 110), p, spacing=1)
    o.save(fuori, quality=85)


if __name__ == "__main__":
    D = Path(sys.argv[1])
    F = json.loads((D / "foglio.json").read_text())
    male, fuori = difetti(D, F), sys.argv[2] if len(sys.argv) > 2 else str(D / "foglio.jpg")
    foglio(D, F, male, fuori)
    for f in F:
        for m in male[f["id"]]:
            print(f"BRUTTA {f['id']} ({f['parte']} {f['evento']}): {m} | {f['testo']}")
    n = sum(1 for m in male.values() if m)
    # tutto il video: la figura del soggetto lo regge, e non e' sempre la stessa vista intera
    viste = [f["parte"] for f in F if not f["parte"].startswith(("schema.", "disegno."))]
    figure, video = [v.split(".")[0].removesuffix("_dentro") for v in viste], []
    figura, intera = (max(set(x), key=x.count, default="nessuna") for x in (figure, [v for v in viste if v.endswith(".insieme")]))
    if figure.count(figura) * 2 < len(F):
        video.append(f"la figura principale ({figura}) si vede solo in {figure.count(figura)} frasi su {len(F)}")
    if viste.count(intera) * 2 > len(F):
        video.append(f"la stessa figura intera ({intera}) sta in {viste.count(intera)} frasi su {len(F)}: le altre cose nominate non si vedono")
    for v in video:
        print(f"BRUTTO tutto il video: {v}")
    print(f"foglio: {fuori}; frasi senza difetti contati {len(F) - n} su {len(F)}{", ma il video intero e' brutto" if video else ""}")
    sys.exit(1 if n or video else 0)
