#!/usr/bin/env python3
"""Prove dei lavori video e testo con un iPhone finto: il motore vero con lo studio gira in un processo a parte.

  python -m unittest tests/test_studio.py            tutte
  TELEFONO_FINTO=/percorso/telefono-finto …          in piu', quelle con il codice Swift vero dell'app (tests/telefono_swift/compila.sh)
"""
import copy, hashlib, http.server, json, os, shutil, signal, subprocess, sys, tempfile, threading, time, unittest, unittest.mock, uuid
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path[:0] = [str(QUI), str(QUI.parent)]
from test_motore import Prova as Base

SCENA = QUI.parents[2] / "CanaliAI/Resources/Scene"
VIDEO = json.loads((QUI / "lavoro-video.json").read_text())
SWIFT = os.environ.get("TELEFONO_FINTO")


class Telefono(Base):
    """L'app, dalla parte dei file. Eredita gli attrezzi delle prove del motore ma non le sue prove."""

    def setUp(self):
        super().setUp()
        self.lm = self.docs / "lavori-mac"
        m = self.home / "studio/pezzi/testo4b"
        m.mkdir(parents=True)
        (m / "modello.gguf").write_bytes(b"GGUF")
        self.env = {"PROVA_LAVORATORE": "1", "CANALIAI_CHROME": sys.executable, "CANALIAI_VOCE": "x", "CANALIAI_LLAMA": str(QUI / "finto_llama.py")}
        self.finto(pausa=0.05)

    def parti(self):
        self.registro = open(self.home / "uscita.txt", "a")
        self.addCleanup(self.registro.close)
        self.p = subprocess.Popen([sys.executable, str(QUI / "avvia_studio.py")], stdout=self.registro, stderr=subprocess.STDOUT,
                                  env=dict(os.environ, CANALIAI_HOME=str(self.home), FINTO_IPHONE=str(self.disco), CANALIAI_ESAME="0",
                                           CANALIAI_PORTA=str(self.porta), CANALIAI_PYTHON_OK="1", **self.env))
        self.aspetta(self.gui, "finestra")

    def pubblica_scena(self):
        dati = [(SCENA / n).read_bytes() for n in ("index.html", "scene.bundle.js")]
        sha = hashlib.sha256(b"".join(dati)).hexdigest()
        d, t = self.lm / "scena" / sha, self.lm / ".scena-prova"
        if not d.exists():                               # come l'app: compare tutta insieme
            t.mkdir(parents=True)
            for n, x in zip(("index.html", "scene.bundle.js"), dati):
                (t / n).write_bytes(x)
            d.parent.mkdir(parents=True, exist_ok=True)
            t.rename(d)
        return sha

    def manda(self, lav=None, **video):
        lav = copy.deepcopy(lav or VIDEO)
        lav["id"] = str(uuid.uuid4()).upper()
        if lav["tipo"] == "video":
            lav["video"]["scena"] = self.pubblica_scena()
            lav["video"]["progetto"]["id"] = video.get("progetto", str(uuid.uuid4()).upper())
        tmp = self.lm / ("." + lav["id"])
        tmp.mkdir(parents=True)
        (tmp / "lavoro.json").write_text(json.dumps(lav))
        tmp.rename(self.lm / lav["id"])
        return lav["id"]

    def domanda(self, domanda="ciao"):
        return self.manda({"v": 1, "tipo": "testo", "creato": time.time(), "testo": {"system": "s", "prompt": domanda, "massimo": 100, "temperatura": 0.7}})

    def leggi(self, i, nome):
        try:
            return json.loads((self.lm / i / nome).read_text())
        except (OSError, ValueError):
            return {}

    def consegnato(self, i): return lambda: self.leggi(i, "consegna/esito.json")
    def fase_di(self, i, *f): return lambda: self.leggi(i, "stato.json").get("fase") in f
    def fatti(self): return (self.home / "fatti.txt").read_text().split() if (self.home / "fatti.txt").exists() else []
    def coda(self): return {j["id"]: j for j in self.http("/studio/stato")["coda"]}

    def intero(self, i):
        e = self.leggi(i, "consegna/esito.json")
        for f in e["file"]:
            x = (self.lm / i / "consegna" / f["nome"]).read_bytes()
            self.assertEqual((len(x), hashlib.sha256(x).hexdigest()), (f["byte"], f["sha256"]))
        return e

    def ritira(self, i): (self.lm / i / "ritirato.json").write_text("{}")


for _n in [n for n in dir(Base) if n.startswith("test_")]:
    setattr(Telefono, _n, None)


