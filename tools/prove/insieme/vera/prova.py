#!/usr/bin/env python3
"""Uno Short vero del giro nuovo diviso fra un telefono finto e il programma vero del Mac, unito e confrontato con quello intero.

  prova.py --short CARTELLA --uscita CARTELLA --app PROGRAMMA [--stacca]
CARTELLA dello short: scena.json, tempi.json, linea.json, short.mp4 (intero, fatto tutto in una volta). PROGRAMMA: TIENI=... tools/prove/insieme/prova.sh.
Prima il telefono finto disegna i suoi atti (telefono_finto.py), poi parte il Mac: un solo Chrome per volta. --stacca: il cavo si toglie mentre il Mac disegna."""
import argparse, hashlib, json, os, shutil, subprocess, sys, time
from pathlib import Path

RADICE = Path(__file__).resolve().parents[4]
sys.path[:0] = [str(RADICE / "training/pc/tests"), str(RADICE / "training/pc")]
from test_insieme import SCENA, Insieme
from studio import fai_video as V

np = V.np
ap = argparse.ArgumentParser()
for x in ("--short", "--uscita", "--app"):
    ap.add_argument(x, type=Path, required=True)
ap.add_argument("--stacca", action="store_true")
A = ap.parse_args()
FF = os.environ.get("CANALIAI_FFMPEG", "ffmpeg")


def lavoro():
    d = A.uscita / "a/lavoro"
    d.mkdir(parents=True, exist_ok=True)
    if not (d.parent / "scena/x").exists():
        shutil.copytree(SCENA, d.parent / "scena/x")
    for n in ("scena.json", "tempi.json"):
        shutil.copy(A.short / n, d / n)
    li = json.loads((A.short / "linea.json").read_text())
    V.scrivi(d / "lavoro.json", {"v": 1, "id": "A", "titolo": json.loads((d / "scena.json").read_text()).get("titolo") or "Short", "formato": "vertical", "scena": "x", "quadri": li["fotogrammi"],
                                 "atti": [{"n": n, "id": a["id"], "da": a["da"], "a": a["a"], "passo": 1} for n, a in enumerate(li["atti"])]})
    return d


class Vera(Insieme):
    def runTest(self):
        d, tel = lavoro(), A.uscita / "tel"
        subprocess.run([sys.executable, str(Path(__file__).with_name("telefono_finto.py")), "--lavoro", d, "--uscita", tel], check=True)
        # il programma del Mac com'e': motore, atti.py, fai_atti.py e Chrome veri; di finto solo il cavo
        self.env = {"PROVA_STRADA": json.dumps(V.STRADE[3]), "CANALIAI_FFMPEG": FF, "CANALIAI_VOCE": "x", "CANALIAI_CHROME": os.environ["CANALIAI_CHROME"]}
        self.cavo(collegato=True)
        self.parti()
        t0, tolto, casa = time.time(), None, self.home / "telefono"
        p = subprocess.Popen(["stdbuf", "-oL", str(A.app), "--giro", str(self.docs), str(casa), str(SCENA), str(d), str(tel)], stdout=subprocess.PIPE, text=True)
        os.set_blocking(p.stdout.fileno(), False)
        righe, resto, tornato = [], "", False
        while p.poll() is None or resto:
            resto += p.stdout.read() or ""
            *nuove, resto = resto.split("\n")
            for r in nuove:
                righe.append(r)
                print(r, flush=True)
            if p.poll() is not None:
                break
            c = self.stato_atti().get("corso") or {}
            if A.stacca and tolto is None and c.get("progresso", 0) > 0.05:
                tolto = (time.time(), c["n"], c["progresso"])
                self.cavo(collegato=False)
                print(f"{time.time() - t0:6.0f} s  CAVO STACCATO: il Mac era all'atto {c['n'] + 1}, {c['progresso'] * 100:.0f}%", flush=True)
            time.sleep(0.5)
        for r in (p.stdout.read() or "").splitlines():
            righe.append(r)
        self.assertEqual(p.returncode, 0)
        atti = [r.split(" ", 3)[1:] for r in righe if r.startswith("ATTO ")]
        print(f"finito in {time.time() - t0:.0f} s; atti: " + ", ".join(f"{int(n) + 1} {chi}" for n, chi, _ in atti))
        if A.stacca:
            self.assertTrue(tolto)
            self.assertEqual({chi for _, chi, _ in atti}, {"telefono"} if not any(c == "mac" for _, c, _ in atti) else {"telefono", "mac"})
            self.assertEqual(atti[tolto[1]][1], "telefono", "l'atto in mano al Mac torna al telefono")
            self.cavo(collegato=True)
            time.sleep(12)
            self.assertFalse(list((self.at).glob("*/fatti/*/esito.json")), "al ritorno il Mac non manda un atto gia' fatto")
            s = self.stato_atti()
            print("cavo riattaccato: il Mac", "disegna ancora" if s.get("corso") else "e' fermo", "e non manda niente")
            self.assertFalse(s.get("corso"))
        else:
            self.assertEqual({chi for _, chi, _ in atti}, {"telefono", "mac"})
        fine = A.uscita / ("staccato.mp4" if A.stacca else "diviso.mp4")
        el = A.uscita / "elenco.txt"
        el.write_text("".join(f"file '{f}'\n" for _, _, f in atti))
        # come UnisciAtti e Muxer: gli atti si attaccano senza ricomprimere, l'audio e' quello dello short intero
        subprocess.run([FF, "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", el, "-i", A.short / "short.mp4", "-map", "0:v", "-map", "1:a", "-c", "copy", fine], check=True)
        shutil.copytree(self.home / "studio/atti", A.uscita / "mac", dirs_exist_ok=True, ignore=shutil.ignore_patterns("scena"))


if __name__ == "__main__":
    A.uscita.mkdir(parents=True, exist_ok=True)
    import unittest
    r = unittest.TextTestRunner().run(Vera())
    sys.exit(not r.wasSuccessful())
