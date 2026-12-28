#!/usr/bin/env python3
"""Il disegnatore, la sagoma e il ritaglio finti (al posto di Pittore e Vision): immagini semplici ma vere. Solo PIL e numpy, nessun caso: la stessa cosa da' sempre gli stessi punti.
  figure.py disegna FUORI.png DESCRIZIONE      figure.py sagoma FOTO FUORI(.rgb .m .json)      figure.py taglia FOTO MASCHERA.m LATO x0 y0 x1 y1 FUORI      figure.py pezzo FOTO x0 y0 x1 y1 FUORI"""
import colorsys, json, sys, zlib
import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def disegna(fuori, testo):
    t, n = testo.lower(), 1024
    fondo = (150, 150, 150) if "medium gray" in t else (255, 255, 255)
    nome = t.split("single ", 1)[-1].split(",")[0]
    h = zlib.crc32(nome.encode())
    def c(k, l=0.45, s=0.65): return tuple(round(x * 255) for x in colorsys.hls_to_rgb((h % 360 / 360 + k * 0.17) % 1, l, s))
    i = Image.new("RGB", (n, n), fondo)
    d = ImageDraw.Draw(i)
    if "submarine" in nome:
        d.rounded_rectangle((430, 330, 590, 480), 40, fill=(52, 84, 112)); d.rectangle((500, 260, 520, 340), fill=(70, 96, 120))
        d.ellipse((110, 420, 910, 700), fill=(38, 66, 92)); d.polygon([(130, 560), (70, 450), (70, 670)], fill=(200, 150, 60)); d.ellipse((150, 440, 880, 560), fill=(60, 98, 130))
        if "cutaway" in t:
            d.ellipse((190, 470, 850, 660), fill=(226, 214, 188))
            for k in range(4): d.rounded_rectangle((250 + 145 * k, 500, 370 + 145 * k, 630), 14, fill=c(k, 0.5))
        else:
            for k in range(5): d.ellipse((300 + 100 * k, 530, 340 + 100 * k, 570), fill=(240, 200, 90))
    elif any(x in nome for x in ("tank", "bottle", "cylinder", "periscope", "tube", "battery")):
        d.rounded_rectangle((360, 150, 664, 880), 90, fill=c(0)); d.rounded_rectangle((390, 420, 634, 850), 60, fill=c(1, 0.55)); d.rectangle((460, 90, 564, 170), fill=c(2, 0.35)); d.rectangle((400, 200, 440, 820), fill=c(0, 0.65))
    elif any(x in nome for x in ("ice", "berg", "crystal")):
        d.polygon([(180, 640), (330, 230), (520, 130), (720, 300), (860, 660), (600, 880), (330, 840)], fill=(120, 180, 220)); d.polygon([(330, 230), (520, 130), (560, 520), (300, 600)], fill=(176, 216, 240)); d.polygon([(560, 520), (860, 660), (600, 880)], fill=(70, 130, 180))
    else:                                   # una cosa qualunque: corpo, tre pezzi, un particolare
        d.ellipse((180, 250, 850, 800), fill=c(0)); d.ellipse((240, 290, 640, 560), fill=c(0, 0.6)); d.rounded_rectangle((420, 140, 610, 360), 50, fill=c(1))
        for k in range(3): d.ellipse((280 + 170 * k, 560, 400 + 170 * k, 680), fill=c(k + 2))
    px = np.asarray(i.filter(ImageFilter.GaussianBlur(1.2)).resize((512, 512), Image.LANCZOS)).astype(np.int16)
    m = np.abs(px - np.array(fondo)).max(2) > 12                        # un po' di grana sulla cosa: tinta unita non e' un'immagine vera
    px[m] += np.random.default_rng(h).integers(-7, 8, px.shape, dtype=np.int16)[m]
    Image.fromarray(px.clip(0, 255).astype(np.uint8)).save(fuori)


def sagoma(foto, fuori):
    """Come Vision, solo piu' semplice: quello che non e' del colore della cornice."""
    i = Image.open(foto).convert("RGB")
    if max(i.size) > 1024:
        i.thumbnail((1024, 1024))
    p = np.asarray(i).astype(np.int16)
    fondo = np.median(np.concatenate([p[0], p[-1], p[:, 0], p[:, -1]]), 0)
    m = Image.fromarray(((np.abs(p - fondo).max(2) > 14) * 255).astype(np.uint8)).filter(ImageFilter.MedianFilter(5)).filter(ImageFilter.GaussianBlur(0.8))
    open(fuori + ".rgb", "wb").write(p.astype(np.uint8).tobytes()); open(fuori + ".m", "wb").write(m.tobytes())
    json.dump({"w": i.width, "h": i.height, "grande": list(Image.open(foto).size)}, open(fuori + ".json", "w"))


def riquadro(s, b): return tuple(round(max(0, min(1, float(x))) * s[k % 2]) for k, x in enumerate(b))


a = sys.argv[1:]
if a[0] == "disegna":
    disegna(a[1], a[2])
elif a[0] == "sagoma":
    sagoma(a[1], a[2])
elif a[0] == "taglia":
    i = Image.open(a[1]).convert("RGB"); w, h = map(int, a[3].split("x")); m = Image.frombytes("L", (w, h), open(a[2], "rb").read())
    i, k = i.crop(riquadro(i.size, a[4:8])), m.crop(riquadro(m.size, a[4:8]))
    if max(i.size) > 1280:
        i.thumbnail((1280, 1280))
    k = k.resize(i.size, Image.BILINEAR); i.save(a[8] + ".jpg", quality=84); k.save(a[8] + "-m.jpg", quality=88)
    Image.composite(i, Image.new("RGB", i.size), k).save(a[8] + "-r.jpg", quality=85)
    json.dump([x / 255 for x in k.resize((24, 24), Image.BOX).tobytes()], open(a[8] + "-g.json", "w"))
elif a[0] == "pezzo":
    i = Image.open(a[1]).convert("RGB"); b = [float(x) for x in a[2:6]]
    i = i.crop(riquadro(i.size, (b[0] - .03, b[1] - .03, b[2] + .03, b[3] + .03))); i.thumbnail((320, 320)); i.save(a[6], "JPEG", quality=85)
