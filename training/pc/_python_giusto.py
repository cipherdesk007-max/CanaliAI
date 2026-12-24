"""Se il programma parte col Python sbagliato (es. /usr/local/bin/python3 di sistema, senza PyTorch),
si riavvia da solo con quello installato da CanaliAI-PC.command in ~/CanaliAI-PC/env."""
import importlib.util, os, sys
from pathlib import Path


def assicura(serve_torch=True):
    if os.environ.get("CANALIAI_PYTHON_OK") == "1":
        return
    if not serve_torch or importlib.util.find_spec("torch") is not None:
        return
    home = Path(os.environ.get("CANALIAI_HOME", Path.home() / "CanaliAI-PC"))
    py = home / "env" / "bin" / "python"
    if py.exists() and Path(sys.executable).resolve() != py.resolve():
        print(f"[CanaliAI] questo Python ({sys.executable}) non ha PyTorch: riparto con {py}", flush=True)
        os.environ["CANALIAI_PYTHON_OK"] = "1"
        os.execv(str(py), [str(py), "-u", *sys.argv])
    sys.exit("Manca PyTorch: apri prima CanaliAI-PC.command (doppio clic) che installa tutto in ~/CanaliAI-PC, "
             "poi usa l'app CanaliAI PC. Non avviare i file .py con il python3 del sistema.")
