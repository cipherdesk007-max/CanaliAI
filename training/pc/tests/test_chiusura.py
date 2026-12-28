#!/usr/bin/env python3
"""Chiuso il programma del Mac non resta acceso niente; chiusa l'app sul telefono il Mac smette. Processi veri, telefono e finestra finti.

  python -m unittest tests/test_chiusura.py
"""
import json, os, signal, subprocess, sys, time, unittest, urllib.request, uuid
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path[:0] = [str(QUI), str(QUI.parent)]
from test_studio import Telefono
import psutil

SVEGLI = [sys.executable, "-c", "import time; time.sleep(600)"]


def comando(p):
    """Un processo puo' finire fra quando lo si trova e quando lo si guarda: allora non ha piu' un comando."""
    try:
        return " ".join(p.cmdline())
    except psutil.Error:
        return ""


def vivo(p):
    try:
        return p.is_running() and p.status() != psutil.STATUS_ZOMBIE
    except psutil.Error:
        return False


class Chiusura(Telefono):
    def setUp(self):
        super().setUp()
        self.altri = []

    def tearDown(self):
        for p in self.altri:
            p.kill(); p.wait()
        for p in self.accesi():             # solo se una prova e' fallita: sono figli delle cartelle di questa prova
            try:
                p.kill()
            except psutil.Error:
                pass
        super().tearDown()

    # ---- attrezzi
    def accesi(self):
        """I processi di questa prova ancora vivi: hanno la sua cartella nel comando o nell'ambiente. Quelli "della persona" non contano."""
        out, suoi = [], {p.pid for p in self.altri} | {os.getpid()}
        for p in psutil.process_iter():
            try:
                if p.pid not in suoi and p.status() != psutil.STATUS_ZOMBIE and (str(self.home) in " ".join(p.cmdline()) or p.environ().get("CANALIAI_HOME") == str(self.home)):
                    out.append(p)
            except psutil.Error:
                pass
        return out

    def nessuno(self, entro):
        t = time.time()
        while (v := self.accesi()) and time.time() - t < entro:
            time.sleep(0.2)
        self.assertEqual([comando(p)[-120:] for p in v], [], f"ancora accesi dopo {entro} s")
        return time.time() - t

    def finestra(self, webview=True, **env):
        (self.home / "comando.txt").unlink(missing_ok=True)
        e = dict(os.environ, CANALIAI_HOME=str(self.home), FINTO_IPHONE=str(self.disco), CANALIAI_ESAME="0", CANALIAI_PORTA=str(self.porta), CANALIAI_PYTHON_OK="1",
                 CANALIAI_MOTORE=str(QUI / "avvia_studio.py"), LENTO="60", **self.env) | env
        if webview:
            e["PYTHONPATH"] = str(QUI / "finta_finestra")
        self.p = subprocess.Popen([sys.executable, str(QUI.parent / "finestra.py")], env=e, stdout=subprocess.DEVNULL, stderr=open(self.home / "uscita.txt", "a"), start_new_session=True)
        self.addCleanup(lambda p=self.p: p.poll() is None and (p.kill(), p.wait()))
        self.aspetta(self.gui, "motore acceso")

    def al_lavoro(self, pausa=0.6):
        """Un video in corso, con i nipoti (uno sordo a SIGTERM e un "Chrome"), piu' un ffmpeg e un Chrome della persona."""
        if not self.altri:
            self.altri = [subprocess.Popen(SVEGLI + [x], start_new_session=True) for x in ("ffmpeg", "--user-data-dir=/Users/io/Library/Application Support/Google/Chrome")]
        self.finto(pausa=pausa, famiglia=True)
        i = self.manda()
        self.aspetta(self.fase_di(i, "immagini"), "al lavoro")
        self.aspetta(lambda: self.leggi_sordo(i) and any("--user-data-dir" in comando(p) for p in self.accesi()), "nipoti accesi, e uno e' davvero sordo")
        self.assertGreaterEqual(len(self.accesi()), 5, "motore, guardiano, disegno, due nipoti (e la finestra)")
        return i

    def leggi_sordo(self, i): return (self.home / "studio/lavori" / i / "testardo").exists()
    def motore(self): return self.http("/info")["pid"]

    def riapri_e_finisci(self, i):
        self.assertTrue(all(p.poll() is None for p in self.altri), "Chrome e ffmpeg della persona non si toccano")
        for f in (self.home / "studio").rglob("*.json"):
            json.loads(f.read_text())
        self.finto(pausa=0.02)
        self.finestra(LENTO="0.02")
        self.aspetta(self.consegnato(i), "riaperto: ripreso e consegnato"); self.intero(i)
        self.assertEqual(self.fatti().count(i), 2, "ripreso una volta sola")
        self.assertLessEqual(self.coda()[i].get("tentativi", 1), 2)

    def comanda(self, c): (self.home / "comando.txt").write_text(c)

    # ---- i modi di chiudere
    def prova_modo(self, chiudi, entro=12):
        self.cavo(collegato=True); self.finestra()
        i = self.al_lavoro()
        chiudi()
        t = self.nessuno(entro)
        self.assertGreater(t, 3, "il sordo ha avuto il suo tempo, poi e' stato spento per forza")
        print(f"  {self._testMethodName}: tutto fermo in {t:.1f} s", flush=True)
        self.riapri_e_finisci(i)
        self.comanda("chiudi"); self.nessuno(12)

    def test_pulsante_rosso(self): self.prova_modo(lambda: self.comanda("chiudi"))
    def test_esci_cmd_q(self): self.prova_modo(lambda: self.comanda("esci"))
    def test_terminale_chiuso(self): self.prova_modo(lambda: self.p.send_signal(signal.SIGHUP))
    def test_ctrl_c(self): self.prova_modo(lambda: self.p.send_signal(signal.SIGINT))
    def test_finestra_uccisa(self): self.prova_modo(lambda: self.p.kill())

    def test_spegni_il_mac(self):
        """macOS manda SIGTERM a tutti insieme."""
        def tutti():
            for p in self.accesi():
                try:
                    p.terminate()
                except psutil.Error:
                    pass
        self.prova_modo(tutti)

    def test_motore_ucciso(self):
        """kill -9 al motore: il guardiano ferma i suoi figli e la finestra lo riaccende; il lavoro riprende."""
        self.cavo(collegato=True); self.finestra(LENTO="0.02")
        i = self.al_lavoro(); m = self.motore()
        vecchi = [p for p in self.accesi() if "testardo" in comando(p)]
        self.finto(pausa=0.02)
        os.kill(m, signal.SIGKILL)
        self.aspetta(lambda: not any(vivo(p) for p in vecchi), "nipoti fermati", 15)
        self.aspetta(lambda: self.gui() and self.motore() != m, "riacceso dalla finestra", 40)
        self.aspetta(self.consegnato(i), "ripreso"); self.intero(i)
        self.assertTrue(all(p.poll() is None for p in self.altri))
        self.comanda("chiudi"); self.nessuno(12)

    def test_tutti_uccisi_tranne_i_figli(self):
        """Finestra, motore e guardiano muoiono di colpo: i figli li toglie la prossima accensione, e nient'altro."""
        self.cavo(collegato=True); self.finestra()
        i = self.al_lavoro(); m = self.motore()
        g = [p.pid for p in self.accesi() if "--guardiano" in comando(p)]
        self.assertEqual(len(g), 1)
        for q in (self.p.pid, *g, m):
            os.kill(q, signal.SIGKILL)
        self.p.wait(); time.sleep(1)
        vecchi = self.accesi()
        self.assertTrue(vecchi, "i figli sono rimasti davvero accesi: si prova la terza rete")
        e = json.loads((self.home / "figli.json").read_text())          # un numero riusato dal sistema: stesso pid, altro processo
        e.append({"pid": self.altri[0].pid, "nato": time.time() - 9999, "comando": SVEGLI[1:] + ["ffmpeg"]})
        e.append({"pid": self.altri[1].pid, "nato": psutil.Process(self.altri[1].pid).create_time(), "comando": ["altro"]})
        (self.home / "figli.json").write_text(json.dumps(e))
        self.riapri_e_finisci(i)
        self.assertFalse([p for p in vecchi if vivo(p)])
        self.comanda("chiudi"); self.nessuno(12)

    def test_testo_in_corso_e_riaperto_subito(self):
        """Mentre il modello scrive (llama-server acceso); riaprendo subito non si pestano i piedi."""
        self.cavo(collegato=True); self.finestra()
        t = self.domanda("lunga")
        self.aspetta(lambda: any("finto_llama" in comando(p) for p in self.accesi()), "llama acceso")
        self.comanda("chiudi"); time.sleep(0.3)
        prima = self.p
        self.finestra(LENTO="0.02")
        self.aspetta(self.consegnato(t), "scritto"); prima.wait(20)
        self.comanda("chiudi"); self.nessuno(12)

    def test_seconda_finestra(self):
        """Una seconda finestra guarda e basta: chiudendola il programma resta."""
        self.finestra(); m, prima = self.motore(), self.p
        self.finestra(); seconda = self.p
        time.sleep(1); seconda.send_signal(signal.SIGHUP); seconda.wait(10); time.sleep(1)
        self.assertEqual(self.motore(), m)
        self.p = prima; self.comanda("chiudi"); self.nessuno(12)

    # ---- la finestra e' una scheda del browser
    def scheda(self): return urllib.request.build_opener(urllib.request.ProxyHandler({})).open(f"http://127.0.0.1:{self.porta}/gui/vivo", timeout=30)

    def ciao(self): self.http("/gui/ciao", b"{}", **{"X-CanaliAI-GUI": "1"})

    def test_scheda_del_browser(self):
        self.finestra(webview=False)
        self.assertTrue(self.gui()["scheda"])
        a = self.scheda(); a.read(5)
        for _ in range(3):                      # ricarico: saluta, si stacca e torna subito
            self.ciao(); a.close(); time.sleep(1.5); a = self.scheda(); a.read(5)
        time.sleep(12)
        self.assertTrue(self.gui(), "un ricarico non chiude niente")
        b = self.scheda(); b.read(5); self.ciao(); a.close(); time.sleep(12)
        self.assertTrue(self.gui(), "c'e' ancora un'altra scheda")
        b.close(); time.sleep(12)
        self.assertTrue(self.gui(), "sparita senza salutare: puo' essere il browser che l'ha addormentata")
        b = self.scheda(); b.read(5); self.ciao(); b.close()
        print(f"  scheda chiusa: tutto fermo in {self.nessuno(25):.1f} s", flush=True)

    # ---- il telefono
    def vita(self, stato, avvio="A", **k):
        t = self.docs / ".vita"
        t.write_text(json.dumps({"v": 1, "avvio": avvio, "stato": stato, "battito": time.time(), **k})); t.replace(self.docs / "canaliai-app-vita.json")

    def fermo(self): return self.http("/studio/stato")["fermo"]
    def disegni(self): return [p for p in self.accesi() if "finto_video" in comando(p) or "testardo" in comando(p)]

    def riparte(self, i):
        self.finto(pausa=0.02); self.vita("davanti", "B")
        self.aspetta(self.consegnato(i), "riaperta l'app: ripreso e consegnato"); self.intero(i)
        self.assertEqual(json.loads((self.home / "studio/lavori" / i / "locale.json").read_text())["tentativi"], 1, "fermarsi non e' un tentativo andato male")

    def test_app_chiusa_lo_dice(self):
        self.vita("davanti"); self.cavo(collegato=True); self.parti(); i = self.al_lavoro(3)
        self.vita("chiusa")
        self.assertIn("da iOS", self.aspetta(self.fermo, "se ne accorge", 10))
        self.aspetta(lambda: not self.disegni(), "smette di disegnare", 10)
        time.sleep(3); self.assertEqual((self.disegni(), self.coda()[i]["stato"]), ([], "attesa"))
        self.p.terminate(); self.p.wait(20); self.parti(); time.sleep(4)            # riacceso il Mac: l'app e' ancora chiusa
        self.assertTrue(self.fermo()); self.assertFalse(self.disegni())
        self.riparte(i)

    def test_il_mac_non_si_addormenta_e_poi_si(self):
        """Con l'app davanti c'e' un solo caffeinate; sparisce con l'app dietro, senza cavo, e chiusa la finestra."""
        self.env["PROVA_VEGLIA"] = "1"
        sveglia = lambda: [p for p in self.accesi() if "finto-caffeinate" in comando(p)]  # noqa: E731
        self.vita("dietro"); self.cavo(collegato=True); self.finestra(); time.sleep(4)
        self.assertEqual(sveglia(), [], "telefono in tasca: il Mac puo' dormire")
        self.vita("davanti"); self.aspetta(sveglia, "sveglio", 15); time.sleep(4)
        self.assertEqual(len(sveglia()), 1, "uno solo")
        self.vita("dietro"); self.aspetta(lambda: not sveglia(), "app dietro", 15)
        self.vita("davanti"); self.aspetta(sveglia, "di nuovo", 15)
        self.cavo(collegato=False); self.aspetta(lambda: not sveglia(), "senza cavo", 15)
        self.vita("davanti"); self.cavo(collegato=True); self.aspetta(sveglia, "ricollegato", 20)
        self.comanda("chiudi"); self.nessuno(12)

    def test_app_chiusa_da_sospesa(self):
        """iOS non avvisa: ultima parola "dietro", ma il processo sparisce dall'elenco."""
        si, no = ["SpringBoard", "LiveContainer"], ["SpringBoard", "backboardd"]
        self.vita("dietro"); self.cavo(collegato=True, processi=si); self.parti(); i = self.al_lavoro(3)
        time.sleep(7); self.assertTrue(self.disegni(), "lasciata, non chiusa: si va avanti")
        self.cavo(collegato=True, processi=no)
        self.aspetta(self.fermo, "se ne accorge", 25); self.aspetta(lambda: not self.disegni(), "smette", 10)
        self.cavo(collegato=True, processi=si); self.riparte(i)

    def test_app_tolta_da_ios_a_telefono_bloccato(self):
        si, no = ["SpringBoard", "LiveContainer"], ["SpringBoard"]
        self.vita("dietro"); self.cavo(collegato=True, processi=si, bloccato=True); self.parti(); i = self.al_lavoro(3)
        time.sleep(7); self.cavo(collegato=True, processi=no, bloccato=True); time.sleep(15)
        self.assertIsNone(self.fermo(), "l'ha chiusa iOS per la memoria: il video continua")
        self.assertTrue(self.disegni()); self.aspetta(lambda: self.coda()[i]["stato"] in ("pronto", "consegnato"), "finito")

    def test_app_davanti_caduta(self):
        self.env["PROVA_MUTA"] = "4"
        self.vita("davanti"); self.cavo(collegato=True); self.parti()
        self.finto(pausa=1.5, famiglia=True); i = self.manda()
        self.aspetta(self.fermo, "non batte piu'", 30); self.aspetta(lambda: not self.disegni(), "smette", 10)
        self.riparte(i)

    def test_cavo_un_attimo_e_a_lungo(self):
        self.env["PROVA_CAVO"] = "8"
        self.vita("dietro"); self.cavo(collegato=True); self.parti(); i = self.al_lavoro(3)
        self.cavo(collegato=False); time.sleep(3); self.cavo(collegato=True); time.sleep(4)
        self.assertEqual((self.fermo(), self.fatti().count(i)), (None, 1), "un attimo: non e' successo niente")
        self.cavo(collegato=False)
        self.aspetta(self.fermo, "a lungo: smette", 25); self.aspetta(lambda: not self.disegni(), "fermo", 10)
        self.aspetta(lambda: self.coda()[i]["stato"] == "attesa", "torna in fila", 5)
        self.finto(pausa=0.02); self.cavo(collegato=True)
        self.aspetta(self.consegnato(i), "ricollegato: ripreso"); self.intero(i)

    def test_app_di_prima(self):
        """Un'app che non scrive il file della vita: tutto come oggi."""
        self.cavo(collegato=True); self.parti(); self.finto(pausa=0.6); i = self.manda()
        self.aspetta(self.fase_di(i, "immagini"), "al lavoro"); time.sleep(8)
        self.assertIsNone(self.fermo()); self.finto(pausa=0.02); self.aspetta(self.consegnato(i), "consegnato")

    # ---- addestramento spento
    def test_non_addestra(self):
        self.env["PROVA_ADDESTRA"] = "0"
        self.esempi(40); self.cavo(collegato=True); self.parti()
        s = self.aspetta(lambda: (g := self.gui()) and g["esempi"]["totale"] >= 30 and g if isinstance((self.gui() or {}).get("esempi"), dict) else self.gui(), "esempi arrivati")
        time.sleep(6)
        self.assertFalse(s["addestramento"]["puo"]); self.assertIn("spento", self.gui()["addestramento"]["testo"])
        self.tocca("addestra"); self.tocca("da_zero")
        (self.docs / "canaliai-pc-richiesta.json").write_text(json.dumps({"id": str(uuid.uuid4()), "tipo": "addestra"}))
        time.sleep(6)
        self.assertEqual((self.righe("preparo l'addestramento"), self.consegnati()), (0, []))
        self.assertFalse([p for p in self.accesi() if "finto_training" in comando(p)])


for _n in [n for n in dir(Telefono) if n.startswith("test_")]:
    if _n not in Chiusura.__dict__:
        setattr(Chiusura, _n, None)
del Telefono

if __name__ == "__main__":
    unittest.main()
