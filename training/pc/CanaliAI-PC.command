#!/bin/bash
# CanaliAI PC — doppio clic e basta. Fa tutto da solo:
#   1. la prima volta installa il suo Python con PyTorch recente (Miniforge, nella cartella ~/CanaliAI-PC: non tocca il sistema)
#   2. scarica il modello base (Qwen3.5 2B) e ci mette sopra l'addestramento gia' fatto (cartella modello-iniziale)
#   3. se ci sono esempi nuovi addestra, poi fa l'esame (palestra) e prepara il modello per l'iPhone
#   4. scrive sulla Scrivania CanaliAI-risultato.txt: mandalo a Claude in chat e lui migliora tutto
#   5. resta acceso: l'iPhone lo trova in Wi-Fi (o usa CanaliAI-USB.command col cavo)
cd "$(dirname "$0")" || exit 1
HOME_DIR="$HOME/CanaliAI-PC"; CONDA="$HOME_DIR/miniforge"; ENV="$HOME_DIR/env"; PY="$ENV/bin/python"
mkdir -p "$HOME_DIR/risultati"
LOG="$HOME_DIR/risultati/registro-$(date +%Y%m%d-%H%M).txt"
export CANALIAI_LOG="$LOG"
exec > >(tee -a "$LOG") 2>&1   # tutto quello che vedi resta anche nel registro (finisce nel risultato)

echo "CanaliAI PC · $(date) · macOS $(sw_vers -productVersion 2>/dev/null) · $(uname -m)"

fail() {
  echo ""; echo "PROBLEMA: $1"
  "$PY" report.py --errore "$1" 2>/dev/null || {
    { echo "CanaliAI - risultato (installazione fallita)"; echo "Errore: $1"; echo; tail -150 "$LOG"; } > "$HOME/Desktop/CanaliAI-risultato.txt"; }
  echo "Ho scritto ~/Desktop/CanaliAI-risultato.txt: mandalo a Claude."
  read -r -p "Invio per chiudere"; exit 1
}

# ---- 1. Python + PyTorch recente (una volta sola). Il PyTorch di pip per Mac Intel e' fermo alla 2.2:
#         Qwen3.5 vuole transformers 5 -> PyTorch >= 2.6, che per Mac Intel c'e' solo su conda-forge.
if [ ! -x "$CONDA/bin/conda" ]; then
  case "$(uname -s)-$(uname -m)" in
    Darwin-x86_64) MF=Miniforge3-MacOSX-x86_64.sh ;;
    Darwin-arm64)  MF=Miniforge3-MacOSX-arm64.sh ;;
    Linux-x86_64)  MF=Miniforge3-Linux-x86_64.sh ;;
    Linux-aarch64) MF=Miniforge3-Linux-aarch64.sh ;;
    *) fail "sistema non supportato: $(uname -s) $(uname -m)" ;;
  esac
  echo "Installo Python (Miniforge, ~100 MB) in $CONDA…"
  curl -fL --retry 3 -o "$HOME_DIR/miniforge.sh" "https://github.com/conda-forge/miniforge/releases/latest/download/$MF" \
    || fail "download di Miniforge non riuscito (internet?)"
  bash "$HOME_DIR/miniforge.sh" -b -u -p "$CONDA" >/dev/null || fail "installazione di Miniforge non riuscita"
  rm -f "$HOME_DIR/miniforge.sh"
fi
if [ ! -x "$PY" ] || ! "$PY" -c "import torch" 2>/dev/null; then   # PyTorch c'e' gia'? allora non rifaccio tutto
  echo "Installo PyTorch (una volta sola, 10-20 minuti)…"
  rm -rf "$ENV"
  "$CONDA/bin/conda" create -y -q -p "$ENV" -c conda-forge "python=3.12" "pytorch>=2.6" "numpy<3" \
    || fail "installazione di PyTorch non riuscita"
  "$PY" -m pip install -q --upgrade pip
fi
# Librerie: solo versioni gia' pronte per questo Mac (mai compilare: su Mac Intel alcune versioni nuove non esistono piu').
PIPARGS=(--prefer-binary)
if [ "$(uname -s)" = Darwin ] && [ "$(uname -m)" = x86_64 ]; then
  PIPARGS=(--only-binary :all: --no-binary proxy_tools -c vincoli-mac-intel.txt)
fi
if ! "$PY" -c "import transformers, peft, accelerate, pymobiledevice3, zeroconf" 2>/dev/null; then
  echo "Installo le librerie AI (qualche minuto)…"
  "$PY" -m pip install -q "${PIPARGS[@]}" -r requirements.txt || fail "installazione delle librerie non riuscita"
else  # gia' installate: aggiorno solo cio' che manca (es. la finestra dell'app per chi aveva la versione prima)
  "$PY" -m pip install -q "${PIPARGS[@]}" -r requirements.txt || echo "Attenzione: aggiornamento librerie non riuscito (continuo)"
fi
"$PY" -c "import torch, transformers; print('PyTorch', torch.__version__, '· transformers', transformers.__version__)"

export BASE="${BASE:-Qwen/Qwen3.5-2B}"

