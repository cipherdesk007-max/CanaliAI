#!/bin/bash
# CanaliAI PC: doppio clic e basta. Installa o aggiorna tutto, quante volte vuoi:
#   1. mette il suo Python con PyTorch in ~/CanaliAI-PC (solo la prima volta; non tocca il sistema)
#   2. ferma la versione di prima, anche se era bloccata
#   3. copia il programma in ~/CanaliAI-PC/programma e toglie il servizio delle versioni di prima, che restava sempre acceso
#   4. crea l'app "CanaliAI PC" (Applicazioni e Scrivania) e la apre: il programma lavora finché la sua finestra è aperta
# Questo file non cancella i tuoi dati in ~/CanaliAI-PC. La ripartenza da zero la fa il programma, una volta sola, al primo avvio della 4.0
# (ripartenza.py): via lavori, video, esempi e modelli vecchi; restano collegamento con l'iPhone, impostazioni e regole.
# Si tolgono solo il modello di partenza e gli esempi non tuoi che copiava la versione 3.0 (li toglie motore.py, e lo dice).
cd "$(dirname "$0")" || exit 1
QUI="$(pwd)"
HOME_DIR="$HOME/CanaliAI-PC"; CONDA="$HOME_DIR/miniforge"; ENV="$HOME_DIR/env"; PY="$ENV/bin/python"
PROG="$HOME_DIR/programma"; SERVIZIO="com.canaliai.usb"; PLIST="$HOME/Library/LaunchAgents/$SERVIZIO.plist"
APP="$HOME/Applications/CanaliAI PC.app"
mkdir -p "$HOME_DIR/risultati"
LOG="$HOME_DIR/risultati/installazione.txt"
exec > >(tee "$LOG") 2>&1
echo "YT Manager AI per Mac · $(date) · macOS $(sw_vers -productVersion 2>/dev/null) · $(uname -m)"

fail() {
  echo ""; echo "PROBLEMA: $1"
  "$PY" report.py --errore "$1" 2>/dev/null || {
    { echo "YT Manager AI: installazione non riuscita"; echo "Errore: $1"; echo; tail -150 "$LOG"; } > "$HOME/Desktop/CanaliAI-risultato.txt"
    echo "Ho scritto CanaliAI-risultato.txt sulla Scrivania."; }
  echo "Mandalo a Claude. Puoi anche riaprire questo file per riprovare: riparte da dove era."
  read -r -p "Invio per chiudere"; exit 1
}

[ "$(uname -s)" = Darwin ] || fail "questo programma funziona solo su Mac"
MACOS="$(sw_vers -productVersion 2>/dev/null)"      # sotto la 13 mancano le librerie già pronte: si dice subito, non dopo mezz'ora di scarichi
case "$MACOS" in 13.[0-2]|13.[0-2].*) VECCHIO=1 ;; *) VECCHIO=0 ;; esac      # il programma dei testi vuole la 13.3
{ [ "${MACOS%%.*}" -ge 13 ] 2>/dev/null && [ "$VECCHIO" = 0 ]; } || [ -z "$MACOS" ] || fail "serve macOS 13.3 o più nuovo, qui c'è $MACOS: aggiorna il Mac da Impostazioni di Sistema (o Preferenze), Aggiornamento Software"

# La ripartenza da zero la fa il programma appena si apre: si dice adesso, quando c'è ancora tempo per fermarsi.
if ! grep -q '"fatta": true' "$HOME_DIR/ripartenza.json" 2>/dev/null \
   && { [ -d "$HOME_DIR/dati" ] || [ -d "$HOME_DIR/modelli" ] || [ -d "$HOME_DIR/studio" ]; }; then
  echo "ATTENZIONE: la versione 4 riparte da zero, una volta sola. Appena si apre toglie da sola lavori, video, esempi e modelli vecchi."
  echo "Restano il collegamento con l'iPhone, le impostazioni e le regole scritte da te."
  echo "Se vuoi tenere le cose vecchie chiudi adesso questa finestra e fai una copia della cartella $HOME_DIR."
fi