class Strada(Telefono):
    def test_iphone_pieno_misura(self):
        """Pochi MB liberi: la prova di velocita' del cavo non riesce. Una volta sola, senza far cadere il collegamento e senza lasciare il file."""
        self.cavo(collegato=True, pieno=True); self.parti()
        self.aspetta(lambda: "velocita' del cavo non misurata" in self.testo_registro(), "misura saltata")
        t = self.domanda("ancora vivo")
        self.assertEqual(self.aspetta(self.consegnato(t), "testo consegnato")["testo"]["risposta"], "Risposta a: ancora vivo")
        time.sleep(4)
        r = self.testo_registro()
        self.assertEqual((r.count("velocita' del cavo non misurata"), "problema col telefono" in r, (self.lm / ".prova-cavo").exists(), self.tentativi()), (1, False, False, 1))

    def testo_registro(self): return "".join(f.read_text(errors="replace") for f in (self.home / "uscita.txt", self.home / "risultati/servizio.txt") if f.exists() and f.name == "servizio.txt")
    def tentativi(self): return json.loads((self.disco.parent / "cavo.json").read_text()).get("tentativi", 0)

    def test_video_e_testo(self):
        self.cavo(collegato=True); self.parti()
        self.aspetta(lambda: (self.lm / "mac.json").exists(), "Mac presente")
        p = json.loads((self.lm / "mac.json").read_text())
        self.assertEqual((p["v"], p["video"]["pronto"], p["video"]["secondi_per_secondo"], p["testo"]["pronto"]), (1, True, 4, True))
        self.aspetta(lambda: json.loads((self.lm / "mac.json").read_text())["video"].get("cavo_secondi_per_secondo") is not None, "cavo misurato")
        self.assertFalse((self.lm / ".prova-cavo").exists())
        self.aspetta(lambda: json.loads((self.lm / "mac.json").read_text())["testo"].get("caratteri_al_secondo"), "testi misurati")
        t = self.domanda("domanda di prova")
        e = self.aspetta(self.consegnato(t), "testo consegnato")
        self.assertEqual(e["testo"]["risposta"], "Risposta a: domanda di prova")
        self.finto(pausa=0.4)
        i = self.manda()
        self.aspetta(self.fase_di(i, "immagini"), "avanzamento")
        self.assertTrue((self.lm / i / "presa.json").exists())
        self.aspetta(lambda: (self.lm / i / "anteprima.jpg").exists(), "anteprima")
        self.aspetta(self.consegnato(i), "video consegnato")
        self.assertEqual(len(self.intero(i)["video"]["durate"]), 3)
        self.aspetta(lambda: self.coda().get(i, {}).get("stato") == "consegnato", "chiuso nella finestra")
        shutil.rmtree(self.lm / i)                       # l'app ha importato
        time.sleep(3)
        self.assertEqual(self.fatti(), [i], "fatto una volta sola")
        self.assertFalse((self.lm / i).exists(), "il Mac non ricrea cartelle tolte dall'app")

    def test_primo_avvio_della_versione_nuova(self):
        """Il programma vero su una cartella vecchia: riparte da zero, resta lo stesso Mac per l'iPhone, e la seconda volta non tocca niente."""
        (self.home / "ripartenza.json").unlink()
        for f, x in {"dati/miei.jsonl": "{}", "studio/lavori/x/finale/video.mp4": "x", "studio/mac.json": '{"id": "MAC-DI-PRIMA"}', "studio/preferenze.json": "{}"}.items():
            (self.home / f).parent.mkdir(parents=True, exist_ok=True); (self.home / f).write_text(x)
        self.cavo(collegato=True); self.parti()
        self.aspetta(lambda: self.leggi(".", "mac.json").get("mac") == "MAC-DI-PRIMA", "stesso Mac")
        self.assertFalse((self.home / "studio/lavori/x").exists()); self.assertEqual(list((self.home / "dati").glob("*")), [])
        self.assertIn("ripartito da zero", self.gui()["addestramento"]["avviso"])
        self.aspetta(lambda: json.loads((self.home / "ripartenza.json").read_text())["scarica"] is False, "niente da scaricare: c'e' gia' tutto", 40)
        i = self.manda(); self.aspetta(self.consegnato(i), "un video si fa")
        self.p.terminate(); self.p.wait(20); self.parti()
        self.assertTrue((self.home / "studio/lavori" / i).exists(), "il lavoro nuovo resta")

    def test_errore_del_mac(self):
        self.finto(pausa=0.02, rompi=True); self.cavo(collegato=True); self.parti()
        i = self.manda()
        self.aspetta(self.fase_di(i, "errore"), "errore detto all'app")
        self.assertIn("scheda grafica", self.leggi(i, "stato.json")["dettaglio"])
        self.finto(pausa=0.02); k = self.manda()
        self.aspetta(self.consegnato(k), "il lavoro dopo va")

    def test_fermato_dalla_finestra(self):
        self.finto(pausa=1); self.cavo(collegato=True); self.parti()
        i = self.manda()
        self.aspetta(self.fase_di(i, "immagini"), "al lavoro")
        self.assertTrue(self.tocca("studio_annulla", id=i)["ok"])
        self.aspetta(self.fase_di(i, "errore"), "l'app lo sa e lo fa lei", 15)
        self.assertFalse((self.lm / i / "consegna").exists())


SCHEDA = {"domanda": "Perche' il cielo e' blu?", "secondi": 60, "frasi": [
    {"id": "F1", "testo": "La luce blu rimbalza di piu' nell'aria.", "figure": [{"id": "I1", "mostra": "aria: la luce rimbalza"}]}, {"id": "F2", "testo": "Per questo il cielo e' blu.", "figure": []}]}


