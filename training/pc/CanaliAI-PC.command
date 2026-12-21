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
if [ ! -x "$PY" ] || ! "$PY" -c "import torch, transformers, peft" 2>/dev/null; then
  echo "Installo PyTorch e le librerie AI (una volta sola, 10-20 minuti)…"
  rm -rf "$ENV"
  "$CONDA/bin/conda" create -y -q -p "$ENV" -c conda-forge "python=3.12" "pytorch>=2.6" "numpy<3" \
    || fail "installazione di PyTorch non riuscita"
  "$PY" -m pip install -q --upgrade pip
  "$PY" -m pip install -q -r requirements.txt || fail "installazione delle librerie non riuscita"
fi
"$PY" -c "import torch, transformers; print('PyTorch', torch.__version__, '· transformers', transformers.__version__)"

# ---- 2-5. tutto il resto lo fa canaliai_pc.py --auto
export BASE="${BASE:-Qwen/Qwen3.5-2B}"
echo "Se macOS chiede di accettare connessioni in entrata, scegli CONSENTI (serve all'iPhone)."
KEEP=(); command -v caffeinate >/dev/null && KEEP=(caffeinate -i)   # il Mac non va in stop mentre addestra
"${KEEP[@]}" "$PY" canaliai_pc.py --auto --base "$BASE" "$@" || fail "CanaliAI PC si e' fermato con un errore"
