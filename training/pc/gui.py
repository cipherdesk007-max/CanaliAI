"""La pagina della finestra e i suoi comandi, serviti dal motore solo a questo Mac (127.0.0.1).

Protezioni: ascolta solo su 127.0.0.1, accetta solo Host locale, e i comandi (POST) solo con l'intestazione
X-CanaliAI-GUI e senza Origin estraneo: un sito aperto nel browser non può comandare il programma.
"""
import json, os, subprocess, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

import adattatori
import dati
import report
from comune import DAL_VIVO, ESAME, HERE, HOME, REGISTRO, RISULTATI, VERSIONE, coda_file, leggi_json


class Pagine:
    """Quando la finestra del programma e' una scheda del browser (manca pywebview): chiusa la scheda il programma si ferma, ma un ricarico non conta.
    Ogni pagina aperta tiene un filo (GET /gui/vivo); andandosene saluta (POST /gui/ciao). Dopo un saluto si aspetta PRESTO che ne torni una (il
    ricarico); senza saluto puo' essere il browser che addormenta una scheda dimenticata: si aspetta DOPO."""
    PRESTO, DOPO, PRIMA = 10, 600, 180

    def __init__(self, ora):
        self.aperte, self.via, self.salutato, self.vista, self.blocco = 0, ora, False, False, threading.Lock()

    def entra(self):
        with self.blocco:
            self.aperte, self.salutato, self.vista = self.aperte + 1, False, True

    def esce(self, ora):
        with self.blocco:
            self.aperte, self.via = self.aperte - 1, ora
            if self.aperte > 0:              # il saluto era di questa: ce n'e' un'altra aperta
                self.salutato = False

    def ciao(self): self.salutato = True

    def da_chiudere(self, ora):
        with self.blocco:
            attesa = self.PRIMA if not self.vista else self.PRESTO if self.salutato else self.DOPO
            return self.aperte <= 0 and ora - self.via > attesa


pagine = Pagine(time.time())


def segui_la_pagina(m):
    """Solo se la finestra e' una scheda del browser (lo dice finestra.py)."""
    def guarda():
        while not pagine.da_chiudere(time.time()):
            time.sleep(1)
        m.spegni()
    if os.environ.get("CANALIAI_PAGINA") == "1":
        threading.Thread(target=guarda, daemon=True).start()


def stato(m):
    a = adattatori.attuale()
    noti = adattatori.imparati(a["nome"])
    imp = dati.impostazioni()
    lavora, no = m.lavorando(), m.ostacolo()
    return {
        "versione": VERSIONE, "scheda": os.environ.get("CANALIAI_PAGINA") == "1", "iphone": dict(m.telefono, dati_letti=m.dati_letti), "app": m.app,
        "lavoro": dict(m.stato, attivo=lavora, in_coda=[j["tipo"] for j in m.coda], pausa=m.pausa, si_ferma=bool(m.figlio)),
        "addestramento": dict(no or {}, puo=not no, avviso=m.memo.get("avviso")),
        "modello": dict(a["info"], c_e=bool(a["nome"]), precedente=a["precedente"], sul_telefono=not m.da_inviare(), visto=m.sul_telefono is not None),
        "nuovi": len(dati.nuovi(noti)), "file": dati.elenco_file(noti),
        "regole": {"regole": imp["regole"], "testo": dati.testo_regole(), "idee": dati.IDEE, "max": dati.MAX_REGOLE,
                   "lunghezza": dati.MAX_LUNGHEZZA, "vietate": imp["vietate"],
                   "altre": sum(1 for v in imp["voci"] if dati.quaderno.viva(v)) - len(imp["regole"])},
        "registro": coda_file(DAL_VIVO, 80) if lavora and m.figlio else coda_file(REGISTRO, 60),
        "esame": leggi_json(ESAME, {}) or {}, "storico": (leggi_json(RISULTATI / "storico.json", []) or [])[-10:],
        "risultato": report.RISULTATO.exists(),
    }


def _apri(*args):
    if sys.platform == "darwin":
        subprocess.Popen(["/usr/bin/open", *map(str, args)])