class Revisore(Telefono):
    """La seconda AI: rilegge la scheda, ma il disegno viene sempre prima."""

    def rilettura(self, **k): return self.manda({"v": 1, "tipo": "revisione", "creato": time.time(), "revisione": dict(SCHEDA, **k)})
    def pronto(self): return lambda: (self.leggi(".", "mac.json").get("revisore") or {}).get("pronto")

    def test_rilegge(self):
        self.cavo(collegato=True); self.parti()
        self.aspetta(self.pronto(), "revisore pronto, dopo la misura")
        i = self.rilettura()
        e = self.aspetta(self.consegnato(i), "revisione consegnata", 30)
        self.assertEqual((e["tipo"], e["file"]), ("revisione", []))
        self.assertEqual(e["revisione"]["problemi"], [{"dove": "F1", "tipo": "contraddizione", "problema": "dice due cose opposte", "correzione": "Una frase giusta."}])
        storta = self.rilettura(frasi=[{"id": "../x", "testo": "a", "figure": []}])
        self.aspetta(self.fase_di(storta, "errore"), "scheda scritta male rifiutata", 20)

    def test_il_disegno_passa_davanti(self):
        self.env["LEGGE"] = "40"; self.cavo(collegato=True); self.parti()
        self.aspetta(self.pronto(), "revisore pronto")
        i = self.rilettura()
        self.aspetta(self.fase_di(i, "rilettura"), "sta rileggendo")
        t = time.time(); v = self.manda()                 # arriva un video mentre legge: la rilettura si lascia subito
        self.aspetta(self.fase_di(i, "errore"), "rilettura lasciata", 15)
        self.assertIn("disegnando", self.leggi(i, "stato.json")["dettaglio"])
        self.aspetta(self.consegnato(v), "video fatto", 30); self.assertLess(time.time() - t, 30)
        self.assertEqual(self.fatti(), [v])

    def test_tempo_massimo(self):
        self.env["LEGGE"] = "60"; self.cavo(collegato=True); self.parti()
        self.aspetta(self.pronto(), "revisore pronto")
        t = time.time(); i = self.rilettura(secondi=10)
        self.aspetta(self.fase_di(i, "errore"), "tempo finito", 25)
        self.assertIn("troppo", self.leggi(i, "stato.json")["dettaglio"]); self.assertLess(time.time() - t, 20)

    def test_risposte_storte(self):
        from studio import revisore as R
        p = lambda *v: R.problemi(json.dumps({"problemi": list(v)}), SCHEDA)  # noqa: E731
        x = {"dove": "F1", "tipo": "contraddizione", "problema": "male", "correzione": "La luce blu rimbalza."}
        self.assertEqual(p(x), [x])
        self.assertEqual(p(dict(x, dove="F9")) + p(dict(x, tipo="stile")) + p(dict(x, problema=" ")) + p("ciao") + p(dict(x, correzione=SCHEDA["frasi"][0]["testo"])), [])
        self.assertNotIn("correzione", p(dict(x, correzione="Rimbalza 16 volte di piu'."))[0], "un numero inventato non si propone")
        self.assertEqual(len(p(x, x)), 1)
        for storta in ("", "non lo so", "[]", '{"problemi": 3}', '{"problemi": [{"dove"'):
            self.assertRaises(ValueError, R.problemi, storta, SCHEDA)


class Cavo(Telefono):
    def test_staccato_e_lo_fa_il_telefono(self):
        self.finto(pausa=0.6); self.cavo(collegato=True); self.parti()
        i = self.manda()
        self.aspetta(self.fase_di(i, "immagini"), "al lavoro")
        self.cavo(collegato=False)
        time.sleep(1)
        self.ritira(i)                                   # l'app: "ci penso io"
        time.sleep(7)                                    # il Mac intanto finisce
        self.cavo(collegato=True)
        self.aspetta(lambda: self.coda()[i]["stato"] == "annullato", "il Mac lascia perdere")
        time.sleep(2)
        self.assertFalse((self.lm / i / "consegna").exists(), "mai due video")

    def test_staccato_e_ricollegato(self):
        self.finto(pausa=0.4); self.cavo(collegato=True); self.parti()
        i = self.manda()
        self.aspetta(self.fase_di(i, "immagini"), "al lavoro")
        self.cavo(collegato=False)
        self.aspetta(lambda: self.coda()[i]["stato"] == "pronto", "il Mac continua anche senza cavo")
        self.cavo(collegato=True)
        self.aspetta(self.consegnato(i), "consegnato al ritorno"); self.intero(i)
        self.assertEqual(self.fatti(), [i])

    def test_staccato_durante_la_copia(self):
        self.finto(pausa=0.02, byte=12_000_000); self.cavo(collegato=True, stacca_dopo=6_000_000); self.parti()    # si conta solo la copia del video
        i = self.manda()
        self.aspetta(lambda: not json.loads((self.disco.parent / "cavo.json").read_text()).get("collegato"), "caduto a meta' copia")
        self.assertFalse((self.lm / i / "consegna").exists(), "mai una consegna a meta'")
        self.cavo(collegato=True)
        self.aspetta(self.consegnato(i), "rimandato"); self.intero(i)
        self.assertEqual(self.fatti(), [i], "non rifatto")

    def test_tolto_durante_la_copia(self):
        self.env["PROVA_CAVO_LENTO"] = "0.15"
        self.finto(pausa=0.02, byte=20_000_000); self.cavo(collegato=True); self.parti()
        i = self.manda()
        self.aspetta(lambda: (self.lm / i / ".consegna-mac").exists(), "copia iniziata")
        (self.lm / i).rename(self.lm / f".tolto-{i}"); shutil.rmtree(self.lm / f".tolto-{i}", ignore_errors=True)
        self.aspetta(lambda: self.coda()[i]["stato"] == "annullato", "lasciato perdere")
        time.sleep(1.5)
        self.assertFalse((self.lm / i).exists(), "il Mac non ricrea la cartella tolta")


