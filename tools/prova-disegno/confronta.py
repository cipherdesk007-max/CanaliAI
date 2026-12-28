"""Quanto si somigliano due cartelle di disegni (PSNR in dB: oltre 40 non si distinguono) e le immagini nel registro."""
import base64, io, os, sys
import numpy as np
from PIL import Image
if sys.argv[1] == "rgb":
    for c in ("lente", "lentetasselli"):
        for f in os.listdir(c) if os.path.isdir(c) else []:
            if f.endswith(".rgb"): Image.fromarray(np.fromfile(f"{c}/{f}", np.uint8).reshape(512, 512, 3)).save(f"{c}/{f[:-4]}.png"); os.remove(f"{c}/{f}")
elif sys.argv[1] == "mostra":
    for c in sys.argv[2:]:
        for f in sorted(os.listdir(c)) if os.path.isdir(c) else []:
            b = io.BytesIO(); Image.open(f"{c}/{f}").convert("RGB").save(b, "JPEG", quality=90); print("IMMAGINE", c, f[:-4], base64.b64encode(b.getvalue()).decode(), flush=True)
else:
    a, b = sys.argv[1:3]
    for f in sorted(set(os.listdir(a)) & set(os.listdir(b))):
        x, y = (np.asarray(Image.open(f"{c}/{f}").convert("RGB"), float) for c in (a, b)); d = np.abs(x - y); m = ((x - y) ** 2).mean()
        print(f"CONFRONTO {a} {b} {f[:-4]}: " + (f"PSNR {10 * np.log10(65025 / m):.1f} dB" if m else "identici") + f", scarto medio {d.mean():.2f}, massimo {d.max():.0f} su 255")
