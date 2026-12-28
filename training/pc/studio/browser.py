"""Chrome senza finestra, comandato con due tubi (--remote-debugging-pipe): nessuna porta aperta, nessun accesso alla rete.

Le pagine vivono all'indirizzo inventato https://canaliai.invalid/: ogni richiesta la risponde questo modulo dai file che conosce,
tutto il resto viene rifiutato.
"""
import base64, fcntl, itertools, json, os, queue, shutil, subprocess, sys, tempfile, threading, time
from pathlib import Path

from comune import HOME

ORIGINE = "https://canaliai.invalid/"
MAC = ["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "~/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
       "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge", "/Applications/Brave Browser.app/Contents/MacOS/Brave Browser",
       "/Applications/Chromium.app/Contents/MacOS/Chromium"]
TIPI = {".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".json": "application/json", ".wasm": "application/wasm", ".glb": "model/gltf-binary",
        ".png": "image/png", ".jpg": "image/jpeg", ".webp": "image/webp", ".svg": "image/svg+xml", ".woff2": "font/woff2"}


def trova():
    """Il Chrome da usare: quello del Mac o quello scaricato dal programma. None se manca."""
    from . import pezzi
    for p in [os.environ.get("CANALIAI_CHROME", ""), *MAC, str(pezzi.CARTELLA / "chrome/chrome-mac-x64/Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing")]:
        p = os.path.expanduser(p)
        if p and os.access(p, os.X_OK) and os.path.isfile(p):
            return p
    return None


class ErroreBrowser(RuntimeError):
    pass


