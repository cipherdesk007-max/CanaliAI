#!/usr/bin/env python3
"""La finestra di YT Manager AI per Mac: accende il motore, ne mostra la pagina e, quando si chiude, ferma tutto.

Il motore e' figlio di questa finestra e ne tiene in mano un tubo: comunque finisca la finestra (pulsante rosso, Cmd+Q, Terminale chiuso, Mac
spento, kill -9) il tubo si chiude e il motore si spegne, coi suoi processi (figli.py). Se invece cade il motore, la finestra lo riaccende.
"""
import json, os, signal, subprocess, sys, threading, time, urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
HOME = Path(os.environ.get("CANALIAI_HOME", Path.home() / "CanaliAI-PC"))
PORTA = int(os.environ.get("CANALIAI_PORTA", "8765"))
MOTORE = os.environ.get("CANALIAI_MOTORE", str(HERE / "motore.py"))
SERVIZIO = "com.canaliai.usb"            # fino alla 4.0 il motore lo teneva sempre acceso macOS: non piu'
PAZIENZA = 15                            # secondi: il motore si chiude da solo in 12 al massimo
CADUTE = 5                               # accensioni andate male di fila prima di lasciar perdere
ATTESA_HTML = """<body style="font:16px -apple-system,sans-serif;display:grid;place-items:center;height:90vh;background:#f5f4f1;color:#333">
<div style="text-align:center;max-width:26em"><p>%s</p></div></body>"""


def info():
    """Quello che dice di se' il motore acceso, o None."""
    try:
        apri = urllib.request.build_opener(urllib.request.ProxyHandler({}))   # mai passare da un proxy per 127.0.0.1
        with apri.open(f"http://127.0.0.1:{PORTA}/info", timeout=2) as r:
            o = json.load(r)
            return o if o.get("programma") == "CanaliAI PC" else None
    except (OSError, ValueError):
        return None


def togli_servizio():
    """Il servizio di prima ripartirebbe da solo all'accesso, senza finestra: si spegne e si toglie."""
    plist = Path.home() / "Library" / "LaunchAgents" / f"{SERVIZIO}.plist"
    if sys.platform == "darwin" and plist.exists():
        subprocess.run(["launchctl", "bootout", f"gui/{os.getuid()}/{SERVIZIO}"], capture_output=True)
        plist.unlink(missing_ok=True)


class Motore:
    """Il motore acceso da questa finestra."""

    def __init__(self, scheda=False, finito=lambda: None):
        self.p, self.fine, self.finito, self.blocco = None, False, finito, threading.Lock()
        self.env = dict(os.environ, CANALIAI_FINESTRA="1", CANALIAI_PAGINA="1" if scheda else "0")
        self.filo = threading.Thread(target=self._tieni, daemon=True)
        self.filo.start()

    def _accendi(self):
        with self.blocco:
            if self.fine:
                return None
            (HOME / "risultati").mkdir(parents=True, exist_ok=True)
            with open(HOME / "risultati" / "servizio-errori.txt", "w") as err:
                self.p = subprocess.Popen([sys.executable, "-u", MOTORE], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=err, cwd=str(Path(MOTORE).parent), env=self.env, start_new_session=True)
            return self.p

    def _tieni(self):
        """Lo riaccende se cade. Se si e' chiuso bene da solo (la scheda del browser, o l'installazione di una versione nuova) si chiude anche la finestra."""
        cadute = 0
        while cadute < CADUTE and (p := self._accendi()):
            t = time.time()
            if p.wait() == 0:
                break
            cadute = cadute + 1 if time.time() - t < 60 else 1
            time.sleep(min(10, 2 * cadute))
        if not self.fine and cadute < CADUTE:
            self.finito()

    def chiudi(self):
        """Torna quando il motore, e tutto quello che aveva avviato, e' fermo."""
        with self.blocco:
            self.fine = True
            p = self.p
        if not p or p.poll() is not None:
            return
        try:
            p.stdin.close()                       # il segnale: il motore ferma i suoi figli ed esce
        except OSError:
            pass
        try:
            p.wait(PAZIENZA)
        except subprocess.TimeoutExpired:         # bloccato: si spegne lui, e i figli li ferma il suo guardiano
            p.kill()
            p.wait()


def aspetta(m, dillo=lambda testo: None):
    """Che il motore risponda. La prima volta toglie le cose vecchie e ci puo' mettere minuti: finche' e' vivo si aspetta, fino a un quarto d'ora."""
    nato, detto = time.time(), False
    while time.time() - nato < (900 if m and m.p and m.p.poll() is None else 60):
        if info():
            return True
        if not detto and time.time() - nato > 30:
            detto = True
            dillo("Sto togliendo le cose vecchie: ci vuole qualche minuto, una volta sola…")
        time.sleep(0.5)
    return False


def main():
    url = f"http://127.0.0.1:{PORTA}/gui"
    signal.signal(signal.SIGINT, signal.SIG_DFL)      # con la finestra aperta Python non riesce ad ascoltarlo: si esce e il tubo si chiude
    togli_servizio()
    fine = time.time() + PAZIENZA + 5                 # appena chiusa e riaperta: si lascia finire quella di prima
    while (i := info()) and i.get("si_chiude") and time.time() < fine:
        time.sleep(0.3)
    ospite = bool(i and not i.get("si_chiude"))       # c'e' gia' un'altra finestra, ed e' sua: questa mostra e basta
    try:
        import webview
    except ImportError:                               # senza pywebview la finestra e' una scheda del browser: la segue gui.py
        fatto = threading.Event()
        m = None if ospite else Motore(True, fatto.set)
        if aspetta(m) and sys.platform == "darwin":
            subprocess.run(["open", url])
        if m:
            signal.signal(signal.SIGTERM, lambda *_: fatto.set())
            while m.filo.is_alive() and not fatto.wait(1):
                pass
            m.chiudi()
        return
    w = webview.create_window("YT Manager AI", html=ATTESA_HTML % "Avvio YT Manager AI…", width=1080, height=800, min_size=(760, 560))
    m = None if ospite else Motore(finito=w.destroy)

    def carica():
        if aspetta(m, lambda t: w.load_html(ATTESA_HTML % t)):
            w.load_url(url)
        else:
            w.load_html(ATTESA_HTML % "Il programma non parte. Apri di nuovo CanaliAI-PC.command: ripara tutto da solo.")
    try:
        webview.start(carica)
    finally:
        if m:
            m.chiudi()


if __name__ == "__main__":
    main()
