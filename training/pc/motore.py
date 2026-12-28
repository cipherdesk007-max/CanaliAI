#!/usr/bin/env python3
"""Il motore di CanaliAI PC: l'unico programma che lavora. Lo accende la finestra (finestra.py) e vive quanto lei: chiusa la finestra si
ferma tutto, anche i processi avviati da qui (figli.py).

Tre parti nello stesso processo:
  - telefono: aspetta l'iPhone sul cavo USB, legge i dati, scrive avanzamento, regole e adattatore nuovo;
  - lavori:   un addestramento o un esame alla volta, in un processo figlio che si può interrompere e riprendere;
  - finestra: serve la pagina http://127.0.0.1:8765/gui, visibile solo da questo Mac (gui.py).

L'addestramento e' SPENTO (ADDESTRA): questo Mac non addestra ne' da solo ne' a comando, finche' non c'e' un esame vero del risultato.
Com'era, e come torna se si riaccende: solo dagli esempi dell'utente. La prima volta ne servono dati.MINIMO; poi su richiesta, oppure da solo con almeno
5 nuovi, o anche 1 solo se l'ultima volta è stata più di 3 giorni fa. Mai se l'iPhone scrive con un modello diverso da quello che
questo Mac sa addestrare (BASE): il risultato non si potrebbe usare. Vedi ostacolo().
"""
import asyncio, hashlib, json, os, re, shutil, signal, subprocess, sys, threading, time

import _python_giusto

if __name__ == "__main__":
    _python_giusto.assicura()

import adattatori
import converti_adattatore
import dati
import figli
from comune import (ADATTATORI, BASE, DAL_VIVO, ESAME, HERE, HOME, LAVORO, PORTA, RISULTATI, VERSIONE, leggi_json, log,
                    scrivi_json)
from telefono import Aspetta, Pieno, Staccato, Telefono

ADDESTRA = False                         # spento apposta: vedi sopra. Le prove lo riaccendono (tests/avvia_motore.py)
SPENTO = "L'addestramento su questo Mac è spento: per ora l'iPhone usa il modello di serie. I tuoi esempi restano salvati."
AL_MASSIMO = 12                          # secondi per chiudere bene tutto; poi si esce comunque
LAVORA = {"preparo", "addestro", "converto", "esame", "invio"}
PEGGIORE = 0.10                          # loss di controllo: oltre questo aumento il modello nuovo si scarta
RITENTA = [30, 120, 360, 1440]           # minuti di attesa dopo un errore, se nessuno chiede niente
RIPROVA, RILEGGI = 3, 10                 # secondi: cercare l'iPhone, rileggere i suoi file
RAM_MINIMA = 5.0                         # GB liberi: sotto, il Mac userebbe il disco e ci metterebbe giorni
DISCO_MINIMO, DISCO_BASE = 2.0, 5.5      # GB: per lavorare, e in più se manca ancora il modello base
PAUSA = 120                              # secondi prima di ricontrollare batteria, memoria, disco
RICOPIA = [60, 300, 1800, 7200]          # secondi di attesa se l'iPhone rifiuta la copia del modello
MEMO, CODA, ERRORI = HOME / "memo.json", HOME / "coda.json", HOME / "ultimo-errore.json"


NOMI = {"qwen3.5-2b": "Qwen3.5 2B", "qwen3.5-4b": "Qwen3.5 4B", "bonsai-2-9b": "Bonsai 2 9B"}


def nome_modello(repo):
    return next((n for k, n in NOMI.items() if k in str(repo).lower()), str(repo).split("/")[-1])


class Fermato(Exception):
    """Il lavoro si è fermato senza essere finito: motivo da mostrare, si riprende dopo."""


def ram_libera():
    import psutil
    return psutil.virtual_memory().available / 2**30


def batteria():
    """(percentuale, a corrente) oppure (100, True) se non si sa."""
    import psutil
    try:
        b = psutil.sensors_battery()
        return (b.percent, bool(b.power_plugged)) if b else (100, True)
    except (AttributeError, OSError):
        return 100, True


def base_presente():
    radice = os.environ.get("HF_HUB_CACHE") or os.path.join(os.environ.get("HF_HOME", os.path.expanduser("~/.cache/huggingface")), "hub")
    snap = os.path.join(radice, "models--" + BASE.replace("/", "--"), "snapshots")
    return os.path.isdir(BASE) or any(f.endswith(".safetensors") for _, _, ff in os.walk(snap) for f in ff)


