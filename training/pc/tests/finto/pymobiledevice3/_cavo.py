"""Il cavo finto: tests/…/cavo.json dice se il telefono e' attaccato, in che stato e' e dopo quanti byte si stacca."""
import json, os
from pathlib import Path
from . import exceptions as ex

DISCO = Path(os.environ["FINTO_IPHONE"])
CAVO = DISCO.parent / "cavo.json"


def cavo():
    try:
        return json.loads(CAVO.read_text())
    except (OSError, ValueError):
        return {}


def controlla():
    if not cavo().get("collegato"):
        raise ex.ConnectionTerminatedError("cavo staccato")


def consuma(n):
    c = cavo()
    if c.get("stacca_dopo") is not None:
        c["stacca_dopo"] -= n
        if c["stacca_dopo"] <= 0:
            c.update(collegato=False)
            c.pop("stacca_dopo")
        t = CAVO.with_name(f".cavo-{os.getpid()}")      # intero o niente: le prove lo rileggono nello stesso momento
        t.write_text(json.dumps(c)); t.replace(CAVO)
    controlla()
