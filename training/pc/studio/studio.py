"""Il Mac fa i video per l'iPhone: coda dei lavori, dialogo sul cavo, misura della velocita'. Si aggancia al motore con innesto.py.

Un lavoro alla volta, nello stesso filo dell'addestramento: prima i testi, poi i video, poi la misura, e solo dopo l'addestramento.
Ogni lavoro vive in ~/CanaliAI-PC/studio/lavori/<id>/ e sopravvive a crash e spegnimenti; `locale.json` dice a che punto e'.
"""
import hashlib, json, os, shutil, subprocess, sys, threading, time, uuid

import figli
import ripartenza
from comune import DAL_VIVO, HERE, HOME, leggi_json, log, scrivi_json
from . import browser, pezzi, protocollo as P, revisore
from .atti import Atti
from .testo import MODELLI, PAZIENZA, NonDisponibile, Testi
from .vita import FRASI, Vita

CASA = HOME / "studio"
LAVORI, SCENE, MISURA, PREFERENZE, CAVO = CASA / "lavori", CASA / "scene", CASA / "misura.json", CASA / "preferenze.json", CASA / "cavo.json"
APERTI = ("attesa", "corso", "pronto")
LAVORATORE = HERE / "studio" / "fai_video.py"
CODA_CALDA = 90            # secondi dopo l'ultimo lavoro in cui non si riparte con l'addestramento: di solito ne arriva subito un altro
MB_AL_SECONDO = 1.6        # peso di un secondo di video finito (12 Mbit/s piu' audio)
PROVA_CAVO = 16            # MB scritti una volta per misurare la copia
TENTATIVI = 3              # un lavoro che fa chiudere il programma non si riprova all'infinito
TIENI_VIDEO = 3            # video finiti da tenere sul Mac per riguardarli
RAM_VIDEO, DISCO_VIDEO = 2.0, 3.0      # GB
BLOCCO = 1024 * 1024
RIMISURA = (300, 1800, 86400)          # secondi prima di rifare da soli una misura non riuscita: la prima volta, la seconda, poi
VEGLIA = ["/usr/bin/caffeinate", "-s", "-w"] if sys.platform == "darwin" else None      # -s: solo a corrente, la batteria non si tocca
FASI = {"attesa": "in coda", "corso": "in lavorazione", "pronto": "da mandare all'iPhone", "consegnato": "consegnato", "annullato": "annullato", "errore": "non riuscito"}


class Annullato(Exception):
    pass


