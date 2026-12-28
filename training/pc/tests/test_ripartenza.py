"""La ripartenza da zero, una volta sola: che cosa va via, che cosa resta, e quando non si cancella niente."""
import hashlib, json, os, subprocess, sys, tempfile, unittest
from pathlib import Path

QUI = Path(__file__).resolve().parent
PROVA = """
import sys; sys.path.insert(0, sys.argv[1])
import json, hashlib
from studio import pezzi
sha = lambda x: hashlib.sha256(x).hexdigest()
pezzi.CATALOGO["voce"]["file"] = [{"nome": "v.onnx", "byte": 4, "sha": sha(b"VOCE")}]
pezzi.CATALOGO["testo4b"]["file"] = [{"nome": "modello.gguf", "byte": 4, "sha": sha(b"GGUF")}]
pezzi.CATALOGO["testo9b"]["file"] = [{"nome": "modello.gguf", "byte": 4, "sha": sha(b"NOVE")}]
import ripartenza
print("ESITO", json.dumps([ripartenza.riparti(), ripartenza.ferma, ripartenza.da_scaricare()]))
"""


class Ripartenza(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory(); self.addCleanup(t.cleanup)
        self.r = Path(t.name); self.h = self.r / "CanaliAI-PC"
        self.fuori = self.r / "Documenti"; self.fuori.mkdir(); (self.fuori / "tesi.txt").write_text("mia")
        for f, x in {"dati/canaliai-training.jsonl": "{}", "modelli/adattatori/canaliai-20260101-000000/mlx/a.safetensors": "x", "modelli/adattatori/attuale.json": "{}", "lavoro/lavoro.json": "{}", "coda.json": "[]",
                     "registro-iphone.txt": "x", "CanaliAI-per-Claude.zip": "x", "venv/bin/python": "x", "risultati/servizio.txt": "x", "risultati/esame.json": "{}", "risultati/servizio-errori.txt": "", "programma/data/seed.jsonl": "x",
                     "studio/lavori/A/finale/video.mp4": "x", "studio/atti/B/fatti/001/atto.mp4": "x", "studio/scene/c/index.html": "x", "studio/pezzi/voce/v.onnx": "VOCE", "studio/pezzi/testo4b/modello.gguf": "GGUF",
                     "studio/pezzi/testo9b/modello.gguf": "NOVE", "studio/pezzi/testo2b/modello.gguf": "x", "studio/pezzi/llama/llama-b0001/llama-server": "x", "studio/pezzi/chrome.zip": "x",
                     "memo.json": json.dumps({"pausa": True, "app": {"modello": "base"}, "richieste": ["r1"], "ultimo_esito": {"x": 1}, "inviato": "canaliai-x"}),
                     "regole.json": json.dumps({"v": 2, "voci": [{"id": "a", "testo": "Frasi corte."}], "file_spenti": ["x.jsonl"]}), "studio/mac.json": '{"id": "MAC"}', "studio/preferenze.json": '{"testi_spenti": false}',
                     "studio/misura.json": '{"v": 1}', "env/bin/python": "x", "miniforge/bin/conda": "x", "programma/pc/motore.py": "x", "nota mia.txt": "x"}.items():
            p = self.h / f; p.parent.mkdir(parents=True, exist_ok=True); p.write_text(x)

    def vai(self):
        r = subprocess.run([sys.executable, "-c", PROVA, str(QUI.parent)], capture_output=True, text=True, env=dict(os.environ, CANALIAI_HOME=str(self.h), HOME=str(self.r)))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.uscita = r.stdout
        return json.loads(r.stdout.rsplit("ESITO ", 1)[1])

    def file(self): return sorted(str(p.relative_to(self.h)) for p in self.h.rglob("*") if p.is_file() or p.is_symlink())

    def test_via_e_resta(self):
        self.assertEqual(self.vai(), [True, None, True])
        self.assertEqual(self.file(), sorted(["env/bin/python", "miniforge/bin/conda", "programma/pc/motore.py", "nota mia.txt", "memo.json", "regole.json", "ripartenza.json", "risultati/servizio-errori.txt", "risultati/servizio.txt",
                                              "studio/mac.json", "studio/preferenze.json", "studio/misura.json", "studio/pezzi/voce/v.onnx", "studio/pezzi/testo4b/modello.gguf"]))      # servizio.txt: quello nuovo
        m = json.loads((self.h / "memo.json").read_text()); r = json.loads((self.h / "regole.json").read_text())
        self.assertEqual((sorted(m), m["richieste"], r["voci"][0]["testo"], r["file_spenti"]), (["app", "avviso", "pausa", "richieste"], ["r1"], "Frasi corte.", []))
        # una volta sola: il lavoro nuovo non si tocca piu'
        (self.h / "dati").mkdir(); (self.h / "dati/nuovo.jsonl").write_text("nuovo")
        self.assertEqual(self.vai()[0], False); self.assertTrue((self.h / "dati/nuovo.jsonl").exists())

    def test_modello_scelto_e_modello_rovinato(self):
        (self.h / "studio/testo.json").write_text('{"modello": "testo9b"}'); (self.h / "studio/pezzi/voce/v.onnx").write_text("ECOV")
        self.vai(); f = self.file()
        self.assertIn("studio/pezzi/testo9b/modello.gguf", f); self.assertNotIn("studio/pezzi/testo4b/modello.gguf", f); self.assertNotIn("studio/pezzi/voce/v.onnx", f)

    def test_file_rovinato_niente_si_cancella(self):
        for rel in ("memo.json", "regole.json", "studio/mac.json"):
            with self.subTest(rel):
                buono = (self.h / rel).read_text(); (self.h / rel).write_text("{rotto")
                prima = self.file(); e = self.vai()
                self.assertEqual((e[0], self.file()), (False, prima)); self.assertIn("Non ho cancellato", e[1])
                (self.h / rel).write_text(buono)
        self.assertTrue(self.vai()[0], "sistemato il file si fa")

    def test_collegamenti_simbolici(self):
        import shutil
        shutil.rmtree(self.h / "dati"); (self.h / "dati").symlink_to(self.fuori)
        shutil.rmtree(self.h / "studio/atti"); (self.h / "studio/lavori/A/fuori").symlink_to(self.fuori); (self.h / "risultati/r").symlink_to(self.fuori / "tesi.txt")
        (self.h / "studio/pezzi/altro").symlink_to(self.fuori)
        self.assertTrue(self.vai()[0])
        self.assertEqual((self.fuori / "tesi.txt").read_text(), "mia")
        self.assertFalse((self.h / "studio/lavori").exists()); self.assertTrue((self.h / "dati").is_symlink())
        self.assertIn("dati", json.loads((self.h / "ripartenza.json").read_text())["rimasti"])

    def test_tutto_il_programma_e_un_collegamento(self):
        vera = self.r / "vera"; self.h.rename(vera); self.h.symlink_to(vera)
        self.assertEqual(self.vai()[0], False); self.assertTrue((vera / "dati/canaliai-training.jsonl").exists())

    def test_interrotta_a_meta(self):
        (self.h / "ripartenza.json").write_text('{"numero": 1, "fatta": false}')
        self.assertTrue(self.vai()[0]); self.assertFalse((self.h / "dati").exists())

    def test_mac_pieno(self):
        """Il segno non si scrive: prima si fa posto con i lavori. Se non basta ci si ferma, e il programma si accende lo stesso."""
        global PROVA
        vera, corpo = PROVA, """import comune, ripartenza
vero, volte = ripartenza.scrivi_json, []
def finto(p, o):
    if p.name == 'ripartenza.json' and len(volte) < QUANTE:
        volte.append(1); raise OSError(28, 'No space left on device')
    vero(p, o)
ripartenza.scrivi_json = finto
"""
        try:
            PROVA = vera.replace("import ripartenza\n", corpo.replace("QUANTE", "9"))
            e = self.vai(); f = self.file()
            self.assertFalse(e[0]); self.assertIn("posto", e[1]); self.assertIn("dati/canaliai-training.jsonl", f); self.assertIn("modelli/adattatori/attuale.json", f)
            PROVA = vera.replace("import ripartenza\n", corpo.replace("QUANTE", "1"))
            self.assertTrue(self.vai()[0]); self.assertFalse((self.h / "dati").exists())
        finally:
            PROVA = vera

    def test_spento_in_ogni_punto(self):
        """Il Mac si spegne dopo la prima, la seconda… cosa tolta: riaperto finisce, e il risultato e' sempre lo stesso."""
        global PROVA
        import shutil
        vera, copia = PROVA, self.r / "copia"
        shutil.copytree(self.h, copia); self.vai(); fine = self.file(); n = 0
        try:
            while True:
                shutil.rmtree(self.h); shutil.copytree(copia, self.h); n += 1
                PROVA = vera.replace("import ripartenza\n", f"""import os, ripartenza
vero, volte = ripartenza._togli, []
def finto(rel, r):
    b = vero(rel, r); volte.append(1)
    if len(volte) == {n}: print('ESITO "spento"', flush=True); os._exit(0)
    return b
ripartenza._togli = finto
""")
                if self.vai() != "spento":
                    break
                PROVA = vera
                self.assertTrue(self.vai()[0]); self.assertEqual(self.file(), fine, f"spento al punto {n}")
                self.assertEqual(json.loads((self.h / "memo.json").read_text())["richieste"], ["r1"])
        finally:
            PROVA = vera
        self.assertGreater(n, 20)

    def test_orologio(self):
        """La data del segno non conta: spostata indietro o avanti non si rifa'."""
        self.vai(); (self.h / "dati").mkdir(); (self.h / "dati/nuovo.jsonl").write_text("nuovo")
        for q in (0, 4e9):
            s = json.loads((self.h / "ripartenza.json").read_text()); (self.h / "ripartenza.json").write_text(json.dumps(dict(s, quando=q)))
            self.assertFalse(self.vai()[0]); self.assertTrue((self.h / "dati/nuovo.jsonl").exists())

    def test_segno_illeggibile_o_mac_nuovo(self):
        (self.h / "ripartenza.json").write_text("{mez"); prima = self.file()
        self.assertFalse(self.vai()[0]); self.assertEqual([f for f in self.file() if f != "risultati/servizio.txt"], [f for f in prima if f != "risultati/servizio.txt"])
        self.h = self.r / "nuovo"; self.h.mkdir()
        self.assertEqual(self.vai(), [True, None, True]); self.assertNotIn("ripartito", self.uscita)


if __name__ == "__main__":
    unittest.main()
