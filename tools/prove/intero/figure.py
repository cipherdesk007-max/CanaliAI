#!/usr/bin/env python3
"""Il disegnatore, la sagoma e il ritaglio finti (al posto di Pittore e Vision): immagini semplici ma vere. Solo PIL e numpy, nessun caso: la stessa cosa da' sempre gli stessi punti.
  figure.py disegna FUORI.png DESCRIZIONE      figure.py sagoma FOTO FUORI(.rgb .m .json)      figure.py taglia FOTO MASCHERA.m LATO x0 y0 x1 y1 FUORI      figure.py pezzo FOTO x0 y0 x1 y1 FUORI      figure.py fondale DESCRIZIONE FUORI(.jpg .rgb .png)"""
import colorsys, json, os, re, sys, zlib
import numpy as np
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
from PIL.PngImagePlugin import PngInfo

# I disegni veri del nostro disegnatore, fatti sul Mac: figure/NOME.jpg con la sua sagoma NOME.m.png. Lo spaccato e' NOME-dentro: se non c'e' si torna al disegno finto, che si vede che e' finto.
VERE = Path(__file__).resolve().parent / "figure"
NOMI = {"submarine": "sottomarino", "pyramid": "piramide", "heart": "cuore", "bee": "ape", "refrigerator": "frigo", "fridge": "frigo", "eye": "occhio", "eyeball": "occhio", "engine": "motore", "bread": "pane", "compressor": "motore",
        "sled": "slitta", "block": "blocco", "ramp": "rampa", "boat": "barca", "sailboat": "barca", "flower": "fiore", "pipe": "tubo", "tube": "tubo", "door": "porta", "ice": "cristallo", "crystal": "cristallo", "hail": "grandine", "hailstone": "grandine", "chisel": "scalpello", "hammer": "scalpello"}      # chisel: ha disegnato un martello, e un martello e' (hammer). L'occhio lo dice nelle risposte registrate


def vera(nome, t):
    n = next((v for k, v in NOMI.items() if nome.split() and nome.split()[-1] == k or f" {k} " in f" {nome} "), None)
    if n and ("cutaway" in t or "sliced exactly in half" in t) and n not in ("piramide", "motore"):      # questi due sono gia' disegni aperti
        n += "-dentro"
    if n and "the classic, most typical" in t and (VERE / f"{n}-rifatta.jpg").exists():      # il secondo tentativo
        n += "-rifatta"
    if n and "suspended in empty space" in t and (VERE / f"{n}-sospeso.jpg").exists():      # rifatto perche' sotto c'era dell'acqua: FLUX.2 klein sul server col testo di FiguraGenerata.corretta(.attorno), non Bonsai sul telefono
        n += "-sospeso"
    return n if n and (VERE / f"{n}.jpg").exists() else None


# I posti veri, disegnati da Bonsai sul Mac coi testi di Fondali.testo e il nome inglese scritto a mano (nota: non quello scelto dall'app in quel giro). Si prende quello che somiglia al testo chiesto: tipo di suolo e parole. Nessuno che somiglia = nessun disegno, e il posto lo fa il motore.
POSTI = [("spazio", ("space", "nebula", "stars")), ("dentro-il-corpo", ("blood vessel", "artery", "vein")), ("fondale-marino", ("seabed",)), ("temporale-mare", ("stormy", "storm", "thunderclouds?")), ("cucina", ("kitchen",)), ("laboratorio", ("laboratory", "laboratories")), ("officina", ("workshop", "garage", "factory", "engine room")),
         ("prato-fiorito", ("flower", "meadow", "garden")), ("montagna-neve", ("snow", "glacier", "ice field")), ("citta-antica", ("ancient roman", "roman city", "ancient city")), ("bosco", ("forest", "woodland")), ("deserto-cava", ("quarry",)), ("deserto", ("desert", "dunes"))]


def posto(t):
    n = t.split(",")[0]
    k = next((k for k, w in POSTI if re.search(r'\b(?:' + '|'.join(w) + r')s?\b', n.lower())), "fondale-marino" if "seabed" in t else None)
    return VERE / "posti" / f"{k}.jpg" if k else None