class Motore:
    def __init__(self, esame=3):
        self.blocco = threading.RLock()
        self.sveglia = threading.Event()
        self.esame_video = esame
        self.stato = {"fase": "attesa", "dettaglio": "Sono pronto.", "ts": time.time()}
        self.telefono = {"collegato": False, "codice": "assente", "messaggio": "Collega l'iPhone al Mac col cavo USB.", "nome": ""}
        self.sul_telefono = None         # adattatori presenti sull'iPhone all'ultimo controllo
        self.memo = leggi_json(MEMO, {}) or {}
        self.app = self.memo.get("app") or {}      # canaliai-app-stato.json, l'ultimo letto: vale anche col cavo staccato
        self.coda = leggi_json(CODA, []) or []
        self.pausa = bool(self.memo.get("pausa"))
        self.figlio = None
        self.interrotto = None
        self.chiusura = False
        self.dati_letti = 0.0
        self.saltato_fino = 0.0
        self.copia = {}                  # ultima copia rifiutata dall'iPhone: {"nome", "volte", "fino", "errore"}

    # ------------------------------------------------------------ stato e memoria

    def imposta(self, fase, dettaglio, **altro):
        """Stato nuovo, tutto intero: niente pezzi rimasti dal lavoro prima."""
        with self.blocco:
            cambia = (fase, dettaglio) != (self.stato.get("fase"), self.stato.get("dettaglio"))
            silenzioso = altro.pop("silenzioso", False)
            self.stato = dict(altro, fase=fase, dettaglio=dettaglio, ts=time.time())
        if cambia and not silenzioso:
            log(f"{fase}: {dettaglio}")

    def ricorda(self, **k):
        with self.blocco:
            self.memo.update(k)
            scrivi_json(MEMO, self.memo)

    def lavorando(self):
        return self.stato["fase"] in LAVORA

    def accoda(self, tipo, da, **extra):
        """Mette in coda un lavoro (addestra, da_zero, esame, indietro). Uno solo per tipo."""
        with self.blocco:
            if not any(j["tipo"] == tipo for j in self.coda):
                self.coda.append(dict(extra, tipo=tipo, da=da, quando=time.time()))
                scrivi_json(CODA, self.coda)
            self.dimentica_errore(tutto=tipo in ("addestra", "da_zero"))      # l'ha chiesto una persona: si riprova subito
            self.pausa = False
            self.saltato_fino = 0
            self.copia = {}
            self.ricorda(pausa=False)
        self.sveglia.set()

    def dimentica_errore(self, tutto=False):
        """Un modello scartato perché peggiore si ricorda ancora, se nessuno ha chiesto di addestrare: altrimenti
        Indietro, Esame o Riprendi farebbero rifare subito ore di lavoro con gli stessi esempi."""
        if tutto or not (leggi_json(ERRORI) or {}).get("scartato"):
            ERRORI.unlink(missing_ok=True)

    def ferma(self):
        """Pulsante Ferma: il lavoro resta salvato e riparte da dove era."""
        with self.blocco:
            self.pausa = True
            self.ricorda(pausa=True)
            self.interrotto = "In pausa: tocca Riprendi quando vuoi, non si perde niente."
            f = self.figlio
        if f and f.poll() is None:
            figli.segnale(f.pid)
        else:
            self.imposta("pausa", self.interrotto)

    def riprendi(self):
        with self.blocco:
            self.pausa, self.saltato_fino, self.copia = False, 0, {}
            self.ricorda(pausa=False)
        self.dimentica_errore()
        if self.stato["fase"] == "pausa" and not self.prossimo():
            self.riposo()
        self.sveglia.set()

    # ------------------------------------------------------------ decisioni

    def ostacolo(self):
        """Perché adesso addestrare non serve o non si può: {"codice", "testo"} e "mancano", oppure None."""
        if not ADDESTRA:
            return {"codice": "spento", "testo": SPENTO, "mancano": 0}
        mio, suo = converti_adattatore.base_app(BASE), self.app.get("modello_base")
        mancano = 0 if adattatori.attuale()["nome"] else dati.mancano()
        pochi = (f"Ho {dati.tutti()} esempi tuoi: per cominciare ne servono {dati.MINIMO}, ne mancano {mancano}. Arrivano dai video "
                 "e dalle risposte della chat a cui metti 👍.") if mancano else ""
        sa = nome_modello(BASE)
        if not self.app:
            codice, testo = "sconosciuto", "Non so ancora con quale modello scrive l'iPhone: collega il cavo e apri YT Manager AI."
        elif self.app.get("modello") == "nessuno":
            codice, testo = "sconosciuto", "Sull'iPhone non c'è ancora il modello AI: appena c'è controllo se è quello che so addestrare."
        elif self.app.get("modello") != "base" or not suo:
            codice, testo = "modello", (f"L'iPhone scrive con un modello importato a mano, e questo Mac sa addestrare solo {sa}: quello che impara "
                                        "non servirebbe, quindi non addestro. Per farlo imparare scegli «Automatico» nei modelli importati e 2B in Chip e prestazioni.")
        elif not mio or suo.lower() != mio[0].lower():
            codice, testo = "modello", (f"L'iPhone scrive con {nome_modello(suo)}, e questo Mac sa addestrare solo {sa}: quello che impara non servirebbe, "
                                        "quindi non addestro. Se vuoi che impari dai tuoi video, sull'iPhone scegli 2B in Impostazioni > Chip e prestazioni.")
        elif mancano:
            codice, testo = "esempi", pochi
        else:
            return None
        return {"codice": codice, "testo": testo + (" " + pochi if pochi and codice != "esempi" else ""), "mancano": mancano}

    def nuovi(self):
        return dati.nuovi(adattatori.imparati())

    def chiave(self):
        return hashlib.sha1("".join(sorted(h for h, _ in self.nuovi())).encode()).hexdigest()

    def sospeso(self):
        """Addestramento interrotto (crash, spegnimento, pausa) ancora buono da riprendere."""
        j = leggi_json(LAVORO / "lavoro.json")
        if not j or j.get("base") != adattatori.attuale()["nome"]:
            return None
        return j if (LAVORO / "esempi.jsonl").exists() else None

    def in_attesa_errore(self):
        """Dopo un errore non si insiste con gli stessi dati: 30 minuti, 2 ore, 6 ore, un giorno."""
        e = leggi_json(ERRORI)
        if not e or e.get("dati") != self.chiave():
            return False
        if e.get("scartato"):
            return True
        return time.time() < e.get("quando", 0) + 60 * RITENTA[min(e.get("tentativi", 1), len(RITENTA)) - 1]

    def prossimo(self):
        """Il prossimo lavoro da fare, oppure None."""
        with self.blocco:
            if self.pausa or time.time() < self.saltato_fino:
                return None
            if self.coda:
                j = self.coda[0]
                if j["tipo"] == "esame":     # inutile provare un modello che l'utente ha già chiesto di togliere
                    j = next((x for x in self.coda if x["tipo"] == "indietro"), j)
                return j
        if self.in_attesa_errore() or self.ostacolo():
            return None
        if self.sospeso():
            return {"tipo": "addestra", "da": "ripresa"}
        n = len(self.nuovi())
        if n >= 5 or (n and time.time() - self.memo.get("ultimo_training", 0) > 3 * 86400):
            return {"tipo": "addestra", "da": "automatico"}
        return None

    def ciclo_lavori(self):
        while not self.chiusura:
            try:
                j = self.prossimo()
                if j:
                    self.esegui(j)
                    continue
            except Exception as e:  # noqa: BLE001 - il motore non deve mai morire
                log(f"errore interno: {type(e).__name__}: {e}")
                self.fallito(f"Errore interno: {e}", j if "j" in locals() else None)
            self.sveglia.wait(20)
            self.sveglia.clear()

    def tolto(self, j):
        with self.blocco:
            self.coda = [x for x in self.coda if x is not j]
            scrivi_json(CODA, self.coda)

    def esegui(self, j):
        veglia = self._sveglio()
        try:
            {"addestra": self.addestra, "da_zero": self.addestra, "esame": self.esame, "indietro": self.indietro}[j["tipo"]](j)
            self.tolto(j)
        except Fermato as e:           # la richiesta resta in coda
            self.imposta("pausa", str(e))
            self.saltato_fino = time.time() + PAUSA
        except Exception as e:  # noqa: BLE001
            self.tolto(j)
            self.fallito(str(e) or type(e).__name__, j)
        finally:
            if veglia:
                veglia.terminate()

    def fallito(self, messaggio, j=None):
        prima = leggi_json(ERRORI, {}) or {}
        k = self.chiave()
        n = prima.get("tentativi", 0) + 1 if prima.get("dati") == k else 1
        scrivi_json(ERRORI, {"dati": k, "quando": time.time(), "tentativi": n, "errore": messaggio})
        attesa = RITENTA[min(n, len(RITENTA)) - 1]
        quando = f"{attesa} minuti" if attesa < 60 else f"{attesa // 60} ore"
        self.imposta("errore", messaggio + (f" Riprovo da solo tra {quando}." if j and j["tipo"] == "addestra" else ""))
        self._rapporto(messaggio)

    def _sveglio(self):
        """Mentre lavora il Mac non va in stop da solo (schermo spento va bene; chiuso il coperchio si ferma e poi riprende)."""
        if sys.platform != "darwin":
            return None
        try:
            return figli.avvia(["/usr/bin/caffeinate", "-i", "-s", "-w", os.getpid()])
        except OSError:
            return None

    # ------------------------------------------------------------ addestramento

    def controlla_mac(self):
        perc, corrente = batteria()
        if not corrente and perc < 20:
            raise Fermato(f"Batteria al {perc:.0f}%: attacca il Mac alla corrente, poi parto da solo.")
        serve = DISCO_MINIMO + (0 if base_presente() else DISCO_BASE)
        libero = shutil.disk_usage(HOME).free / 1e9
        if libero < serve:
            raise Fermato(f"Spazio quasi finito sul Mac: servono {serve:.0f} GB liberi, ce ne sono {libero:.1f}. Svuota il Cestino, poi parto da solo.")
        ram = ram_libera()
        if ram < RAM_MINIMA:
            raise Fermato(f"Memoria del Mac piena: servono {RAM_MINIMA:.0f} GB liberi, ce ne sono {ram:.1f}. "
                          "Chiudi qualche app (di solito il browser), poi parto da solo.")

    def prepara_lavoro(self, zero, da):
        """Cartella di lavoro nuova. Ritorna lavoro.json oppure None se non c'è niente da imparare."""
        att = adattatori.attuale()
        vuoto = zero or not att["nome"]
        if vuoto:   # adattatore nuovo sul modello base: la loss di partenza è quella del modello base, la misura chi addestra
            partenza, noti, loss = None, set(), None
            dati.metti_da_parte()
        else:
            partenza, noti, loss = str(att["cartella"]), adattatori.imparati(att["nome"]), att["info"].get("valid_loss")
        nuove, ordine, quanti_ripasso = dati.componi(noti, vuoto)
        if not nuove:
            return None
        shutil.rmtree(LAVORO, ignore_errors=True)
        LAVORO.mkdir(parents=True)
        for nome, righe in (("esempi", ordine), ("controllo", dati.controllo())):
            (LAVORO / f"{nome}.jsonl").write_text("".join(dati.compatto({"messages": m}) + "\n" for m in righe), encoding="utf-8")
        j = {"chiave": hashlib.sha1("".join(nuove).encode()).hexdigest() + str(time.time()), "base": att["nome"], "partenza": partenza,
             "origine": "utente", "zero": vuoto, "da": da, "nuove": nuove, "ripasso": quanti_ripasso, "lr": 1e-4, "loss_prima": loss, "creato": time.time()}
        scrivi_json(LAVORO / "lavoro.json", j)
        return j

    def addestra(self, j):
        no = self.ostacolo()
        if no:
            return self.imposta("niente", no["testo"])
        zero = j["tipo"] == "da_zero"
        if zero and not j.get("iniziato") and self.appena_da_vuoto(j):
            return self.riposo()
        lav = None if zero and not j.get("iniziato") else self.sospeso()
        if not lav:
            if not (dati.nuovi(()) if zero else self.nuovi()):
                if self.memo.get("ultimo_training", 0) > j.get("quando", time.time()):   # imparato mentre la richiesta aspettava
                    return self.riposo()
                return self.imposta("niente", "Niente di nuovo da imparare: il modello è già aggiornato. Impara dai video andati "
                                              "meglio (dopo 3 giorni) e dalle risposte della chat con 👍.")
            self.controlla_mac()
            lav = self.prepara_lavoro(zero, j["da"])
            if zero:
                j["iniziato"] = True
                scrivi_json(CODA, self.coda)
        else:
            self.controlla_mac()
        esito_f = LAVORO / "esito.json"
        if not (esito_f.exists() and (LAVORO / "nuovo" / "adapter_model.safetensors").exists()):
            riga = f"{len(lav['nuove'])} esempi nuovi e {lav['ripasso']} di ripasso"
            self.imposta("preparo", f"preparo l'addestramento: {riga}", da=lav["da"])
            self.figlio_esegui(self.comando_training(), lambda d: self.imposta(
                d.get("fase", "addestro"), d.get("dettaglio", ""), silenzioso=True, da=lav["da"], nuovi=len(lav["nuove"]),
                **{k: d[k] for k in ("progresso", "passo", "passi", "mancano_min", "loss") if d.get(k) is not None}))
        esito = leggi_json(esito_f)
        if not esito:
            raise RuntimeError("L'addestramento è finito senza risultato.")
        self.ricorda(ultimo_training=time.time(), ultimo_esito=esito)
        # l'addestramento è finito: la richiesta esce subito dalla coda, così niente può farlo rifare da capo. Se il
        # programma si chiude proprio adesso, la cartella di lavoro col risultato c'è ancora e si riparte da qui.
        self.tolto(j)
        # si confronta anche col migliore di sempre: tanti piccoli peggioramenti di fila non devono sommarsi. Partendo da vuoto il
        # confronto è col modello base, e lì peggiorare anche di poco vuol dire che non è servito
        dopo = esito.get("loss_dopo")
        prima = min((x for x in (esito.get("loss_prima"), None if lav["zero"] else adattatori.migliore(lav["base"])) if x is not None), default=None)
        if prima is not None and dopo is not None and dopo > prima + (0 if lav["zero"] else PEGGIORE):
            shutil.rmtree(LAVORO, ignore_errors=True)
            scrivi_json(ERRORI, {"dati": self.chiave(), "quando": time.time(), "scartato": True})
            self.imposta("errore", f"Il modello nuovo è venuto peggio (errore {dopo:.2f}, {'il modello base' if lav['zero'] else 'il migliore finora'} {prima:.2f}): l'ho scartato e "
                                   "resta tutto com'era. Riprovo quando ci sono esempi nuovi.")
            return self._rapporto("modello nuovo scartato")
        self.imposta("converto", "preparo il modello per l'iPhone", da=lav["da"])
        a = adattatori.promuovi(LAVORO / "nuovo", lav["nuove"], esito, lav["base"], lav["zero"])
        shutil.rmtree(LAVORO, ignore_errors=True)
        ERRORI.unlink(missing_ok=True)
        self.ricorda(avviso=None)
        if self.esame_video:     # un lavoro a parte: se si interrompe si rifà solo l'esame, mai l'addestramento
            self.accoda_esame(lav["da"], a["nome"], j.get("id"))
        self.riposo()
        self._rapporto()

    def appena_da_vuoto(self, j):
        """"Da zero" chiesto mentre finiva proprio un addestramento da vuoto con gli stessi esempi: rifarlo sarebbe solo tempo perso."""
        i = adattatori.attuale()["info"]
        return bool(i) and not i.get("partenza") and not i.get("ripristino") and self.memo.get("ultimo_training", 0) > j.get("quando", 0) and not self.nuovi()

    def accoda_esame(self, da, modello, richiesta):
        """Esame automatico dopo un addestramento. Non tocca la pausa: se l'utente ha premuto Ferma, aspetta anche lui."""
        with self.blocco:
            self.coda = [x for x in self.coda if x["tipo"] != "esame"]
            self.coda.append({"tipo": "esame", "da": da, "quando": time.time(), "modello": modello, **({"id": richiesta} if richiesta else {})})
            scrivi_json(CODA, self.coda)

    def comando_training(self):
        return [sys.executable, "-u", str(HERE / "train_torch.py"), "--lavoro", str(LAVORO), "--base", BASE]

    def comando_esame(self, n):
        return [sys.executable, "-u", str(HERE / "esame.py"), "--adattatore", str(adattatori.attuale()["cartella"]), "-n", str(n)]

    def figlio_esegui(self, cmd, su_avanzamento):
        """Lancia un processo figlio, ne segue l'uscita e traduce i modi in cui può finire male."""
        RISULTATI.mkdir(parents=True, exist_ok=True)
        ultime = []
        with self.blocco:        # stesso blocco di ferma() e spegni(): o vedono il figlio, o il figlio non parte
            self.se_fermato()
            self.interrotto = None
            self.figlio = figli.avvia(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace",
                                      bufsize=1, cwd=str(HERE), env=dict(os.environ, CANALIAI_PYTHON_OK="1"))
        p = self.figlio
        with open(DAL_VIVO, "w", encoding="utf-8") as reg:
            for riga in p.stdout:
                riga = riga.rstrip("\n")
                if riga.startswith("@{"):
                    try:
                        su_avanzamento(json.loads(riga[1:]))
                    except ValueError:
                        pass
                    continue
                reg.write(riga + "\n")
                reg.flush()
                ultime = (ultime + [riga])[-30:]
        codice = p.wait()
        with self.blocco:
            self.figlio = None
        if codice == 0:
            return
        if self.interrotto:
            raise Fermato(self.interrotto)
        if codice in (-9, 137):
            raise RuntimeError("macOS ha chiuso l'addestramento per mancanza di memoria: chiudi le altre app. Riparto dall'ultimo punto salvato.")
        for r in ultime:
            log("   " + r)
        testo = next((r for r in reversed(ultime) if r.strip()), "nessun messaggio")
        raise RuntimeError(testo[:300])

    def se_fermato(self):
        if self.pausa or self.chiusura:
            raise Fermato(self.interrotto or "In pausa: tocca Riprendi quando vuoi, non si perde niente.")

    # ------------------------------------------------------------ dopo l'addestramento

    def da_inviare(self):
        """Il modello di adesso manca sull'iPhone?"""
        a = adattatori.attuale()
        if not a["nome"]:
            return None
        if self.sul_telefono is None:
            return a if self.memo.get("inviato") != a["nome"] else None
        return a if a["nome"] not in self.sul_telefono else None

    def pronto(self, a):
        if self.copia.get("nome") == a["nome"]:      # l'iPhone l'ha rifiutato: si dice, invece di promettere la copia
            return self.imposta("errore", self.copia["errore"], modello=a["nome"])
        self.imposta("pronto", "Modello nuovo pronto: " + ("lo copio nell'iPhone." if self.telefono["collegato"]
                                                           else "collega l'iPhone col cavo per riceverlo."), modello=a["nome"])

    def aspetta_consegna(self, massimo=90):
        fine = time.time() + massimo
        while (self.telefono["collegato"] and self.da_inviare() and not self.copia and time.time() < fine
               and not (self.chiusura or self.pausa)):
            time.sleep(0.5)

    def riposo(self):
        """Stato finale quando non c'è altro da fare."""
        a = adattatori.attuale()
        if self.pausa:
            return self.imposta("pausa", "In pausa: tocca Riprendi quando vuoi, non si perde niente.", modello=a["nome"])
        if self.da_inviare():
            return self.pronto(a)
        voto = (leggi_json(ESAME, {}) or {}) if ESAME.exists() else {}
        no = self.ostacolo()
        if not a["nome"]:
            return self.imposta("niente", no["testo"]) if no else self.imposta("fatto", "Gli esempi bastano: comincio appena il Mac è libero.")
        extra = {"esame": voto.get("voto")} if voto.get("modello") == a["nome"] else {}
        self.imposta("fatto", "Il modello nuovo è nell'iPhone." + (" " + no["testo"] if no else " L'app lo usa da sola."), modello=a["nome"], **extra)

    def aggiorna_riposo(self):
        """Sono arrivati esempi, o l'iPhone ha cambiato modello: se il Mac è fermo la frase si riscrive."""
        if self.stato["fase"] in ("attesa", "niente", "fatto") and not self.coda and not self.figlio:
            self.riposo()

    def esame(self, j):
        if not adattatori.attuale()["nome"]:
            return self.imposta("niente", "Non c'è ancora un modello da provare: prima serve un addestramento coi tuoi esempi.")
        if not j.get("modello"):         # chiesto dall'utente
            self.controlla_mac()
            return self._esame(j)
        if j["modello"] != adattatori.attuale()["nome"]:
            return self.riposo()         # intanto il modello è cambiato
        try:
            self.aspetta_consegna()
            self.se_fermato()
            try:
                self.controlla_mac()
            except Fermato as e:         # automatico: non deve bloccare i lavori veri in attesa di memoria o corrente
                raise RuntimeError(str(e)) from e
            self._esame(j)
        except Fermato:
            raise
        except Exception as e:  # noqa: BLE001 - il modello è buono anche se l'esame non parte
            log(f"esame saltato: {e}")
            self.riposo()

    def _esame(self, j):
        n = self.esame_video or 3
        self.imposta("esame", f"provo il modello: {n} video di prova", da=j["da"])
        self.figlio_esegui(self.comando_esame(n), lambda d: self.imposta("esame", d.get("dettaglio", ""), silenzioso=True, da=j["da"],
                                                                         progresso=d.get("progresso")))
        r = dict(leggi_json(ESAME, {}) or {}, modello=adattatori.attuale()["nome"])
        scrivi_json(ESAME, r)
        storico = (leggi_json(RISULTATI / "storico.json", []) or [])[-29:]
        scrivi_json(RISULTATI / "storico.json", storico + [{"data": r.get("data"), "voto": r.get("voto"), "modello": r["modello"]}])
        self.riposo()
        self._rapporto()

    def indietro(self, _):
        a = adattatori.torna_indietro()
        if not a:
            return self.imposta("niente", "Non c'è un modello precedente a cui tornare.")
        shutil.rmtree(LAVORO, ignore_errors=True)
        self.pronto(a)

    def _rapporto(self, errore=""):
        try:
            import report
            report.scrivi_rapporto(errore)
            report.crea_pacchetto()
        except Exception as e:  # noqa: BLE001 - il rapporto è un di più
            log(f"rapporto non scritto: {e}")

    # ------------------------------------------------------------ iPhone

    def stato_iphone(self):
        """Contenuto di canaliai-pc-stato.json. Il battito (ts) ogni 20 secondi dice all'app che il cavo è attaccato."""
        with self.blocco:
            s, m = dict(self.stato), self.memo
        a = adattatori.attuale()
        fase = s["fase"]
        out = {"v": 2, "id": m.get("richiesta"), "fase": fase, "dettaglio": s["dettaglio"], "progresso": s.get("progresso"),
               "passo": s.get("passo"), "passi": s.get("passi"), "mancano_min": s.get("mancano_min"),
               "aggiornato": time.strftime("%Y-%m-%dT%H:%M:%S"), "ts": time.time(), "nuovi": s.get("nuovi", m.get("n_nuovi")),
               "modello": a["nome"], "versione": a["info"].get("versione"), "loss": a["info"].get("valid_loss"),
               "esempi": a["info"].get("esempi"), "esame": s.get("esame"), "mac": VERSIONE}
        # la richiesta dell'app resta aperta finché il suo lavoro non è davvero finito
        if m.get("richiesta") and fase in ("fatto", "niente", "errore") and any(j.get("id") == m["richiesta"] for j in self.coda):
            out["fase"], out["dettaglio"] = "preparo", "Richiesta ricevuta: parto tra un attimo."
            if any(j.get("id") == m["richiesta"] and j.get("modello") for j in self.coda):
                out["dettaglio"] = "Il modello è pronto: tra un attimo lo provo."
        return {k: v for k, v in out.items() if v is not None}

    async def ciclo_telefono(self):
        ultimo = None
        while not self.chiusura:
            try:
                t = await Telefono.collega()
            except Aspetta as e:
                if e.codice != ultimo:
                    log(str(e))
                    ultimo = e.codice
                self.telefono.update(collegato=False, codice=e.codice, messaggio=str(e))
                if e.codice == "assente" and self.copia:
                    self.copia["fino"] = 0       # il cavo è stato staccato davvero: al ritorno si riprova subito
                await asyncio.sleep(RIPROVA)
                continue
            except Exception as e:  # noqa: BLE001
                log(f"collegamento non riuscito: {type(e).__name__}: {e}")
                await asyncio.sleep(5)
                continue
            ultimo = None
            try:
                await self.sessione(t)
            except Staccato as e:
                log(f"iPhone staccato ({e})" if not self.chiusura else "chiudo il collegamento")
            except Exception as e:  # noqa: BLE001
                log(f"problema col telefono: {type(e).__name__}: {e}")
                await asyncio.sleep(5)
            finally:
                self.telefono.update(collegato=False, codice="assente", messaggio="iPhone staccato: ricollegalo quando vuoi.")
                await t.chiudi()

    async def sessione(self, t):
        log(f"iPhone collegato: {t.nome} (iOS {t.ios}){' in LiveContainer' if t.live else ''}")
        self.sul_telefono = await t.adattatori()
        self.telefono.update(collegato=True, codice="ok", messaggio="", nome=t.nome, ios=t.ios)
        visti, scritto, ultimo_stato, prossimo_dati, rifiuto = {}, None, 0.0, 0.0, ""

        async def prova(coro):
            """Un file che l'iPhone rifiuta (spazio finito, permessi) non deve far cadere il collegamento."""
            nonlocal rifiuto
            try:
                await coro
                return True
            except FileNotFoundError:    # la cartella dell'app non c'è più (reinstallata): si ricollega e la ritrova
                raise
            except OSError as e:         # AfcException è un OSError; cavo staccato (Staccato) no
                if str(e) != rifiuto:
                    rifiuto = str(e)
                    log(f"non riesco a leggere o scrivere un file, riprovo: {e}")
                return False
        while not self.chiusura:
            ora = time.time()
            if ora >= prossimo_dati:
                if not await prova(self.leggi_telefono(t, visti)):
                    visti.clear()
                prossimo_dati = ora + RILEGGI
            a = await asyncio.to_thread(self.da_inviare)
            if a and self.copia.get("nome") not in (None, a["nome"]):
                self.copia = {}          # modello nuovo: si prova subito
            if a and self.stato["fase"] != "converto" and ora >= self.copia.get("fino", 0):
                await self.consegna(t, a)
            nuovo = await asyncio.to_thread(self.stato_iphone)
            firma = {k: v for k, v in nuovo.items() if k not in ("ts", "aggiornato")}
            if ora - ultimo_stato >= 20 or (firma != scritto and (ora - ultimo_stato >= 4 or not scritto or firma["fase"] != scritto["fase"])):
                await prova(t.scrivi_json("canaliai-pc-stato.json", nuovo))
                scritto, ultimo_stato = firma, ora
            await asyncio.sleep(1)

    async def leggi_telefono(self, t, visti):
        """Rilegge solo i file cambiati dall'ultima volta."""
        async def cambiato(nome):
            d = await t.data(nome)
            if d == visti.get(nome, "mai"):
                return False
            visti[nome] = d
            return d is not None
        cambi = [await cambiato(n) for n in ("canaliai-training.json", "canaliai.json", "canaliai-chat.json")]
        if any(cambi):
            testo = await t.esempi()
            if testo is None:
                for n in ("canaliai-training.json", "canaliai.json", "canaliai-chat.json"):
                    visti.pop(n, None)       # a metà: riprovo tra 10 secondi
            else:
                n = await asyncio.to_thread(dati.salva_miei, testo)
                nuovi = len(await asyncio.to_thread(self.nuovi))
                self.dati_letti = time.time()
                self.ricorda(n_nuovi=nuovi, iphone=t.nome)
                log(f"dati letti dall'iPhone: {n} esempi, {nuovi} da imparare")
                await asyncio.to_thread(self.aggiorna_riposo)
                self.sveglia.set()
        if await cambiato("canaliai-app-stato.json"):
            try:
                app = json.loads(await t.leggi("canaliai-app-stato.json") or b"{}")
            except ValueError:
                app = None
            if isinstance(app, dict) and app:
                prima = {k: self.app.get(k) for k in ("modello", "modello_base")}
                self.app = app
                if prima != {k: app.get(k) for k in prima}:
                    self.ricorda(app={k: app[k] for k in prima if app.get(k)})
                    await asyncio.to_thread(self.aggiorna_riposo)
                    if not await asyncio.to_thread(self.ostacolo):
                        self.sveglia.set()       # adesso si può addestrare
        if await cambiato("canaliai-log.txt"):
            corpo = await t.leggi("canaliai-log.txt")
            if corpo:
                (HOME / "registro-iphone.txt").write_bytes(corpo[-2**20:])
        # le regole vanno nei due versi: prima si prendono le novità del telefono, poi si dà il quaderno intero
        nostre = json.dumps(dati.file_regole_iphone(), ensure_ascii=False)
        if await cambiato("canaliai-regole.json") or visti.get("regole") != nostre:
            la = await t.leggi("canaliai-regole.json")
            if await asyncio.to_thread(dati.unisci_iphone, la):
                log("regole nuove prese dall'iPhone")
            da_scrivere = dati.per_l_iphone(la)
            if da_scrivere and (la or da_scrivere["voci"]):
                await t.scrivi_json("canaliai-regole.json", da_scrivere)
                log(f"regole copiate nell'iPhone: {len(da_scrivere['regole'])}")
            visti["regole"] = json.dumps(dati.file_regole_iphone(), ensure_ascii=False)
        if await cambiato("canaliai-richiesta.json"):
            try:
                r = json.loads(await t.leggi("canaliai-richiesta.json") or b"{}")
            except ValueError:
                visti.pop("canaliai-richiesta.json")
                return
            fatte = self.memo.get("richieste", [])
            if r.get("id") and r["id"] not in fatte:
                log("richiesta dall'app: " + ("riaddestra da zero" if r.get("completo") else "addestra"))
                self.ricorda(richieste=(fatte + [r["id"]])[-50:], richiesta=r["id"])
                self.accoda("da_zero" if r.get("completo") else "addestra", "iPhone", id=r["id"])

    async def consegna(self, t, a):
        """Copia l'adattatore nell'iPhone. Se il cavo si stacca, al prossimo collegamento si ricomincia da capo.
        Se l'iPhone rifiuta la copia si dice il perché e si riprova dopo attese sempre più lunghe (RICOPIA)."""
        lavora = self.stato["fase"] in ("addestro", "preparo", "esame")   # non coprire l'avanzamento di un altro lavoro
        ultimo = [0.0]

        async def avanzamento(fatti, totale):
            if lavora:
                return
            self.imposta("invio", "copio il modello nell'iPhone: non staccare il cavo", silenzioso=fatti != 0,
                         progresso=round(fatti / totale, 2), modello=a["nome"])
            if time.time() - ultimo[0] > 2:
                ultimo[0] = time.time()
                await t.scrivi_json("canaliai-pc-stato.json", self.stato_iphone())
        log(f"copio {a['nome']} nell'iPhone")
        try:
            await avanzamento(0, 1)
            await t.installa(a["mlx"], a["nome"], avanzamento)
        except Staccato:
            if not lavora:
                self.pronto(a)
            raise
        except (Pieno, OSError) as e:
            return self.copia_rifiutata(a, e, lavora)
        self.copia = {}
        self.sul_telefono = await t.adattatori()
        self.ricorda(inviato=a["nome"])
        log("modello copiato nell'iPhone")
        if not lavora:
            self.riposo()

    def copia_rifiutata(self, a, e, lavora):
        volte = self.copia.get("volte", 0) + 1 if self.copia.get("nome") == a["nome"] else 1
        attesa = RICOPIA[min(volte, len(RICOPIA)) - 1]
        testo = str(e) if isinstance(e, Pieno) else (
            "L'iPhone non ha accettato la copia del modello nuovo: sbloccalo, apri YT Manager AI e stacca e riattacca il cavo.")
        quando = "un minuto" if attesa < 120 else f"{attesa // 60} minuti" if attesa < 3600 else f"{attesa // 3600} ore"
        self.copia = {"nome": a["nome"], "volte": volte, "fino": time.time() + attesa,
                      "errore": testo + f" Il modello è al sicuro sul Mac: riprovo da solo tra {quando}."}
        log(f"copia non riuscita ({type(e).__name__}: {e}), riprovo tra {quando}")
        if not lavora:                   # altrimenti lo dice pronto(), appena finisce il lavoro in corso
            self.pronto(a)

    # ------------------------------------------------------------ avvio

    def avvio(self):
        """Riparte da dove si era: niente stato inventato."""
        adattatori.pulisci_versione_vecchia()
        self.togli_partenza()
        a = adattatori.attuale()
        self.ricorda(n_nuovi=len(self.nuovi()), ultimo_training=self.memo.get("ultimo_training", time.time()))
        e = leggi_json(ERRORI)
        if self.pausa:
            self.imposta("pausa", "In pausa: tocca Riprendi quando vuoi, non si perde niente.")
        elif self.sospeso() and not self.ostacolo():
            self.imposta("preparo", "riprendo l'addestramento interrotto")
        elif self.da_inviare():
            self.pronto(a)
        elif e and e.get("errore") and self.in_attesa_errore():
            self.imposta("errore", e["errore"])
        else:
            self.riposo()

    def togli_partenza(self):
        """Fino alla 3.0 il programma partiva da un modello addestrato su esempi non dell'utente e se li copiava fra i dati: si tolgono
        loro e quello che ne è venuto. Gli esempi dell'utente restano e tornano da imparare."""
        vecchi, semi = adattatori.vecchi(), dati.togli_semi()
        if not vecchi and not semi:
            return
        testo = "Ho tolto il modello di partenza e gli esempi non tuoi della versione di prima. I tuoi esempi, le regole e i registri ci sono ancora: adesso si impara solo da quelli."
        for k in ("inviato", "ultimo_esito"):
            self.memo.pop(k, None)
        self.ricorda(avviso=testo)           # prima si scrive: se il Mac si spegne a metà si finisce la volta dopo
        ERRORI.unlink(missing_ok=True)
        log(f"{testo} Liberati {adattatori.togli_vecchi() / 1e6:.0f} MB.")

    def spegni(self, *_):
        """Il programma si chiude: si chiede a tutti di fermarsi. Il resto lo fa main(), e dopo AL_MASSIMO secondi si esce comunque."""
        prima, self.chiusura = self.chiusura, True
        self.interrotto = "Il programma si è riavviato: riprendo da solo."
        if not prima:
            threading.Thread(target=self._basta, daemon=True).start()
        f = self.figlio
        if f and f.poll() is None:
            figli.segnale(f.pid)
        self.sveglia.set()

    @staticmethod
    def _basta():
        fine = time.time() + AL_MASSIMO
        figli.chiudi()
        time.sleep(max(0, fine - time.time()))
        log("non riesco a chiudere tutto con calma: esco lo stesso")
        figli.chiudi(0)
        os._exit(0)


