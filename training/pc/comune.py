"""Cartelle, registro e file JSON sicuri: le cose usate da tutti i moduli di CanaliAI PC."""
import json, os, threading, time
from pathlib import Path

VERSIONE = "4.0"
PORTA = 8765
BASE = os.environ.get("BASE", "Qwen/Qwen3.5-2B")
HERE = Path(__file__).resolve().parent
HOME = Path(os.environ.get("CANALIAI_HOME", Path.home() / "CanaliAI-PC"))
DATI = HOME / "dati"                          # esempi di addestramento (*.jsonl)
ADATTATORI = HOME / "modelli" / "adattatori"  # un adattatore per cartella + attuale.json
LAVORO = HOME / "lavoro"                      # addestramento in corso, con i punti di ripresa
RISULTATI = HOME / "risultati"
REGISTRO = RISULTATI / "servizio.txt"
DAL_VIVO = RISULTATI / "training-in-corso.txt"
ESAME = RISULTATI / "esame.json"
PACCHETTO = HOME / "CanaliAI-per-Claude.zip"

_blocco = threading.Lock()


def log(*a):
    """Terminale + registro del servizio (al massimo 5 MB, poi ricomincia tenendo il precedente)."""
    riga = time.strftime("[%d/%m %H:%M:%S] ") + " ".join(str(x) for x in a)
    print(riga, flush=True)
    with _blocco:
        try:
            RISULTATI.mkdir(parents=True, exist_ok=True)
            if REGISTRO.exists() and REGISTRO.stat().st_size > 5 * 2**20:
                os.replace(REGISTRO, REGISTRO.with_name("servizio-prima.txt"))
            with open(REGISTRO, "a", encoding="utf-8") as f:
                f.write(riga + "\n")
        except OSError:
            pass


def leggi_json(path, altrimenti=None):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return altrimenti


def scrivi_json(path, obj):
    """Scrittura atomica: chi legge vede il file vecchio o quello nuovo, mai mezzo file."""
    scrivi(path, json.dumps(obj, ensure_ascii=False, indent=1))


def scrivi(path, testo):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.{os.getpid()}-{threading.get_ident()}.tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(testo)
        f.flush()
        os.fsync(f.fileno())             # il Mac puo' spegnersi di colpo: prima i dati sul disco, poi il nome nuovo
    os.replace(tmp, path)


def coda_file(path, n):
    """Ultime n righe di un file di testo."""
    try:
        with open(path, "rb") as f:
            f.seek(0, 2)
            f.seek(max(0, f.tell() - 200 * n))
            return f.read().decode("utf-8", "replace").splitlines()[-n:]
    except OSError:
        return []