class Studio:
    def __init__(self, motore):
        self.m, self.blocco, self.testi = motore, threading.RLock(), Testi()
        self.scarichi = pezzi.Scarichi(finito=motore.sveglia.set)
        self.lavori, self.figlio, self.ultimo, self.chiusura, self._scena_no, self._testi_no = {}, None, 0.0, False, {}, 0.0
        self._cavo_no = 0.0      # misura del cavo non riuscita: fino a quando non si riprova
        self._da_solo, self._riprova_scarico = ripartenza.da_scaricare(), 0.0
        for d in (LAVORI, SCENE):
            d.mkdir(parents=True, exist_ok=True)
        self.mac = (leggi_json(CASA / "mac.json", {}) or {}).get("id")
        if not self.mac:
            self.mac = str(uuid.uuid4())
            scrivi_json(CASA / "mac.json", {"id": self.mac})
        self.vita, self.fermo, self.veglia = Vita(time.time(), leggi_json(CASA / "vita.json")), None, None
        self.atti = Atti(self)                  # insieme al telefono, un atto per uno
        for d in LAVORI.iterdir():
            j = leggi_json(d / "locale.json")
            if not P.ID.match(d.name) or not j:
                shutil.rmtree(d, ignore_errors=True)
                continue
            if j["stato"] == "corso":          # il programma si era chiuso a meta': si riprende
                j["stato"] = "attesa"
            self.lavori[d.name] = j
        for j in [j for j in self.lavori.values() if j["stato"] == "attesa" and j.get("tentativi", 0) >= TENTATIVI]:
            log(f"lasciato all'iPhone dopo {TENTATIVI} interruzioni: {j['titolo']}")
            self.segna(j, fase="errore")
            self.chiudi_lavoro(j, "errore", f"interrotto {TENTATIVI} volte a metà")
        self.scarichi.riprendi()                # quello che stavo scaricando quando mi hanno chiuso
        threading.Thread(target=self._guarda_vita, daemon=True).start()

    # ------------------------------------------------------------ l'app e' chiusa, o il cavo manca da troppo (vita.py)

    def _guarda_vita(self):
        while not self.chiusura:
            try:
                self.controlla_vita(time.time())
            except Exception as e:  # noqa: BLE001 - non deve mai smettere di guardare
                log(f"controllo dell'app non riuscito: {type(e).__name__}: {e}")
            time.sleep(1)

    def controlla_vita(self, ora):
        """Se il telefono non c'e' piu' si ferma quello che si stava facendo per lui; se torna si riprende."""
        self.vita.cavo(bool(self.m.telefono.get("collegato")), ora)
        prima, self.fermo = self.fermo, self.vita.fermo(ora)
        if self.fermo != prima:
            log(FRASI[self.fermo] if self.fermo else "l'app sull'iPhone è di nuovo aperta: riprendo")
            scrivi_json(CASA / "vita.json", self.vita.ricordo())
            self.m.sveglia.set()
        self._veglia()
        if not self.fermo:
            return
        with self.blocco:
            corso = [j for j in self.lavori.values() if j["stato"] == "corso" and not j.get("_sospeso")]
            if (a := self.atti.j) and not a.get("_sospeso"):
                corso.append(a)
            for j in corso:
                j["_sospeso"] = True            # torna in fila com'era: non e' un errore e non conta come tentativo
                if j is a or j["tipo"] == "video":
                    self._ferma_figlio()

    def _veglia(self):
        """Con l'app davanti il telefono sta preparando gli atti: il Mac non deve addormentarsi prima che arrivino. Un processo solo, che non fa niente."""
        serve = bool(VEGLIA and self.m.telefono.get("collegato")) and not self.fermo and not self.chiusura and self.vita.stato == "davanti" and not self.preferenze().get("spento")
        if serve and self.veglia is None:
            try:
                self.veglia = figli.avvia([*VEGLIA, os.getpid()])
            except OSError:
                self.veglia = False             # non c'e', o ci stiamo chiudendo: non si insiste ogni secondo
        elif not serve and self.veglia is not None:
            v, self.veglia = self.veglia, None
            if v:
                figli.ferma(v)

    def _ferma_figlio(self):
        """Quello che sta disegnando: prima con gentilezza, poi per forza, senza far aspettare chi chiama."""
        if self.figlio:
            threading.Thread(target=figli.ferma, args=(self.figlio,), daemon=True).start()

    def _basta(self, j):
        return bool(j.get("_annulla") or j.get("_sospeso") or self.chiusura)

    async def sorveglia(self, t):
        """Accanto al dialogo, sullo stesso cavo: l'app e' aperta, lasciata o chiusa?"""
        import asyncio
        visto, giro, d = "mai", 0, None
        while not self.chiusura:
            try:
                if (q := await t.data("canaliai-app-vita.json")) != visto:
                    d = json.loads(await t.leggi("canaliai-app-vita.json") or b"null")
                    visto = q
            except (ValueError, OSError):       # a meta', o il telefono non lo lascia leggere: si riprova al giro dopo
                pass
            self.vita.file(d, time.time())
            if giro % 3 == 0:
                c_e = await t.processo_aperto()
                self.vita.processi(c_e, await t.bloccato() if c_e is not None else None, time.time())
            giro += 1
            await asyncio.sleep(2)

    # ------------------------------------------------------------ stato

    def segna(self, j, **k):
        with self.blocco:
            j.update(k)
            d = LAVORI / j["id"]
            if d.is_dir():
                scrivi_json(d / "locale.json", {a: b for a, b in j.items() if not a.startswith("_")})

    def aperti(self, tipo=None):
        with self.blocco:
            # nell'ordine in cui li ha creati l'app: piu' video mandati insieme si leggono dal cavo in ordine di nome
            return sorted((j for j in self.lavori.values() if j["stato"] in APERTI and tipo in (None, j["tipo"])), key=lambda j: (j.get("creato") or j["arrivato"], j["arrivato"]))

    def stima(self, j):
        """Secondi di lavoro per un video ancora da cominciare, dalle misure di questo Mac. None = non si sa."""
        mis, d = leggi_json(MISURA, {}) or {}, j.get("durata")
        r = mis.get("reale") or mis.get("secondi_per_secondo")
        return r * d + (0 if mis.get("reale") else mis.get("secondi_fissi") or 0) if r and d else None

    def fila(self):
        """[(lavoro, secondi alla SUA fine)] dei video da finire, quelli davanti compresi. None da quando non si puo' piu' dire."""
        with self.blocco:
            v, tot, out = [j for j in self.aperti("video") if j["stato"] != "pronto"], 0.0, []
            v.sort(key=lambda j: j["stato"] != "corso")
            for j in v:
                s = j.get("mancano_s") if j["stato"] == "corso" else None
                if s is None and (t := self.stima(j)) is not None:
                    s = t * (1 - (j.get("progresso") or 0)) if j["stato"] == "corso" else t
                tot = None if tot is None or s is None else tot + s
                out.append((j, tot))
            return out

    def preferenze(self):
        return leggi_json(PREFERENZE, {}) or {}

    def scena(self):
        """La scena piu' recente ricevuta dall'app (quella degli atti ha tutti i suoi file)."""
        d = [x for c in (SCENE, CASA / "atti" / "scena") for x in c.iterdir() if P.IMPRONTA.match(x.name)]
        return max(d, key=lambda x: x.stat().st_mtime, default=None)

    def video_pronto(self):
        """Un video intero, voce compresa: (pronto, motivo leggibile)"""
        if not self.preferenze().get("spento") and browser.trova() and not pezzi.pronto("voce") and not os.environ.get("CANALIAI_VOCE"):
            return False, "Manca la voce: tocca «Prepara il Mac»."
        return self.disegno_pronto()

    def disegno_pronto(self):
        """Solo le immagini (gli atti divisi col telefono, che fa lui la voce)."""
        if self.preferenze().get("spento"):
            return False, "I video sul Mac sono spenti: li fa l'iPhone."
        if not browser.trova():
            return False, "Manca Google Chrome."
        mis = leggi_json(MISURA)
        if not self.scena() and not mis:
            return False, "Collega l'iPhone: mi serve la scena 3D dell'app."
        if not mis:
            return False, "Sto per misurare quanto è veloce questo Mac."
        if mis.get("errore"):
            return False, "La prova di velocità non è riuscita: chiudi le altre app e tocca «Misura di nuovo»."
        if shutil.disk_usage(HOME).free / 1e9 < DISCO_VIDEO:
            return False, "Spazio finito sul Mac."
        carica, corrente = sys.modules[type(self.m).__module__].batteria()
        if not corrente and carica < 20:
            return False, "Batteria del Mac scarica: attaccalo alla corrente."
        return True, None

    def presenza(self):
        """mac.json: cosa sa fare questo Mac adesso."""
        ok, perche = self.video_pronto()
        mis = leggi_json(MISURA, {}) or {}
        t_ok, t_perche = self.testi.stato()
        if self.preferenze().get("testi_spenti") or self.preferenze().get("spento"):
            t_ok, t_perche = False, "spenti dalla finestra del Mac"
        modello, corso = self.testi.scelto(), next((j for j in self.aperti() if j["stato"] == "corso"), None)
        v = {"pronto": ok, "secondi_per_secondo": mis.get("reale") or mis.get("secondi_per_secondo"), "secondi_fissi": 0 if mis.get("reale") else mis.get("secondi_fissi"),
             "cavo_secondi_per_secondo": round(MB_AL_SECONDO / mb, 3) if (mb := (leggi_json(CAVO, {}) or {}).get("mb_s")) else None, "motivo": perche}
        t = {"pronto": t_ok, "modello": MODELLI[modello]["nome"] if modello else None, "caratteri_al_secondo": (self.testi.misure().get(modello) or {}).get("caratteri_s"), "motivo": t_perche}
        pulito = lambda d: {k: x for k, x in d.items() if x is not None}  # noqa: E731
        return pulito({"v": P.VERSIONE, "mac": self.mac, "video": pulito(v), "testo": pulito(t), "atti": self.atti.presenza(), "revisore": pulito(self.revisore(t_ok, t_perche)), "occupato": corso["titolo"] if corso else None,
                       "in_coda": len(self.fila()) or None})

    def revisore(self, t_ok=None, perche=None):
        """La parte `revisore` di mac.json: puo' rileggere una scheda adesso? Il disegno viene sempre prima."""
        if t_ok is None:
            t_ok, perche = self.testi.stato()
            if self.preferenze().get("testi_spenti") or self.preferenze().get("spento"):
                t_ok, perche = False, "spento dalla finestra del Mac"
        m = self.testi.scelto()
        s = (self.testi.misure().get(m) or {}).get("secondi")
        if t_ok:
            if s is None:
                t_ok, perche = False, "sto per misurare quanto e' veloce il modello"
            elif s > PAZIENZA:
                t_ok, perche = False, "il modello su questo Mac e' troppo lento"
            elif perche_no := self.disegna_ora():
                t_ok, perche = False, perche_no
        return {"pronto": t_ok, "modello": MODELLI[m]["nome"] if m else None, "secondi": round(s * revisore.VOLTE) if s else None, "motivo": None if t_ok else perche}

    def disegna_ora(self):
        """Perche' una scheda adesso non si rilegge, o None: c'e' da disegnare, o il Mac sta facendo altro."""
        if self.atti.da_fare() or self.aperti("video"):
            return "sto disegnando"
        f = self.m.figlio
        return "mi sto addestrando" if f and f.poll() is None else None

    # ------------------------------------------------------------ coda (filo dei lavori del motore)

    def serve_misura(self):
        if not (self.scena() and browser.trova()) or self.preferenze().get("spento"):
            return False
        mis = leggi_json(MISURA)
        if mis and mis.get("voce_errore") and not mis.get("errore") and pezzi.pronto("voce") and time.time() - mis.get("quando", 0) > 3600:
            return True                       # misurato prima di avere la voce: si completa
        if mis and mis.get("errore"):
            return time.time() - mis.get("quando", 0) > RIMISURA[min(max(1, mis.get("volte", 1)), len(RIMISURA)) - 1]
        return not mis or mis.get("rifai") or time.time() - mis.get("quando", 0) > 60 * 86400

    def prossimo(self):
        """Il prossimo lavoro per il ciclo del motore, oppure None. False = aspetta: niente addestramento per ora."""
        if self.chiusura:
            return None
        self._scarica_da_solo()
        if self.fermo:
            self.testi.ferma()                  # libera anche la memoria
            return None
        for j in [x for x in self.aperti("revisione") if x["stato"] == "attesa"]:      # una rilettura non sta mai in fila: o subito o la salta
            if not (no := self.disegna_ora()) and not self.aperti("testo"):
                return {"tipo": "studio", "id": j["id"], "da": "iPhone"}
            self.segna(j, fase="errore")
            self.chiudi_lavoro(j, "errore", no or "sto scrivendo un testo")
        for tipo in ("testo", "video"):
            j = next((x for x in self.aperti(tipo) if x["stato"] == "attesa"), None)
            if j:
                return {"tipo": "studio", "id": j["id"], "da": "iPhone"}
            if tipo == "testo" and self.atti.da_fare():
                return {"tipo": "studio", "id": "atti", "da": "iPhone"}
        if self.serve_misura():
            return {"tipo": "studio", "id": None, "da": "Mac"}
        if not self.preferenze().get("spento") and not self.preferenze().get("testi_spenti") and time.time() > self._testi_no and self.testi.da_misurare():
            return {"tipo": "studio", "id": "testi", "da": "Mac"}
        self.testi.riposa()
        return False if time.time() - self.ultimo < CODA_CALDA or self.atti.video_vivo() else None

    def _scarica_da_solo(self):
        """Dopo la ripartenza (o la prima installazione) quello che manca si scarica senza chiedere; se non riesce si riprova ogni mezz'ora."""
        if not self._da_solo or time.time() < self._riprova_scarico or self.scarichi.attivo():
            return
        p = self.preferenze()
        n = [] if p.get("spento") else [x for x in ("voce", "llama", "testo4b") if x == "voce" or not p.get("testi_spenti")]
        # un altro modello scelto a mano va bene lo stesso
        n = [x for x in n if not pezzi.pronto(x) and not (x == "testo4b" and self.testi.scelto())]
        if not n:
            self._da_solo = False
            return ripartenza.scaricato()
        self._riprova_scarico = time.time() + 1800
        self.scarichi.chiedi(n)

    def _basta_da_solo(self):
        self._da_solo = False
        ripartenza.scaricato()

    def fai_spazio(self):
        """Arriva un video mentre il Mac si addestra: l'addestramento si ferma (salva i punti di ripresa) e riparte dopo."""
        m = self.m
        with m.blocco:
            f = m.figlio
            if f and f.poll() is None and (self.atti.video_vivo() or any(j["stato"] == "attesa" and j["tipo"] != "revisione" for j in self.aperti())):
                if m.interrotto is None:
                    m.interrotto = "Prima faccio un video per l'iPhone, poi riprendo l'addestramento da solo."
                    log("addestramento sospeso: c'e' un lavoro per l'iPhone")
                f.terminate()

    def esegui(self, q):
        if q["id"] == "atti":
            try:
                return self.atti.esegui()
            finally:
                self.ultimo = time.time()
        if q["id"] == "testi":
            self.corrente = {"titolo": "Misuro i modelli per i testi", "fase": "misura"}
            try:
                # se arriva un lavoro dall'iPhone la prova si interrompe e si rifa' dopo
                self.testi.misura(lambda: self.chiusura or self.fermo or self.atti.da_fare() or any(x["stato"] == "attesa" for x in self.aperti()))
            except Exception as e:  # noqa: BLE001
                self._testi_no = time.time() + (60 if self.aperti() or self.atti.da_fare() else 86400)
                log(f"misura dei testi rimandata: {e}")
            finally:
                self.corrente = None
            return
        try:
            if q["id"] is None:
                return self.misura()
            j = self.lavori.get(q["id"])
            if not j or j["stato"] != "attesa":
                return
            j.pop("_sospeso", None)
            self.segna(j, stato="corso", iniziato=time.time(), tentativi=j.get("tentativi", 0) + 1)
            log(f"{j['tipo']} per l'iPhone: {j['titolo']}")
            {"video": self.fai_video, "testo": self.fai_testo, "revisione": self.fai_revisione}[j["tipo"]](j)
            self.segna(j, stato="pronto", fase="consegna", progresso=1.0, dettaglio="finito: lo mando all'iPhone", mancano_s=None, secondi=round(time.time() - j["iniziato"], 1))
        except Annullato:
            if q["id"] is None:
                return                                        # era la misura: si rifa' alla prossima accensione
            if self._in_sospeso(j):
                return
            self.chiudi_lavoro(j, "annullato", "lo fa l'iPhone")
        except Exception as e:  # noqa: BLE001 - un lavoro storto non ferma la coda: lo fa l'iPhone
            if q["id"] is None:
                log(f"misura non riuscita: {e}")
                return scrivi_json(MISURA, {"v": 1, "quando": time.time(), "errore": str(e)[:300], "volte": ((leggi_json(MISURA, {}) or {}).get("volte") or 0) + 1})
            if self._in_sospeso(j):
                return
            log(f"lavoro non riuscito, lo fa l'iPhone: {e}")
            self.segna(j, fase="errore")
            self.chiudi_lavoro(j, "errore", str(e)[:300] or type(e).__name__)
        finally:
            self.ultimo = time.time()

    def _in_sospeso(self, j):
        """Fermato perche' il programma si chiude, o perche' l'app e' chiusa: resta in fila, si riprende dopo e non conta come tentativo."""
        sospeso = j.pop("_sospeso", False)
        if j.get("_annulla") or not (sospeso or self.chiusura):
            return False
        self.segna(j, stato="attesa", fase="in_coda", tentativi=max(0, j.get("tentativi", 1) - 1))
        return True

    def fai_testo(self, j):
        d = LAVORI / j["id"]
        t = leggi_json(d / "lavoro.json")["testo"]
        self.segna(j, fase="copione", dettaglio="carico il modello per i testi")
        ultimo = [0.0]

        def parole(n):
            if time.time() - ultimo[0] > 1:
                ultimo[0] = time.time()
                j.update(progresso=round(min(0.95, n / 500), 3), dettaglio="scrivo")
        t0 = time.time()
        try:
            risposta, modello = self.testi.chiedi(t, parole, lambda: self._basta(j))
        except NonDisponibile as e:
            if self._basta(j):
                raise Annullato() from e
            raise
        if not risposta.strip():
            raise RuntimeError("il modello non ha risposto")
        self._metti_finale(d, {"v": P.VERSIONE, "id": j["id"], "tipo": "testo", "file": [], "testo": {"risposta": risposta, "modello": modello, "secondi": round(time.time() - t0, 1)}})

    def fai_revisione(self, j):
        """La seconda AI: rilegge la scheda e segnala solo i problemi grossi. Se arriva da disegnare, o passa il tempo dato dall'app, lascia stare."""
        d = LAVORI / j["id"]
        r = leggi_json(d / "lavoro.json")["revisione"]
        fine, t0 = j["arrivato"] + r["secondi"], time.time()
        self.segna(j, fase="rilettura", dettaglio="rileggo la scheda")
        basta = lambda: self._basta(j) or time.time() > fine or self.atti.da_fare() or bool(self.aperti("video"))  # noqa: E731
        try:
            risposta, modello = self.testi.chiedi(revisore.domanda(r), annulla=basta)
        except NonDisponibile as e:
            if self._basta(j):
                raise Annullato() from e
            raise RuntimeError("ci metto troppo" if time.time() > fine else self.disegna_ora() or str(e)) from e
        problemi = revisore.problemi(risposta, r)
        self._metti_finale(d, {"v": P.VERSIONE, "id": j["id"], "tipo": "revisione", "file": [], "revisione": {"problemi": problemi, "modello": modello, "secondi": round(time.time() - t0, 1)}})

    @staticmethod
    def _metti_finale(d, esito):
        fine = d / ".finale"
        fine.mkdir(exist_ok=True)
        scrivi_json(fine / "esito.json", esito)
        shutil.rmtree(d / "finale", ignore_errors=True)
        os.replace(fine, d / "finale")

    def fai_video(self, j):
        ok, perche = self.video_pronto()
        if not ok:
            raise RuntimeError(perche)
        self.testi.ferma()                      # la memoria serve ai disegni
        import psutil
        if psutil.virtual_memory().available / 1e9 < RAM_VIDEO:
            raise RuntimeError("memoria del Mac piena: chiudi qualche app")
        d = LAVORI / j["id"]
        lav = leggi_json(d / "lavoro.json")
        scena = SCENE / lav["video"]["scena"]
        if not scena.is_dir():
            raise RuntimeError("manca la scena 3D dell'app")
        if not (d / "scena").exists():
            shutil.rmtree(d / ".scena", ignore_errors=True)
            shutil.copytree(scena, d / ".scena")
            os.replace(d / ".scena", d / "scena")          # intera o niente: una copia a meta' sembrerebbe buona
        scrivi_json(d / "strada.json", (leggi_json(MISURA, {}) or {}).get("strada"))
        self._processo([sys.executable, "-u", str(LAVORATORE), "--lavoro", str(d)], j)
        e = leggi_json(d / "finale" / "esito.json")
        if not e:
            raise RuntimeError("il video è finito senza risultato")
        mis, dur = leggi_json(MISURA, {}) or {}, sum(e["video"]["durate"])
        if j["tentativi"] == 1 and dur > 10:     # d'ora in poi si decide sui tempi veri
            veri = (mis.get("veri") or [])[-4:] + [round(e["video"]["secondi_lavoro"] / dur, 2)]
            scrivi_json(MISURA, dict(mis, veri=veri, reale=round(sum(veri) / len(veri), 2)))
        for f in ("voci", "pezzi", "scena"):
            shutil.rmtree(d / f, ignore_errors=True)
        (d / "audio.f32").unlink(missing_ok=True)

    def misura(self):
        log("misuro la velocita' di questo Mac")
        self.testi.ferma()
        self.corrente = {"titolo": "Misuro la velocità di questo Mac", "fase": "misura", "progresso": 0.0}
        try:
            self._processo([sys.executable, "-u", str(LAVORATORE), "--misura", str(self.scena()), str(MISURA)], self.corrente)
        finally:
            self.corrente = None
        if not leggi_json(MISURA):
            raise RuntimeError("misura non scritta")

    corrente = None

    def _processo(self, cmd, j):
        """Lancia fai_video.py nel suo gruppo di processi (Chrome compreso) e ne segue l'avanzamento."""
        with self.blocco:
            if self._basta(j):
                raise Annullato()
            self.figlio = p = figli.avvia(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace", bufsize=1, cwd=str(HERE),
                                          env=dict(os.environ, CANALIAI_PYTHON_OK="1"))
        ultime = []
        with open(DAL_VIVO, "w", encoding="utf-8") as reg:
            for riga in p.stdout:
                riga = riga.rstrip("\n")
                if riga.startswith("@{"):
                    try:
                        x = json.loads(riga[1:])
                        if "finito" in x:                  # un atto e' pronto: il cavo lo manda subito
                            x = {"atto": None, "progresso": 0.0}
                        if "atto" in x:
                            x.setdefault("manca", None)
                        j.update({k: v for k, v in x.items() if k in ("fase", "progresso", "mancano_s", "dettaglio", "atto", "manca")})
                    except ValueError:
                        pass
                    continue
                reg.write(riga + "\n")
                reg.flush()
                ultime = (ultime + [riga])[-20:]
        codice = p.wait()
        with self.blocco:
            self.figlio = None
        figli.ferma(p, 0)                        # nessun Chrome lasciato indietro
        if self._basta(j):
            raise Annullato()
        for r in ultime:
            log("   " + r)
        if codice:
            raise RuntimeError(next((r for r in reversed(ultime) if r.strip()), "si è chiuso senza dire perché")[:300])

    def annulla(self, j):
        with self.blocco:
            j["_annulla"] = True
            if j["stato"] == "corso":
                if j["tipo"] == "video":
                    self._ferma_figlio()
                return
        self.chiudi_lavoro(j, "annullato", "lo fa l'iPhone")

    def chiudi_lavoro(self, j, stato, dettaglio):
        """Lavoro finito per sempre: resta la riga nella coda, i file pesanti se ne vanno (tranne gli ultimi video)."""
        self.segna(j, stato=stato, dettaglio=dettaglio, finito=time.time())
        d = LAVORI / j["id"]
        if stato != "consegnato":
            for x in d.iterdir() if d.is_dir() else []:
                if x.name not in ("locale.json", "anteprima.jpg"):
                    shutil.rmtree(x, ignore_errors=True) if x.is_dir() else x.unlink(missing_ok=True)
        with self.blocco:
            chiusi = sorted((x for x in self.lavori.values() if x["stato"] not in APERTI), key=lambda x: -x.get("finito", 0))
            for x in [x for x in chiusi if x["stato"] == "consegnato" and x["tipo"] == "video"][TIENI_VIDEO:]:
                shutil.rmtree(LAVORI / x["id"] / "finale", ignore_errors=True)
            for tipo, n in (("video", 30), ("testo", 40), ("revisione", 10)):
                for x in [x for x in chiusi if x["tipo"] == tipo][n:]:
                    shutil.rmtree(LAVORI / x["id"], ignore_errors=True)
                    self.lavori.pop(x["id"], None)

    def spegni(self):
        """Si chiede a tutti di fermarsi, senza aspettare: a contare i secondi ci pensa figli.chiudi(). I lavori aperti riprendono alla prossima accensione."""
        self.chiusura = True
        self.scarichi.chiudi()
        for p in (self.figlio, self.testi.p):
            if p:
                figli.segnale(p.pid)

    # ------------------------------------------------------------ cavo (ciclo asincrono del motore)

    async def dialogo(self, t):
        """Gira insieme a Motore.sessione finche' il telefono e' attaccato. Un errore su un lavoro non ferma gli altri."""
        import asyncio
        from pymobiledevice3.exceptions import AfcException
        c, visto, presenza, ultimo, scene = Cavo(t), {}, None, 0.0, None
        await c.cartella("")
        while not self.chiusura:
            if self.fermo:                             # app chiusa: niente da leggere e nessuno a cui scrivere
                presenza = None
                await asyncio.sleep(1)
                continue
            ora = time.time()
            nuova = await asyncio.to_thread(self.presenza)
            if ora - ultimo > (4 if self.aperti() else 9) or nuova != presenza:
                await c.scrivi("mac.json", nuova)
                presenza, ultimo = nuova, ora
            nomi = await c.elenco("")
            if "scena" in nomi and (s := await c.elenco("scena")) != scene:
                try:
                    scene = s if await self._scene(c, s) else None
                except OSError as e:                   # disco del Mac pieno: il telefono fa da solo, il resto va avanti
                    log(f"scena 3D dell'app non copiata: {e}")
                    self._scena_no.update({n: time.time() + 60 for n in s})
            for i in sorted(n for n in nomi if P.ID.match(n)):
                try:
                    await self._lavoro(c, i, visto.setdefault(i, {}))
                except (P.NonValido, AfcException, FileNotFoundError) as e:
                    if visto[i].get("errore") != str(e):
                        visto[i]["errore"] = str(e)
                        log(f"lavoro dell'iPhone saltato: {e}")
            for j in self.aperti():
                if j["id"] not in nomi and not j.get("_annulla"):      # l'app l'ha tolto: ci ha gia' pensato lei
                    self.annulla(j)
            try:
                await self.atti.cavo(c)
            except (P.NonValido, OSError) as e:      # una cartella tolta dall'app mentre la leggevo (AfcException e' un OSError), disco del Mac pieno
                log(f"atti: riprovo ({e})")
            self.fai_spazio()
            if not CAVO.exists() and not self.aperti() and nuova["video"]["pronto"] and time.time() > self._cavo_no:
                try:
                    await c.misura()
                except AfcException as e:              # iPhone quasi pieno: la misura si salta, il collegamento resta
                    self._cavo_no = time.time() + 600
                    log(f"velocita' del cavo non misurata, riprovo tra 10 minuti (l'iPhone potrebbe essere pieno): {e}")
            await asyncio.sleep(1)

    async def _scene(self, c, nomi):
        """Copia la scena dell'app e ne controlla l'impronta: si usa solo se e' proprio quella dichiarata. False = da riprovare."""
        bene = True
        for n in nomi:
            if not P.IMPRONTA.match(n) or (SCENE / n).is_dir() or time.time() < self._scena_no.get(n, 0):
                continue
            dati = [await c.leggi(f"scena/{n}/{f}", m) for f, m in P.SCENA.items()]
            if None in dati or hashlib.sha256(b"".join(dati)).hexdigest() != n:
                log("scena 3D dell'app non leggibile: riprovo tra un minuto")
                self._scena_no[n], bene = time.time() + 60, False
                continue
            tmp = SCENE / f".{n}"
            shutil.rmtree(tmp, ignore_errors=True)
            tmp.mkdir()
            for f, x in zip(P.SCENA, dati):
                (tmp / f).write_bytes(x)
            os.replace(tmp, SCENE / n)
            log("scena 3D dell'app ricevuta")
            for v in sorted((x for x in SCENE.iterdir() if x.name != n), key=lambda x: -x.stat().st_mtime)[2:]:
                shutil.rmtree(v, ignore_errors=True)
            self.m.sveglia.set()
        return bene

    async def _lavoro(self, c, i, visto):
        import asyncio
        j, dentro = self.lavori.get(i), await c.elenco(i)
        if "ritirato.json" in dentro:
            if j and j["stato"] in APERTI and not j.get("_annulla"):
                log(f"l'iPhone fa da solo: {j['titolo']}")
                self.annulla(j)
            return
        if "consegna" in dentro:                       # gia' consegnato: manca solo che l'app lo importi
            if j and j["stato"] == "pronto":
                self.chiudi_lavoro(j, "consegnato", "")
            return
        if "lavoro.json" not in dentro:                # avanzi: l'app l'ha tolto mentre copiavo
            if j and j["stato"] in APERTI and not j.get("_annulla"):
                self.annulla(j)
            return
        if not j:
            corpo = await c.leggi(f"{i}/lavoro.json", P.MASSIMO)
            if corpo is None:
                return
            try:
                lav = P.valida(corpo, i)
            except P.NonValido as e:
                await c.scrivi(f"{i}/stato.json", {"v": P.VERSIONE, "id": i, "fase": "errore", "dettaglio": str(e)})
                raise
            await c.scrivi(f"{i}/presa.json", {"v": P.VERSIONE, "id": i, "mac": self.mac})
            if "ritirato.json" in await c.elenco(i):   # l'app ha cambiato idea proprio adesso
                return
            j = await asyncio.to_thread(self._accetta, lav)
        elif j["stato"] == "consegnato":               # la consegna e' sparita prima che l'app la leggesse: si rimanda, non si rifa'
            if (LAVORI / i / "finale" / "esito.json").exists():
                self.segna(j, stato="pronto")
            else:
                self.segna(j, stato="errore", fase="errore", dettaglio="il risultato non c'è più")
        elif j["stato"] == "annullato":
            self.segna(j, fase="errore")
        s = {"v": P.VERSIONE, "id": i, "fase": j.get("fase") or "in_coda", "progresso": j.get("progresso"), "mancano_s": j.get("mancano_s"), "dettaglio": j.get("dettaglio")}
        if j["stato"] == "attesa" and j["tipo"] == "video":                # in fila: quanto manca alla fine di questo, a passi di 30 s
            fine = next((x for k, x in self.fila() if k is j), None)
            s.update(fase="in_coda", progresso=None, mancano_s=max(30, round(fine / 30) * 30) if fine else None)
        s = {k: x for k, x in s.items() if x is not None}
        if s != visto.get("stato") or time.time() - visto.get("quando", 0) > 10:
            await c.scrivi(f"{i}/stato.json", s)
            visto.update(stato=s, quando=time.time())
        a = LAVORI / i / "anteprima.jpg"
        if a.exists() and a.stat().st_mtime != visto.get("foto"):
            visto["foto"] = a.stat().st_mtime
            await c.scrivi(f"{i}/anteprima.jpg", a.read_bytes())
        if j["stato"] == "pronto" and time.time() >= visto.get("riprova", 0):
            from telefono import Pieno
            try:
                if await c.consegna(LAVORI / i / "finale", i):
                    self.chiudi_lavoro(j, "consegnato", "")
                    log(f"consegnato all'iPhone: {j['titolo']}")
            except Pieno as e:
                visto["riprova"] = time.time() + 60
                self.segna(j, dettaglio=str(e))

    def _accetta(self, lav):
        d = LAVORI / lav["id"]
        d.mkdir(parents=True, exist_ok=True)
        scrivi_json(d / "lavoro.json", lav)
        v = lav.get("video")
        j = {"id": lav["id"], "tipo": lav["tipo"], "stato": "attesa", "arrivato": time.time(), "fase": "in_coda", "titolo": v["titolo"] if v else "Rileggo una scheda" if "revisione" in lav else "Testo per un video", "progetto": v["progetto"] if v else None,
             "creato": lav["creato"], "durata": round(sum(max(v["audio"]["minimo"], b["parole"] / b["ritmo"] * 60 + v["audio"]["attacco"]) for b in v["audio"]["battute"]), 1) if v else None}
        with self.blocco:
            for x in self.aperti("video") if v else []:            # stesso video chiesto di nuovo: vale l'ultima richiesta
                if x["progetto"] == j["progetto"] and x["progetto"]:
                    self.annulla(x)
            self.lavori[lav["id"]] = j
        self.segna(j)
        self.m.sveglia.set()
        return j

    # ------------------------------------------------------------ finestra

    def per_finestra(self):
        ok, perche = self.video_pronto()
        t_ok, t_perche = self.testi.stato()
        mis = leggi_json(MISURA, {}) or {}
        with self.blocco:
            # prima quelli da fare, nell'ordine in cui li faccio; poi i finiti, dal piu' recente
            fila, posto = self.fila(), {"corso": 0, "attesa": 1, "pronto": 2}
            fine, turno = {j["id"]: s for j, s in fila}, {j["id"]: n for n, (j, _) in enumerate(fila)}
            tutti = sorted((j for j in self.lavori.values() if j["tipo"] == "video" or j["stato"] in APERTI),
                           key=lambda j: (posto.get(j["stato"], 3), turno.get(j["id"], 0), -(j.get("finito") or 0)))[:max(12, len(fila) + 6)]
            righe = [{k: j.get(k) for k in ("id", "tipo", "titolo", "stato", "fase", "progresso", "mancano_s", "dettaglio", "secondi", "arrivato")} | {
                "scritta": FASI[j["stato"]], "fine_s": fine.get(j["id"]), "turno": turno.get(j["id"]), "foto": (LAVORI / j["id"] / "anteprima.jpg").exists(), "guarda": (LAVORI / j["id"] / "finale" / "video.mp4").exists()} for j in tutti]
        mostra = ["voce", "llama", "testo4b", "testo9b"] + ([] if browser.trova() and not (pezzi.dove("chrome")).exists() else ["chrome"])
        return {"fermo": FRASI.get(self.fermo), "insieme": self.atti.per_finestra(), "atti": dict(zip(("pronto", "motivo"), self.disegno_pronto())), "video": {"pronto": ok, "motivo": perche}, "testo": {"pronto": t_ok, "motivo": t_perche, "modello": self.testi.scelto(), "misure": self.testi.misure()},
                "misura": {k: mis.get(k) for k in ("grafica", "software", "ms_fotogramma", "secondi_per_secondo", "reale", "errore", "quando")} | {"strada": (mis.get("strada") or {}).get("nome")} if mis else None,
                "lavoro": self.corrente and {k: v for k, v in self.corrente.items() if not k.startswith("_")}, "coda": righe, "fine_s": fila[-1][1] if fila else None, "da_fare": len(fila), "da_mandare": sum(1 for j in tutti if j["stato"] == "pronto"), "collegato": bool(self.m.telefono.get("collegato")), "preferenze": self.preferenze(), "scarica": self.scarichi.attivo(),
                "pezzi": [{"nome": n, "titolo": pezzi.CATALOGO[n]["titolo"], "mb": int(sum(f["byte"] for f in pezzi.CATALOGO[n]["file"]) / 1e6) or None, "pronto": pezzi.pronto(n), **self.scarichi.stato.get(n, {})} for n in mostra]}

    def azione(self, nome, o):
        if nome == "studio_prepara":
            n = ["voce", "llama", "testo4b"] + ([] if browser.trova() else ["chrome"])
            self.scarichi.chiedi(n)
            return True, "Scarico quello che manca: lascia aperta questa finestra. Se la chiudi mi fermo, e riaprendo continuo da dove ero."
        if nome == "studio_scarica" and o.get("nome") in pezzi.CATALOGO:
            self.scarichi.chiedi([o["nome"]])
            return True, "Scarico."
        if nome == "studio_ferma_scarico":
            self._basta_da_solo()
            self.scarichi.ferma()
            return True, "Fermato: quello che ho già scaricato resta."
        if nome == "studio_togli" and o.get("nome") in ("testo4b", "testo9b", "voce"):
            if self.aperti():
                return False, "Sto lavorando per l'iPhone: riprova quando ha finito."
            self._basta_da_solo()
            self.testi.ferma()
            shutil.rmtree(pezzi.dove(o["nome"]), ignore_errors=True)
            return True, "Tolto: si può riscaricare quando vuoi."
        if nome == "studio_modello" and o.get("nome") in MODELLI:
            if not pezzi.pronto(o["nome"]):
                return False, "Prima scaricalo."
            threading.Thread(target=self.testi.scegli, args=(o["nome"],), daemon=True).start()
            return True, f"Da adesso i testi li scrive {MODELLI[o['nome']]['nome']}."
        if nome == "studio_misura":
            scrivi_json(MISURA, dict(leggi_json(MISURA, {}) or {}, rifai=True, veri=[], reale=None, errore=None, volte=0))
            self.m.sveglia.set()
            return True, "Misuro di nuovo appena il Mac è libero."
        if nome == "studio_preferenza" and o.get("nome") in ("spento", "testi_spenti"):
            scrivi_json(PREFERENZE, dict(self.preferenze(), **{o["nome"]: o.get("valore") is True}))
            return True, "Fatto."
        j = self.lavori.get(str(o.get("id")))
        if nome == "studio_annulla" and j and j["stato"] in APERTI:
            self.segna(j, fase="errore", dettaglio="fermato dal Mac")
            with self.blocco:
                j["_annulla"] = True
                if j["stato"] == "corso" and self.figlio and j["tipo"] == "video":
                    self._ferma_figlio()
                elif j["stato"] != "corso":
                    self.chiudi_lavoro(j, "annullato", "fermato da questo Mac: lo fa l'iPhone")
            return True, "Fermato: lo fa l'iPhone."
        if nome == "studio_guarda" and j and (LAVORI / j["id"] / "finale" / "video.mp4").exists():
            if sys.platform == "darwin":
                subprocess.Popen(["/usr/bin/open", str(LAVORI / j["id"] / "finale" / "video.mp4")])
            return True, "Aperto."
        return False, "Comando sconosciuto."

    def foto(self, i):
        p = LAVORI / i / "anteprima.jpg"
        return p.read_bytes() if P.ID.match(i) and p.is_file() else None