def main():
    # si aspetta un po': quello di prima si sta ancora chiudendo, o il guardiano sta fermando i suoi figli
    lock = figli.unico(float(os.environ.get("CANALIAI_ASPETTA", "15")))  # tenuto finché il processo vive
    if not lock:
        sys.exit("YT Manager AI per Mac è già acceso.")
    log(f"YT Manager AI per Mac {VERSIONE} acceso (processo {os.getpid()})")
    if n := figli.pulisci():
        log(f"fermati {n} processi rimasti accesi dall'ultima volta")
    figli.guardia()
    import ripartenza
    ripartenza.riparti()             # una volta sola, prima che qualcuno legga i file vecchi
    m = Motore(int(os.environ.get("CANALIAI_ESAME", "3")))
    for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):       # SIGHUP: chiuso il Terminale da cui è partito
        signal.signal(s, lambda *_: m.spegni())
    import gui
    from studio.innesto import innesta
    innesta(m)                       # il Mac fa anche i video (studio/)
    server = gui.avvia_server(m, int(os.environ.get("CANALIAI_PORTA", PORTA)))
    m.avvio()
    if ripartenza.ferma:
        m.memo["avviso"] = ripartenza.ferma
    figli.segui_chi_mi_ha_aperto(lambda: m.spegni())
    gui.segui_la_pagina(m)
    filo = threading.Thread(target=m.ciclo_lavori, daemon=True)
    filo.start()

    async def tutto():
        t = asyncio.create_task(m.ciclo_telefono())
        while not m.chiusura:
            await asyncio.sleep(0.3)
        t.cancel()
    asyncio.run(tutto())
    figli.chiudi()                   # torna quando non ne resta acceso nessuno
    filo.join(3)                     # scrive a che punto era: riaprendo si riprende da lì
    server.shutdown()
    log("spento")
    os._exit(0)


if __name__ == "__main__":
    main()