class Robusto(Telefono):
    def test_crash_a_meta(self):
        self.finto(pausa=0.5); self.cavo(collegato=True); self.parti()
        i = self.manda()
        self.aspetta(self.fase_di(i, "immagini"), "al lavoro")
        figli = subprocess.run(["pgrep", "-f", str(self.home / "studio/lavori" / i)], capture_output=True, text=True).stdout.split()
        self.p.send_signal(signal.SIGKILL); self.p.wait()
        self.finto(pausa=0.02); self.parti()
        self.aspetta(self.consegnato(i), "ripreso e consegnato"); self.intero(i)
        self.assertTrue(figli)

    def test_spento_bene_a_meta(self):
        self.finto(pausa=0.5); self.cavo(collegato=True); self.parti()
        i = self.manda()
        self.aspetta(self.fase_di(i, "immagini"), "al lavoro")
        self.p.terminate(); self.p.wait(15)
        time.sleep(0.5)
        self.assertEqual(subprocess.run(["pgrep", "-f", str(self.home / "studio/lavori" / i)], capture_output=True, text=True).stdout, "", "nessun processo lasciato acceso")
        self.finto(pausa=0.02); self.parti()
        self.aspetta(self.consegnato(i), "ripreso")

    def test_doppi(self):
        self.finto(pausa=0.5); self.cavo(collegato=True); self.parti()
        i = self.manda(progetto="P1")
        self.aspetta(self.fase_di(i, "immagini"), "al lavoro")
        k = self.manda(progetto="P1")                    # l'app si e' riavviata e ha richiesto lo stesso video
        self.finto(pausa=0.02)
        self.aspetta(self.consegnato(k), "vale l'ultima richiesta")
        self.assertFalse((self.lm / i / "consegna").exists())
        self.aspetta(lambda: self.coda()[k]["stato"] == "consegnato", "chiuso")
        prima = self.intero(k)
        shutil.rmtree(self.lm / k / "consegna")          # sparita prima che l'app la leggesse
        self.aspetta(self.consegnato(k), "rimandata")
        self.assertEqual((self.intero(k), self.fatti().count(k)), (prima, 1), "stesso file, non rifatto")

    def test_lavori_sbagliati(self):
        self.cavo(collegato=True); self.parti()
        self.aspetta(lambda: (self.lm / "mac.json").exists(), "Mac presente")
        v2 = self.manda(dict(VIDEO, v=2))
        self.aspetta(self.fase_di(v2, "errore"), "versione diversa")
        self.assertIn("versioni", self.leggi(v2, "stato.json")["dettaglio"])
        rotto = str(uuid.uuid4()).upper(); (self.lm / rotto).mkdir(); (self.lm / rotto / "lavoro.json").write_text("{mezzo")
        for n in ("..x", "ciao; rm -rf", str(uuid.uuid4())):          # nomi non nostri: ignorati
            (self.lm / n).mkdir(); (self.lm / n / "lavoro.json").write_text(json.dumps(VIDEO))
        altro = self.manda(); (self.lm / altro / "lavoro.json").write_text(json.dumps(dict(VIDEO, id=str(uuid.uuid4()).upper())))
        self.aspetta(self.fase_di(rotto, "errore"), "illeggibile")
        buono = self.manda()
        self.aspetta(self.consegnato(buono), "i lavori buoni passano lo stesso")
        self.assertFalse((self.lm / "ciao; rm -rf" / "stato.json").exists())

    def test_scena_falsa(self):
        self.cavo(collegato=True); self.parti()
        i = self.manda(); sha = "0" * 64
        d = self.lm / "scena" / sha; d.mkdir(); [(d / n).write_text("x") for n in ("index.html", "scene.bundle.js")]
        self.aspetta(self.consegnato(i), "scena vera accettata")
        self.assertFalse((self.home / "studio/scene" / sha).exists(), "impronta sbagliata: non si usa")


