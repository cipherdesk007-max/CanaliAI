#!/bin/bash
# Facoltativo: mette dentro l'app anche un modello AI, poi si genera il progetto con project-modello.yml.
#   ./tools/modello_incluso.sh 2B          il modello base che altrimenti l'app scarica
#   ./tools/modello_incluso.sh <nome>      quello descritto in modello/incluso/<nome>.json
set -e
cd "$(dirname "$0")/.."
python3 tools/inclusi.py modello "$1"
