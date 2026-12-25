#!/usr/bin/env python3
"""Prove del programma del Mac con un iPhone finto: il motore vero gira in un processo a parte.

  ~/CanaliAI-PC/env/bin/python -m unittest discover -s training/pc/tests -v
"""
import hashlib, json, os, signal, socket, subprocess, sys, tempfile, time, unittest, urllib.error, urllib.request, zipfile
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path.insert(0, str(QUI.parent))


def es(testo, risposta="Va bene."):
    return json.dumps({"messages": [{"role": "system", "content": "Sei l'assistente dell'app."}, {"role": "user", "content": testo},
                                    {"role": "assistant", "content": risposta}]}, ensure_ascii=False)


class Prova(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        r = Path(self.tmp.name)
        self.home, self.disco = r / "home", r / "iphone"
        self.docs = self.disco / "Documents/Data/Application/A1/Documents"
        vecchia = self.disco / "Documents/Data/Application/B2/Documents"      # altra copia, non piu' usata
        for d in (self.docs, vecchia, self.home):
            d.mkdir(parents=True)
            if d != self.home:
                (d / "canaliai.json").write_text("{}")
        os.utime(vecchia / "canaliai.json", (1e9, 1e9))
        self.finto(pausa=0.05)
        self.cavo(collegato=False)
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            self.porta = s.getsockname()[1]
        self.p = None

    def tearDown(self):
        if self.p and self.p.poll() is None:
            self.p.terminate()
            self.p.wait(20)
        self.tmp.cleanup()

    # ---- attrezzi
    def finto(self, **k): (self.home / "finto.json").write_text(json.dumps(k))
    def cavo(self, **k): (self.disco.parent / "cavo.json").write_text(json.dumps(k))

    def accendi(self, **env):
        self.registro = open(self.home / "uscita.txt", "a")
        self.p = subprocess.Popen([sys.executable, str(QUI / "avvia_motore.py")], stdout=self.registro, stderr=subprocess.STDOUT,
                                  env=dict(os.environ, CANALIAI_HOME=str(self.home), FINTO_IPHONE=str(self.disco), CANALIAI_ESAME="0",
                                           CANALIAI_PORTA=str(self.porta), CANALIAI_PYTHON_OK="1", **env))
        self.aspetta(lambda: self.gui(), "finestra")

    def http(self, via, dati=None, **h):
        r = urllib.request.Request(f"http://127.0.0.1:{self.porta}{via}", data=dati, headers=h)
        with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(r, timeout=20) as x:
            return json.load(x)

    def gui(self):
        try:
            return self.http("/gui/stato")
        except OSError:
            return None

    def tocca(self, nome, **dati): return self.http("/gui/azione/" + nome, json.dumps(dati).encode(), **{"X-CanaliAI-GUI": "1"})

    def aspetta(self, cosa, nome, secondi=90):
        fine = time.time() + secondi
        while time.time() < fine:
            if r := cosa():
                return r
            time.sleep(0.2)
        self.fail(f"mai successo: {nome}\n" + (self.home / "uscita.txt").read_text()[-3000:])

    def esempi(self, n, da=0):
        corpo = "".join(es(f"domanda {i}") + "\n" for i in range(da + n)).encode()
        (self.docs / "canaliai-training.jsonl").write_bytes(corpo)
        (self.docs / "canaliai-training.json").write_text(json.dumps({"v": 1, "righe": da + n, "sha256": hashlib.sha256(corpo).hexdigest()}))

    def stato(self):
        try:
            return json.loads((self.docs / "canaliai-pc-stato.json").read_text())
        except (OSError, ValueError):
            return {}

    def consegnati(self):
        d = self.docs / "Adattatori"
        return sorted(x.name for x in d.iterdir() if not x.name.startswith(".")) if d.exists() else []

    def righe(self, testo): return (self.home / "uscita.txt").read_text().count(testo)
    def fase(self, *f): return lambda: self.stato().get("fase") in f

    def buono(self, nome):
        import converti_adattatore as c
        self.assertEqual(c.controlla(self.docs / "Adattatori" / nome), 300)
        s = json.loads((self.docs / "Adattatori" / nome / "canaliai.json").read_text())
        self.assertEqual(s["id"], hashlib.sha256((self.docs / "Adattatori" / nome / "adapters.safetensors").read_bytes()).hexdigest()[:16])
        return s

    # ---- prove
    def test_01_prima_volta_senza_novita(self):
        self.accendi()
        self.assertFalse(self.gui()["iphone"]["collegato"])
        self.cavo(collegato=True)
        self.aspetta(self.fase("fatto"), "stato scritto")
        time.sleep(3)
        self.assertEqual(self.consegnati(), [], "il modello iniziale e' gia' nell'app: non si copia")
        self.assertEqual(self.righe("addestro"), 0)
        s = self.stato()
        self.assertEqual((s["v"], s["esempi"]), (2, 109))
        self.assertFalse((self.disco / "Documents/Data/Application/B2/Documents/canaliai-pc-stato.json").exists())

    def test_02_dati_nuovi_poi_niente_poi_altri(self):
        self.esempi(6); self.cavo(collegato=True); self.accendi()
        self.aspetta(self.consegnati, "adattatore consegnato")
        self.aspetta(self.fase("fatto"), "fatto")
        nome = self.consegnati()[0]
        self.assertEqual(self.buono(nome)["esempi"], 115)
        self.assertEqual(self.stato()["modello"], nome)
        time.sleep(4)
        self.assertEqual((self.consegnati(), self.righe("parto da")), ([nome], 0))   # niente di nuovo: non rifa'
        self.esempi(5, da=6)
        self.aspetta(lambda: len(self.consegnati()) == 2, "secondo adattatore")
        self.assertEqual(self.buono(self.consegnati()[1])["esempi"], 120)
        self.assertEqual(self.gui()["modello"]["precedente"], nome)
        self.assertTrue(self.tocca("indietro")["ok"])
        self.aspetta(lambda: len(self.consegnati()) == 2 and nome not in self.consegnati(), "modello di prima rimesso")
        s = self.buono(self.consegnati()[1])
        self.assertEqual((s["ripristino"], s["esempi"]), (nome, 115))
        self.assertEqual(s["id"], json.loads((self.home / "modelli/adattatori" / s["nome"] / "mlx/canaliai.json").read_text())["id"])
        time.sleep(2)
        self.assertEqual(self.gui()["nuovi"], 0, "dopo il ritorno non deve riaddestrare da solo")

    def test_03_staccato_durante_addestramento(self):
        self.finto(pausa=0.6); self.esempi(5); self.cavo(collegato=True); self.accendi()
        self.aspetta(self.fase("addestro"), "addestro")
        self.cavo(collegato=False)
        self.aspetta(lambda: not self.gui()["iphone"]["collegato"], "staccato")
        self.aspetta(lambda: self.gui()["lavoro"]["fase"] == "pronto", "finisce senza telefono")
        self.assertEqual(self.consegnati(), [])
        self.cavo(collegato=True)
        self.aspetta(self.consegnati, "consegna al ritorno")
        self.buono(self.consegnati()[0])

    def test_04_staccato_durante_la_copia(self):
        self.esempi(5); self.cavo(collegato=True, stacca_dopo=9_000_000); self.accendi()
        self.aspetta(lambda: not json.loads((self.disco.parent / "cavo.json").read_text())["collegato"], "si stacca a meta'")
        time.sleep(1)
        self.assertEqual(self.consegnati(), [], "l'app non deve vedere una copia a meta'")
        self.assertTrue(list((self.docs / "Adattatori").glob(".*-usb")))
        self.cavo(collegato=True)
        self.aspetta(self.consegnati, "copia rifatta")
        self.aspetta(self.fase("fatto"), "fatto")
        self.buono(self.consegnati()[0])
        self.assertEqual(list((self.docs / "Adattatori").glob(".*")), [])

    def test_05_crash_e_ripresa(self):
        self.finto(pausa=0.6); self.esempi(5); self.cavo(collegato=True); self.accendi()
        self.aspetta(lambda: (self.stato().get("passo") or 0) >= 4, "a meta'")
        self.p.kill(); self.p.wait()
        time.sleep(1)
        fatti = int((self.home / "lavoro/punto.json").read_text())
        chiave = json.loads((self.home / "lavoro/lavoro.json").read_text())["chiave"]
        self.finto(pausa=0.05)
        self.accendi()
        self.aspetta(self.consegnati, "finito dopo il riavvio")
        ripreso = (self.home / "risultati/training-in-corso.txt").read_text()
        self.assertGreaterEqual(int(ripreso.split("parto da ")[1].split()[0]), min(fatti, 4))
        self.assertTrue(chiave)

    def test_06_richiesta_dall_app_una_volta_sola(self):
        self.esempi(1); self.cavo(collegato=True); self.accendi()
        self.http("/info")
        (self.home / "memo.json")
        (self.docs / "canaliai-richiesta.json").write_text(json.dumps({"id": "R1", "azione": "addestra", "completo": False}))
        self.aspetta(lambda: self.stato().get("id") == "R1" and self.stato()["fase"] == "fatto", "richiesta finita")
        self.assertEqual(len(self.consegnati()), 1)
        os.utime(self.docs / "canaliai-richiesta.json")
        time.sleep(3)
        self.p.terminate(); self.p.wait(20); self.accendi()
        time.sleep(4)
        self.assertEqual(self.righe("richiesta dall'app"), 1)
        (self.docs / "canaliai-richiesta.json").write_text(json.dumps({"id": "R2", "azione": "addestra", "completo": False}))
        self.aspetta(lambda: self.stato().get("id") == "R2" and self.stato()["fase"] == "niente", "niente di nuovo")
        (self.docs / "canaliai-richiesta.json").write_text(json.dumps({"id": "R3", "azione": "addestra", "completo": True}))
        self.aspetta(lambda: len(self.consegnati()) == 2, "da zero")
        self.assertEqual(self.buono(self.consegnati()[1])["esempi"], 110, "da zero: 109 di partenza + 1 tuo")

    def test_07_errore_non_insiste(self):
        self.finto(pausa=0, errore="disco rotto"); self.esempi(5); self.cavo(collegato=True); self.accendi()
        self.aspetta(self.fase("errore"), "errore")
        self.assertIn("disco rotto", self.stato()["dettaglio"])
        time.sleep(4)
        self.assertEqual(self.righe("errore: "), 1, "deve aspettare prima di riprovare")
        self.finto(pausa=0.05)
        self.esempi(1, da=5)                         # dati nuovi: riprova subito
        self.aspetta(self.consegnati, "riuscito")

    def test_08_modello_peggiore_scartato(self):
        self.finto(pausa=0, loss_dopo=0.95); self.esempi(5); self.cavo(collegato=True); self.accendi()
        self.aspetta(self.fase("errore"), "scartato")
        self.assertIn("peggio", self.stato()["dettaglio"])
        time.sleep(3)
        self.assertEqual((self.consegnati(), self.gui()["modello"]["iniziale"]), ([], True))

    def test_09_regole_file_e_protezioni(self):
        self.esempi(2); self.cavo(collegato=True); self.accendi()
        self.assertTrue(self.tocca("regole", regole=[{"testo": "Niente neon.", "attiva": True}, {"testo": "Spenta", "attiva": False}])["ok"])
        r = self.aspetta(lambda: (self.docs / "canaliai-regole.json").exists() and json.loads((self.docs / "canaliai-regole.json").read_text()), "regole")
        self.assertEqual(r["regole"], ["Niente neon."])
        self.assertTrue(r["testo"].startswith("REGOLE DELL'UTENTE") and r["testo"].endswith("\n- Niente neon."))
        self.assertFalse(self.tocca("regole", regole=[{"testo": "x" * 500}])["ok"])
        self.aspetta(lambda: self.gui()["nuovi"] == 2, "esempi letti")
        self.assertTrue(self.tocca("file", nome="canaliai-training.jsonl", usa=False)["ok"])
        self.assertEqual(self.gui()["nuovi"], 0)
        self.assertFalse(self.tocca("file", nome="../regole.json", usa=False)["ok"])
        self.assertFalse(self.tocca("file", nome="seed-valid.jsonl", usa=False)["ok"])
        self.tocca("file", nome="canaliai-training.jsonl", usa=True)
        self.finto(pausa=0.5)
        self.assertTrue(self.tocca("addestra")["ok"])
        righe = self.aspetta(lambda: (self.home / "lavoro/esempi.jsonl").exists() and (self.home / "lavoro/esempi.jsonl").read_text().splitlines(), "lavoro")
        mie = [x for x in righe if "domanda" in x]
        self.assertEqual((len(mie), all("Niente neon." in x for x in mie)), (4, True))
        self.assertFalse(any("Niente neon." in x for x in righe if "domanda" not in x), "il ripasso resta com'era")
        self.assertEqual(self.http("/gui/esempi?nome=canaliai-training.jsonl")["totale"], 2)
        for via, dati, h in (("/gui/stato", None, {"Host": "sito.it"}), ("/gui/azione/ferma", b"{}", {}),
                             ("/gui/azione/ferma", b"{}", {"X-CanaliAI-GUI": "1", "Origin": "https://sito.it"})):
            with self.assertRaises(urllib.error.HTTPError) as e:
                self.http(via, dati, **h)
            self.assertEqual(e.exception.code, 403)

    def test_10_pausa_e_riprendi(self):
        self.finto(pausa=0.5); self.esempi(5); self.accendi(); self.cavo(collegato=True)
        self.aspetta(lambda: (self.gui()["lavoro"].get("passo") or 0) >= 2, "in corso")
        self.tocca("ferma")
        self.aspetta(self.fase("pausa"), "pausa")
        self.p.terminate(); self.p.wait(20); self.accendi()
        time.sleep(3)
        self.assertTrue(self.gui()["lavoro"]["pausa"], "la pausa resta anche dopo un riavvio")
        self.finto(pausa=0.02); self.tocca("riprendi")
        self.aspetta(self.consegnati, "finito")

    def test_11_telefono_bloccato_memoria_e_file_a_meta(self):
        self.esempi(5)
        (self.docs / "canaliai-training.jsonl").write_bytes(b'{"messages": [')     # l'app sta ancora scrivendo
        self.cavo(collegato=True, errore="PasswordRequiredError"); self.accendi(PROVA_RAM="9999")
        self.aspetta(lambda: self.gui()["iphone"]["codice"] == "sblocca", "sblocca")
        self.cavo(collegato=True, errore="PairingDialogResponsePendingError")
        self.aspetta(lambda: self.gui()["iphone"]["codice"] == "autorizza", "autorizza")
        self.cavo(collegato=True)
        self.aspetta(lambda: self.gui()["iphone"]["collegato"], "collegato")
        time.sleep(3)
        self.assertEqual(self.gui()["nuovi"], 0)
        self.esempi(5)
        self.aspetta(self.fase("pausa"), "memoria piena")
        self.assertIn("Memoria", self.stato()["dettaglio"])

    def test_12_dati_dalla_versione_vecchia_dell_app(self):
        rec = {"system": "s", "prompt": "p"}
        (self.docs / "canaliai.json").write_text(json.dumps({"channels": [{"id": "C"}], "projects": [
            {"channelId": "C", "status": "uploaded", "views": v, "createdAt": g, "prompts": {"Sceneggiatore": rec, "Regista": dict(rec, prompt=str(v))},
             "shots": [{"narration": "n", "hero": "h", "style": "s"}], "tags": [], "youtubeTitle": f"t{v}", "description": "d"}
            for v, g in ((10, 0), (90, 0), (95, time.time() - 978307200))]}))
        (self.docs / "canaliai-chat.json").write_text(json.dumps([{"record": rec, "answer": "ok", "rating": 1}, {"record": rec, "answer": "no", "rating": -1}]))
        self.cavo(collegato=True); self.accendi()
        self.aspetta(lambda: self.gui()["nuovi"] == 3, "copione + regia del video buono e la chat con pollice in su")

    def test_13_un_motore_solo(self):
        self.accendi()
        r = subprocess.run([sys.executable, str(QUI / "avvia_motore.py")], capture_output=True, text=True, timeout=60,
                           env=dict(os.environ, CANALIAI_HOME=str(self.home), FINTO_IPHONE=str(self.disco), CANALIAI_PORTA="0"))
        self.assertIn("gia' acceso", r.stderr)
        self.tocca("pacchetto")
        with zipfile.ZipFile(self.home / "CanaliAI-per-Claude.zip") as z:
            self.assertIn("adattatore/adapter_model.safetensors", z.namelist())


if __name__ == "__main__":
    unittest.main()