class Coda(Telefono):
    """Piu' video affidati insieme: ordine, tempi, telefono che dorme, programma che muore."""

    def manda_tre(self):
        """Creati in ordine 1, 2, 3 ma scritti sul telefono al contrario (dal cavo si leggono in ordine di nome)."""
        t = time.time()
        return [self.manda(dict(VIDEO, creato=t + n)) for n in (3, 2, 1)][::-1]

    def test_ordine_tempi_e_telefono_che_dorme(self):
        self.finto(pausa=2); self.cavo(collegato=True)
        tre = self.manda_tre(); self.parti()             # tutti gia' sul telefono quando il Mac guarda
        self.aspetta(self.fase_di(tre[0], "immagini"), "comincia dal primo creato")
        self.aspetta(lambda: self.leggi(tre[2], "stato.json").get("mancano_s"), "il terzo sa quando tocca a lui")
        due, ter = (self.leggi(i, "stato.json") for i in tre[1:])
        self.assertEqual((due["fase"], ter["fase"]), ("in_coda", "in_coda"))
        self.assertGreater(ter["mancano_s"], due["mancano_s"], "il tempo conta anche quelli davanti")
        self.aspetta(lambda: json.loads((self.lm / "mac.json").read_text()).get("in_coda") == 3, "quanti ne restano")
        d = self.http("/studio/stato")
        self.assertEqual(([j["id"] for j in d["coda"]][:3], d["da_fare"], [j["turno"] for j in d["coda"]][:3]), (tre, 3, [0, 1, 2]))
        self.assertGreaterEqual(d["fine_s"], d["coda"][1]["fine_s"])
        self.finto(pausa=0.1)
        # da qui l'app non legge piu' niente: telefono bloccato, il Mac deve finire e consegnare tutto da solo
        for i in tre: self.aspetta(self.consegnato(i), "consegnato senza l'app")
        self.assertEqual(self.fatti(), tre, "ognuno una volta, nell'ordine giusto")
        for i in tre: self.intero(i)
        self.aspetta(lambda: self.http("/studio/stato")["da_fare"] == 0, "fila vuota")

    def test_staccato_e_ricollegato(self):
        self.finto(pausa=0.2); self.cavo(collegato=True); self.parti()
        self.aspetta(lambda: (self.lm / "mac.json").exists(), "Mac presente")
        tre = self.manda_tre()
        self.aspetta(self.fase_di(tre[0], "immagini"), "al lavoro")
        self.aspetta(lambda: all(i in self.coda() for i in tre), "li ha presi tutti")
        self.cavo(collegato=False)
        self.aspetta(lambda: len(self.fatti()) == 3, "senza cavo li finisce lo stesso")
        self.assertGreater(self.http("/studio/stato")["da_mandare"], 0)
        self.cavo(collegato=True)
        for i in tre: self.aspetta(self.consegnato(i), "consegnato al ritorno del cavo")

    def test_programma_che_muore_sempre(self):
        self.finto(pausa=1); self.cavo(collegato=True); self.parti()
        i = self.manda()
        for _ in range(3):
            self.aspetta(self.fase_di(i, "immagini"), "al lavoro")
            self.aspetta(lambda: self.coda()[i]["stato"] == "corso", "in corso")
            time.sleep(1); self.p.kill(); self.p.wait()
            (self.lm / i / "stato.json").unlink()
            self.parti()
        self.aspetta(self.fase_di(i, "errore"), "dopo tre morti lo fa l'iPhone")
        self.assertIn("3 volte", self.leggi(i, "stato.json")["dettaglio"])
        self.finto(pausa=0.02); k = self.manda()
        self.aspetta(self.consegnato(k), "gli altri vanno")


class Addestramento(Telefono):
    def test_il_video_passa_davanti(self):
        self.finto(pausa=0.3); self.esempi(6); self.cavo(collegato=True); self.parti()
        self.aspetta(self.fase("addestro"), "addestramento partito")
        i = self.manda()
        self.aspetta(self.consegnato(i), "video fatto durante l'addestramento")
        self.assertEqual(self.righe("addestramento sospeso"), 1)
        self.finto(pausa=0.02)
        self.aspetta(self.consegnati, "poi l'addestramento finisce")

    def test_testi_in_fila(self):
        self.cavo(collegato=True); self.parti()
        a, b, c = self.domanda("uno"), self.domanda("due"), self.manda()
        # l'ordine lo prova Coda: qui il motore puo' vedere il video un attimo prima dei testi, se lo trova per primo nella cartella
        self.aspetta(lambda: all(self.consegnato(x)() for x in (a, b, c)), "tutto fatto")


class Finestra(Telefono):
    def test_protezioni(self):
        import urllib.error
        self.parti()
        self.assertIn(b"/studio/finestra.js", self.grezzo("/gui"))
        self.assertIn(b"t-video", self.grezzo("/studio/finestra.js"))
        for via in ("/studio/foto?id=../../../etc/passwd", "/studio/foto?id=", "/studio/../motore.py"):
            with self.assertRaises(urllib.error.HTTPError):
                self.grezzo(via)
        with self.assertRaises(urllib.error.HTTPError) as e:
            self.http("/studio/stato", Host="cattivo.example")
        self.assertEqual(e.exception.code, 403)
        with self.assertRaises(urllib.error.HTTPError):
            self.http("/gui/azione/studio_prepara", b"{}")            # manca l'intestazione della finestra
        self.assertFalse(self.tocca("studio_boh")["ok"])
        self.assertTrue(self.http("/gui/azione/studio_preferenza", b'{"nome": "spento", "valore": true}', **{"X-CanaliAI-GUI": "1"})["ok"])
        self.assertFalse(self.http("/studio/stato")["video"]["pronto"])

    def grezzo(self, via):
        import urllib.request
        with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(f"http://127.0.0.1:{self.porta}{via}", timeout=10) as r:
            return r.read()


