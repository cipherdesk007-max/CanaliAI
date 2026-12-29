"""Telefono e Mac insieme, dalla parte del Mac: disegna gli atti che gli assegna l'app e li rimanda appena sono pronti.

Decide sempre l'app (CanaliAI/Store/Direttore.swift). Regole del Mac:
  - lavora solo agli atti dell'ultimo elenco letto (atti/compiti.json), nell'ordine in cui sono scritti;
  - quando legge un elenco nuovo lo dice (`letta` in atti/stato.json) solo dopo aver fermato quello che non gli tocca piu':
    l'app aspetta quel numero prima di dare l'atto al telefono, cosi' nessuno lo fa due volte;
  - se il cavo si stacca finisce quello che ha in mano, lo tiene, e lo consegna al ritorno se l'app lo vuole ancora;
  - un atto compare sul telefono tutto insieme, con byte e sha256.
I file sono descritti in PROTOCOLLO.md; il disegno sta in fai_atti.py.
"""
import hashlib, json, os, re, shutil, sys, threading, time

from comune import HERE, HOME, leggi_json, log, scrivi_json
from . import protocollo as P
from .fai_atti import nome, quadri

CASA = HOME / "studio" / "atti"
LAVORATORE = HERE / "studio" / "fai_atti.py"
MASSIMO, SCENA_TOTALE, SCENA_FILE = 40_000_000, 600_000_000, 3000      # byte di lavoro.json, byte e numero dei file della pagina
NOME_FILE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_ .@+-]*(/[A-Za-z0-9_][A-Za-z0-9_ .@+-]*)*\Z")
ATTO = re.compile(r"^A[0-9]{1,3}\Z")
CREATO, BASE64 = 3_200_000, re.compile(r"^(data:image/(jpeg|png);base64,)?[A-Za-z0-9+/]+={0,2}\Z")      # come TETTI.foto di cs-creato.js; un oggetto 3D arriva a 2.796.204
POSTO = 400_000      # come Posto.pesoMassimo nell'app
FOTO = 6_700_000          # una foto vera nelle scene (`reale`): fino a 5 MB prima del base64, come ImmaginiVere.riempi dell'app
SPAZIO = 500_000_000      # byte che restano liberi sul Mac dopo aver copiato la pagina
TENTATIVI = 3             # un atto che fa cadere il programma non si riprova all'infinito
PIENI = 3                 # volte che si prova a consegnare un atto a un iPhone pieno, una al minuto; poi l'atto torna al telefono
AVVISO = 10 * 60          # secondi in cui la finestra ricorda perche' il Mac non fa niente: quanto lo lascia riposare il Direttore
BATTITO = 4               # secondi tra due segni di vita
VIDEO_VIVO = 15 * 60      # l'elenco fermo da tanto: l'app e' chiusa, l'addestramento puo' ripartire


def _json(x, fondo=0, lungo=0):
    """Solo dati, non troppo annidati ne' con testi enormi: finiscono nella pagina come JSON, mai come codice.
    Gli oggetti fatti apposta per il video (`creati`), i posti disegnati (`posti`) e le foto vere delle scene (spec.shots[].reale) portano con se' immagini e oggetti 3D:
    li' e solo li' un testo puo' essere lungo (`lungo` caratteri), se e' tutto base64."""
    P.serve(fondo < 24, "scena troppo annidata")
    if isinstance(x, dict):
        for k, v in x.items():
            P.serve(len(k) <= 200, "nome troppo lungo")
            _json(v, fondo + 1, lungo or {(0, "creati"): CREATO, (0, "posti"): POSTO, (3, "reale"): FOTO}.get((fondo, k), 0))
    elif isinstance(x, list):
        for v in x:
            _json(v, fondo + 1, lungo)
    elif isinstance(x, str):
        P.serve(len(x) <= 20_000 or len(x) <= lungo and BASE64.match(x), "testo troppo lungo")
    elif isinstance(x, float):
        P.numero(x, -1e18, 1e18, "numero")


