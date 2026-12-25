"""I testi scritti dal Mac con un modello piu' grande di quello del telefono: Qwen3.5 4B o 9B con llama.cpp.

llama-server ascolta su un file socket nella cartella del programma (permessi 0700), non su una porta: non e' un servizio di rete.
Istruzioni, domande e controlli sulle risposte sono quelli dell'app: qui arriva la domanda gia' scritta e torna la risposta cosi' com'e'.
"""
import http.client, json, os, shutil, signal, socket, subprocess, time

from comune import HOME, RISULTATI, leggi_json, log, scrivi_json
from . import pezzi

MODELLI = {   # memoria = GB liberi che servono per caricarlo senza usare il disco
    "testo4b": {"nome": "Qwen3.5 4B", "memoria": 4.2},
    "testo9b": {"nome": "Qwen3.5 9B", "memoria": 7.5},
}
CONTESTO = 8192
RIPOSO = 180               # secondi senza domande prima di liberare la memoria
SCELTA = HOME / "studio" / "testo.json"        # {"modello", "velocita": {nome: parole al secondo}}


class NonDisponibile(RuntimeError):
    pass


class _Unix(http.client.HTTPConnection):
    def __init__(self, via, attesa):
        super().__init__("localhost", timeout=attesa)
        self.via = via

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(self.timeout)
        self.sock.connect(self.via)


def ram_libera():
    import psutil
    return psutil.virtual_memory().available / 1e9