@unittest.skipUnless(SWIFT, "manca telefono-finto (codice Swift dell'app)")
class AppVera(Telefono):
    """Il codice dell'app scrive il lavoro, decide e controlla la consegna; il Mac e' quello vero con il video finto."""

    def swift(self, *a): return subprocess.run([SWIFT, a[0], str(self.docs), *a[1:]], capture_output=True, text=True, env=dict(os.environ, SCENA=str(SCENA)), timeout=170)

    def test_giro_intero(self):
        self.cavo(collegato=True); self.parti()
        self.aspetta(lambda: (self.lm / "mac.json").exists(), "Mac presente")
        i = self.swift("manda", str(QUI / "copione-breve.json")).stdout.strip()
        r = self.swift("segui", i, "video", "60")
        self.assertEqual(r.stdout.strip(), "IMPORTATO 9.0 prova", r.stderr)
        t = self.swift("chiedi", "istruzioni", "domanda").stdout.strip()
        self.assertEqual(self.swift("segui", t, "testo", "60").stdout.strip(), "IMPORTATO Risposta a: domanda")

    def test_revisore(self):
        self.cavo(collegato=True); self.parti()
        self.aspetta(lambda: (self.leggi(".", "mac.json").get("revisore") or {}).get("pronto"), "revisore pronto")
        i = self.swift("rileggi").stdout.strip()
        self.assertEqual(self.swift("segui", i, "revisione", "60").stdout.strip(), "IMPORTATO F1 contraddizione Una frase giusta.")

    def test_consegna_rovinata(self):
        self.cavo(collegato=True); self.parti()
        i = self.swift("manda", str(QUI / "copione-breve.json")).stdout.strip()
        self.aspetta(self.consegnato(i), "consegnato")
        v = self.lm / i / "consegna/video.mp4"; b = bytearray(v.read_bytes()); b[1000] ^= 1; v.write_bytes(b)
        self.assertIn("FACCIO IO: video.mp4 è arrivato rovinato", self.swift("segui", i, "video", "20").stdout)

    def test_cavo_staccato(self):
        self.finto(pausa=30); self.cavo(collegato=True); self.parti()
        i = self.swift("manda", str(QUI / "copione-breve.json")).stdout.strip()
        self.aspetta(self.fase_di(i, "immagini"), "al lavoro")
        self.cavo(collegato=False)
        t = time.time(); r = self.swift("segui", i, "video", "150")
        self.assertIn("FACCIO IO: il cavo è staccato", r.stdout); self.assertLess(time.time() - t, 80)
        self.assertTrue((self.lm / i / "ritirato.json").exists())


