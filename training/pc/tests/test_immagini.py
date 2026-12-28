#!/usr/bin/env python3
"""Prove vere del disegno, con Chrome (anche senza scheda grafica: lento ma uguale). Servono:
  CANALIAI_CHROME=/percorso/chrome CANALIAI_FFMPEG=/percorso/ffmpeg   python -m unittest tests.test_immagini
"""
import base64, io, os, signal, sys, tempfile, threading, time, unittest
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path.insert(0, str(QUI.parent))
os.environ.setdefault("CANALIAI_HOME", tempfile.mkdtemp())
os.environ.setdefault("CANALIAI_CAMPIONI", "1")
import numpy as np
from studio import browser, fai_video as F

SCENA = QUI.parents[2] / "CanaliAI/Resources/Scene"
LIBERA = F.STRADE[2]          # WebCodecs senza scheda grafica


@unittest.skipUnless(browser.trova(), "manca Chrome")
class Immagini(unittest.TestCase):
    def setUp(self): self.d = Path(tempfile.mkdtemp())

    def test_testi_uguali_alla_pagina(self):
        """Il fotogramma mandato al video e' identico a quello che si vede nella pagina (come lo fotografa l'iPhone)."""
        from PIL import Image
        with F.Browser() as b:
            for formato, look, i in (("vertical", "documentary", 40), ("horizontal", "synthwave", 20), ("vertical", "luxury", 75)):
                v, r = F.campione(formato, look)
                p = F.apri_scena(b, SCENA, F.specifica(v, r), r, formato)
                W = 1080 if formato == "vertical" else 1920
                nostro = Image.open(io.BytesIO(base64.b64decode(p.esegui(f"__mac.foto({i}, {W}, 1)", attesa=120)))).convert("RGB")
                vero = Image.open(io.BytesIO(base64.b64decode(p.chiama("Page.captureScreenshot", format="png")["data"]))).convert("RGB")
                self.assertEqual(nostro.size, vero.size)
                x = np.abs(np.asarray(nostro, int) - np.asarray(vero, int)).max(2)
                print(f"{look}: differenza media {x.mean():.2f}, pixel diversi {(x > 40).mean() * 100:.3f}%", flush=True)
                self.assertLess((x > 40).mean(), 0.006)          # il titolo puo' spostarsi di un pixel su 1920: arrotondamento di Chrome
                p.chiudi()

    def test_sempre_uguali(self):
        """Stesso istante = stessa immagine, anche ripartendo da un Chrome nuovo e da un altro punto del video.
        Senza scheda grafica qualche decina di pixel puo' cambiare di 1 su 255 (arrotondamento di Chrome): se le impronte non tornano si contano i pixel."""
        from PIL import Image
        v, r = F.campione("vertical", "neon"); giri, foto = [], []
        for da in (58, 61):
            with F.Browser() as b:
                p, imp = F.apri_scena(b, SCENA, F.specifica(v, r), r, "vertical"), {}
                F.disegna(p, da, 64, LIBERA, self.d / "a.h264", impronte=imp); giri.append(imp)
                foto.append({k: np.asarray(Image.open(io.BytesIO(base64.b64decode(p.esegui(f"__mac.foto({k}, 1080, 1)", attesa=120)))).convert("RGB"), int) for k in range(61, 64)})
        self.assertEqual(sorted(giri[0]), list(range(58, 64)))
        self.assertEqual(sorted(giri[1]), list(range(61, 64)))
        for k in giri[1]:
            x = np.abs(foto[0][k] - foto[1][k]).max(2)
            if giri[0][k] != giri[1][k]:
                print(f"fotogramma {k}: {(x > 0).sum()} pixel diversi, al massimo di {x.max()} su 255", flush=True)
            self.assertLessEqual(x.max(), 2, f"fotogramma {k}")
            self.assertLess((x > 0).mean(), 0.001, f"fotogramma {k}")

    def test_chrome_cade(self):
        """Chrome ucciso a meta': si riapre e continua dai pezzi gia' fatti."""
        v, r = F.campione("vertical", "pastel"); aperti, passi = [], []
        r["durate"], F.PEZZO = [0.5, 0.5], 10

        def apri():
            aperti.append(F.Browser()); return aperti[-1]

        def avanza(f, s):
            passi.append(f)
            if f > 0.35 and len(aperti) == 1:
                os.kill(aperti[0].p.pid, signal.SIGKILL)
        F.time.sleep, dormi = (lambda s: None if s >= 2 else dormi(s)), time.sleep
        try:
            v["spec"]["shots"] = [dict(x, duration=2) for x in v["spec"]["shots"]]
            self.assertEqual(F.rendi(v, dict(r, durate=[0.5, 0.5]), self.d, SCENA, LIBERA, avanza, apri), 30)
        finally:
            F.time.sleep, F.PEZZO = dormi, 150
        self.assertEqual((len(aperti), len(list((self.d / "pezzi").glob("*.h264")))), (2, 3))

    def test_niente_rete(self):
        with F.Browser() as b:
            p = b.pagina(100, 100, file={"a.html": b"<p>ciao"}); p.vai("a.html"); F._aspetta(p, "document.readyState === 'complete'", 10)
            for u in ("https://example.com/", "http://127.0.0.1:8765/info", "https://canaliai.invalid/../../etc/passwd", "file:///etc/passwd"):
                self.assertEqual(p.esegui(f"fetch('{u}').then(() => 'aperto', () => 'chiuso')"), "chiuso", u)


if __name__ == "__main__":
    unittest.main()