def valida(corpo, atteso):
    """lavoro.json -> lavoro. Lo spec passa intero: togliere un campo che non conosco darebbe un'immagine diversa da quella del telefono."""
    try:
        o = json.loads(corpo)
        P.serve(isinstance(o, dict) and o.get("v") == P.VERSIONE, "app e programma del Mac hanno versioni diverse: aggiornali tutti e due")
        P.serve(P.ID.match(str(atteso)) and o.get("id") == atteso, "identificativo sbagliato")
        P.serve(o.get("formato") in ("vertical", "horizontal"), "formato sconosciuto")
        P.serve(isinstance(o.get("scena"), str) and P.IMPRONTA.match(o["scena"]), "scena non indicata")
        giro = o.get("giro")
        if giro is not None:                              # Short del giro nuovo: scena.json e tempi.json stanno accanto, con la loro impronta
            P.serve(isinstance(giro, dict) and all(P.IMPRONTA.match(str(giro.get(k))) for k in ("scena", "tempi")), "scena e tempi senza impronta")
            P.serve(o["formato"] == "vertical" and all(ATTO.match(str(a.get("id"))) for a in o["atti"]), "atti della scena")
            dati = {"giro": {k: giro[k] for k in ("scena", "tempi")}}
        else:
            dati = {"spec": o.get("spec")}
        P.serve(giro is not None or isinstance(o.get("spec"), dict) and isinstance(o["spec"].get("shots"), list) and 1 <= len(o["spec"]["shots"]) <= 1000, "scene mancanti o troppe")
        _json(dati)
        tot = int(P.numero(o.get("quadri"), 1, 30 * 3600, "fotogrammi"))
        suono = {}
        for k in ("rms", "basso"):
            P.serve(isinstance(o.get(k), list) and len(o[k]) <= tot * 2 + 1000, "volumi")
            suono[k] = [P.numero(x, -10, 10, "volume") for x in o[k]]
        atti = [{k: int(P.numero(a.get(k), 0, tot, "atto")) for k in ("n", "da", "a", "passo")} | ({"id": a["id"]} if giro is not None else {}) for a in o["atti"]]
        P.serve(1 <= len(atti) <= 999 and len({a["n"] for a in atti}) == len(atti) and all(a["n"] <= 999 and a["da"] < a["a"] and a["passo"] >= 1 for a in atti), "atti")
        return {"v": P.VERSIONE, "id": atteso, "titolo": str(o.get("titolo") or "Video")[:200], "formato": o["formato"], "scena": o["scena"], "quadri": tot, **dati, **suono, "atti": atti}
    except (ValueError, TypeError, AttributeError, KeyError, RecursionError, OverflowError) as e:
        raise e if isinstance(e, P.NonValido) else P.NonValido("lavoro scritto male") from e