class Scarico(unittest.TestCase):
    """Scaricamento: ripresa, impronte, spazio."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        os.environ["CANALIAI_HOME"] = str(self.tmp)
        from studio import pezzi
        self.z, corpo, prova = pezzi, os.urandom(3_000_000), self
        self.corpo, self.taglia, self.chieste = corpo, 1_200_000, []

        class H(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a): pass

            def do_GET(self):
                da = int((self.headers.get("Range") or "bytes=0-")[6:-1]); prova.chieste.append(da)
                self.send_response(206 if da else 200); self.send_header("Content-Length", str(len(corpo) - da)); self.end_headers()
                self.wfile.write(corpo[da:da + prova.taglia] if prova.taglia else corpo[da:]); prova.taglia = 0    # la prima volta cade a meta'
        self.s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
        threading.Thread(target=self.s.serve_forever, daemon=True).start()
        self.url, self.sha = f"http://127.0.0.1:{self.s.server_port}/f", hashlib.sha256(corpo).hexdigest()
        self.vecchio = dict(pezzi.CATALOGO["testo4b"])
        self.no = os.environ.get("no_proxy"); os.environ["no_proxy"] = "127.0.0.1"

    def tearDown(self):
        self.s.shutdown(); self.z.CATALOGO["testo4b"] = self.vecchio; shutil.rmtree(self.tmp)

    def test_riprende_da_dove_era(self):
        self.z.scarica_file(self.url, self.tmp / "a/f", 3_000_000, self.sha, lambda n: None, lambda: False)
        self.assertEqual((self.tmp / "a/f").read_bytes(), self.corpo)
        self.assertEqual(self.chieste[0], 0); self.assertGreater(self.chieste[1], 0)

    def test_file_sbagliato_e_spazio(self):
        self.taglia = 0
        with unittest.mock.patch.object(self.z.time, "sleep"), self.assertRaisesRegex(OSError, "rovinato"):
            self.z.scarica_file(self.url, self.tmp / "b", 3_000_000, "0" * 64, lambda n: None, lambda: False)
        self.assertFalse((self.tmp / "b").exists())
        self.z.CATALOGO["testo4b"] = {"titolo": "x", "file": [{"url": self.url, "nome": "f", "byte": 10**15, "sha": self.sha}]}
        s = self.z.Scarichi(); s.chiedi(["testo4b"]); s._filo.join(20)
        self.assertIn("spazio insufficiente", s.stato["testo4b"]["errore"])


    def nostra_release(self, corpi, elenco):
        """Una release finta: {nome: byte}. `corpi` si puo' cambiare durante la prova."""
        prova = self
        self.presi = []

        class G(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a): pass

            def do_GET(self):
                n = self.path.rsplit("/", 1)[-1]; prova.presi.append(n)
                x = json.dumps(elenco(prova.base)).encode() if n == "modelli.json" else corpi.get(n)
                if x is None:
                    self.send_response(404); self.end_headers(); return
                da = int((self.headers.get("Range") or "bytes=0-")[6:-1])
                self.send_response(206 if da else 200); self.send_header("Content-Length", str(len(x) - da)); self.end_headers(); self.wfile.write(x[da:])
        g = http.server.ThreadingHTTPServer(("127.0.0.1", 0), G)
        threading.Thread(target=g.serve_forever, daemon=True).start(); self.addCleanup(g.shutdown)
        self.base = f"http://127.0.0.1:{g.server_port}/modelli-1/"
        return self.base

    def test_prima_il_nostro_progetto(self):
        """Tre pezzi da riunire; un pezzo che manca o rovinato: continua la riserva da dove era; impronta diversa: non e' il nostro file."""
        sha = lambda x: hashlib.sha256(x).hexdigest()  # noqa: E731
        T = [self.corpo[:1_000_000], self.corpo[1_000_000:2_000_000], self.corpo[2_000_000:]]
        voce = {"titolo": "x", "file": [{"url": self.url, "nome": "f", "byte": 3_000_000, "sha": self.sha}]}
        el = lambda dichiarata: lambda b: {"testo": {"file": [{"nome": "f", "byte": 3_000_000, "sha": dichiarata, "pezzi": [{"url": f"{b}t.{n:02d}", "byte": len(x), "sha": sha(x)} for n, x in enumerate(T)]}]}}  # noqa: E731
        buoni = {f"t.{n:02d}": x for n, x in enumerate(T)}
        for nome, corpi, dichiarata, da_noi, primo in (("buono", buoni, self.sha, True, None), ("manca", {k: v for k, v in buoni.items() if k != "t.01"}, self.sha, False, 1_000_000),
                                                       ("rovinato", dict(buoni, **{"t.02": b"x" * 1_000_000}), self.sha, False, 2_000_000), ("altro file", buoni, "0" * 64, False, 0), ("senza elenco", None, self.sha, False, 0)):
            with self.subTest(nome):
                self.taglia, self.chieste = 0, []
                base = self.nostra_release(corpi or {}, el(dichiarata)) if corpi else "http://127.0.0.1:9/"
                with unittest.mock.patch.dict(os.environ, {"CANALIAI_NOSTRI": base}), unittest.mock.patch.object(self.z, "CARTELLA", self.tmp / nome), unittest.mock.patch.object(self.z.time, "sleep"), unittest.mock.patch.object(self.z, "MARGINE", 0):
                    self.z.CATALOGO["testo4b"] = voce
                    s = self.z.Scarichi(); s.chiedi(["testo4b"]); s._filo.join(30)
                    self.assertTrue(self.z.identico("testo4b"), s.stato)
                    (self.tmp / nome / "testo4b/f").write_bytes(b"\0" * 3_000_000); self.assertFalse(self.z.identico("testo4b"), "stessa misura, contenuto diverso")
                self.assertEqual(s.da["testo4b"].startswith("nostro"), da_noi)
                self.assertEqual(self.chieste[:1], [] if primo is None else [primo], "la riserva continua, non ricomincia")

    def test_llama_da_github(self):
        """llama.cpp da GitHub (finto): file giusto per il chip, impronta, estrazione, prova di avvio, macOS troppo vecchio."""
        import io, tarfile
        b = io.BytesIO()
        with tarfile.open(fileobj=b, mode="w:gz") as t:
            t.add(QUI / "finto_llama.py", "build/bin/llama-server")
        arch, prova = b.getvalue(), self

        class G(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a): pass

            def do_GET(self):
                prova.viste.append(self.path)
                self.send_response(200); self.send_header("Content-Length", str(len(arch))); self.end_headers(); self.wfile.write(arch)
        g = http.server.ThreadingHTTPServer(("127.0.0.1", 0), G)
        threading.Thread(target=g.serve_forever, daemon=True).start(); self.addCleanup(g.shutdown)
        with unittest.mock.patch.dict(os.environ, {"CANALIAI_GITHUB": f"http://127.0.0.1:{g.server_port}"}), unittest.mock.patch.object(self.z, "CARTELLA", self.tmp / "pezzi"), unittest.mock.patch.object(self.z, "MARGINE", 0), \
                unittest.mock.patch.object(self.z.time, "sleep"):
            for sha, bene in (("0" * 64, False), (hashlib.sha256(arch).hexdigest(), True)):
                self.viste = []
                with unittest.mock.patch.object(self.z, "LLAMA", {"x86_64": ("x64", len(arch), sha)}), unittest.mock.patch.object(self.z.platform, "machine", lambda: "x86_64"):
                    s = self.z.Scarichi(); s.chiedi(["llama"]); s._filo.join(30)
                self.assertEqual(bool(self.z.llama()), bene, s.stato)
                self.assertTrue(self.viste and all(v.endswith(f"/{self.z.LLAMA_TAG}/llama-{self.z.LLAMA_TAG}-bin-macos-x64.tar.gz") for v in self.viste))
            for v, bene in (("12.7.6", False), ("13.2", False), ("13.7.8", True), ("26.1", True), ("14", True)):
                with unittest.mock.patch.object(self.z.platform, "mac_ver", lambda v=v: (v, ("", "", ""), "")):
                    if bene: self.z._asset_llama()
                    else: self.assertRaisesRegex(OSError, "macOS 13.3", self.z._asset_llama)
            self.assertTrue(self.z.llama().endswith("build/bin/llama-server"))


