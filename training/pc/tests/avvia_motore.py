"""Il motore vero, con l'addestramento finto e i tempi accorciati."""
import os, sys
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path[:0] = [str(QUI / "finto"), str(QUI.parent)]
import comune
import motore

comune.leggi_json(comune.HOME / "x")
motore.RIPROVA, motore.RILEGGI, motore.PAUSA = 0.5, 1, 2
motore.RAM_MINIMA = float(os.environ.get("PROVA_RAM", "0"))
motore.DISCO_MINIMO = motore.DISCO_BASE = 0
motore.batteria = lambda: (100, True)
motore.Motore.comando_training = lambda self: [sys.executable, "-u", str(QUI / "finto_training.py"), "--lavoro", str(comune.LAVORO)]
motore.main()
