"""CanaliAI PC: la finestra dell'app sul Mac (al posto del Terminale).

Mostra iPhone collegato, modello, avanzamento del training dal vivo (passo, loss, tempo che manca) chiunque
stia addestrando (questa app, il servizio del cavo USB o il Wi-Fi), il codice per l'iPhone e il file risultato
da mandare a Claude. La pagina e' servita dallo stesso server di canaliai_pc.py su /gui, solo per questo Mac.
La finestra e' una WebView di macOS (pywebview); se non parte si apre la stessa pagina nel browser.
"""
import asyncio, json, os, subprocess, sys, threading, time
from pathlib import Path

import canaliai_pc as pc

HOME = pc.HOME
RES = HOME / "risultati"
PLIST = Path.home() / "Library" / "LaunchAgents" / "com.canaliai.usb.plist"
_phone = {"collegato": False, "nome": "", "controllato": 0.0}
_jobs = {}   # azioni lunghe avviate dalla finestra: nome -> {"stato", "righe"}


# ------------------------------------------------------------------ iPhone via USB (solo "c'e' o no": niente abbinamento)

def _watch_phone():
    while True:
        try:
            from pymobiledevice3.usbmux import list_devices
            devs = asyncio.run(list_devices())
            usb = [d for d in devs if str(getattr(d, "connection_type", "USB")).upper().startswith("USB")]
            _phone["collegato"] = bool(usb)
        except Exception:  # noqa: BLE001 - pymobiledevice3 mancante o usbmuxd assente
            _phone["collegato"] = None
        try:  # il nome lo scrive il servizio USB quando si collega
            info = json.loads((HOME / "iphone.json").read_text())
            _phone["nome"] = info.get("nome", "")
        except (OSError, ValueError):
            pass
        _phone["controllato"] = time.time()
        time.sleep(6)


def start_phone_watch():
    threading.Thread(target=_watch_phone, daemon=True).start()


# ------------------------------------------------------------------ stato per la pagina

def _tail(path, n):
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return [l.rstrip("\n") for l in fh.readlines()[-n:]]
    except OSError:
        return []


def _service_on():
    if sys.platform != "darwin":
        return None
    try:
        out = subprocess.run(["launchctl", "list"], capture_output=True, text=True, timeout=5).stdout
        return "com.canaliai.usb" in out
    except Exception:  # noqa: BLE001
        return None


def _lock_held():
    return pc.lock_held()


def state(app):
    st = pc.read_status()
    st.pop("pid", None)
    training = _lock_held() or app.trainer.state in ("running", "converting")
    meta = {}
    try:
        meta = json.loads((pc.TRAINED / "canaliai.json").read_text())
    except (OSError, ValueError):
        pass
    exam = {}
    try:
        exam = json.loads((RES / "esame.json").read_text())
    except (OSError, ValueError):
        pass
    try:
        hist = json.loads((RES / "storico.json").read_text())[-8:]
    except (OSError, ValueError):
        hist = []
    res_file = RES / "ultimo-risultato.txt"
    risultato = res_file.read_text(encoding="utf-8")[:6000] if res_file.exists() else ""
    risultato_ora = time.strftime("%d/%m %H:%M", time.localtime(res_file.stat().st_mtime)) if res_file.exists() else ""
    log = _tail(pc.LIVE, 60) if training or not app.trainer.lines else app.trainer.lines[-60:]
    return {
        "mac": pc.socket.gethostname(), "codice": app.code, "indirizzo": f"http://{pc.lan_ip()}:{app.port}",
        "iphone": {"collegato": _phone["collegato"], "nome": _phone["nome"]},
        "servizio_usb": _service_on(),
        "modello": {"pronto": pc.TRAINED.exists(), "iphone_pronto": bool(pc.phone_files()),
                    "esempi": meta.get("examples"), "loss": meta.get("valid_loss"), "data": meta.get("date"),
                    "base": meta.get("base") or app.trainer.base},
        "dati": {"esempi": pc.count_examples(), "nuovi": len(pc.new_lines()) if pc.TRAINED.exists() else pc.count_examples()},
        "training": {"attivo": training, **st},
        "registro": log,
        "esame": {"voto": exam.get("score"), "data": exam.get("date"),
                  "video": [{"argomento": v.get("topic"), "ok": bool(v.get("writer_ok") and v.get("director_ok")),
                             "secondi": v.get("secs"),
                             "problemi": ((v.get("writer_errors") or []) + (v.get("director_errors") or []))[:3]}
                            for v in exam.get("videos", [])]},
        "storico": hist,
        "risultato": risultato, "risultato_ora": risultato_ora,
        "pacchetto": next((str(p) for p in (Path.home() / "Desktop" / "CanaliAI-per-Claude.zip", HOME / "CanaliAI-per-Claude.zip") if p.exists()), ""),
        "azioni": {k: {"stato": v["stato"], "righe": v["righe"][-12:]} for k, v in _jobs.items()},
    }


