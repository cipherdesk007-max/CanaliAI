"""Il motore vero con lo studio; in piu', se si vuole, lavoratore finto (video in pochi secondi) e tempi accorciati."""
import json, os, sys
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path[:0] = [str(QUI / "finto"), str(QUI.parent)]
import motore
from studio import atti, pezzi, studio, testo, vita

motore.RIPROVA, motore.RILEGGI, motore.PAUSA = 0.5, 1, 2
motore.ADDESTRA = os.environ.get("PROVA_ADDESTRA", "1") == "1"      # nel programma vero e' spento
vita.CAVO, vita.MUTA = float(os.environ.get("PROVA_CAVO", "600")), float(os.environ.get("PROVA_MUTA", "60"))
motore.RAM_MINIMA = motore.DISCO_MINIMO = motore.DISCO_BASE = 0
motore.batteria = lambda: (100, True)
motore.Motore.comando_training = lambda self: [sys.executable, "-u", str(QUI / "finto_training.py"), "--lavoro", str(studio.HOME / "lavoro")]
studio.CODA_CALDA = float(os.environ.get("PROVA_CALDA", "1"))
testo.ram_libera = lambda: 99
if os.environ.get("PROVA_VEGLIA"):                 # al posto di caffeinate, che c'e' solo sui Mac
    studio.VEGLIA = [sys.executable, "-c", "import time; time.sleep(600)", "finto-caffeinate"]
studio.DISCO_VIDEO = atti.SPAZIO = 0                            # le prove non dipendono da quanto disco c'e' qui
pezzi.CATALOGO["voce"]["file"] = []
pezzi.CATALOGO["testo4b"]["file"] = [{"nome": "modello.gguf", "byte": 4}]
if os.environ.get("PROVA_LAVORATORE"):
    studio.LAVORATORE = QUI / "finto_video.py"
    atti.LAVORATORE = QUI / "finto_atti.py"
if os.environ.get("PROVA_MISURA", "1") == "1" and not studio.MISURA.exists():
    studio.scrivi_json(studio.MISURA, {"v": 1, "quando": 4e9, "strada": json.loads(os.environ.get("PROVA_STRADA", "null")), "secondi_per_secondo": 4, "secondi_fissi": 10})
if os.environ.get("PROVA_CAVO_LENTO"):            # secondi per ogni MB copiato
    import asyncio
    from pymobiledevice3.services.house_arrest import HouseArrestService as H
    veloce = H.fwrite

    async def lento(self, h, dati):
        await asyncio.sleep(float(os.environ["PROVA_CAVO_LENTO"]))
        return await veloce(self, h, dati)
    H.fwrite = lento
if os.environ.get("PROVA_DISCO_PIENO"):           # finche' c'e' questo file, una scrittura su cinque di dati sul Mac trova il disco pieno
    vera, volte = Path.write_bytes, [0]

    def piena(self, dati):
        volte[0] += 1
        if volte[0] % 5 == 0 and Path(os.environ["PROVA_DISCO_PIENO"]).exists():
            raise OSError(28, "No space left on device")
        return vera(self, dati)
    Path.write_bytes = piena
motore.main()