class Cavo:
    """La cartella lavori-mac dell'app attraverso AFC. I nomi arrivano sempre da ID, IMPRONTA o costanti: mai testo del telefono."""

    def __init__(self, t):
        self.t = t

    def _p(self, rel):
        return self.t._p(f"{P.RADICE}/{rel}" if rel else P.RADICE)

    async def cartella(self, rel):
        await self.t._fai(self.t.afc.makedirs(self._p(rel)))

    async def elenco(self, rel):
        from pymobiledevice3.exceptions import AfcException
        try:
            return sorted(n for n in await self.t._fai(self.t.afc.listdir(self._p(rel))) if n not in (".", ".."))
        except (AfcException, FileNotFoundError):
            return []

    async def leggi(self, rel, massimo):
        try:
            if (await self.t._fai(self.t.afc.stat(self._p(rel))))["st_size"] > massimo:
                raise P.NonValido(f"{rel.split('/')[-1]} troppo grande")
            return await self.t._fai(self.t.afc.get_file_contents(self._p(rel)))
        except FileNotFoundError:
            return None

    async def scrivi(self, rel, obj):
        """Atomico: prima un nome provvisorio accanto, poi si rinomina. Su iOS rename sostituisce il file; se no, si toglie prima."""
        from pymobiledevice3.exceptions import AfcException
        dati = obj if isinstance(obj, bytes) else json.dumps(obj, ensure_ascii=False).encode()
        dir_, _, nome = rel.rpartition("/")
        tmp, dest = self._p(f"{dir_}/.{nome}.mac" if dir_ else f".{nome}.mac"), self._p(rel)
        await self.t._fai(self.t.afc.set_file_contents(tmp, dati))
        try:
            await self.t._fai(self.t.afc.rename(tmp, dest))
        except AfcException:
            await self.t._fai(self.t.afc.rm(dest, force=True))
            await self.t._fai(self.t.afc.rename(tmp, dest))

    async def misura(self):
        """Quanto e' veloce la copia su questo cavo: scrive un file di prova e lo toglie. Poi si corregge con le consegne vere."""
        t0, h = time.time(), await self.t._fai(self.t.afc.fopen(self._p(".prova-cavo"), "w"))
        from pymobiledevice3.exceptions import AfcException
        try:
            for _ in range(PROVA_CAVO):
                await self.t._fai(self.t.afc.fwrite(h, bytes(BLOCCO)))
            await self.t._fai(self.t.afc.fclose(h))
        except AfcException:                           # pieno a meta': il pezzo scritto si toglie, se no lo spazio resta occupato
            for togli in (lambda: self.t.afc.fclose(h), lambda: self.t.afc.rm(self._p(".prova-cavo"), force=True)):
                try:
                    await self.t._fai(togli())
                except AfcException:
                    pass
            raise
        self.annota(PROVA_CAVO * BLOCCO, time.time() - t0)
        await self.t._fai(self.t.afc.rm(self._p(".prova-cavo"), force=True))

    @staticmethod
    def annota(byte, secondi):
        scrivi_json(CAVO, {"mb_s": round(byte / 1e6 / max(secondi, 1e-3), 1), "quando": time.time()})

    async def consegna(self, cartella, i):
        """Copia i file in .consegna-mac e la rinomina in `consegna`: l'app vede tutto o niente. False = l'app ha gia' fatto da sola."""
        if "lavoro.json" not in await self.elenco(i):
            return False
        await self._copia(cartella, f"{i}/.consegna-mac")
        dentro = await self.elenco(i)
        if "ritirato.json" in dentro or "lavoro.json" not in dentro:       # l'app ha fatto da sola proprio durante la copia
            await self.t._fai(self.t.afc.rm(self._p(i), force=True))
            return False
        await self.t._fai(self.t.afc.rename(self._p(f"{i}/.consegna-mac"), self._p(f"{i}/consegna")))
        return True

    async def _copia(self, cartella, tmp, battito=None):
        """Tutti i file di `cartella` in `tmp`, l'esito per ultimo, controllando spazio e misure."""
        from telefono import Pieno, Staccato
        file = sorted(cartella.iterdir(), key=lambda f: f.name == "esito.json")
        libero = str((await self.t._fai(self.t.afc.get_device_info())).get("FSFreeBytes", ""))
        if libero.isdigit() and int(libero) < sum(f.stat().st_size for f in file) + 200 * 2**20:
            raise Pieno("L'iPhone è pieno: libera un po' di spazio, poi ti mando il video.")
        if tmp.rpartition("/")[2] in await self.elenco(tmp.rpartition("/")[0]):
            await self.t._fai(self.t.afc.rm(self._p(tmp), force=True))
        await self.cartella(tmp)
        t0, segno = time.time(), time.time()
        for f in file:
            h = await self.t._fai(self.t.afc.fopen(self._p(f"{tmp}/{f.name}"), "w"))
            with open(f, "rb") as x:
                while b := x.read(BLOCCO):
                    await self.t._fai(self.t.afc.fwrite(h, b))
                    if battito and time.time() - segno > 5:              # una copia lunga non deve sembrare un Mac muto
                        await battito()
                        segno = time.time()
            await self.t._fai(self.t.afc.fclose(h))
            if (await self.t._fai(self.t.afc.stat(self._p(f"{tmp}/{f.name}"))))["st_size"] != f.stat().st_size:
                raise Staccato(f"copia incompleta di {f.name}")
        if (byte := sum(f.stat().st_size for f in file)) > 4e6:
            self.annota(byte, time.time() - t0)

    async def metti_cartella(self, cartella, tmp, dest, base, battito):
        """Un atto finito: False se l'app intanto ha tolto il video, o se l'atto c'e' gia'."""
        if "lavoro.json" not in await self.elenco(base) or dest.rpartition("/")[2] in await self.elenco(dest.rpartition("/")[0]):
            return False
        await self._copia(cartella, tmp, battito)
        if "lavoro.json" not in await self.elenco(base):          # tolto proprio durante la copia: niente cartelle orfane
            await self.t._fai(self.t.afc.rm(self._p(base), force=True))
            return False
        await self.t._fai(self.t.afc.rename(self._p(tmp), self._p(dest)))
        return True