class Formato(unittest.TestCase):
    def test_valida(self):
        import random
        from studio import protocollo as P
        i = str(uuid.uuid4()).upper(); buono = dict(copy.deepcopy(VIDEO), id=i); buono["video"]["scena"] = "a" * 64
        v = P.valida(json.dumps(buono).encode(), i)
        self.assertEqual(len(v["video"]["audio"]["battute"]), 3)
        self.assertNotIn("canale", v["video"])
        r = random.Random(1)

        def guasta(o):
            """Cambia un valore a caso con uno assurdo."""
            strada = []
            while isinstance(o, (dict, list)) and o:
                k = r.choice(list(o) if isinstance(o, dict) else range(len(o))); strada.append((o, k)); o = o[k]
            p, k = strada[r.randrange(len(strada))]; p[k] = r.choice([None, "", "x" * 10**5, -1, 1e308, float("nan"), [], {}, True, "</script><script>", "../../x", [[1]] * 5])
        rifiutati = 0
        for _ in range(1500):
            o = copy.deepcopy(buono); guasta(o)
            try:
                x = P.valida(json.dumps(o).encode(), i)
                json.dumps(x, allow_nan=False)
            except P.NonValido:
                rifiutati += 1
        self.assertGreater(rifiutati, 500)


class Modelli(unittest.TestCase):
    def test_misura_interrotta(self):
        """Programma chiuso mentre misura la velocita': nessun errore (prima cercava un lavoro che non c'era)."""
        from studio import studio as S
        x = S.Studio.__new__(S.Studio); x.chiusura, x.lavori = True, {}
        with unittest.mock.patch.object(x, "misura", side_effect=S.Annullato()):
            self.assertIsNone(x.esegui({"id": None}))

    def test_misura_non_riuscita(self):
        """Una misura andata male si rifa' dopo 5 minuti, poi mezz'ora, poi un giorno; e si dice cosa fare."""
        from studio import studio as S
        with tempfile.TemporaryDirectory() as t, unittest.mock.patch.multiple(S, MISURA=Path(t) / "misura.json", log=lambda *_: None), unittest.mock.patch.object(S.browser, "trova", lambda: "chrome"):
            x = S.Studio.__new__(S.Studio); x.chiusura, x.lavori, x.m = False, {}, unittest.mock.Mock()
            x.scena, x.preferenze = lambda: Path(t), lambda: {}
            for attesa in (300, 1800, 86400, 86400):
                with unittest.mock.patch.object(x, "misura", side_effect=RuntimeError("Chrome è caduto")):
                    x.esegui({"id": None})
                m = json.loads(S.MISURA.read_text())
                for passati, serve in ((attesa - 20, False), (attesa + 20, True)):
                    S.MISURA.write_text(json.dumps(dict(m, quando=time.time() - passati)))
                    self.assertEqual(x.serve_misura(), serve, (attesa, passati))
            ok, perche = x.disegno_pronto()
            self.assertFalse(ok); self.assertIn("Misura di nuovo", perche); self.assertNotIn("caduto", perche)
            x.azione("studio_misura", {}); self.assertTrue(x.serve_misura()); self.assertEqual(json.loads(S.MISURA.read_text())["volte"], 0)

    def test_modello_di_partenza(self):
        """Il piu' bravo tra quelli svelti nella prova; la scelta a mano vince."""
        from studio import testo as T
        with unittest.mock.patch.object(T.pezzi, "pronto", lambda m: True):
            for misure, mano, atteso in (({}, None, "testo4b"), ({"testo4b": {"secondi": 40}, "testo9b": {"secondi": 70}}, None, "testo9b"),
                                         ({"testo4b": {"secondi": 40}, "testo9b": {"secondi": 160}}, None, "testo4b"), ({"testo9b": {"secondi": 160}}, "testo9b", "testo9b")):
                with unittest.mock.patch.object(T, "leggi_json", lambda *_: {"misure": misure, "modello": mano}):
                    self.assertEqual(T.Testi().scelto(), atteso)


del Base
if __name__ == "__main__":
    unittest.main()
