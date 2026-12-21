#!/bin/bash
# CanaliAI PC — doppio clic per avviare. La prima volta installa tutto (5-10 minuti).
cd "$(dirname "$0")" || exit 1
HOME_DIR="$HOME/CanaliAI-PC"; VENV="$HOME_DIR/venv"; mkdir -p "$HOME_DIR"

pick_python() {
  for p in python3.12 python3.11 python3.10 /usr/bin/python3 python3; do
    command -v "$p" >/dev/null 2>&1 || continue
    v=$("$p" -c 'import sys;print(sys.version_info[0]*100+sys.version_info[1])' 2>/dev/null) || continue
    if [ "$v" -ge 309 ] && [ "$v" -le 312 ]; then echo "$p"; return; fi
  done
}

if [ ! -x "$VENV/bin/python" ]; then
  PY=$(pick_python)
  if [ -z "$PY" ]; then
    echo "Serve Python 3.9-3.12. Installo gli strumenti Apple (contengono Python 3.9)…"
    xcode-select --install 2>/dev/null
    echo "Finita l'installazione, fai di nuovo doppio clic su questo file."; read -r -p "Invio per chiudere"; exit 1
  fi
  echo "Uso $PY ($("$PY" --version))"
  "$PY" -m venv "$VENV" || exit 1
  "$VENV/bin/python" -m pip install -q --upgrade pip
  if [ "$(uname -s)" = Darwin ] && [ "$(uname -m)" = x86_64 ]; then
    TORCH="torch==2.2.2"   # ultima versione di PyTorch per Mac Intel
  else
    TORCH="torch>=2.2"
  fi
  echo "Installo PyTorch e le librerie AI (una volta sola)…"
  "$VENV/bin/python" -m pip install "$TORCH" -r requirements.txt || { rm -rf "$VENV"; echo "Installazione fallita"; read -r; exit 1; }
fi

if [ -z "$BASE" ]; then
  MEM=$(( $(sysctl -n hw.memsize 2>/dev/null || echo 17179869184) / 1073741824 ))
  if [ "$MEM" -ge 16 ]; then BASE="Qwen/Qwen3-1.7B"; else BASE="Qwen/Qwen3-0.6B"; fi
  echo "RAM: ${MEM} GB -> modello base $BASE"
fi
export BASE
echo "Se macOS chiede di accettare connessioni in entrata, scegli CONSENTI (serve all'iPhone)."
exec "$VENV/bin/python" canaliai_pc.py --base "$BASE" --preload "$@"
