#!/bin/bash
# CanaliAI via cavo USB — doppio clic. Collega l'iPhone, sbloccalo, tocca "Autorizza".
cd "$(dirname "$0")" || exit 1
VENV="$HOME/CanaliAI-PC/env"
if [ ! -x "$VENV/bin/python" ]; then
  echo "Prima avvia una volta CanaliAI-PC.command (installa tutto), poi riapri questo."; read -r -p "Invio per chiudere"; exit 1
fi
PIPARGS=(--prefer-binary); [ "$(uname -m)" = x86_64 ] && PIPARGS=(--only-binary :all: --no-binary proxy_tools -c vincoli-mac-intel.txt)
"$VENV/bin/python" -c "import pymobiledevice3" 2>/dev/null || "$VENV/bin/python" -m pip install -q "${PIPARGS[@]}" "pymobiledevice3>=4.0"
LOG="$HOME/CanaliAI-PC/risultati/registro-$(date +%Y%m%d-%H%M)-usb.txt"; mkdir -p "$(dirname "$LOG")"; export CANALIAI_LOG="$LOG"
exec > >(tee -a "$LOG") 2>&1
PY="$VENV/bin/python"
echo ""
echo "  1) Controlla iPhone e app"
echo "  2) Configura l'app (Client ID Google, autopilota)"
echo "  3) Una volta: dati dall'iPhone -> addestra (solo esempi nuovi) -> modello dentro l'iPhone"
echo "  4) Copia solo i dati di training sul Mac"
echo "  5) Leggi il registro dell'app (per capire un crash)"
echo "  6) AUTOMATICO: resta acceso, ogni volta che colleghi l'iPhone aggiorna dati e modello"
echo "  7) Togli il servizio USB automatico (quello che parte da solo all'accesso)"
echo "  8) GUARDA DAL VIVO cosa fa il servizio USB (training, passi, tempo che manca)"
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
  8) touch "$HOME/CanaliAI-PC/risultati/usb-automatico.txt"; echo "Avanzamento dal vivo (Ctrl+C per chiudere; il training continua lo stesso):"
     tail -n 40 -f "$HOME/CanaliAI-PC/risultati/usb-automatico.txt" ;;
  7) launchctl unload "$HOME/Library/LaunchAgents/com.canaliai.usb.plist" 2>/dev/null; rm -f "$HOME/Library/LaunchAgents/com.canaliai.usb.plist"; echo "Servizio USB tolto." ;;
  *) CMD=tutto; [ "$C" = 6 ] && CMD=auto
     [ "$C" = 6 ] && launchctl list 2>/dev/null | grep -q com.canaliai.usb && { echo "Il servizio USB automatico e' gia' acceso: basta collegare l'iPhone. Ecco cosa sta facendo (Ctrl+C per chiudere):"; touch "$HOME/CanaliAI-PC/risultati/usb-automatico.txt"; tail -n 40 -f "$HOME/CanaliAI-PC/risultati/usb-automatico.txt"; exit 0; }
     BASE=${BASE:-Qwen/Qwen3.5-2B}
     echo "Modello: $BASE (lo stesso che gira sull'iPhone). Dopo ogni training scrivo CanaliAI-risultato.txt sulla Scrivania."
     KEEP=(); command -v caffeinate >/dev/null && KEEP=(caffeinate -i)
     "${KEEP[@]}" "$PY" usb_sync.py "$CMD" --base "$BASE" "${ARGS[@]}" ;;
esac
read -r -p "Finito. Invio per chiudere"
