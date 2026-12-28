"""I testi scritti dal Mac con un modello piu' grande di quello del telefono: Qwen3.5 4B o 9B con llama.cpp.

llama-server ascolta su un file socket nella cartella del programma (permessi 0700), non su una porta: non e' un servizio di rete.
Istruzioni, domande e controlli sulle risposte sono quelli dell'app: qui arriva la domanda gia' scritta e torna la risposta cosi' com'e'.
"""
import http.client, json, os, shutil, socket, subprocess, threading, time

import figli
from comune import HOME, RISULTATI, leggi_json, log, scrivi_json
from . import pezzi



class Llama:
    """Il motore: un programma che risponde come OpenAI su un file socket. Per cambiarlo basta un'altra classe cosi' e una voce in MOTORI.
    (Colibri' valutato a dicembre 2026: niente versione pronta per Mac Intel, andrebbe compilato, e ascolta su una porta. Vedi AGGANCI.md.)"""

    @staticmethod
    def programma():
        return pezzi.llama()

    @staticmethod
    def comando(programma, modello, via, fili):
        return [programma, "-m", str(modello), "--host", via, "-t", str(fili), "-c", str(CONTESTO), "-np", "1", "--jinja", "--no-webui", "--offline"]


MOTORI = {"llama": Llama}
MODELLI = {   # memoria = GB liberi che servono per caricarlo senza usare il disco; dal piu' piccolo al piu' bravo
    "testo4b": {"nome": "Qwen3.5 4B", "memoria": 4.2, "motore": "llama"},
    "testo9b": {"nome": "Qwen3.5 9B", "memoria": 7.5, "motore": "llama"},
}
PROVA = {"system": "Sei lo sceneggiatore di un canale YouTube italiano di divulgazione. Rispondi solo con JSON valido, senza altro testo. " * 6,
         "prompt": "Argomento: perche' il cielo e' blu. Scrivi 6 frasi brevi da leggere ad alta voce, la prima e' un gancio. Formato: {\"lines\": [\"...\"]}",
         "massimo": 220, "temperatura": 0.0}
PAZIENZA = 75              # secondi per la domanda di prova: il modello piu' bravo che ci sta diventa quello di partenza
CONTESTO = 8192
RIPOSO = 180               # secondi senza domande prima di liberare la memoria
SCELTA = HOME / "studio" / "testo.json"        # {"modello": scelto a mano, "misure": {nome: {"caratteri_s", "secondi"}}}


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

    # ---- scelta

    def scelto(self):
        """Quello scelto nella finestra; se no il piu' bravo che nella prova e' stato abbastanza svelto; se no il piu' piccolo."""
        pronti = [m for m in MODELLI if pezzi.pronto(m)]
        s = (leggi_json(SCELTA, {}) or {}).get("modello")
        if s in pronti:
            return s
        svelti = [m for m in pronti if (self.misure().get(m) or {}).get("secondi", 1e9) <= PAZIENZA]
        return (svelti or pronti[:1] or [None])[-1]

    def scegli(self, m):
        scrivi_json(SCELTA, dict(leggi_json(SCELTA, {}) or {}, modello=m))
        self.ferma()

    def misure(self):
        return (leggi_json(SCELTA, {}) or {}).get("misure") or {}

    def da_misurare(self):
        """I modelli pronti mai provati su questo Mac."""
        return [m for m in MODELLI if MOTORI[MODELLI[m]["motore"]].programma() and pezzi.pronto(m) and m not in self.misure()
                and ram_libera() >= MODELLI[m]["memoria"]]

    def misura(self, annulla=lambda: False):
        """Una domanda tipo a ogni modello mai provato: caratteri al secondo, lettura della domanda compresa."""
        for m in self.da_misurare():
            self.avvia(annulla, m)
            t = time.time()
            testo, _ = self.chiedi(PROVA, annulla=annulla, modello=m)
            sec = max(0.1, time.time() - t)
            s = leggi_json(SCELTA, {}) or {}
            scrivi_json(SCELTA, dict(s, misure=dict(s.get("misure") or {}, **{m: {"caratteri_s": round(len(testo) / sec, 1), "secondi": round(sec, 1)}})))
            log(f"testi: {MODELLI[m]['nome']} risponde alla domanda di prova in {sec:.0f} secondi")
        self.ferma()

    def stato(self):
        """(pronto, motivo)"""
        m = self.scelto()
        if not m:
            return False, "manca il modello per i testi"
        if not MOTORI[MODELLI[m]["motore"]].programma():
            return False, "manca il programma per i testi"
        if self.caricato != m and ram_libera() < MODELLI[m]["memoria"]:
            return False, "memoria del Mac piena"
        return True, None

    # ---- processo

    def avvia(self, annulla=lambda: False, modello=None):
        ok, motivo = self.stato()
        if not ok:
            raise NonDisponibile(motivo)
        m = modello or self.scelto()
        motore = MOTORI[MODELLI[m]["motore"]]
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
            self.p = figli.avvia(motore.comando(motore.programma(), pezzi.dove(m) / "modello.gguf", self.via, fili), stdin=subprocess.DEVNULL, stdout=reg, stderr=subprocess.STDOUT)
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

    def chiedi(self, t, su_parole=lambda n: None, annulla=lambda: False, modello=None):
        """La risposta del modello. `su_parole` riceve quante parti ha scritto finora. `t["schema"]` (facoltativo): la risposta e' JSON fatto cosi'."""
        m = self.avvia(annulla, modello)
        corpo = {"messages": [{"role": "system", "content": t["system"]}, {"role": "user", "content": t["prompt"]}], "temperature": t["temperatura"],
                 "max_tokens": t["massimo"], "stream": True, "chat_template_kwargs": {"enable_thinking": False}}
        if t.get("schema"):
            corpo["response_format"] = {"type": "json_schema", "json_schema": {"name": "risposta", "strict": True, "schema": t["schema"]}}
        c, out, n, finita = _Unix(self.via, 600), [], 0, threading.Event()

        def guardia():
            """Mentre il modello legge la domanda non arriva niente per decine di secondi: chi annulla non deve aspettare. Chiusa la linea, si ferma anche lui."""
            while not finita.wait(0.3):
                if annulla():
                    try:
                        linea.shutdown(socket.SHUT_RDWR)
                    except OSError:
                        pass                          # gia' chiusa
                    return
        try:
            c.connect()
            linea = c.sock                            # http.client puo' staccarla da `c` appena arrivano le intestazioni
            threading.Thread(target=guardia, daemon=True).start()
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
                for s in o.get("choices", []):
                    if x := (s.get("delta") or {}).get("content"):
                        out.append(x)
                        n += 1
                        su_parole(n)
            if annulla():
                raise NonDisponibile("annullato")
        except (OSError, http.client.HTTPException, ValueError) as e:
            if annulla():
                raise NonDisponibile("annullato") from e
            self.ferma()
            raise RuntimeError(f"il modello per i testi si e' chiuso ({type(e).__name__})") from e
        finally:
            finita.set()
            c.close()
            self.usato = time.time()
        return "".join(out), MODELLI[m]["nome"]

    def ferma(self):
        p, self.p, self.caricato = self.p, None, None
        if p:
            figli.ferma(p)
        if self.via:
            shutil.rmtree(os.path.dirname(self.via), ignore_errors=True)
            self.via = None

    def riposa(self):
        if self.caricato and time.time() - self.usato > RIPOSO:
            self.ferma()
