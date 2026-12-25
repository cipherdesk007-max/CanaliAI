#!/usr/bin/env python3
"""L'icona di YT Manager AI, disegnata da zero: tre colonne che crescono (i canali) e una stella a quattro punte (l'AI).
Uso: python3 tools/icona.py   (serve Pillow). Scrive CanaliAI/Assets.xcassets/AppIcon.appiconset/icona.png, 1024x1024 senza trasparenza."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

N, K = 1024, 3
L = N * K


def sfuma(a, b, w, h, diagonale=False):
    """Sfumatura da a (alto, o alto a sinistra) a b."""
    p = Image.new("RGB", (64, 64))
    p.putdata([tuple(round(a[i] + (b[i] - a[i]) * ((x + y) / 126 if diagonale else y / 63)) for i in range(3)) for y in range(64) for x in range(64)])
    return p.resize((w, h), Image.BICUBIC)


def stella(cx, cy, r, vita=0.16, passi=40):
    """Quattro punte con i lati curvi verso il centro."""
    punte = [(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)]
    out = []
    for i in range(4):
        (ax, ay), (bx, by) = punte[i], punte[(i + 1) % 4]
        mx, my = cx + ((ax + bx) / 2 - cx) * vita, cy + ((ay + by) / 2 - cy) * vita
        for k in range(passi):
            t = k / passi
            out.append(((1 - t) ** 2 * ax + 2 * t * (1 - t) * mx + t * t * bx, (1 - t) ** 2 * ay + 2 * t * (1 - t) * my + t * t * by))
    return out


img = sfuma((38, 30, 92), (10, 96, 122), L, L, True)
def u(v): return round(v * K)

def maschera(disegna):
    m = Image.new("L", (L, L)); disegna(ImageDraw.Draw(m)); return m

colonne = [(214, 610, (94, 234, 212), (45, 190, 190)), (426, 470, (125, 211, 252), (56, 150, 230)), (638, 300, (255, 255, 255), (205, 224, 255))]
for x, y, a, b in colonne:
    m = maschera(lambda d: d.rounded_rectangle((u(x), u(y), u(x + 172), u(816)), u(52), fill=255))
    ombra = Image.new("RGB", (L, L), (6, 12, 40))
    img.paste(ombra, (0, u(14)), m.filter(ImageFilter.GaussianBlur(u(16))).point(lambda v: v * 0.45))
    img.paste(sfuma(a, b, L, L), (0, 0), m)
s = maschera(lambda d: (d.polygon([(u(a), u(b)) for a, b in stella(352, 322, 156)], fill=255), d.polygon([(u(a), u(b)) for a, b in stella(536, 232, 54)], fill=255)))
img.paste(Image.new("RGB", (L, L), (255, 196, 84)), (0, 0), s.filter(ImageFilter.GaussianBlur(u(30))).point(lambda v: v * 0.55))
img.paste(sfuma((255, 236, 170), (255, 186, 73), L, L), (0, 0), s)
f = Path(__file__).resolve().parent.parent / "CanaliAI/Assets.xcassets/AppIcon.appiconset/icona.png"
img.resize((N, N), Image.LANCZOS).save(f, optimize=True)
print(f, img.mode, f.stat().st_size // 1024, "KB")
