#!/bin/bash
# CanaliAI via cavo USB — doppio clic. Collega l'iPhone, sbloccalo, tocca "Autorizza".
cd "$(dirname "$0")" || exit 1
VENV="$HOME/CanaliAI-PC/venv"
if [ ! -x "$VENV/bin/python" ]; then
  echo "Prima avvia una volta CanaliAI-PC.command (installa tutto), poi riapri questo."; read -r -p "Invio per chiudere"; exit 1
fi
"$VENV/bin/python" -c "import pymobiledevice3" 2>/dev/null || "$VENV/bin/python" -m pip install -q "pymobiledevice3>=4.0"
PY="$VENV/bin/python"
echo ""
echo "  1) Controlla iPhone e app"
echo "  2) Configura l'app (Client ID Google, autopilota)"
echo "  3) Una volta: dati dall'iPhone -> addestra (solo esempi nuovi) -> modello dentro l'iPhone"
echo "  4) Copia solo i dati di training sul Mac"
echo "  5) Leggi il registro dell'app (per capire un crash)"
echo "  6) AUTOMATICO: resta acceso, ogni volta che colleghi l'iPhone aggiorna dati e modello"
read -r -p "Scelta [6]: " C; C=${C:-6}
ARGS=()
if [ "$C" = 2 ] || [ "$C" = 3 ] || [ "$C" = 6 ]; then
  read -r -p "Client ID Google iOS (Invio per saltare): " CID
  [ -n "$CID" ] && ARGS+=(--client-id "$CID")
  read -r -p "Autopilota continuo, un giro ogni 8 ore? [s/N]: " CONT
  [ "$CONT" = s ] || [ "$CONT" = S ] && ARGS+=(--continuous)
fi
case "$C" in
  1) "$PY" usb_sync.py stato ;;
  2) "$PY" usb_sync.py configura "${ARGS[@]}" ;;
  4) "$PY" usb_sync.py dati ;;
  5) "$PY" usb_sync.py registro ;;
  *) CMD=tutto; [ "$C" = 6 ] && CMD=auto
     MEM=$(( $(sysctl -n hw.memsize 2>/dev/null || echo 17179869184) / 1073741824 ))
     BASE=${BASE:-Qwen/Qwen3-1.7B}; [ "$MEM" -lt 16 ] && BASE=${BASE_SMALL:-Qwen/Qwen3-0.6B}
     echo "Modello base: $BASE (RAM ${MEM} GB). Su Mac Intel ci vuole tempo: lascia il Mac acceso e collegato."
     "$PY" usb_sync.py "$CMD" --base "$BASE" "${ARGS[@]}" ;;
esac
read -r -p "Finito. Invio per chiudere"