class Atti:
    def __init__(self, studio):
        self.s, self.blocco = studio, threading.RLock()
        self.letta, self.lista, self.guasti, self.assenti = 0, [], {}, set()
        self.compiti, self.cambiato, self.j, self.chiave = {}, 0.0, None, None
        self._stato, self._quando, self._no = None, 0.0, {}
        self.pieni, self.pieno, self.ultimo_no = {}, 0.0, (0.0, "")      # {atto: volte}, l'ultima volta che l'iPhone era pieno, (quando, perche' non ho disegnato)
        (CASA / "scena").mkdir(parents=True, exist_ok=True)
        for d in CASA.iterdir():
            if d.name.startswith("."):
                shutil.rmtree(d, ignore_errors=True)
        # consegnati e non ancora presi dall'app: {id/n: {"rev", "volte"}}
        self.consegnati = {tuple([k.split("/")[0], int(k.split("/")[1])]): v for k, v in (leggi_json(CASA / "consegnati.json", {}) or {}).items()}

    # ------------------------------------------------------------ cosa c'e' da fare

    def _finito(self, k):
        return (CASA / k[0] / "fatti" / nome(k[1]) / "esito.json").exists()

    def da_fare(self):
        """I prossimi atti, in ordine: quelli dell'elenco, non finiti e non andati male."""
        with self.blocco:
            return [k for k in self.lista if k not in self.guasti and k not in self.consegnati and not self._finito(k) and self._lavoro(k[0])]

    def _lavoro(self, i):
        x = leggi_json(CASA / i / "breve.json")
        return x if x and (CASA / "scena" / x["scena"]).is_dir() else None

    def video_vivo(self):
        """C'e' un video da finire e l'app ci sta lavorando: l'addestramento aspetta."""
        if self.da_fare():
            return True
        return bool(self.s.m.telefono.get("collegato")) and time.time() - self.cambiato < VIDEO_VIVO and any(r["attivo"] for r in self.compiti.get("coda", []))

    def presenza(self):
        """La parte `atti` di mac.json."""
        from .studio import MISURA
        mis = leggi_json(MISURA, {}) or {}
        ok, perche = self.s.disegno_pronto()
        v = hashlib.sha256(b"".join((HERE / "studio" / f).read_bytes() for f in ("pagina.js", "fai_atti.py", "browser.py"))).hexdigest()[:12]
        x = {"pronto": ok, "ms_fotogramma": mis.get("ms_fotogramma"), "versione": f"{v} {mis.get('chrome') or ''} {mis.get('grafica') or ''} {(mis.get('strada') or {}).get('nome') or ''}".strip(), "motivo": perche, "giro": True}      # sa disegnare anche scena.json
        return {k: y for k, y in x.items() if y is not None}

    # ------------------------------------------------------------ disegno (filo dei lavori del motore)

    def _fare(self, i):
        """L'elenco per il processo che disegna: solo gli atti di quel video. Aspetta altri atti solo se non c'e' altro da fare."""
        mie = self.da_fare()
        altro = any(k[0] != i for k in mie) or any(x["stato"] == "attesa" for x in self.s.aperti())
        scrivi_json(CASA / i / "fare.json", {"lista": [k[1] for k in mie if k[0] == i], "aspetta": not altro and not self.s.chiusura})

    def esegui(self):
        from .studio import DISCO_VIDEO, MISURA, RAM_VIDEO, Annullato
        with self.blocco:
            mie = self.da_fare()
            if not mie:
                return
            i = mie[0][0]
            d = CASA / i
            self._fare(i)
            lav = leggi_json(d / "breve.json")
            self.j = j = {"id": i, "titolo": lav["titolo"], "atto": None, "progresso": 0.0}
            self.chiave = None
        prove = leggi_json(d / "tentativi.json", {}) or {}
        primo = str(mie[0][1])
        try:
            if prove.get(primo, 0) >= TENTATIVI:
                raise RuntimeError(f"interrotto {TENTATIVI} volte a metà")
            scrivi_json(d / "tentativi.json", dict(prove, **{primo: prove.get(primo, 0) + 1}))
            self.s.testi.ferma()                      # la memoria serve ai disegni
            import psutil
            if psutil.virtual_memory().available / 1e9 < RAM_VIDEO:
                raise RuntimeError("memoria del Mac piena, chiudi qualche app")
            if shutil.disk_usage(HOME).free / 1e9 < DISCO_VIDEO:
                raise RuntimeError("spazio finito sul Mac")
            scrivi_json(d / "strada.json", (leggi_json(MISURA, {}) or {}).get("strada"))
            log(f"insieme al telefono: atto {mie[0][1] + 1} di {lav['atti']}, {lav['titolo']}")
            self.s._processo([sys.executable, "-u", str(LAVORATORE), "--lavoro", str(d)], j)
            (d / "tentativi.json").unlink(missing_ok=True)
            self.ultimo_no = (0.0, "")
        except Annullato:                             # ripreso dal telefono, o programma spento apposta: non conta come tentativo
            if d.is_dir():
                scrivi_json(d / "tentativi.json", prove)
        except Exception as e:  # noqa: BLE001 - un atto storto lo fa il telefono
            n = j.get("atto") if j.get("atto") is not None else mie[0][1]
            log(f"atto {n + 1} non riuscito, lo dico al telefono: {e}")
            with self.blocco:
                self.guasti[(i, n)] = (self.letta, str(e)[:200] or type(e).__name__)
                self.ultimo_no = (time.time(), self.guasti[(i, n)][1])
            (d / "tentativi.json").unlink(missing_ok=True) if d.is_dir() else None
        finally:
            with self.blocco:
                self.j = None

    def _in_corso(self):
        j = self.j
        return (j["id"], j["atto"]) if j and j.get("atto") is not None else None

    def _ferma(self):
        """L'atto che sto disegnando non serve piu'."""
        if self.j:
            with self.s.blocco:
                self.j["_annulla"] = True
                self.s._ferma_figlio()

    # ------------------------------------------------------------ cavo (ciclo asincrono del motore)

    async def cavo(self, c):
        """Un giro al secondo, dentro Studio.dialogo."""
        nomi = await c.elenco("atti")
        if not nomi:
            return                                    # app vecchia, o niente da dividere
        assenti = {k for k in self.consegnati if nome(k[1]) not in await c.elenco(f"atti/{k[0]}/fatti")}
        if "scena" in nomi:
            await self._scene(c)
        await self._elenco(c, nomi)
        for i in {k[0] for k in self.lista}:
            await self._correzioni(c, i)
        with self.blocco:
            # l'app non ha piu' il file ma l'atto e' ancora in un elenco piu' nuovo: era arrivato rovinato. Una volta si rimanda, poi si rifa'
            for k in assenti & self.assenti & set(self.lista):
                v = self.consegnati.get(k)
                if v and self.letta > v["rev"]:
                    if v["volte"] >= 2 or not self._integro(k):
                        del self.consegnati[k]
                        shutil.rmtree(CASA / k[0] / "fatti" / nome(k[1]), ignore_errors=True)
                    else:
                        v["da_mandare"] = True
            for k in [k for k in assenti if k not in self.lista]:                  # presi dall'app
                del self.consegnati[k]
                shutil.rmtree(CASA / k[0] / "fatti" / nome(k[1]), ignore_errors=True)
            self.assenti = assenti
            self._ricorda()
            if self.j and (CASA / self.j["id"]).is_dir():
                self._fare(self.j["id"])
        await self._battito(c)
        k = next((k for k in self.lista if self._finito(k) and (k not in self.consegnati or self.consegnati[k].get("da_mandare")) and time.time() >= self._no.get(k, 0)), None)
        if k:
            await self._consegna(c, k)
            await self._battito(c)

    def _ricorda(self):
        x = {f"{k[0]}/{k[1]}": v for k, v in self.consegnati.items()}
        if x != getattr(self, "_scritti", None):
            scrivi_json(CASA / "consegnati.json", x)
            self._scritti = x

    async def _elenco(self, c, nomi):
        corpo = await c.leggi("atti/compiti.json", 2_000_000)
        try:
            o = json.loads(corpo or b"null")
            if not isinstance(o, dict) or o.get("v") != P.VERSIONE:
                return
            rev = int(P.numero(o.get("rev"), 0, 1e12, "elenco"))
            lista = [(x["id"], int(P.numero(x["n"], 0, 999, "atto"))) for x in o["lista"] if P.ID.match(str(x["id"]))][:5000]
            coda = [{"titolo": str(r["titolo"])[:200], "frase": str(r["frase"])[:300], "fatti": int(r["fatti"]), "atti": int(r["atti"]), "attivo": r.get("attivo") is not False} for r in (o.get("coda") or [])[:50]]
        except (ValueError, TypeError, KeyError):
            return
        if o != getattr(self, "_letto", None):
            self._letto, self.cambiato = o, time.time()
            self.compiti = {"telefono": str(o.get("telefono") or "")[:300], "coda": coda}
        for i in {k[0] for k in lista}:
            if not (CASA / i / "breve.json").exists() and i in nomi and time.time() >= self._no.get(i, 0):
                try:
                    await self._prendi(c, i)
                except P.NonValido as e:
                    log(f"atti dell'iPhone saltati: {e}")
                    self._no[i] = time.time() + 60
                    with self.blocco:
                        self.guasti.update({k: (rev, str(e)) for k in lista if k[0] == i})
                except OSError as e:                  # disco pieno, o il cavo che balbetta: non e' colpa del lavoro, si riprova
                    log(f"non riesco a prendere gli atti dell'iPhone, riprovo: {e}")
                    self._no[i] = time.time() + 20
        with self.blocco:
            nuova = rev != self.letta or lista != self.lista
            self.lista = lista
            corso = self._in_corso()
            if corso and corso not in lista:
                self._ferma()
            for k in [k for k, (r, _) in self.guasti.items() if k not in lista or rev > r]:
                del self.guasti[k]
            self.letta = rev                          # solo adesso: quello che non mi tocca piu' e' fermo
            for d in CASA.iterdir():                  # video tolti dall'app
                if P.ID.match(d.name) and d.name not in nomi:
                    if self.j and self.j["id"] == d.name:
                        self._ferma()
                    shutil.rmtree(d, ignore_errors=True)
                    self.consegnati = {k: v for k, v in self.consegnati.items() if k[0] != d.name}
        if nuova:
            self.s.m.sveglia.set()

    async def _prendi(self, c, i):
        corpo = await c.leggi(f"atti/{i}/lavoro.json", MASSIMO)
        if corpo is None:
            return
        lav = valida(corpo, i)
        d = CASA / i
        d.mkdir(parents=True, exist_ok=True)
        for k, sha in (lav.get("giro") or {}).items():    # gli stessi byte che ha disegnato il telefono, o niente
            x = await c.leggi(f"atti/{i}/{k}.json", MASSIMO)
            P.serve(x is not None and hashlib.sha256(x).hexdigest() == sha, f"{k}.json rovinato o mancante")
            try:
                o = json.loads(x)
                _json(o)
            except (ValueError, RecursionError) as e:
                raise P.NonValido(f"{k}.json scritto male") from e
            P.serve(isinstance(o, dict), f"{k}.json")
            scrivi_json(d / f"{k}.json", o)
        scrivi_json(d / "lavoro.json", lav)
        scrivi_json(d / "breve.json", {"titolo": lav["titolo"], "scena": lav["scena"], "atti": len(lav["atti"]), "quadri": {str(a["n"]): len(quadri(a)) for a in lav["atti"]}})

    async def _correzioni(self, c, i):
        """Il controllo immagini lo fa una macchina sola. Se il telefono ne ha uno diverso dal mio vale il suo, e i miei atti non ancora consegnati si rifanno."""
        d = CASA / i
        if not (d / "breve.json").exists():
            return
        try:
            sue = json.loads(await c.leggi(f"atti/{i}/correzioni.json", 4_000_000) or b"null")
            _json(sue)
        except (ValueError, RecursionError):
            sue = None
        mie = leggi_json(d / "correzioni.json")
        if isinstance(sue, dict):
            if mie is None:
                scrivi_json(d / "correzioni.json", sue)
            elif mie != sue:
                with self.blocco:
                    if self.j and self.j["id"] == i:
                        self._ferma()
                    for k in [k for k in self._pronti() if k[0] == i]:
                        shutil.rmtree(d / "fatti" / nome(k[1]), ignore_errors=True)
                    shutil.rmtree(d / "pezzi", ignore_errors=True)
                    scrivi_json(d / "correzioni.json", sue)
        elif mie is not None and "lavoro.json" in await c.elenco(f"atti/{i}"):
            await c.scrivi(f"atti/{i}/correzioni.json", mie)

    async def _scene(self, c):
        """La pagina 3D dell'app, file per file: si usa solo se l'elenco e tutte le impronte tornano."""
        for n in await c.elenco("atti/scena"):
            if not P.IMPRONTA.match(n) or (CASA / "scena" / n).is_dir() or time.time() < self._no.get(n, 0):
                continue
            tmp = CASA / f".{n}"
            shutil.rmtree(tmp, ignore_errors=True)
            try:
                voci = json.loads(await c.leggi(f"atti/scena/{n}/elenco.json", 4_000_000) or b"null")
                P.serve(isinstance(voci, list) and 1 <= len(voci) <= SCENA_FILE and all(isinstance(v.get("nome"), str) and NOME_FILE.match(v["nome"]) and ".." not in v["nome"] and P.IMPRONTA.match(str(v.get("sha256"))) for v in voci), "elenco dei file")
                P.serve(hashlib.sha256("".join(f"{v['nome']}\n{int(v['byte'])}\n{v['sha256']}\n" for v in voci).encode()).hexdigest() == n, "impronta dell'elenco")
                peso = sum(int(v["byte"]) for v in voci)
                P.serve(peso <= SCENA_TOTALE, "scena troppo grande")
                P.serve(shutil.disk_usage(HOME).free > peso + SPAZIO, "spazio finito sul Mac")
                for v in voci:
                    x = await c.leggi(f"atti/scena/{n}/{v['nome']}", int(v["byte"]))
                    P.serve(x is not None and hashlib.sha256(x).hexdigest() == v["sha256"], f"file {v['nome']}")
                    (tmp / v["nome"]).parent.mkdir(parents=True, exist_ok=True)
                    (tmp / v["nome"]).write_bytes(x)
                    await self._battito(c)
            except (ValueError, TypeError, AttributeError, KeyError, OSError) as e:      # OSError: disco pieno, o un nome che qui non si puo' scrivere
                log(f"pagina 3D dell'app non leggibile ({e}): riprovo tra un minuto")
                self._no[n] = time.time() + 60
                shutil.rmtree(tmp, ignore_errors=True)
                continue
            os.replace(tmp, CASA / "scena" / n)
            log("pagina 3D dell'app ricevuta")
            for v in sorted((x for x in (CASA / "scena").iterdir() if x.name != n), key=lambda x: -x.stat().st_mtime)[1:]:
                shutil.rmtree(v, ignore_errors=True)
            self.s.m.sveglia.set()

    def _pronti(self):
        """Finiti qui e non ancora sul telefono, anche se non sono piu' nell'elenco: l'app puo' ancora volerli."""
        out = []
        for d in CASA.iterdir():
            if P.ID.match(d.name) and (d / "fatti").is_dir():
                out += [(d.name, int(x.name)) for x in sorted((d / "fatti").iterdir()) if x.name.isdigit()]
        return [k for k in out if k not in self.consegnati or self.consegnati[k].get("da_mandare")]

    async def _battito(self, c):
        with self.blocco:
            s = {"v": P.VERSIONE, "letta": self.letta, "pronti": [{"id": i, "n": n} for i, n in self._pronti()],
                 "guasti": [{"id": i, "n": n, "rev": r, "perche": p} for (i, n), (r, p) in self.guasti.items()]}
            j, k = self.j, self._in_corso()
            if k and not self.s._basta(j) and not self._finito(k):
                s["corso"] = {a: b for a, b in {"id": k[0], "n": k[1], "progresso": j.get("progresso") or 0.0, "manca": j.get("manca"), "fase": j.get("dettaglio")}.items() if b is not None}
        if s != self._stato or time.time() - self._quando > BATTITO:
            await c.scrivi("atti/stato.json", s)
            self._stato, self._quando = s, time.time()

    def _integro(self, k):
        d = CASA / k[0] / "fatti" / nome(k[1])
        try:
            return hashlib.sha256((d / "atto.mp4").read_bytes()).hexdigest() == (leggi_json(d / "esito.json") or {}).get("sha256")
        except OSError:
            return False

    async def _consegna(self, c, k):
        """Copia l'atto con un nome provvisorio e poi lo rinomina: l'app vede tutto o niente."""
        from telefono import Pieno
        base, n = f"atti/{k[0]}", nome(k[1])
        try:
            fatto = await c.metti_cartella(CASA / k[0] / "fatti" / n, f"{base}/fatti/.{n}-mac", f"{base}/fatti/{n}", base, lambda: self._battito(c))
        except Pieno as e:
            log(str(e))
            self.pieno, self._no[k] = time.time(), time.time() + 60
            self.pieni[k] = self.pieni.get(k, 0) + 1
            if self.pieni[k] >= PIENI:                # non resta appeso a un atto che qui non passa: esce da `pronti` e lo rifa' il telefono
                with self.blocco:
                    self.guasti[k] = (self.letta, str(e))
                    self.consegnati.pop(k, None)
                    shutil.rmtree(CASA / k[0] / "fatti" / n, ignore_errors=True)
                    self._ricorda()
                del self.pieni[k], self._no[k]
            return
        self.pieni.pop(k, None)
        if fatto:
            self.pieno = 0.0
            with self.blocco:
                self.consegnati[k] = {"rev": self.letta, "volte": self.consegnati.get(k, {}).get("volte", 0) + 1}
                self.assenti.discard(k)
                self._ricorda()

    # ------------------------------------------------------------ finestra

    def per_finestra(self):
        with self.blocco:
            j, k, ora = self.j, self._in_corso(), time.time()
            pieno = "L'iPhone è pieno: libera un po' di spazio" if ora - self.pieno < AVVISO else None
            mac = pieno or (f"non disegno: {self.ultimo_no[1]}" if ora - self.ultimo_no[0] < AVVISO else "libero")
            if k:
                b = leggi_json(CASA / k[0] / "breve.json", {}) or {}
                mac = f"disegna l'atto {k[1] + 1} di {b.get('atti', '?')} di «{j['titolo']}», {int(100 * (j.get('progresso') or 0))}%"
            elif self.da_fare():
                mac = "sta per disegnare"
            elif self.lista and self._pronti():
                mac = pieno or "manda un atto al telefono"
            collegato = bool(self.s.m.telefono.get("collegato"))
            return {"mac": mac, "telefono": (self.compiti.get("telefono") or "libero") if collegato else "non collegato", "coda": self.compiti.get("coda", []), "manca": (j or {}).get("manca") if k else None}
