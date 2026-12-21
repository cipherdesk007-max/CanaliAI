#!/bin/bash
# Palestra del modello CanaliAI — doppio clic. Il modello si allena a scrivere copioni e regie perfetti.
cd "$(dirname "$0")" || exit 1
VENV="$HOME/CanaliAI-PC/env"
if [ ! -x "$VENV/bin/python" ]; then
  echo "Prima avvia una volta CanaliAI-PC.command (installa tutto), poi riapri questo."; read -r -p "Invio per chiudere"; exit 1
fi
PY="$VENV/bin/python"
echo ""
echo "  1) Parla col modello: scrivi un argomento, lui fa copione + regia e vedi il voto"
echo "  2) Esercizi: 12 video di prova, tiene solo quelli perfetti come nuovi esempi"
echo "  3) Esercizi + addestra subito (serve CanaliAI-PC aperto)"
echo "  4) Esame del modello + file risultato da mandare a Claude"
read -r -p "Scelta [2]: " C; C=${C:-2}
case "$C" in
  1) "$PY" palestra.py parla ;;
  4) "$PY" palestra.py esame -n 6 && "$PY" report.py ;;
  3) read -r -p "Quanti esercizi? [12]: " N; "$PY" palestra.py esercizi -n "${N:-12}" --addestra ;;
  *) read -r -p "Quanti esercizi? [12]: " N; "$PY" palestra.py esercizi -n "${N:-12}" ;;
esac
read -r -p "Finito. Invio per chiudere"
