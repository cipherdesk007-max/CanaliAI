#!/usr/bin/env python3
"""Scorciatoia: il convertitore vero, uno solo, e' training/pc/converti_adattatore.py
(sta li' perche' la cartella training si copia da sola sul Mac).

  python3 tools/converti_adattatore.py cartella-peft cartella-mlx --nome 01 --versione "2026-12-25 00:44"
"""
import runpy
from pathlib import Path

if __name__ == "__main__":
    runpy.run_path(str(Path(__file__).resolve().parent.parent / "training" / "pc" / "converti_adattatore.py"), run_name="__main__")