# ---- cavo USB sempre pronto: un servizio del Mac (parte da solo all'accesso) aspetta l'iPhone.
#      Colleghi il telefono -> legge dati e richieste dell'app -> addestra con LoRA -> rimette il modello nell'app.
#      Il programma viene copiato in ~/CanaliAI-PC/programma: macOS non lascia leggere la Scrivania ai servizi.
if [ "$(uname -s)" = Darwin ] && [ -z "$CANALIAI_NO_USB_SERVICE" ]; then
  PROG="$HOME_DIR/programma"; mkdir -p "$PROG"
  # se il servizio sta addestrando adesso NON lo tocco (si perderebbe il training): lo aggiorno la prossima volta
  BUSY=0; "$PY" -c "import sys; sys.path.insert(0, '.'); import canaliai_pc as p; sys.exit(0 if p.lock_owner() else 1)" 2>/dev/null && BUSY=1
  pgrep -f "train_torch.py|palestra.py|mlx_export" >/dev/null 2>&1 && BUSY=1   # anche col servizio della versione vecchia
  [ "$BUSY" = 0 ] && rsync -a --delete --exclude __pycache__ "$(cd .. && pwd)/" "$PROG/"
  PLIST="$HOME/Library/LaunchAgents/com.canaliai.usb.plist"; mkdir -p "$HOME/Library/LaunchAgents"
  cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.canaliai.usb</string>
  <key>ProgramArguments</key><array>
    <string>/usr/bin/caffeinate</string><string>-i</string>
    <string>$PY</string><string>$PROG/pc/usb_sync.py</string><string>auto</string><string>--base</string><string>$BASE</string>
  </array>
  <key>WorkingDirectory</key><string>$PROG/pc</string>
  <key>EnvironmentVariables</key><dict><key>CANALIAI_LOG</key><string>$HOME_DIR/risultati/usb-automatico.txt</string></dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>30</integer>
  <key>StandardOutPath</key><string>$HOME_DIR/risultati/usb-automatico.txt</string>
  <key>StandardErrorPath</key><string>$HOME_DIR/risultati/usb-automatico.txt</string>
</dict></plist>
PL
  if [ "$BUSY" = 1 ]; then echo "Il servizio del cavo USB sta addestrando: lo lascio lavorare (lo vedi nell'app CanaliAI PC)."
  else launchctl unload "$PLIST" 2>/dev/null; launchctl load "$PLIST" \
    && echo "Cavo USB pronto: da ora basta collegare l'iPhone (anche senza aprire questo file). Per toglierlo: ./CanaliAI-USB.command e scegli 7." \
    || echo "Servizio USB non attivato (usa CanaliAI-USB.command a mano)"
  fi
fi

# ---- l'app CanaliAI PC: una finestra vera (in Applicazioni e sulla Scrivania) al posto di questo Terminale
if [ "$(uname -s)" = Darwin ] && [ -z "$CANALIAI_NO_GUI" ]; then
  APP="$HOME/Applications/CanaliAI PC.app"
  mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
  cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>CanaliAI PC</string>
  <key>CFBundleDisplayName</key><string>CanaliAI PC</string>
  <key>CFBundleIdentifier</key><string>com.canaliai.pc</string>
  <key>CFBundleExecutable</key><string>CanaliAI-PC</string>
  <key>CFBundleIconFile</key><string>icona</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PL
  cat > "$APP/Contents/MacOS/CanaliAI-PC" <<SH
#!/bin/bash
# Apre la finestra di CanaliAI PC; se non c'e' ancora un modello addestrato, intanto addestra (lo vedi nella finestra).
H="$HOME_DIR"; mkdir -p "\$H/risultati"
P="\$H/programma/pc"; [ -f "\$P/canaliai_pc.py" ] || P="$(pwd)"
cd "\$P" || exit 1
exec /usr/bin/caffeinate -i "$PY" canaliai_pc.py --auto --gui --base "$BASE" >> "\$H/risultati/app-canaliai-pc.txt" 2>&1
SH
  chmod +x "$APP/Contents/MacOS/CanaliAI-PC"
  "$PY" make_icon.py "$APP/Contents/Resources" >/dev/null 2>&1 || true
  ln -sfn "$APP" "$HOME/Desktop/CanaliAI PC.app" 2>/dev/null || true
  touch "$APP"
  echo ""
  echo "Pronto: apro l'app CanaliAI PC (la trovi anche sulla Scrivania e in Applicazioni)."
  echo "Da ora usa quella: questo Terminale si puo' chiudere."
  open "$APP" || "$APP/Contents/MacOS/CanaliAI-PC" &
  sleep 3
  exit 0
fi

# ---- senza finestra (CANALIAI_NO_GUI=1 o non Mac): tutto qui nel Terminale
echo "Se macOS chiede di accettare connessioni in entrata, scegli CONSENTI (serve all'iPhone)."
KEEP=(); command -v caffeinate >/dev/null && KEEP=(caffeinate -i)   # il Mac non va in stop mentre addestra
"${KEEP[@]}" "$PY" canaliai_pc.py --auto --base "$BASE" "$@" || fail "CanaliAI PC si e' fermato con un errore"
