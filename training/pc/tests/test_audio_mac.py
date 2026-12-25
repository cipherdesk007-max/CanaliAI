#!/usr/bin/env python3
"""L'audio del Mac (studio/audio.js) contro il codice Swift dell'app, con la stessa voce. Serve Node e telefono-finto (telefono_swift/compila.sh):
  TELEFONO_FINTO=/percorso/telefono-finto python -m unittest tests.test_audio_mac"""
import json, os, shutil, subprocess, tempfile, unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

QUI, SWIFT = Path(__file__).resolve().parent, os.environ.get("TELEFONO_FINTO")
FRASI = ["Perché il mare è salato, ma i fiumi no?", "In un litro d'acqua ci sono 35 grammi di sale.", "Lo portano i fiumi, dalle rocce. Iscriviti per altri."]
STILI = ["reveal", "city", "orbs", "turntable", "flythrough", "reveal"]
LOOK, MOOD = "neon cinematic documentary pastel synthwave nature blueprint luxury".split(), "energetic tense calm epic warm mysterious".split()


def parlato(n, seme):
    """Rumore modulato come una voce: sillabe e pause, 44,1 kHz."""
    r = np.random.default_rng(seme)
    s = [np.sin(np.linspace(0, np.pi, k := int(r.integers(4000, 9000)))) * r.uniform(-.3, .3, k) for _ in range(n)]
    return np.concatenate([np.zeros(4000), *[x for y in s for x in (y, np.zeros(int(r.integers(200, 6000))))], np.zeros(6000)]).astype(np.float32)


def duello(q, n):
    """Una scena d'azione con tutti gli esiti."""
    colpi = [{"chi": "ab"[k % 2], "mossa": ["pugno", "energia", "picchiata", "calcio"][(q + k) % 4], "esito": ["colpo", "parata", "schiva", "ko"][(q + k) % 4], "danno": .2, "forte": k == 1} for k in range(2 + q % 2)]
    return {"mode": "vs" if q == 0 else "vittoria" if q == n - 1 else "azione", "a": "zefira", "b": "cenere", "arena": "tetto", "hpA": 1, "hpB": 1, "beats": colpi if 0 < q < n - 1 else []}


@unittest.skipUnless(SWIFT and shutil.which("node"), "servono telefono-finto e node")
class Audio(unittest.TestCase):
    def test_uguale_allo_swift(self):
        casi = [(l, MOOD[(i * 2 + k * 3 + i // 3) % 6], 31 * (i + 1) + k * 977, 6, None) for i, l in enumerate(LOOK) for k in (0, 1)]
        casi += [("cinematic", "epic", 5, 20, 5), ("neon", "calm", 5, 4, 0)]         # lungo a capitoli; senza musica
        casi += [("neon", "epic", 9, 6, "duello"), ("nature", "tense", 12, 7, "duello")]
        with ThreadPoolExecutor(4) as e:
            for nome, err in e.map(self.caso, casi):
                self.assertLess(err, -60, nome)

    def caso(self, c):
        look, mood, seme, n, extra = c
        d = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, d)
        scene = [{"stile": STILI[q % 6], "titolo": "Un titolo" if q % 2 == 0 else "", "testo": FRASI[q % 3], **({"capitolo": q // extra} if isinstance(extra, int) and extra else {}), **({"duello": duello(q, n)} if extra == "duello" else {})} for q in range(n)]
        (d / "c.json").write_text(json.dumps({"titolo": "x", "formato": "vertical", "look": look, "mood": mood, "seme": seme, "musica": extra != 0, "scene": scene}))
        (d / "l.json").write_text(subprocess.run([SWIFT, "progetto", str(d / "c.json")], capture_output=True, text=True, check=True).stdout)
        for i, b in enumerate(json.loads((d / "l.json").read_text())["video"]["audio"]["battute"]):
            for k, p in enumerate(b["pezzi"]):
                parlato(len(p["parole"]) * 2, i * 10 + k).tofile(d / f"{i}-{k}.raw")
        subprocess.run(["node", str(QUI / "confronta_audio.js"), str(d / "l.json"), str(d), str(d / "a")], check=True)
        subprocess.run([SWIFT, "audio", str(d / "l.json"), str(d), str(d / "a")], check=True)
        s, j = json.loads((d / "a.json").read_text()), json.loads((d / "a.js.json").read_text())
        x, y = np.fromfile(d / "a.f32", np.float32), np.fromfile(d / "a.js.f32", np.float32)
        nome = f"{look}/{mood}"
        self.assertEqual((len(x), s["durate"], s.get("firma")), (len(y), j["durate"], j["firma"]), nome)
        self.assertEqual([(e["kind"], round(e["t"], 3)) for e in s["effetti"]], [(e["kind"], round(e["t"], 3)) for e in j["effetti"]], nome)
        for a, b in zip(s["parole"], j["parole"]):
            np.testing.assert_allclose(a, b, atol=1e-3, err_msg=nome)
        for k in ("rms", "basso"):
            np.testing.assert_allclose(s[k], j[k], atol=2e-3, err_msg=nome)
        return nome, 20 * np.log10(np.sqrt(((x - y) ** 2).mean()) / np.sqrt((x ** 2).mean()))


if __name__ == "__main__":
    unittest.main()
