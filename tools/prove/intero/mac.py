#!/usr/bin/env python3
"""Il programma del Mac com'e', col telefono finto di training/pc/tests. Due differenze sole, per stare nei tempi: la pagina ha 1 punto per punto invece di 3 (360x640) e, su Linux, il disegno passa da Mesa.
  mac.py = il programma (come avvia_studio.py)      mac.py --lavoro CARTELLA = chi disegna gli atti (fai_atti.py)"""
import os, runpy, sys
from pathlib import Path

PC = Path(__file__).resolve().parents[3] / "training/pc"
if "--lavoro" in sys.argv:
    sys.path.insert(0, str(PC))
    from studio import browser, fai_atti
    vera, scala = browser.Browser.pagina, int(os.environ.get("PROVA_SCALA", "1"))
    browser.Browser.pagina = lambda self, w, h, s=1, *a, **k: vera(self, w, h, scala, *a, **k)
    fai_atti.main()
else:
    sys.path[:0] = [str(PC / "tests/finto"), str(PC)]
    import motore
    from studio import atti
    atti.LAVORATORE = Path(__file__).resolve()
    runpy.run_path(str(PC / "tests/avvia_studio.py"), run_name="__main__")