def azione(m, nome, o):
    """(riuscita, messaggio per l'utente)."""
    if nome in ("addestra", "da_zero") and m.ostacolo():
        return False, m.ostacolo()["testo"]
    if nome == "addestra":
        if not m.nuovi() and not m.sospeso():
            return False, ("Non c'è niente di nuovo da imparare. Metti 👍 alle risposte buone della chat o carica dei video: "
                           "gli esempi arrivano da soli col cavo.")
        m.accoda("addestra", "Mac")
        return True, "Addestramento avviato."
    if nome == "da_zero":
        m.accoda("da_zero", "Mac")
        return True, "Riparto da vuoto, sul modello base, e imparo di nuovo i tuoi esempi."
    if nome == "esame":
        if not adattatori.attuale()["nome"]:
            return False, "Non c'è ancora un modello da provare: prima serve un addestramento coi tuoi esempi."
        m.accoda("esame", "Mac")
        return True, "Esame avviato: 3 video di prova."
    if nome == "indietro":
        if not adattatori.attuale()["precedente"]:
            return False, "Non c'è un modello precedente. Per usare il modello base, sull'iPhone: Impostazioni, Intelligenza artificiale, «Usa il modello base»."
        m.accoda("indietro", "Mac")
        return True, "Rimetto il modello di prima."
    if nome == "ferma":
        m.ferma()
        return True, "Mi fermo: riprende da dove era quando vuoi."
    if nome == "riprendi":
        m.riprendi()
        return True, "Riprendo."
    if nome == "regole":
        errore = dati.salva_regole(o.get("regole"), o.get("viste"))
        return not errore, errore or "Regole salvate: le uso dal prossimo addestramento e le copio nell'iPhone appena è collegato."
    if nome == "file":
        if str(o.get("nome")) not in [f.name for f in dati.file_dati() if not dati.di_controllo(f.name)]:
            return False, "File non trovato."
        dati.usa_file(str(o["nome"]), bool(o.get("usa")))
        return True, "Fatto."
    if nome == "copia":
        testo = report.scrivi_rapporto().read_text(encoding="utf-8")
        if sys.platform != "darwin":
            return False, "Copia disponibile solo su Mac."
        subprocess.run(["/usr/bin/pbcopy"], input=testo, text=True, env=dict(os.environ, LANG="it_IT.UTF-8"))
        return True, "Copiato: incollalo nella chat con Claude."
    if nome == "pacchetto":
        report.scrivi_rapporto()
        f = report.crea_pacchetto()
        _apri("-R", f)
        return True, f"Pronto: {f.name} ({f.stat().st_size / 2**20:.0f} MB). Trascinalo nella chat con Claude."
    if nome == "apri_dati":
        _apri(dati.DATI)
        return True, "Puoi aggiungere qui altri file .jsonl."
    if nome == "apri_cartella":
        _apri(HOME)
        return True, "Aperta nel Finder."
    return False, "Comando sconosciuto."


def crea_handler(m, porta):
    ospiti = (f"127.0.0.1:{porta}", f"localhost:{porta}")

    class H(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"
        timeout = 30

        def log_message(self, *a):
            pass

        def manda(self, codice, corpo, tipo="application/json"):
            if not isinstance(corpo, bytes):
                corpo = json.dumps(corpo, ensure_ascii=False).encode()
            self.send_response(codice)
            self.send_header("Content-Type", tipo + "; charset=utf-8")
            self.send_header("Content-Length", str(len(corpo)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Frame-Options", "DENY")
            self.end_headers()
            self.wfile.write(corpo)

        def fidato(self):
            if self.headers.get("Host", "") in ospiti:
                return True
            self.close_connection = True
            self.manda(403, {"errore": "host non valido"})
            return False

        def vivo(self):
            """Resta aperto finche' la pagina c'e'."""
            self.close_connection = True
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            pagine.entra()
            try:
                while not m.chiusura:
                    self.wfile.write(b": ci sono\n\n")
                    self.wfile.flush()
                    time.sleep(1)
            except OSError:
                pass
            finally:
                pagine.esce(time.time())

        def do_GET(self):
            if not self.fidato():
                return
            u = urlsplit(self.path)
            q = {k: v[0] for k, v in parse_qs(u.query).items()}
            try:
                if u.path == "/info":
                    return self.manda(200, {"programma": "CanaliAI PC", "versione": VERSIONE, "pid": os.getpid(), "si_chiude": m.chiusura})
                if u.path == "/gui/vivo":
                    return self.vivo()
                if u.path in ("/", "/gui"):
                    return self.manda(200, (HERE / "gui.html").read_bytes(), "text/html")
                if u.path == "/gui/stato":
                    return self.manda(200, stato(m))
                if u.path == "/gui/esempi":
                    da = int(q.get("da", "0")) if q.get("da", "0").isdigit() else 0
                    r = dati.mostra_esempi(q.get("nome", ""), da, 10, adattatori.imparati())
                    return self.manda(200, r) if r else self.manda(404, {"errore": "file non trovato"})
                self.manda(404, {"errore": "non trovato"})
            except (BrokenPipeError, ConnectionResetError):
                pass
            except Exception as e:  # noqa: BLE001
                self.manda(500, {"errore": f"{type(e).__name__}: {e}"})

        def do_POST(self):
            if not self.fidato():
                return
            n = int(self.headers.get("Content-Length") or 0) if (self.headers.get("Content-Length") or "0").isdigit() else -1
            origine = self.headers.get("Origin")
            if self.headers.get("X-CanaliAI-GUI") != "1" or (origine and origine not in ["http://" + x for x in ospiti]) or not 0 <= n <= 100_000:
                self.close_connection = True
                return self.manda(403, {"errore": "richiesta non valida"})
            corpo = self.rfile.read(n)
            if self.path == "/gui/ciao":
                pagine.ciao()
                return self.manda(200, {"ok": True})
            if not self.path.startswith("/gui/azione/"):
                return self.manda(404, {"errore": "non trovato"})
            try:
                o = json.loads(corpo or b"{}")
                ok, msg = azione(m, self.path.rsplit("/", 1)[-1], o if isinstance(o, dict) else {})
            except Exception as e:  # noqa: BLE001
                ok, msg = False, f"Non riuscito: {e}"
            self.manda(200, {"ok": ok, "messaggio": msg})
    return H


def avvia_server(m, porta):
    ThreadingHTTPServer.daemon_threads = True
    for prova in range(20):
        try:
            s = ThreadingHTTPServer(("127.0.0.1", porta), crea_handler(m, porta))
            break
        except OSError as e:      # la porta si libera pochi secondi dopo la chiusura della versione di prima
            if prova == 19:
                raise SystemExit(f"La porta {porta} è occupata da un altro programma: riavvia il Mac.") from e
            time.sleep(1)
    threading.Thread(target=s.serve_forever, daemon=True).start()
    return s