class Browser:
    def __init__(self, eseguibile=None):
        eseguibile = eseguibile or trova()
        if not eseguibile:
            raise ErroreBrowser("Manca Google Chrome: serve per disegnare i video.")
        casa = HOME / "studio" / "chrome"                 # nella nostra cartella: da questo si riconosce un Chrome nostro (figli.py), mai quello della persona
        casa.mkdir(parents=True, exist_ok=True)
        self.profilo = tempfile.mkdtemp(prefix="p-", dir=casa)
        r1, w1 = os.pipe()   # noi -> Chrome (il suo 3)
        r2, w2 = os.pipe()   # Chrome -> noi (il suo 4)
        alto = [fcntl.fcntl(fd, fcntl.F_DUPFD_CLOEXEC, 20) for fd in (r1, w2)]
        os.close(r1), os.close(w2)
        grafica = ["--use-angle=metal"] if sys.platform == "darwin" else ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--no-sandbox"]
        cmd = [eseguibile, "--headless=new", "--remote-debugging-pipe", f"--user-data-dir={self.profilo}", "--no-first-run",
               "--no-default-browser-check", "--disable-background-networking", "--disable-component-update", "--disable-sync", "--disable-extensions",
               "--disable-default-apps", "--disable-breakpad", "--metrics-recording-only", "--use-mock-keychain", "--password-store=basic", "--mute-audio",
               "--hide-scrollbars", "--force-color-profile=srgb", "--disable-background-timer-throttling", "--disable-renderer-backgrounding",
               "--disable-backgrounding-occluded-windows", "--disable-gpu-watchdog", "--ignore-gpu-blocklist", "--force_high_performance_gpu",
               "--proxy-server=127.0.0.1:9", "--host-resolver-rules=MAP * ~NOTFOUND", *grafica, "about:blank"]
        # un piccolo Python mette i tubi ai numeri 3 e 4 e poi diventa Chrome (preexec_fn non e' sicuro con i thread)
        avvio = "import os,sys;a,b=map(int,sys.argv[1:3]);os.dup2(a,3);os.dup2(b,4);os.closerange(20,64);os.execv(sys.argv[3],sys.argv[3:])"
        self.p = subprocess.Popen([sys.executable, "-I", "-c", avvio, str(alto[0]), str(alto[1]), *cmd], pass_fds=alto,
                                  stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for fd in alto:
            os.close(fd)
        self.w, self.r = os.fdopen(w1, "wb", 0), os.fdopen(r2, "rb", 0)
        self.n, self.attese, self.pagine, self.blocco, self.chiuso = itertools.count(1), {}, {}, threading.Lock(), False
        threading.Thread(target=self._leggi, daemon=True).start()

    def _leggi(self):
        parti = []
        try:
            while pezzo := self.r.read(1 << 20):
                *interi, resto = pezzo.split(b"\0")
                for x in interi:
                    parti.append(x)
                    m, parti = json.loads(b"".join(parti)), []
                    if "id" in m:
                        q = self.attese.pop(m["id"], None)
                        if q:
                            q.put(m)
                    elif (p := self.pagine.get(m.get("sessionId"))) is not None:
                        p._evento(m["method"], m["params"])
                if resto:
                    parti.append(resto)
        except (OSError, ValueError):
            pass
        self.chiuso = True
        for q in list(self.attese.values()) + [p.fine for p in self.pagine.values()]:
            q.put(None)

    def spedisci(self, metodo, sessione=None, **p):
        """Manda un comando senza aspettare; restituisce la coda in cui arrivera' la risposta."""
        i, q = next(self.n), queue.Queue()
        self.attese[i] = q
        m = {"id": i, "method": metodo, "params": p}
        if sessione:
            m["sessionId"] = sessione
        dati = json.dumps(m).encode() + b"\0"
        try:
            with self.blocco:
                vista = memoryview(dati)
                while vista:
                    vista = vista[self.w.write(vista):]
        except (OSError, ValueError) as e:
            raise ErroreBrowser("Chrome si e' chiuso") from e
        return q

    def chiama(self, metodo, sessione=None, attesa=60, **p):
        q = self.spedisci(metodo, sessione, **p)
        try:
            r = q.get(timeout=attesa)
        except queue.Empty:
            raise ErroreBrowser(f"Chrome non risponde ({metodo})") from None
        if r is None or self.chiuso and "error" not in r and "result" not in r:
            raise ErroreBrowser("Chrome si e' chiuso")
        if "error" in r:
            raise ErroreBrowser(f"{metodo}: {r['error'].get('message')}")
        return r["result"]

    def pagina(self, w, h, scala=1, file=None, prima=""):
        return Pagina(self, w, h, scala, file or {}, prima)

    def chiudi(self):
        try:
            self.chiama("Browser.close", attesa=5)
        except (ErroreBrowser, OSError):
            pass
        for f in (self.w, ):
            try:
                f.close()
            except OSError:
                pass
        try:
            self.p.wait(5)
        except subprocess.TimeoutExpired:
            self.p.kill()
            self.p.wait()
        for _ in range(5):    # i processi aiutanti di Chrome possono scrivere ancora per un attimo
            shutil.rmtree(self.profilo, ignore_errors=True)
            if not os.path.exists(self.profilo):
                break
            time.sleep(0.3)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.chiudi()


class Pagina:
    """`file`: {nome: Path o bytes} serviti alla pagina. `ricevi(tipo, messaggio)` riceve quello che la pagina manda con __canaliai."""

    def __init__(self, b, w, h, scala, file, prima):
        self.b, self.file, self.ricevi, self.errori, self.fine = b, file, None, [], queue.Queue()
        t = b.chiama("Target.createTarget", url="about:blank")["targetId"]
        self.s = b.chiama("Target.attachToTarget", targetId=t, flatten=True)["sessionId"]
        b.pagine[self.s] = self
        self.chiama("Runtime.enable"), self.chiama("Page.enable")
        self.chiama("Runtime.addBinding", name="__canaliai")
        self.chiama("Fetch.enable", patterns=[{"urlPattern": "*"}])
        self.chiama("Emulation.setDeviceMetricsOverride", width=w, height=h, deviceScaleFactor=scala, mobile=False)
        if prima:
            self.chiama("Page.addScriptToEvaluateOnNewDocument", source=prima)

    def chiama(self, metodo, attesa=60, **p):
        return self.b.chiama(metodo, self.s, attesa, **p)

    def _evento(self, nome, p):
        if nome == "Runtime.bindingCalled":
            m = json.loads(p["payload"])
            if self.ricevi:
                self.ricevi(m.pop("tipo"), m)
        elif nome == "Fetch.requestPaused":
            url = p["request"]["url"].split("?")[0]
            corpo = self.file.get(url[len(ORIGINE):]) if url.startswith(ORIGINE) else None
            try:
                if corpo is None:
                    self.b.spedisci("Fetch.failRequest", self.s, requestId=p["requestId"], errorReason="AccessDenied")
                else:
                    corpo = corpo if isinstance(corpo, bytes) else Path(corpo).read_bytes()
                    self.b.spedisci("Fetch.fulfillRequest", self.s, requestId=p["requestId"], responseCode=200, body=base64.b64encode(corpo).decode(),
                                    responseHeaders=[{"name": "Content-Type", "value": TIPI.get(os.path.splitext(url)[1], "application/octet-stream")},
                                                     {"name": "Cache-Control", "value": "no-store"}])
            except (ErroreBrowser, OSError):
                pass
        elif nome == "Runtime.exceptionThrown":
            d = p["exceptionDetails"]
            self.errori.append((d.get("exception") or {}).get("description") or d.get("text", "errore"))
        elif nome == "Inspector.targetCrashed":
            self.fine.put("la pagina si e' chiusa")

    def vai(self, nome="index.html"):
        r = self.chiama("Page.navigate", url=ORIGINE + nome)
        if r.get("errorText"):
            raise ErroreBrowser(f"pagina non caricata: {r['errorText']}")

    def esegui(self, js, attesa=60, silenzio=None):
        """Valuta `js` (anche una promessa). Se `silenzio` secondi passano senza notizie dalla pagina, si considera bloccata."""
        q = self.b.spedisci("Runtime.evaluate", self.s, expression=js, awaitPromise=True, returnByValue=True)
        self.vivo = time.monotonic()
        fine = time.monotonic() + attesa
        while True:
            try:
                r = q.get(timeout=0.5)
                break
            except queue.Empty:
                if not self.fine.empty():
                    raise ErroreBrowser(self.fine.get() or "Chrome si e' chiuso") from None
                ora = time.monotonic()
                if (silenzio and ora - self.vivo > silenzio) or (not silenzio and ora > fine):
                    raise ErroreBrowser("la pagina non risponde") from None
        if r is None:
            raise ErroreBrowser("Chrome si e' chiuso")
        if "error" in r:
            raise ErroreBrowser(r["error"].get("message", "errore"))
        r = r["result"]
        if "exceptionDetails" in r:
            d = r["exceptionDetails"]
            raise ErroreBrowser(((d.get("exception") or {}).get("description") or d.get("text", "errore")).split("\n")[0][:300])
        return r["result"].get("value")

    def chiudi(self):
        try:
            self.chiama("Page.close", attesa=10)
        except ErroreBrowser:
            pass
        self.b.pagine.pop(self.s, None)