# ---- 1. Python + PyTorch (una volta sola). Il PyTorch di pip per Mac Intel è fermo alla 2.2: Qwen3.5 vuole >= 2.6,
#         che per Mac Intel c'è solo su conda-forge.
if [ ! -x "$PY" ] || ! "$PY" -c "import torch" 2>/dev/null; then
  LIBERI=$(df -k "$HOME" | awk 'NR==2 {print int($4 / 1048576)}')
  [ "${LIBERI:-99}" -ge 14 ] || fail "servono 14 GB liberi sul Mac, ce ne sono $LIBERI: svuota il Cestino e riprova"
  if [ ! -x "$CONDA/bin/conda" ]; then
    case "$(uname -m)" in
      x86_64) MF=Miniforge3-MacOSX-x86_64.sh ;;
      arm64)  MF=Miniforge3-MacOSX-arm64.sh ;;
      *) fail "Mac non supportato: $(uname -m)" ;;
    esac
    echo "Installo Python (circa 100 MB)…"
    curl -fL --retry 3 -o "$HOME_DIR/miniforge.sh" "https://github.com/conda-forge/miniforge/releases/latest/download/$MF" \
      || fail "non riesco a scaricare Python: controlla internet"
    bash "$HOME_DIR/miniforge.sh" -b -u -p "$CONDA" >/dev/null || fail "installazione di Python non riuscita"
    rm -f "$HOME_DIR/miniforge.sh"
  fi
  echo "Installo PyTorch (una volta sola: può volerci un po')…"
  rm -rf "$ENV"
  "$CONDA/bin/conda" create -y -q -p "$ENV" -c conda-forge "python=3.12" "pytorch>=2.6" "numpy<3" \
    || fail "installazione di PyTorch non riuscita: controlla internet e lo spazio sul disco"
fi

# Librerie: solo versioni già pronte per questo Mac (mai compilare) e solo se l'elenco è cambiato.
TIMBRO="$(cat requirements.txt vincoli-mac-intel.txt studio/requisiti.txt | shasum | cut -c1-40)"
if [ "$(cat "$ENV/.canaliai-librerie" 2>/dev/null)" != "$TIMBRO" ] \
   || ! "$PY" -c "import transformers, peft, pymobiledevice3, psutil, webview, onnxruntime, imageio_ffmpeg" 2>/dev/null; then
  echo "Installo le librerie (qualche minuto)…"
  if [ "$(uname -m)" = x86_64 ]; then
    "$PY" -m pip install -q --only-binary :all: --no-binary proxy_tools -c vincoli-mac-intel.txt -r requirements.txt -r studio/requisiti.txt
  else
    "$PY" -m pip install -q --prefer-binary -r requirements.txt -r studio/requisiti.txt
  fi || fail "installazione delle librerie non riuscita: controlla internet"
  echo "$TIMBRO" > "$ENV/.canaliai-librerie"
fi

# ---- 2. ferma la versione di prima. Solo processi di QUESTO programma: il suo Python con uno dei suoi file.
#         Un addestramento a metà non si perde: riprende dall'ultimo punto salvato.
nostri() {
  ps -axo pid=,command= | while read -r P C; do
    case "$C" in
      "$ENV/bin/python"*/finestra.py*|"$ENV/bin/python"*" finestra.py"*|\
      "$ENV/bin/python"*motore.py*|"$ENV/bin/python"*train_torch.py*|"$ENV/bin/python"*esame.py*|\
      "$ENV/bin/python"*usb_sync.py*|"$ENV/bin/python"*canaliai_pc.py*|"$ENV/bin/python"*palestra.py*|"$ENV/bin/python"*mlx_export.py*|\
      "$ENV/bin/python"*fai_video.py*|"$ENV/bin/python"*fai_atti.py*)
        echo "$P" ;;
    esac
  done
}
DOMINIO="gui/$(id -u)"
launchctl bootout "$DOMINIO/$SERVIZIO" 2>/dev/null || launchctl unload "$PLIST" 2>/dev/null
VECCHI="$(nostri)"
if [ -n "$VECCHI" ]; then
  echo "Fermo la versione che era accesa…"
  for P in $VECCHI; do kill "$P" 2>/dev/null; done
  for N in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do [ -z "$(nostri)" ] && break; sleep 1; done   # gli serve un attimo per fermare bene Chrome e gli altri
  for P in $(nostri); do kill -9 "$P" 2>/dev/null; done