class Testi:
    def __init__(self):
        self.p, self.caricato, self.usato, self.via = None, None, 0.0, None
        self.pid = HOME / "studio" / "llama.pid"

    # ---- scelta

    def scelto(self):
        """Il modello da usare: quello scelto nella finestra se c'e', altrimenti il primo scaricato."""
        s = (leggi_json(SCELTA, {}) or {}).get("modello")
        return next((m for m in (s, "testo4b", "testo9b") if m in MODELLI and pezzi.pronto(m)), None)

    def scegli(self, m):
        scrivi_json(SCELTA, dict(leggi_json(SCELTA, {}) or {}, modello=m))
        self.ferma()

    def velocita(self, m=None):
        return ((leggi_json(SCELTA, {}) or {}).get("velocita") or {}).get(m or self.scelto())

    def stato(self):
        """(pronto, motivo)"""
        if not pezzi.llama():
            return False, "manca il programma per i testi"
        m = self.scelto()
        if not m:
            return False, "manca il modello per i testi"
        if self.caricato != m and ram_libera() < MODELLI[m]["memoria"]:
            return False, "memoria del Mac piena"
        return True, None

    # ---- processo

    def pulisci_orfano(self):
        """Se il programma si era chiuso di colpo, llama-server puo' essere rimasto acceso: si ferma solo il nostro."""
        import psutil
        try:
            p = psutil.Process(int(self.pid.read_text()))
            if "llama-server" in " ".join(p.cmdline()) and str(HOME) in " ".join(p.cmdline()):
                p.kill()
        except (OSError, ValueError, psutil.Error):
            pass
        self.pid.unlink(missing_ok=True)

    def avvia(self, annulla=lambda: False):
        ok, motivo = self.stato()
        if not ok:
            raise NonDisponibile(motivo)
        m = self.scelto()
        if self.p and self.p.poll() is None and self.caricato == m:
            return m
        self.ferma()
        d = HOME / "studio" / "s"
        shutil.rmtree(d, ignore_errors=True)
        d.mkdir(parents=True, mode=0o700)
        self.via = str(d / "t.sock")
        if len(self.via.encode()) > 100:         # macOS accetta al massimo 104 byte
            import tempfile
            self.via = os.path.join(tempfile.mkdtemp(prefix="cai-", dir="/tmp"), "t.sock")
        import psutil
        fili = psutil.cpu_count(logical=False) or 4
        RISULTATI.mkdir(parents=True, exist_ok=True)
        with open(RISULTATI / "testi.txt", "w") as reg:
            self.p = subprocess.Popen([pezzi.llama(), "-m", str(pezzi.dove(m) / "modello.gguf"), "--host", self.via, "-t", str(fili), "-c", str(CONTESTO), "-np", "1",
                                       "--jinja", "--no-webui", "--offline"], stdin=subprocess.DEVNULL, stdout=reg, stderr=subprocess.STDOUT, start_new_session=True)
        self.pid.write_text(str(self.p.pid))
        fine = time.time() + 180
        while time.time() < fine:
            if self.p.poll() is not None or annulla():
                break
            try:
                if self._chiama("GET", "/health", attesa=5)[0] == 200:
                    self.caricato, self.usato = m, time.time()
                    log(f"testi: {MODELLI[m]['nome']} caricato")
                    return m
            except OSError:
                pass
            time.sleep(0.3)
        self.ferma()
        raise NonDisponibile("il modello per i testi non parte (vedi risultati/testi.txt)")

    def _chiama(self, metodo, via, corpo=None, attesa=60):
        c = _Unix(self.via, attesa)
        try:
            c.request(metodo, via, json.dumps(corpo) if corpo else None, {"Content-Type": "application/json"})
            r = c.getresponse()
            return r.status, r.read()
        finally:
            c.close()

    def chiedi(self, t, su_parole=lambda n: None, annulla=lambda: False):
        """La risposta del modello. `su_parole` riceve quante parti ha scritto finora."""
        m = self.avvia(annulla)
        corpo = {"messages": [{"role": "system", "content": t["system"]}, {"role": "user", "content": t["prompt"]}], "temperature": t["temperatura"],
                 "max_tokens": t["massimo"], "stream": True, "chat_template_kwargs": {"enable_thinking": False}, "timings_per_token": False}
        c, out, n, tempi = _Unix(self.via, 600), [], 0, None
        try:
            c.request("POST", "/v1/chat/completions", json.dumps(corpo), {"Content-Type": "application/json"})
            r = c.getresponse()
            if r.status != 200:
                raise RuntimeError("il modello ha rifiutato la domanda: " + r.read(300).decode("utf-8", "replace"))
            while riga := r.readline():
                if annulla():
                    raise NonDisponibile("annullato")
                if not riga.startswith(b"data: ") or b"[DONE]" in riga:
                    continue
                o = json.loads(riga[6:])
                if "error" in o:
                    raise RuntimeError(str(o["error"].get("message", "errore"))[:200])
                tempi = o.get("timings") or tempi
                for s in o.get("choices", []):
                    if x := (s.get("delta") or {}).get("content"):
                        out.append(x)
                        n += 1
                        su_parole(n)
        except (OSError, http.client.HTTPException, ValueError) as e:
            self.ferma()
            raise RuntimeError(f"il modello per i testi si e' chiuso ({type(e).__name__})") from e
        finally:
            c.close()
            self.usato = time.time()
        if tempi and tempi.get("predicted_per_second"):
            s = leggi_json(SCELTA, {}) or {}
            scrivi_json(SCELTA, dict(s, velocita=dict(s.get("velocita") or {}, **{m: round(tempi["predicted_per_second"], 1)})))
        return "".join(out), MODELLI[m]["nome"]

    def ferma(self):
        p, self.p, self.caricato = self.p, None, None
        if p and p.poll() is None:
            for s in (signal.SIGTERM, signal.SIGKILL):
                try:
                    os.killpg(p.pid, s)
                    p.wait(8)
                    break
                except (ProcessLookupError, subprocess.TimeoutExpired):
                    continue
        self.pid.unlink(missing_ok=True)
        if self.via:
            shutil.rmtree(os.path.dirname(self.via), ignore_errors=True)
            self.via = None

    def riposa(self):
        if self.caricato and time.time() - self.usato > RIPOSO:
            self.ferma()
