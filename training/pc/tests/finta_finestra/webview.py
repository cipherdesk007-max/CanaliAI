"""pywebview finto: la "finestra" resta aperta finche' CANALIAI_HOME/comando.txt non dice "chiudi" (pulsante rosso) o "esci" (Cmd+Q)."""
import os, threading, time
from pathlib import Path

HOME = Path(os.environ["CANALIAI_HOME"])


class Finestra:
    via = False
    def destroy(self): self.via = True
    def load_url(self, u): (HOME / "pagina.txt").write_text(u)
    def load_html(self, h): pass


finestra = Finestra()
def create_window(*a, **k): return finestra


def start(f):
    threading.Thread(target=f, daemon=True).start()
    while not finestra.via:
        c = (HOME / "comando.txt").read_text() if (HOME / "comando.txt").exists() else ""
        if c == "esci":
            os._exit(0)                  # come NSApplication: il processo finisce li', senza tornare a Python
        if c == "chiudi":
            return
        time.sleep(0.1)
