"""Il motore vero, con l'addestramento finto e i tempi accorciati."""
import os, sys, time
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path[:0] = [str(QUI / "finto"), str(QUI.parent)]
import comune
import motore
import telefono

comune.leggi_json(comune.HOME / "x")
motore.RIPROVA, motore.RILEGGI, motore.PAUSA = 0.5, 1, 2
motore.ADDESTRA = os.environ.get("PROVA_ADDESTRA", "1") == "1"      # nel programma vero e' spento
motore.RAM_MINIMA = float(os.environ.get("PROVA_RAM", "0"))
motore.DISCO_MINIMO = motore.DISCO_BASE = 0
motore.batteria = lambda: (100, True)
motore.Motore.comando_training = lambda self: [sys.executable, "-u", str(QUI / "finto_training.py"), "--lavoro", str(comune.LAVORO)]
motore.Motore.comando_esame = lambda self, n: [sys.executable, "-u", str(QUI / "finto_esame.py")]
motore.RICOPIA = [float(os.environ.get("PROVA_RICOPIA", "60"))] * 2
telefono.ATTESA = float(os.environ.get("PROVA_ATTESA", "40"))
promuovi = motore.adattatori.promuovi


def lento(*a, **k):          # per poter premere Ferma mentre prepara il modello per l'iPhone
    time.sleep(float(os.environ.get("PROVA_CONVERTO", "0")))
    return promuovi(*a, **k)


motore.adattatori.promuovi = lento
motore.main()
