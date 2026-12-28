#!/usr/bin/env python3
"""Prove del programma del Mac con un iPhone finto: il motore vero gira in un processo a parte.

  ~/CanaliAI-PC/env/bin/python -m unittest discover -s training/pc/tests -v
"""
import hashlib, json, os, signal, socket, subprocess, sys, tempfile, time, unittest, urllib.error, urllib.request, zipfile
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path[:0] = [str(QUI), str(QUI.parent)]


def es(testo, risposta="Va bene."):
    return json.dumps({"approvato": True, "messages": [{"role": "system", "content": "Sei l'assistente dell'app."}, {"role": "user", "content": testo},
                                    {"role": "assistant", "content": risposta}]}, ensure_ascii=False)


PRIMI = 29       # sotto a questi, più uno, il primo addestramento non parte (dati.MINIMO = 30)
DUEB, QUATTROB = "mlx-community/Qwen3.5-2B-4bit", "mlx-community/Qwen3.5-4B-MLX-4bit"


class Prova(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        r = Path(self.tmp.name)
        self.home, self.disco = r / "home", r / "iphone"
        self.docs = self.disco / "Documents/Data/Application/A1/Documents"
        vecchia = self.disco / "Documents/Data/Application/B2/Documents"      # altra copia, non più usata
        for d in (self.docs, vecchia, self.home):
            d.mkdir(parents=True)
            if d != self.home:
                (d / "canaliai.json").write_text("{}")
        os.utime(vecchia / "canaliai.json", (1e9, 1e9))
        # ripartenza gia' fatta: qui si prova il programma di tutti i giorni (la ripartenza ha le sue prove, test_ripartenza.py)
        (self.home / "ripartenza.json").write_text(json.dumps({"numero": 1, "fatta": True}))
        self.finto(pausa=0.05)
        self.usa(DUEB)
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
    def finto(self, **k):
        t = self.home / ".finto"                         # intero o niente: i programmi finti lo rileggono mentre lavorano
        t.write_text(json.dumps(k)); t.replace(self.home / "finto.json")

    def usa(self, repo, modello="base"): (self.docs / "canaliai-app-stato.json").write_text(json.dumps({"v": 1, "modello": modello, "modello_base": repo}))
    def cavo(self, **k): (self.disco.parent / "cavo.json").write_text(json.dumps(k))

    def accendi(self, **env):
        self.registro = open(self.home / "uscita.txt", "a")
        self.p = subprocess.Popen([sys.executable, str(QUI / "avvia_motore.py")], stdout=self.registro, stderr=subprocess.STDOUT,
                                  env=dict(os.environ, CANALIAI_HOME=str(self.home), FINTO_IPHONE=str(self.disco), CANALIAI_ESAME="0",
                                           CANALIAI_PORTA=str(self.porta), CANALIAI_PYTHON_OK="1") | env)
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

    def tocca(self, azione, **dati): return self.http("/gui/azione/" + azione, json.dumps(dati).encode(), **{"X-CanaliAI-GUI": "1"})

    def aspetta(self, cosa, nome, secondi=90):
        fine = time.time() + secondi
        while time.time() < fine:
            if r := cosa():
                return r
            time.sleep(0.2)
        self.fail(f"mai successo: {nome}\n" + (self.home / "uscita.txt").read_text()[-3000:])

    def esempi(self, n, da=0, primi=PRIMI):
        da += primi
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
    def test_01_prima_volta_pochi_esempi(self):
        self.accendi()
        self.assertFalse(self.gui()["iphone"]["collegato"])
        self.assertIn("collega il cavo", self.gui()["addestramento"]["testo"])
        self.esempi(12, primi=0); self.cavo(collegato=True)
        self.aspetta(lambda: "ne mancano 18" in self.stato().get("dettaglio", ""), "dice quanti ne mancano")
        self.assertFalse(self.tocca("addestra")["ok"])
        self.assertFalse(self.tocca("esame")["ok"])
        (self.docs / "canaliai-richiesta.json").write_text(json.dumps({"id": "P", "azione": "addestra", "completo": False}))
        self.aspetta(lambda: self.stato().get("id") == "P" and self.stato()["fase"] == "niente", "lo dice anche all'app")
        time.sleep(2)
        self.assertEqual((self.consegnati(), self.partenze()), ([], 0))
        s, g = self.stato(), self.gui()
        self.assertEqual((s["v"], s.get("esempi"), s.get("modello")), (2, None, None))
        self.assertEqual((g["addestramento"]["puo"], g["addestramento"]["mancano"], g["modello"]["c_e"]), (False, 18, False))
        self.assertEqual([f["nome"] for f in g["file"]], ["canaliai-training.jsonl"], "nessun esempio del programma")
        self.assertFalse((self.disco / "Documents/Data/Application/B2/Documents/canaliai-pc-stato.json").exists())

    def test_02_dati_nuovi_poi_niente_poi_altri(self):
        self.esempi(6); self.cavo(collegato=True); self.accendi()
        self.aspetta(self.consegnati, "adattatore consegnato")
        self.aspetta(self.fase("fatto"), "fatto")
        nome = self.consegnati()[0]
        s = self.buono(nome)
        self.assertEqual((s["esempi"], s["origine"], "iniziale" in s), (30, "utente", False), "35 esempi, 5 di controllo")
        self.assertEqual(self.stato()["modello"], nome)
        time.sleep(4)
        self.assertEqual((self.consegnati(), self.righe("parto da")), ([nome], 0))   # niente di nuovo: non rifa'
        self.esempi(5, da=6)
        self.aspetta(lambda: len(self.consegnati()) == 2, "secondo adattatore")
        self.assertEqual(self.buono(self.consegnati()[1])["esempi"], 35)
        self.assertEqual(self.gui()["modello"]["precedente"], nome)
        self.assertTrue(self.tocca("indietro")["ok"])
        self.aspetta(lambda: len(self.consegnati()) == 2 and nome not in self.consegnati(), "modello di prima rimesso")
        s = self.buono(self.consegnati()[1])
        self.assertEqual((s["ripristino"], s["esempi"]), (nome, 30))
        self.assertEqual(s["id"], json.loads((self.home / "modelli/adattatori" / s["nome"] / "mlx/canaliai.json").read_text())["id"])
        time.sleep(2)
        self.assertEqual(self.gui()["nuovi"], 0, "dopo il ritorno non deve riaddestrare da solo")

    def test_03_staccato_durante_addestramento(self):
        self.finto(pausa=0.1); self.esempi(5); self.cavo(collegato=True); self.accendi()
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
        self.aspetta(lambda: not json.loads((self.disco.parent / "cavo.json").read_text())["collegato"], "si stacca a metà")
        time.sleep(1)
        self.assertEqual(self.consegnati(), [], "l'app non deve vedere una copia a metà")
        self.assertTrue(list((self.docs / "Adattatori").glob(".*-usb")))
        self.cavo(collegato=True)
        self.aspetta(self.consegnati, "copia rifatta")
        self.aspetta(self.fase("fatto"), "fatto")
        self.buono(self.consegnati()[0])
        self.assertEqual(list((self.docs / "Adattatori").glob(".*")), [])

    def test_05_crash_e_ripresa(self):
        self.finto(pausa=0.6); self.esempi(5); self.cavo(collegato=True); self.accendi()
        self.aspetta(lambda: (self.stato().get("passo") or 0) >= 4, "a metà")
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
        self.assertEqual(self.buono(self.consegnati()[1])["esempi"], 25, "da zero: 30 esempi tuoi, 5 di controllo")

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
        self.assertEqual((self.consegnati(), self.gui()["modello"]["c_e"]), ([], False))
        self.assertIn("il modello base", self.stato()["dettaglio"])

    def test_09_regole_file_e_protezioni(self):
        self.esempi(5); self.usa(QUATTROB); self.cavo(collegato=True); self.accendi()
        self.assertTrue(self.tocca("regole", regole=[{"testo": "Niente neon.", "attiva": True}, {"testo": "Spenta", "attiva": False}])["ok"])
        r = self.aspetta(lambda: (self.docs / "canaliai-regole.json").exists() and json.loads((self.docs / "canaliai-regole.json").read_text()), "regole")
        self.assertEqual(r["regole"], ["Niente neon."])
        self.assertTrue(r["testo"].startswith("REGOLE DELL'UTENTE") and r["testo"].endswith("\n- Niente neon."))
        self.assertFalse(self.tocca("regole", regole=[{"testo": "x" * 700}])["ok"])
        self.aspetta(lambda: self.gui()["nuovi"] == 34, "esempi letti")
        self.assertTrue(self.tocca("file", nome="canaliai-training.jsonl", usa=False)["ok"])
        self.assertEqual(self.gui()["nuovi"], 0)
        self.assertFalse(self.tocca("file", nome="../regole.json", usa=False)["ok"])
        self.assertFalse(self.tocca("file", nome="controllo-valid.jsonl", usa=False)["ok"])
        self.finto(pausa=0.5); self.usa(DUEB)
        self.aspetta(lambda: self.gui()["addestramento"].get("codice") == "esempi", "file spento: esempi pochi")
        self.tocca("file", nome="canaliai-training.jsonl", usa=True)
        self.assertTrue(self.tocca("addestra")["ok"])
        righe = self.aspetta(lambda: (self.home / "lavoro/esempi.jsonl").exists() and (self.home / "lavoro/esempi.jsonl").read_text().splitlines(), "lavoro")
        self.assertEqual((len(righe), all("Niente neon." in x for x in righe)), (58, True), "29 esempi, due passate")
        controllo = (self.home / "dati/controllo-valid.jsonl").read_text().splitlines()
        self.assertEqual((len(controllo), any("Niente neon." in x for x in controllo)), (5, False))
        domande = lambda l: {json.loads(x)["messages"][1]["content"] for x in l}
        self.assertFalse(domande(controllo) & domande(righe), "quelli di controllo non si imparano")
        self.assertEqual(domande(controllo) | domande(righe), {f"domanda {i}" for i in range(34)}, "solo esempi dell'utente")
        self.assertEqual(self.http("/gui/esempi?nome=canaliai-training.jsonl")["totale"], 34)
        for via, dati, h in (("/gui/stato", None, {"Host": "sito.it"}), ("/gui/azione/ferma", b"{}", {}),
                             ("/gui/azione/ferma", b"{}", {"X-CanaliAI-GUI": "1", "Origin": "https://sito.it"})):
            with self.assertRaises(urllib.error.HTTPError) as e:
                self.http(via, dati, **h)
            self.assertEqual(e.exception.code, 403)

    def test_10_pausa_e_riprendi(self):
        self.finto(pausa=0.2); self.esempi(5); self.accendi(); self.cavo(collegato=True)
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
        self.aspetta(lambda: self.gui()["nuovi"] == 1, "solo la chat col pollice in su: i video scelti dalle visualizzazioni no")

    def test_12b_solo_esempi_approvati(self):
        """Un file di un'app di prima, senza il segno "approvato": non entra niente, e quello approvato di prima resta. Le regole del programmatore mai."""
        self.assertEqual((QUI.parents[2] / "CanaliAI/Store/AppStore.swift").read_text().count('"approvato": true, "messages"'), 2, "l'app mette il segno su video e chat")
        senza = lambda t: json.dumps({k: v for k, v in json.loads(es(t)).items() if k != "approvato"}, ensure_ascii=False)
        def file(righe):
            c = "".join(r + "\n" for r in righe).encode()
            (self.docs / "canaliai-training.jsonl").write_bytes(c)
            (self.docs / "canaliai-training.json").write_text(json.dumps({"v": 1, "righe": len(righe), "sha256": hashlib.sha256(c).hexdigest()}))
        file([senza(f"scelto dalle viste {i}") for i in range(40)])
        self.cavo(collegato=True); self.accendi()
        self.aspetta(lambda: self.righe("dati letti dall'iPhone: 0 esempi, 0 da imparare"), "letti e scartati")
        mio = dict(json.loads(es("con la regola")), messages=[{"role": "system", "content": "s\n- Usa sempre la griglia nuova."}, {"role": "user", "content": "x"}, {"role": "assistant", "content": "y"}])
        falso = [json.dumps(dict(json.loads(es("falso")), approvato=v)) for v in ("true", 1, None, False)]
        ora = time.time()
        (self.docs / "canaliai-regole.json").write_text(json.dumps({"v": 2, "voci": [
            {"id": "P", "testo": "Usa sempre la griglia nuova.", "attiva": True, "ordine": 0, "cambiata": ora, "origine": "programmatore"},
            {"id": "U", "testo": "Frasi corte.", "attiva": True, "ordine": 1, "cambiata": ora}]}))
        self.aspetta(lambda: self.righe("regole nuove prese"), "regole")
        file([es("mia 1"), es("mia 2"), senza("no"), *falso, json.dumps(mio)])
        self.aspetta(lambda: self.gui()["nuovi"] == 2, "solo le due approvate")
        f = self.gui()["file"][0]
        self.assertEqual((f["esempi"], f["senza_ok"], f["rotte"]), (3, 5, 0))
        r = subprocess.run([sys.executable, "-c", "import dati; print(dati.componi(set(), True)[1])"], cwd=QUI.parent, capture_output=True, text=True, env=dict(os.environ, CANALIAI_HOME=str(self.home)))
        self.assertIn("Frasi corte", r.stdout, r.stderr); self.assertNotIn("griglia", r.stdout); self.assertNotIn("dalle viste", r.stdout)
        file([senza("solo vecchi")]); time.sleep(4)
        self.assertEqual(self.gui()["nuovi"], 2, "un'app di prima non cancella quelli approvati")

    def test_13_un_motore_solo(self):
        self.accendi()
        r = subprocess.run([sys.executable, str(QUI / "avvia_motore.py")], capture_output=True, text=True, timeout=60,
                           env=dict(os.environ, CANALIAI_HOME=str(self.home), FINTO_IPHONE=str(self.disco), CANALIAI_PORTA="0"))
        self.assertIn("già acceso", r.stderr)
        self.tocca("pacchetto")
        with zipfile.ZipFile(self.home / "CanaliAI-per-Claude.zip") as z:
            self.assertEqual(z.namelist(), ["risultato.txt"], "senza addestramenti c'è solo il testo")
        self.assertIn("ancora nessuno", (self.home / "risultati/ultimo-risultato.txt").read_text())
        self.esempi(5); self.cavo(collegato=True)
        self.aspetta(self.consegnati, "addestrato")
        self.tocca("pacchetto")
        with zipfile.ZipFile(self.home / "CanaliAI-per-Claude.zip") as z:
            self.assertIn("adattatore/adapter_model.safetensors", z.namelist())

    # ---- esame, pausa, qualità, copia rifiutata
    def esami(self): return len((self.home / "esami.txt").read_text()) if (self.home / "esami.txt").exists() else 0
    def addestrati(self): return self.righe("converto: ")
    def partenze(self): return self.righe("preparo l'addestramento")

    def test_14_esame_interrotto_non_rifa_l_addestramento(self):
        self.esempi(1); self.cavo(collegato=True); self.finto(pausa=0.05, pausa_esame=60)
        # chiesto "da zero" mentre sta già partendo da solo da vuoto: si addestra una volta sola
        (self.docs / "canaliai-richiesta.json").write_text(json.dumps({"id": "Z", "azione": "addestra", "completo": True}))
        self.accendi(CANALIAI_ESAME="3")
        self.aspetta(lambda: self.gui()["lavoro"]["fase"] == "esame" and self.esami() == 1, "esame in corso")
        self.assertNotEqual(self.stato()["fase"], "fatto")
        uno = self.consegnati()
        self.assertEqual(len(uno), 1)
        self.tocca("ferma")
        self.aspetta(self.fase("pausa"), "pausa")
        self.tocca("riprendi")
        self.aspetta(lambda: self.esami() == 2, "riprende solo l'esame")
        self.p.terminate(); self.p.wait(20)                  # riavvio del Mac o installatore rilanciato
        self.finto(pausa=0.01, pausa_esame=0); self.accendi(CANALIAI_ESAME="3")
        self.aspetta(lambda: self.stato()["fase"] == "fatto" and self.stato().get("esame") == "3/3", "esame finito")
        time.sleep(3)
        self.assertEqual((self.partenze(), self.consegnati(), self.esami()), (1, uno, 3))
        self.aspetta(lambda: self.gui()["lavoro"]["in_coda"] == [], "coda vuota (prima comprime il modello nel pacchetto)")

    def test_15_ferma_mentre_converte(self):
        self.esempi(5); self.accendi(CANALIAI_ESAME="3", PROVA_CONVERTO="3")     # senza cavo: resta "pronto"
        self.tocca("addestra") if self.gui()["nuovi"] else None
        self.cavo(collegato=True)
        self.aspetta(lambda: self.gui()["lavoro"]["fase"] == "converto", "converto")
        self.tocca("ferma")
        self.aspetta(self.consegnati, "il modello finito arriva lo stesso")
        time.sleep(3)
        self.assertEqual((self.esami(), self.gui()["lavoro"]["pausa"], self.gui()["lavoro"]["fase"]), (0, True, "pausa"))
        self.tocca("riprendi")
        self.aspetta(lambda: self.esami() == 1 and self.stato()["fase"] == "fatto", "esame dopo Riprendi")
        self.assertEqual(self.partenze(), 1)

    def test_16_tanti_piccoli_peggioramenti(self):
        self.cavo(collegato=True); self.finto(pausa=0, loss_dopo=0.66); self.esempi(5); self.accendi()
        self.aspetta(self.consegnati, "0.66 accettato: il modello base faceva 0.70")
        self.finto(pausa=0, loss_dopo=0.75); self.esempi(5, da=5)
        self.aspetta(lambda: len(self.consegnati()) == 2, "0.75 accettato")
        buoni = self.consegnati()
        self.assertLess(self.buono(buoni[1])["migliore"], 0.67)
        self.finto(pausa=0, loss_dopo=0.80); self.esempi(5, da=10)      # vicino a 0.75, ma lontano dal migliore
        self.aspetta(self.fase("errore"), "0.80 scartato")
        self.assertIn("peggio", self.stato()["dettaglio"])
        self.tocca("indietro")
        self.aspetta(lambda: self.consegnati() != buoni and self.fase("fatto")(), "indietro")
        self.assertLess(self.buono(self.consegnati()[-1])["migliore"], 0.67)
        time.sleep(2)
        self.assertEqual((self.home / "uscita.txt").read_text().count("l'ho scartato"), 1, "indietro non rifà lo stesso addestramento")
        self.finto(pausa=0, loss_dopo=0.50); self.esempi(5, da=15)
        self.aspetta(lambda: self.gui()["modello"]["valid_loss"] == 0.5, "uno migliore passa")
        self.assertEqual(self.gui()["modello"]["migliore"], 0.5)

    def test_17_iphone_rifiuta_la_copia(self):
        def cavo(): return json.loads((self.disco.parent / "cavo.json").read_text())
        self.esempi(5); self.cavo(collegato=True, rifiuta=True); self.accendi()
        self.aspetta(self.fase("errore"), "errore detto anche all'app")
        self.assertIn("pieno", self.stato()["dettaglio"])
        time.sleep(7)
        self.assertEqual((cavo()["tentativi"], self.gui()["lavoro"]["attivo"], self.consegnati()), (1, False, []))
        self.assertTrue(self.gui()["iphone"]["collegato"], "il collegamento resta su")
        self.cavo(collegato=False)                           # liberato spazio, cavo riattaccato: riprova subito
        self.aspetta(lambda: not self.gui()["iphone"]["collegato"], "staccato")
        time.sleep(1)
        self.cavo(collegato=True)
        self.aspetta(self.consegnati, "copiato")
        self.aspetta(self.fase("fatto"), "fatto")

    def test_18_iphone_muto(self):
        self.cavo(collegato=True, muto=True); self.accendi(PROVA_ATTESA="1")
        self.aspetta(lambda: self.gui()["iphone"]["codice"] == "sblocca", "non resta appeso")
        self.cavo(collegato=True)
        self.aspetta(lambda: self.gui()["iphone"]["collegato"], "si collega appena risponde")


    # ---- modello diverso, versione di prima
    def test_19_l_iphone_scrive_con_un_altro_modello(self):
        self.usa(QUATTROB); self.esempi(5); self.cavo(collegato=True); self.accendi()
        self.aspetta(lambda: "Qwen3.5 4B" in self.stato().get("dettaglio", ""), "lo dice all'iPhone")
        self.assertIn("solo Qwen3.5 2B", self.stato()["dettaglio"])
        self.assertEqual(self.stato()["fase"], "niente")
        r = self.tocca("addestra")
        self.assertEqual((r["ok"], "non addestro" in r["messaggio"]), (False, True))
        (self.docs / "canaliai-richiesta.json").write_text(json.dumps({"id": "Q", "azione": "addestra", "completo": True}))
        self.aspetta(lambda: self.stato().get("id") == "Q" and self.stato()["fase"] == "niente", "richiesta chiusa col perché")
        self.p.terminate(); self.p.wait(20); self.cavo(collegato=False); self.accendi()
        time.sleep(2)
        self.assertEqual((self.gui()["addestramento"]["codice"], self.partenze()), ("modello", 0), "se lo ricorda anche senza cavo")
        self.usa("prism-ml/Ternary-Bonsai-2-9B-mlx-2bit"); self.cavo(collegato=True)
        self.aspetta(lambda: "Bonsai 2 9B" in self.stato().get("dettaglio", ""), "9B")
        self.usa(None, modello="mio-modello")
        self.aspetta(lambda: "importato" in self.stato().get("dettaglio", ""), "importato")
        self.usa(DUEB)                                   # scelto 2B in Chip e prestazioni: parte da solo
        self.aspetta(self.consegnati, "addestrato")
        self.assertEqual(self.buono(self.consegnati()[0])["base"], DUEB)

    def test_20_aggiorna_dalla_versione_di_prima(self):
        """Mac con la 3.0: esempi di partenza copiati, adattatore iniziale e uno ricavato, un addestramento a metà."""
        from adattatore_finto import crea
        import converti_adattatore as c
        dati, ada = self.home / "dati", self.home / "modelli/adattatori"
        dati.mkdir(); (self.home / "risultati").mkdir()
        mio = "".join(es(f"domanda {i}") + "\n" for i in range(10))
        for n in ("seed-train", "seed-valid", "seed-claude-train", "seed-claude-valid"):
            (dati / f"{n}.jsonl").write_text(es("esempio non dell'utente " + n) + "\n")
        (dati / "canaliai-training.jsonl").write_text(mio); (dati / "miei-aggiunti.jsonl").write_text(es("aggiunto a mano") + "\n")
        regole = {"v": 2, "voci": [], "regole": [], "vietate": [], "file_spenti": ["seed-train.jsonl", "miei-aggiunti.jsonl"]}
        (self.home / "regole.json").write_text(json.dumps(regole))
        for n, iniziale in (("canaliai-20261221-074900", True), ("canaliai-20261223-120000", False)):
            crea(ada / n); s = c.converti(ada / n, ada / n / "mlx", n, n[9:])
            (ada / n / "mlx/canaliai.json").write_text(json.dumps(dict(s, iniziale=iniziale, esempi=115, valid_loss=0.6)))
            (ada / n / "imparati.json").write_text("[]")
        (ada / "attuale.json").write_text(json.dumps({"nome": "canaliai-20261223-120000", "precedente": "canaliai-20261221-074900"}))
        (self.home / "lavoro").mkdir()
        (self.home / "lavoro/lavoro.json").write_text(json.dumps({"base": "canaliai-20261223-120000", "partenza": "x", "nuove": []}))
        (self.home / "lavoro/esempi.jsonl").write_text(es("esempio non dell'utente") + "\n")
        (self.home / "CanaliAI-per-Claude.zip").write_bytes(b"vecchio"); (self.home / "risultati/esame.json").write_text("{}")
        (self.home / "risultati/servizio.txt").write_text("registro\n")
        self.accendi()
        g = self.gui()
        self.assertEqual(sorted(x.name for x in dati.iterdir()), ["canaliai-training.jsonl", "miei-aggiunti.jsonl"])
        self.assertEqual((dati / "canaliai-training.jsonl").read_text(), mio, "gli esempi dell'utente non si toccano")
        self.assertEqual((list(ada.iterdir()), (self.home / "lavoro").exists(), (self.home / "CanaliAI-per-Claude.zip").exists()), ([], False, False))
        self.assertEqual(json.loads((self.home / "regole.json").read_text())["file_spenti"], ["miei-aggiunti.jsonl"])
        self.assertIn("esempi non tuoi", g["addestramento"]["avviso"])
        self.assertTrue((self.home / "risultati/servizio.txt").read_text().startswith("registro\n"))
        self.assertEqual((g["modello"]["c_e"], g["nuovi"], g["addestramento"]["mancano"]), (False, 10, 20))
        self.p.terminate(); self.p.wait(20); self.accendi()
        self.assertEqual(self.righe("Ho tolto il modello di partenza"), 1, "una volta sola")
        self.assertIn("esempi non tuoi", self.gui()["addestramento"]["avviso"])
        self.esempi(5); self.cavo(collegato=True)
        self.aspetta(self.consegnati, "poi impara dai tuoi")
        self.assertIsNone(self.gui()["addestramento"]["avviso"])

    def test_21_tre_esempi_poi_trenta(self):
        """Con 3 non parte, con 30 sì: 5 restano di controllo e non finiscono mai fra quelli imparati."""
        self.esempi(3, primi=0); self.cavo(collegato=True); self.accendi()
        self.aspetta(lambda: "ne mancano 27" in self.stato().get("dettaglio", ""), "ne mancano 27")
        self.assertEqual((self.partenze(), self.consegnati()), (0, []))
        self.esempi(30, primi=0)
        self.aspetta(self.consegnati, "a 30 parte da solo")
        self.assertEqual(self.buono(self.consegnati()[0])["esempi"], 25)
        import dati
        fuori = [json.loads(r)["messages"] for r in (self.home / "dati/controllo-valid.jsonl").read_text().splitlines()]
        noti = json.loads(next((self.home / "modelli/adattatori").glob("canaliai-*/imparati.json")).read_text())
        self.assertEqual((len(fuori), len(noti), [m for m in fuori if dati.impronta(m) in noti]), (5, 25, []))
        # "da zero" con pochi esempi rimasti accesi e senza più il file di controllo: si impara lo stesso, senza errori
        self.aspetta(self.fase("fatto"), "finito")
        (self.home / "dati/controllo-valid.jsonl").unlink(); self.esempi(3, primi=0)
        self.aspetta(lambda: self.gui()["file"][0]["esempi"] == 3, "letti")
        time.sleep(1.1); self.assertTrue(self.tocca("da_zero")["ok"])
        self.aspetta(lambda: self.gui()["modello"].get("esempi") == 3, "da zero con tre")
        self.assertFalse((self.home / "dati/controllo-valid.jsonl").exists())


if __name__ == "__main__":
    unittest.main()