def cornice(n, cosa, fondo, lato=512):
    """Il ritaglio al centro del quadrato che esce dal disegnatore."""
    i = Image.open(cosa).convert("RGB" if isinstance(fondo, tuple) else "L")
    i.thumbnail((lato - 14, lato - 14))
    o = Image.new(i.mode, (lato, lato), fondo)
    o.paste(i, ((lato - i.width) // 2, (lato - i.height) // 2))
    return o


LEGNO, SCURO, PIETRA, FERRO = (166, 112, 62), (110, 70, 38), (205, 180, 140), (120, 128, 138)
FORME = {
    "sled": [("polygon", [(100, 640), (850, 640), (930, 540), (970, 570), (880, 720), (100, 720)], LEGNO), ("rectangle", (180, 560, 240, 650), SCURO), ("rectangle", (460, 560, 520, 650), SCURO), ("rectangle", (740, 560, 800, 650), SCURO), ("rectangle", (130, 520, 840, 570), LEGNO), ("line", [(960, 555), (1010, 480)], SCURO, {"width": 14})],
    "ramp": [("polygon", [(60, 800), (960, 800), (960, 360)], (190, 140, 90)), ("polygon", [(60, 800), (960, 360), (960, 310), (60, 760)], (220, 178, 122))] + [("rectangle", (300 + 130 * k, 730 - 0 * k, 410 + 130 * k, 780), (150, 100, 60)) for k in range(5)],
    "boat": [("polygon", [(70, 560), (950, 560), (820, 760), (210, 760)], LEGNO), ("rectangle", (490, 160, 515, 560), SCURO), ("polygon", [(525, 180), (840, 510), (525, 510)], (240, 226, 200)), ("rectangle", (70, 545, 950, 580), SCURO)],
    "chisel": [("rounded_rectangle", (420, 80, 600, 480), LEGNO, {"radius": 50}), ("rectangle", (445, 470, 575, 540), SCURO), ("polygon", [(460, 540), (560, 540), (560, 900), (460, 960)], (190, 120, 80))],
    "hammer": [("rectangle", (475, 330, 550, 950), LEGNO), ("rounded_rectangle", (280, 160, 740, 360), FERRO, {"radius": 40})],
    "block": [("polygon", [(150, 420), (640, 480), (640, 860), (150, 780)], PIETRA), ("polygon", [(640, 480), (890, 380), (890, 740), (640, 860)], (165, 140, 104)), ("polygon", [(150, 420), (410, 330), (890, 380), (640, 480)], (228, 206, 170))],
    "wall": [("rectangle", (90, 200, 930, 840), (190, 180, 170))] + [("rectangle", (105 + 165 * k + (80 if r % 2 else 0) - 0, 215 + 90 * r, min(915, 250 + 165 * k + (80 if r % 2 else 0)), 290 + 90 * r), (176, 78, 56)) for r in range(7) for k in range(5)],
    "plate": [("rounded_rectangle", (170, 180, 860, 840), FERRO, {"radius": 40}), ("polygon", [(250, 230), (520, 230), (260, 640), (220, 640)], (176, 186, 196))] + [("ellipse", (x, y, x + 40, y + 40), (74, 80, 90)) for x in (205, 785) for y in (215, 765)],
    "flower": [("rectangle", (495, 560, 525, 980), (70, 140, 70))] + [("ellipse", (x - 130, y - 130, x + 130, y + 130), (232, 110, 160)) for x, y in ((510, 200), (690, 330), (630, 530), (390, 530), (330, 330))] + [("ellipse", (410, 270, 610, 470), (250, 200, 70))],
    "food": [("ellipse", (120, 380, 560, 860), (206, 50, 46)), ("rectangle", (330, 300, 350, 410), SCURO), ("polygon", [(520, 860), (930, 860), (930, 560), (520, 700)], (246, 206, 90)), ("ellipse", (640, 730, 720, 810), (214, 168, 60))],
    "beehive": [("ellipse", (330, 120, 690, 400), (222, 170, 80)), ("ellipse", (240, 250, 780, 600), (210, 152, 62)), ("ellipse", (200, 440, 820, 860), (222, 170, 80)), ("ellipse", (440, 640, 580, 790), (70, 44, 24))],
    "grid": [("rounded_rectangle", (150, 90, 880, 930), FERRO, {"radius": 40}), ("rounded_rectangle", (195, 135, 835, 885), (70, 76, 88), {"radius": 24})] + [("rounded_rectangle", (195, 165 + 92 * k, 835, 200 + 92 * k), (200, 120, 76), {"radius": 16}) for k in range(8)] + [("rectangle", (300 + 140 * k, 135, 312 + 140 * k, 885), FERRO) for k in range(4)],
    "door": [("rounded_rectangle", (300, 60, 730, 960), (226, 228, 232), {"radius": 30}), ("rounded_rectangle", (340, 110, 690, 910), (206, 210, 216), {"radius": 20}), ("rounded_rectangle", (640, 400, 672, 620), (60, 64, 74), {"radius": 14})],
    "ice": [("polygon", [(510, 90), (760, 300), (690, 820), (510, 940), (330, 820), (260, 300)], (150, 206, 240)), ("polygon", [(510, 90), (760, 300), (560, 380)], (206, 234, 250)), ("polygon", [(260, 300), (510, 90), (560, 380), (450, 860), (330, 820)], (178, 222, 246))],
    "hail": [("ellipse", (x - r, y - r, x + r, y + r), c) for x, y, r in ((330, 360, 190), (690, 330, 150), (560, 680, 210), (250, 720, 120), (810, 640, 110)) for r, c in ((r, (150, 176, 200)), (r * 0.72, (196, 214, 230)))],
    "router": [("rounded_rectangle", (120, 520, 900, 760), (58, 64, 76), {"radius": 60}), ("rectangle", (230, 200, 262, 530), (40, 44, 54)), ("rectangle", (495, 170, 527, 530), (40, 44, 54)), ("rectangle", (760, 200, 792, 530), (40, 44, 54))] + [("ellipse", (260 + 130 * k, 625, 300 + 130 * k, 665), (90, 220, 130)) for k in range(4)],
    "phone": [("rounded_rectangle", (300, 80, 724, 944), (40, 44, 54), {"radius": 70}), ("rounded_rectangle", (330, 150, 694, 860), (110, 170, 230), {"radius": 24}), ("ellipse", (490, 880, 534, 924), (90, 96, 110))] + [("rounded_rectangle", (372 + 110 * x, 220 + 120 * y, 452 + 110 * x, 300 + 120 * y), ((240, 200, 90), (232, 110, 160), (90, 200, 140))[(x + y) % 3], {"radius": 18}) for x in range(3) for y in range(3)],
    "piston": [("rounded_rectangle", (270, 120, 750, 470), FERRO, {"radius": 30}), ("rectangle", (270, 190, 750, 215), (74, 80, 90)), ("rectangle", (270, 250, 750, 275), (74, 80, 90)), ("rectangle", (460, 470, 560, 840), (120, 126, 138)), ("ellipse", (410, 780, 610, 970), FERRO), ("ellipse", (465, 830, 555, 920), (60, 64, 74))],
    "key": [("ellipse", (80, 330, 420, 690), (214, 168, 60)), ("ellipse", (170, 430, 320, 590), (120, 92, 40)), ("rectangle", (400, 475, 940, 545), (214, 168, 60)), ("rectangle", (700, 545, 760, 650), (214, 168, 60)), ("rectangle", (820, 545, 880, 620), (214, 168, 60))],
    "pipe": [("rounded_rectangle", (90, 440, 930, 580), (200, 120, 76), {"radius": 70}), ("ellipse", (860, 440, 940, 580), (90, 50, 30))],
}
FORME["smartphone"] = FORME["telephone"] = FORME["phone"]
FORME["grille"] = FORME["coil"] = FORME["grid"]; FORME["tube"] = FORME["pipe"]
FORME["bricks"] = FORME["wall"]; FORME["brick"] = [(t, q, (176, 78, 56) if k == 0 else (140, 58, 42) if k == 1 else (200, 104, 80)) for k, (t, q, _) in enumerate(FORME["block"])]


def disegna(fuori, testo):
    t, n = testo.lower(), 1024
    fondo = (150, 150, 150) if "medium gray" in t else (255, 255, 255)
    nome = (t.split("single ", 1)[-1] if "single " in t else t.removeprefix("a ")).split(",")[0].split(" seen from")[0].split(" sliced exactly")[0]
    if v := vera(nome, t):
        i, m = cornice(v, VERE / f"{v}.jpg", (255, 255, 255)), cornice(v, VERE / f"{v}.m.png", 0)
        if fondo != (255, 255, 255) or min(i.getpixel((m.getbbox()[0], m.getbbox()[1]))) < 235:      # un disegno su grigio, tagliato stretto: il grigio non e' della cosa
            i = Image.composite(i, Image.new("RGB", i.size, fondo), m)
        x = PngInfo()
        x.add_text("figura", v)
        i.save(fuori, pnginfo=x)
        return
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
    elif nome.split() and (forma := FORME.get(nome.split()[-1])):      # finte anche queste, ma si capisce che cosa sono
        for tipo, punti, colore, *resto in forma:
            getattr(d, tipo)(punti, fill=colore, **(resto[0] if resto else {}))
    else:                                   # una cosa qualunque: corpo, tre pezzi, un particolare
        d.ellipse((180, 250, 850, 800), fill=c(0)); d.ellipse((240, 290, 640, 560), fill=c(0, 0.6)); d.rounded_rectangle((420, 140, 610, 360), 50, fill=c(1))
        for k in range(3): d.ellipse((280 + 170 * k, 560, 400 + 170 * k, 680), fill=c(k + 2))
    px = np.asarray(i.filter(ImageFilter.GaussianBlur(1.2)).resize((512, 512), Image.LANCZOS)).astype(np.int16)
    m = np.abs(px - np.array(fondo)).max(2) > 12                        # un po' di grana sulla cosa: tinta unita non e' un'immagine vera
    px[m] += np.random.default_rng(h).integers(-7, 8, px.shape, dtype=np.int16)[m]
    Image.fromarray(px.clip(0, 255).astype(np.uint8)).save(fuori)


def sagoma(foto, fuori):
    """Come Vision, solo piu' semplice: quello che non e' del colore della cornice."""
    i = Image.open(foto)
    vero = i.info.get("figura")      # per i disegni veri la sagoma e' quella che ha fatto Vision
    i = i.convert("RGB")
    if max(i.size) > 1024:
        i.thumbnail((1024, 1024))
    p = np.asarray(i).astype(np.int16)
    fondo = np.median(np.concatenate([p[0], p[-1], p[:, 0], p[:, -1]]), 0)
    m = Image.fromarray(((np.abs(p - fondo).max(2) > 14) * 255).astype(np.uint8)).filter(ImageFilter.MedianFilter(5)).filter(ImageFilter.GaussianBlur(0.8))
    if vero:
        m = cornice(vero, VERE / f"{vero}.m.png", 0).resize(i.size)
    open(fuori + ".rgb", "wb").write(p.astype(np.uint8).tobytes()); open(fuori + ".m", "wb").write(m.tobytes())
    json.dump({"w": i.width, "h": i.height, "grande": list(Image.open(foto).size)}, open(fuori + ".json", "w"))


def fondale(testo, fuori):
    """Un posto FINTO, con scritto sopra che e' finto: serve a provare la strada (misure, distanze, scena), non a giudicare come viene.
    FONDALE=immagine.jpg nell'ambiente: quella al suo posto (un disegno vero fatto prima dal nostro disegnatore). La mappa delle distanze resta finta."""
    t, (W, H) = testo.lower(), (448, 672)
    cielo, terra = next(((np.array(a), np.array(b)) for k, a, b in (("seabed", (30, 120, 170), (190, 176, 130)), ("water", (120, 190, 235), (24, 92, 140)), ("tiled", (232, 226, 214), (176, 190, 196)), ("wooden", (236, 220, 196), (160, 112, 70)),
        ("sand", (250, 196, 130), (212, 160, 96)), ("snow", (150, 196, 235), (232, 240, 248)), ("grass", (130, 196, 245), (96, 150, 66)), ("space", (30, 22, 70), (90, 50, 130))) if k in t), (np.array((130, 180, 230)), np.array((120, 104, 90))))
    y, x = np.mgrid[0:H, 0:W]; v, u = y / H, x / W; o = 0.45 + 0.02 * np.sin(u * 7)
    p = np.where((v < o)[..., None], cielo * (0.62 + 0.45 * v / 0.45 + 0.12 * u)[..., None], terra * (1.05 - 0.55 * (v - 0.45) + 0.05 * np.sin(x / 9 + y / 5))[..., None])
    i = Image.fromarray(np.clip(p, 0, 255).astype(np.uint8)); d = ImageDraw.Draw(i)
    for k in range(4): d.polygon([(k * 130 - 60, 300), (k * 130 + 40, 235 - 12 * (k % 2)), (k * 130 + 150, 300)], fill=tuple(int(c * 0.7) for c in cielo))
    d.text((12, 12), "FONDALE FINTO", fill=(255, 255, 255))
    if os.environ.get("FONDALE"):
        i = Image.open(os.environ["FONDALE"]).convert("RGB").resize((W, H), Image.LANCZOS)
    vero = os.environ.get("FONDALI") == "veri"
    if vero:      # la distanza non c'e': l'orizzonte lo trova l'app dai colori, come quando il Profondimetro non risponde
        f = posto(testo)
        if not f:
            print("niente", file=sys.stderr)
            return
        i = Image.open(f).convert("RGB")
        open(fuori + ".nome", "w").write(f.stem)
    i.save(fuori + ".jpg", quality=88); open(fuori + ".rgb", "wb").write(i.resize((96, 144), Image.BOX).tobytes())
    if not vero: Image.fromarray(np.clip(np.where(v < o, 4, 4 + 251 * (v - 0.45) / 0.55), 0, 255).astype(np.uint8)).resize((224, 336)).save(fuori + ".png")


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
elif a[0] == "fondale":
    fondale(a[1], a[2])