# ------------------------------------------------------------------ azioni dei pulsanti

def _job(name, cmd):
    if _jobs.get(name, {}).get("stato") == "in corso":
        return "gia' in corso"
    job = _jobs[name] = {"stato": "in corso", "righe": []}

    def run():
        try:
            p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1, cwd=str(pc.HERE))
            for line in p.stdout:
                job["righe"].append(line.rstrip())
                job["righe"] = job["righe"][-200:]
            job["stato"] = "fatto" if p.wait() == 0 else "errore"
        except Exception as e:  # noqa: BLE001
            job["righe"].append(str(e))
            job["stato"] = "errore"
    threading.Thread(target=run, daemon=True).start()
    return "avviato"


def action(app, name, opts):
    if name in ("addestra", "da_zero"):
        if _lock_held():
            return {"ok": False, "messaggio": "Sta gia' addestrando (servizio del cavo USB): l'avanzamento e' qui sotto."}
        if pc.count_examples() == 0:
            return {"ok": False, "messaggio": "Nessun dato da imparare."}
        full = name == "da_zero"
        if pc.TRAINED.exists() and not full and not pc.new_lines():
            return {"ok": True, "messaggio": "Niente di nuovo da imparare: il modello e' gia' aggiornato. Usa 'Riaddestra da zero' per rifarlo tutto."}
        if not pc.TRAINED.exists():  # prima volta: prima il modello di partenza (gia' addestrato da Claude), poi il resto
            def first():
                pc.bootstrap(app.trainer.base)
                if not pc.TRAINED.exists() or pc.new_lines():
                    app.trainer.start(app, None, None, full)
            threading.Thread(target=first, daemon=True).start()
        else:
            app.trainer.start(app, None, None, full)
        return {"ok": True, "messaggio": "Addestramento avviato: segui passo, loss e tempo che manca qui sotto."}
    if name == "esame":
        if _lock_held():
            return {"ok": False, "messaggio": "Il Mac sta gia' lavorando: l'esame si fa da solo alla fine del training."}
        if not pc.TRAINED.exists():
            return {"ok": False, "messaggio": "Prima serve un modello addestrato."}
        threading.Thread(target=pc.after_training, args=(3,), daemon=True).start()  # col lucchetto, registro dal vivo
        return {"ok": True, "messaggio": "Esame avviato: 3 video di prova (qualche minuto), lo segui qui sotto."}
    if name == "risultato":
        return {"ok": True, "messaggio": _job("risultato", [sys.executable, "-u", "report.py"]) + ": scrivo il file risultato"}
    if name == "iphone":
        if _service_on():
            return {"ok": True, "messaggio": "Lo fa gia' il servizio del cavo USB: collega l'iPhone (sbloccato) e parte da solo."}
        return {"ok": True, "messaggio": _job("iphone", [sys.executable, "-u", "usb_sync.py", "tutto", "--base", app.trainer.base])
                + ": dati dall'iPhone, training se serve, modello nell'iPhone"}
    if name == "pacchetto":
        if _lock_held():
            return {"ok": False, "messaggio": "Aspetta che finisca: il pacchetto si crea da solo alla fine del training."}
        path, msg = pc.make_package()
        if path and sys.platform == "darwin":
            subprocess.Popen(["open", "-R", str(path)])
        return {"ok": bool(path), "messaggio": ("Pronto: " + msg + ". Trascinalo nella chat con Claude.") if path else msg}
    if name == "copia":
        f = RES / "ultimo-risultato.txt"
        if not f.exists():
            return {"ok": False, "messaggio": "Nessun risultato ancora: tocca 'Scrivi risultato'."}
        if sys.platform == "darwin":
            subprocess.run(["pbcopy"], input=f.read_text(encoding="utf-8"), text=True)
            return {"ok": True, "messaggio": "Copiato: incollalo nella chat con Claude."}
        return {"ok": False, "messaggio": "Copia disponibile solo su Mac"}
    if name in ("apri_risultato", "apri_cartella"):
        target = RES / "ultimo-risultato.txt" if name == "apri_risultato" else HOME
        if sys.platform == "darwin" and target.exists():
            subprocess.Popen(["open", "-R", str(target)] if name == "apri_risultato" else ["open", str(target)])
        return {"ok": True, "messaggio": f"Aperto in Finder: {target}"}
    if name in ("servizio_on", "servizio_off"):
        if pc.lock_owner() is not None:
            return {"ok": False, "messaggio": "Il servizio sta addestrando adesso: lo spegni quando ha finito (altrimenti il training si perde)."}
        if sys.platform != "darwin" or not PLIST.exists():
            return {"ok": False, "messaggio": "Il servizio si installa aprendo una volta CanaliAI-PC.command."}
        if name == "servizio_off":
            subprocess.run(["launchctl", "unload", str(PLIST)], capture_output=True)
        elif not _service_on():
            subprocess.run(["launchctl", "load", str(PLIST)], capture_output=True)
        return {"ok": True, "messaggio": "Servizio del cavo USB " + ("acceso" if name == "servizio_on" else "spento")}
    return {"ok": False, "messaggio": "azione sconosciuta"}


