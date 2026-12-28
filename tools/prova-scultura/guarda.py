"""Fogli da guardare, in base64 nel registro. guarda.py ritagli | guarda.py viste <cartella di .splat>: ogni oggetto da quattro lati."""
import base64, io, os, sys
import numpy as np
from PIL import Image
def mostra(nome, im):
    b = io.BytesIO(); im.save(b, "JPEG", quality=85); im.save(nome + ".jpg"); print("IMMAGINE", nome, base64.b64encode(b.getvalue()).decode(), flush=True)
def disegna(d, giro, lato=300):
    f = d[:, :24].copy().view("<f4").astype(np.float64); rgb, a = d[:, 24:27] / 255.0, d[:, 27] / 255.0
    # nel file l'alto e' -y e il davanti e' x (ScultoreMacchie.swift)
    p = np.stack([-f[:, 2], -f[:, 1], f[:, 0]], 1); lo, hi = np.quantile(p, 0.005, 0), np.quantile(p, 0.995, 0); p -= (lo + hi) / 2; g = np.radians(giro)
    x, z = p[:, 0] * np.cos(g) - p[:, 2] * np.sin(g), p[:, 0] * np.sin(g) + p[:, 2] * np.cos(g); e = np.radians(12); y, z = p[:, 1] * np.cos(e) - z * np.sin(e), p[:, 1] * np.sin(e) + z * np.cos(e)
    k = lato * 0.86 / max(np.linalg.norm((hi - lo)[[0, 2]]), (hi - lo)[1], 1e-6); X, Y = lato / 2 + x * k, lato / 2 - y * k; s = np.clip(np.sort(f[:, 3:6], 1)[:, 1:].mean(1) * k, 0.45, 12)
    t = np.zeros((lato, lato, 3)) + 0.12
    for i in np.argsort(z):
        r = int(np.ceil(2.5 * s[i])); u, v = int(X[i]), int(Y[i]); x0, x1, y0, y1 = max(0, u - r), min(lato, u + r + 1), max(0, v - r), min(lato, v + r + 1)
        if x0 >= x1 or y0 >= y1: continue
        w = a[i] * np.exp(-((np.arange(x0, x1) + 0.5 - X[i]) ** 2 + (np.arange(y0, y1)[:, None] + 0.5 - Y[i]) ** 2) / (2 * s[i] ** 2)); t[y0:y1, x0:x1] += w[..., None] * (rgb[i] - t[y0:y1, x0:x1])
    return Image.fromarray((t.clip(0, 1) * 255).astype(np.uint8))
if sys.argv[1] == "ritagli":
    n = sorted({f.rsplit("-", 1)[0] for f in os.listdir("ritagli")}); F = Image.new("RGB", (4 * 2 * 200, (len(n) + 3) // 4 * 200))
    for i, q in enumerate(n):
        for j, c in enumerate(("vision", "pulito")):
            try: im = Image.open(f"ritagli/{q}-{c}.jpg").convert("RGB")
            except FileNotFoundError: continue
            im.thumbnail((196, 196)); F.paste(im, ((i % 4 * 2 + j) * 200, i // 4 * 200))
    print("ORDINE", *n); mostra("ritagli-foglio", F)
else:
    c = sys.argv[2]; n = sorted(f[:-6] for f in os.listdir(c) if f.endswith(".splat"))
    for q in n:
        d = np.fromfile(f"{c}/{q}.splat", np.uint8).reshape(-1, 32); F = Image.new("RGB", (1200, 300))
        for j, g in enumerate((0, 90, 180, 270)): F.paste(disegna(d, g), (300 * j, 0))
        mostra(f"{c}-{q}", F)
