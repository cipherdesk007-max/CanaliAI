#!/usr/bin/env python3
"""La finestra dell'app CanaliAI PC: mostra la pagina del motore. Chiuderla non ferma niente."""
import json, os, subprocess, sys, time, urllib.request
from pathlib import Path

PORTA = int(os.environ.get("CANALIAI_PORTA", "8765"))
SERVIZIO = "com.canaliai.usb"
ATTESA_HTML = """<body style="font:16px -apple-system,sans-serif;display:grid;place-items:center;height:90vh;background:#f5f4f1;color:#333">
<div style="text-align:center;max-width:26em"><p>%s</p></div></body>"""


def motore_acceso():
    try:
        apri = urllib.request.build_opener(urllib.request.ProxyHandler({}))   # mai passare da un proxy per 127.0.0.1
        with apri.open(f"http://127.0.0.1:{PORTA}/info", timeout=2) as r:
            return json.load(r).get("programma") == "CanaliAI PC"
    except (OSError, ValueError):
        return False


def accendi_motore():
    """Il servizio parte da solo all'accesso; se l'utente o macOS l'hanno spento lo riaccende."""
    dominio = f"gui/{os.getuid()}"
    plist = Path.home() / "Library" / "LaunchAgents" / f"{SERVIZIO}.plist"
    subprocess.run(["launchctl", "enable", f"{dominio}/{SERVIZIO}"], capture_output=True)
    subprocess.run(["launchctl", "bootstrap", dominio, str(plist)], capture_output=True)
    subprocess.run(["launchctl", "kickstart", f"{dominio}/{SERVIZIO}"], capture_output=True)


def aspetta(secondi):
    fine = time.time() + secondi
    while time.time() < fine:
        if motore_acceso():
            return True
        time.sleep(0.5)
    return False


def main():
    url = f"http://127.0.0.1:{PORTA}/gui"
    try:
        import webview
    except ImportError:
        if not motore_acceso():
            accendi_motore()
            aspetta(60)
        return subprocess.run(["open", url])
    w = webview.create_window("YT Manager AI", html=ATTESA_HTML % "Avvio YT Manager AI…", width=1080, height=800, min_size=(760, 560))

    def carica():
        if not motore_acceso():
            accendi_motore()
        if aspetta(60):
            w.load_url(url)
        else:
            w.load_html(ATTESA_HTML % "Il programma non parte. Apri di nuovo CanaliAI-PC.command: ripara tutto da solo.")
    webview.start(carica)


if __name__ == "__main__":
    sys.exit(main() and 0)
