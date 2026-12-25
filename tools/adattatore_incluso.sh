#!/bin/bash
# Mette dentro l'app l'adattatore iniziale (30 MB): da fare prima di "xcodegen generate" con project.yml.
# Nome e data vengono da training/modello-iniziale/info.json, come fa il Mac (training/pc/adattatori.py, iniziale()):
# cosi' il Mac sa che l'iPhone ce l'ha gia' e non lo rimanda.
set -e
cd "$(dirname "$0")/.."
# project.yml vuole anche la cartella della voce: vuota va bene, l'app allora la scarica (voce_inclusa.sh la riempie)
mkdir -p CanaliAI/Resources/VoceInclusa
INFO=training/modello-iniziale/info.json
DATA=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["date"])' "$INFO")
NOME=canaliai-$(python3 -c 'import sys,time; print(time.strftime("%Y%m%d-%H%M%S", time.strptime(sys.argv[1], "%Y-%m-%d %H:%M")))' "$DATA")
python3 tools/converti_adattatore.py modello/adattatori/01 CanaliAI/Resources/AdattatoreIncluso --nome "$NOME" --versione "$DATA" --info "$INFO"
