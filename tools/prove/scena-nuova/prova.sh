#!/bin/bash
# Prove della pagina che disegna gli Short dai dati. Senza Chromium si dice saltata, mai riuscita. "lunga" aggiunge i conti di tutte le scene di prova e di tutti i soggetti.
cd "$(dirname "$0")"; command -v node >/dev/null && [ -x "${CHROME:-/opt/pw-browsers/chromium-1243/real/chrome-linux64/chrome}" ] || { echo "SCENA-NUOVA: SALTATA (manca node o Chromium)"; exit 0; }
# "rilievo cartella": le figure con la profondita' vera, da sole (lunga)
if [ "$1" = rilievo ]; then node creati.js rilievo "$2" || exit 1; echo "RILIEVO: RIUSCITO"; exit; fi
node pagina-prova.js dita || exit 1
node appoggio.js || exit 1
node posti.js || exit 1
node macchie.js prova || exit 1
node provino3d.js || exit 1
node generali.js || exit 1
if [ "$1" = lunga ]; then for s in finestrino dita rialto; do u=$(node vedi.js $s 1 /dev/null 180x320 1 1 conti 2>&1); echo "$u" | grep -q "<<<" && { echo "$u" | grep "<<<"; echo "SCENA-NUOVA: $s NO"; exit 1; }; echo "  ok  $s"; done; node soggetti.js tutti "" conti || exit 1; fi
echo "SCENA-NUOVA: RIUSCITA"