# ------------------------------------------------------------------ HTTP (chiamato da canaliai_pc.make_handler)

def handle(h, app, method, path):
    if h.client_address[0] not in ("127.0.0.1", "::1"):
        return h.send_json(403, {"error": {"message": "la finestra di CanaliAI PC si apre solo su questo Mac"}})
    # niente siti esterni: solo la pagina servita qui (Host giusto; per i comandi anche l'intestazione della pagina)
    port = str(getattr(app, "port", ""))
    if h.headers.get("Host", "") not in (f"127.0.0.1:{port}", f"localhost:{port}"):
        return h.send_json(403, {"error": {"message": "host non valido"}})
    if method == "POST":
        origin = h.headers.get("Origin")
        if h.headers.get("X-CanaliAI-GUI") != "1" or (origin and origin not in (f"http://127.0.0.1:{port}", f"http://localhost:{port}")):
            return h.send_json(403, {"error": {"message": "richiesta non valida"}})
    if method == "GET" and path in ("/gui", "/gui/index.html"):
        body = (pc.HERE / "gui.html").read_bytes()
        h.send_response(200)
        h.send_header("Content-Type", "text/html; charset=utf-8")
        h.send_header("Content-Length", str(len(body)))
        h.send_header("Cache-Control", "no-store")
        h.end_headers()
        return h.wfile.write(body)
    if method == "GET" and path == "/gui/stato":
        return h.send_json(200, state(app))
    if method == "POST" and path.startswith("/gui/azione/"):
        try:
            opts = json.loads(h.body() or b"{}")
        except ValueError:
            opts = {}
        return h.send_json(200, action(app, path.rsplit("/", 1)[-1], opts))
    return h.send_json(404, {"error": {"message": "non trovato"}})


# ------------------------------------------------------------------ finestra

def open_window(url, keep_alive=True):
    """Finestra vera di macOS. Va chiamata nel thread principale (lo vuole Cocoa)."""
    try:
        import webview
        webview.create_window("CanaliAI PC", url, width=1100, height=800, min_size=(820, 600),
                              background_color="#0b0f17", confirm_close=True,
                              localization={"global.quitConfirmation": "Chiudere CanaliAI PC? Se questa finestra sta addestrando, "
                                                                       "l'addestramento si ferma (quello del servizio del cavo USB continua)."})
        webview.start()
        return True
    except Exception as e:  # noqa: BLE001
        pc.log(f"finestra non disponibile ({e}): apro la pagina nel browser")
        try:
            subprocess.Popen(["open" if sys.platform == "darwin" else "xdg-open", url])
        except OSError:
            print(f"Apri nel browser: {url}", flush=True)
        if keep_alive:
            while True:
                time.sleep(3600)
        return False
