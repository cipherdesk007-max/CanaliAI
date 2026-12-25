"""Il motore vero con lo studio agganciato; in piu', se si vuole, lavoratore finto (video in pochi secondi) e tempi accorciati."""
import json, os, sys
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path[:0] = [str(QUI / "finto"), str(QUI.parent)]
import gui
import motore
from studio import innesto, pezzi, studio, testo

motore.RIPROVA, motore.RILEGGI, motore.PAUSA = 0.5, 1, 2
motore.RAM_MINIMA = motore.DISCO_MINIMO = motore.DISCO_BASE = 0
motore.batteria = lambda: (100, True)
motore.Motore.comando_training = lambda self: [sys.executable, "-u", str(QUI / "finto_training.py"), "--lavoro", str(studio.HOME / "lavoro")]
studio.CODA_CALDA = float(os.environ.get("PROVA_CALDA", "1"))
testo.ram_libera = lambda: 99
pezzi.CATALOGO["voce"]["file"] = []
pezzi.CATALOGO["testo4b"]["file"] = [{"nome": "modello.gguf", "byte": 4}]
if os.environ.get("PROVA_LAVORATORE"):
    studio.LAVORATORE = QUI / "finto_video.py"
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
avvia = gui.avvia_server


def avvia_con_studio(m, porta):
    innesto.innesta(m)               # quello che fara' motore.main()
    return avvia(m, porta)


gui.avvia_server = avvia_con_studio
motore.main()
