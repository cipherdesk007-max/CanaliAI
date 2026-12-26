#!/usr/bin/env python3
"""Il disegno del telefono, su Linux: la stessa pagina e le stesse chiamate di CanaliAI/Render/PaginaWebKit.swift (carica, prepara, disegna, foto dello schermo), un file per atto.
  telefono_finto.py --lavoro CARTELLA --uscita CARTELLA
Riparte dagli atti gia' fatti. Accanto agli atti lascia, senza perdite, i fotogrammi di prova (meta' atto) e quelli attorno ai tagli."""
import argparse, base64, os, subprocess, sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[4] / "training/pc"))
from studio import fai_atti as F
from studio.browser import Browser

ap = argparse.ArgumentParser()
ap.add_argument("--lavoro", type=Path, required=True)
ap.add_argument("--uscita", type=Path, required=True)
a = ap.parse_args()
a.uscita.mkdir(parents=True, exist_ok=True)
lav = F.leggi(a.lavoro / "lavoro.json")
tagli = {x["da"] for x in lav["atti"]}
tieni = {x["da"] + (x["a"] - x["da"]) // 2 for x in lav["atti"]} | {k + d for k in tagli for d in (-2, -1, 0, 1)}
da_fare = [x for x in lav["atti"] if not (a.uscita / f"{x['n']:03d}.mp4").exists()]
if da_fare:
    with Browser() as b:
        p = F.apri_giro(b, lav, a.lavoro)
        for x in da_fare:
            p.esegui(f"window.__video.prepara({{ atto: '{x['id']}' }})", attesa=300)
            t0, tmp = time.time(), a.uscita / f".{x['n']:03d}.mp4"
            # come SceneRenderer.uscitaVideo: High, 12 Mbit, BT.709, chiave ogni 60, niente fotogrammi riordinati
            f = subprocess.Popen([os.environ.get("CANALIAI_FFMPEG", "ffmpeg"), "-v", "error", "-y", "-f", "image2pipe", "-c:v", "png", "-r", "30", "-i", "-", "-vf", "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p",
                                  "-c:v", "libx264", "-threads", "2", "-profile:v", "high", "-b:v", "12M", "-g", "60", "-bf", "0", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", tmp], stdin=subprocess.PIPE)
            for k in range(x["da"], x["a"]):
                if '"ok":true' not in p.esegui(f"(async () => {{ const r = await window.__video.disegna({k} / 30, {{}}); await new Promise((s) => requestAnimationFrame(() => s())); return r; }})()", attesa=120):
                    raise SystemExit(f"fotogramma {k} non disegnato")
                png = base64.b64decode(p.chiama("Page.captureScreenshot", format="png")["data"])
                f.stdin.write(png)
                if k in tieni:
                    (a.uscita / f"f{k:05d}.png").write_bytes(png)
                if (k - x["da"]) % 20 == 0:
                    print(f"atto {x['n'] + 1}: {k - x['da']} di {x['a'] - x['da']}, {(time.time() - t0) / (k - x['da'] + 1):.2f} s a fotogramma", flush=True)
            f.stdin.close()
            if f.wait():
                raise SystemExit("ffmpeg non ha scritto l'atto")
            (a.uscita / f"{x['n']:03d}.secondi").write_text(f"{(time.time() - t0) / (x['a'] - x['da']):.3f}")
            os.replace(tmp, a.uscita / f"{x['n']:03d}.mp4")
print("tutti gli atti disegnati", flush=True)