fi

# ---- 3. programma. Si copia: così puoi cancellare lo zip e la cartella.
if [ "$QUI" != "$PROG/pc" ]; then
  for F in motore.py figli.py finestra.py gui.html studio/innesto.py; do
    [ -f "$F" ] || fail "manca il file $F: scompatta di nuovo lo zip in una cartella nuova e riapri questo file da lì"
  done
  mkdir -p "$PROG"
  rsync -a --delete --exclude __pycache__ --exclude tests --exclude campione "$QUI/" "$PROG/pc/" || fail "copia del programma non riuscita"
fi
rm -rf "$PROG/data" "$PROG/modello-iniziale" "$PROG/pc/campione"   # c'erano nella 3.0: esempi e modello non dell'utente
rm -f "$PLIST"                                                    # fino alla 4.0 il programma restava acceso anche a finestra chiusa: non più
: > "$HOME_DIR/risultati/servizio-errori.txt"

# ---- 4. l'app. Il programma vive quanto la sua finestra: chiusa quella si ferma tutto.
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
NUMERO="$(sed -n 's/^VERSIONE = "\([0-9.]*\)".*/\1/p' comune.py)"
cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>YT Manager AI</string>
  <key>CFBundleDisplayName</key><string>YT Manager AI</string>
  <key>CFBundleIdentifier</key><string>com.canaliai.pc</string>
  <key>CFBundleExecutable</key><string>CanaliAI-PC</string>
  <key>CFBundleIconFile</key><string>icona</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$NUMERO</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSAppNapIsDisabled</key><true/>
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PL
cat > "$APP/Contents/MacOS/CanaliAI-PC" <<SH
#!/bin/bash
cd "$PROG/pc" || exit 1
exec "$PY" finestra.py >> "$HOME_DIR/risultati/finestra.txt" 2>&1
SH
chmod +x "$APP/Contents/MacOS/CanaliAI-PC"
[ -f "$APP/Contents/Resources/icona.icns" ] || "$PY" make_icon.py "$APP/Contents/Resources" >/dev/null 2>&1
ln -sfn "$APP" "$HOME/Desktop/CanaliAI PC.app" 2>/dev/null
touch "$APP"
echo "Avvio il programma…"
open "$APP"
ACCESO=0
N=0; DETTO=0
while [ "$N" -lt 30 ]; do
  curl -s --noproxy '*' -m 2 "http://127.0.0.1:8765/info" 2>/dev/null | grep -q "CanaliAI PC" && { ACCESO=1; break; }
  sleep 2
  N=$((N + 1))
  # la prima volta, prima di rispondere, toglie le cose vecchie e ricontrolla i modelli: con tanti gigabyte ci vogliono minuti (al massimo 15 qui)
  if [ "$N" = 30 ] && [ "$DETTO" -lt 14 ] && grep -q '"fatta": false' "$HOME_DIR/ripartenza.json" 2>/dev/null \
     && ! grep -q Traceback "$HOME_DIR/risultati/servizio-errori.txt" 2>/dev/null; then
    [ "$DETTO" = 0 ] && echo "Sto togliendo le cose vecchie e ricontrollando i modelli: ci vuole qualche minuto, una volta sola…"
    DETTO=$((DETTO + 1)); N=0
  fi
done
if [ "$ACCESO" = 0 ]; then
  tail -30 "$HOME_DIR/risultati/servizio-errori.txt" "$HOME_DIR/risultati/finestra.txt" 2>/dev/null
  fail "il programma non si è acceso"
fi
echo ""
echo "Pronto. Collega l'iPhone col cavo e lascia aperta la finestra YT Manager AI: finché c'è, il Mac lavora."
echo "Quando la chiudi si ferma tutto. Per riaprirla: CanaliAI PC, sulla Scrivania o in Applicazioni. Riparte da dove era."
echo "Questo Terminale si può chiudere."
exit 0
