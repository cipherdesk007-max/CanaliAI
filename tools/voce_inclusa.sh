#!/bin/bash
# Mette dentro l'app la voce naturale (circa 400 MB) e il modello che misura la profondita' delle figure (50 MB): da fare prima di "xcodegen generate" con project.yml.
# File, revisione e impronte sono quelli di CanaliAI/Voice/VoiceModelStore.swift. Si scarica una volta e resta in .cache-inclusi.
set -e
cd "$(dirname "$0")/.."
python3 tools/inclusi.py voce
python3 tools/inclusi.py profondita
