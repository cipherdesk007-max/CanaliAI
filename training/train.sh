#!/bin/bash
# Specializza un modello piccolo (per l'iPhone) sui compiti degli agenti di CanaliAI, con LoRA su Mac Apple Silicon.
#
#   ./train.sh                       usa i dati in data/ (distill + esportati dall'app)
#   Se in data/ c'e' un file seed-* si ferma: quegli esempi non sono dell'utente.
#   BASE=mlx-community/gemma-4-e4b-it-4bit ./train.sh
#   HF_REPO=tuonome/canaliai-qwen3-4b ./train.sh      carica anche il modello su Hugging Face
#
# Poi nell'app: Impostazioni > Motore AI > MLX > ID Hugging Face = il tuo HF_REPO.
set -e
cd "$(dirname "$0")"
BASE=${BASE:-mlx-community/Qwen3-4B-4bit}
ITERS=${ITERS:-800}
OUT=${OUT:-out}
SEMI="$(find data -name 'seed-*' 2>/dev/null)"
[ -z "$SEMI" ] || { echo "Mi fermo: in training/data ci sono esempi non dell'utente:"; echo "$SEMI"; echo "Spostali fuori da training/data e rilancia."; exit 1; }

[ "$(uname -m)" = "arm64" ] || { echo "MLX funziona solo sui chip Apple (M1 o successivo)."; echo "Mac Intel: usa training/pc/CanaliAI-PC.command (PyTorch) oppure training/colab/ (GPU gratuita)."; exit 1; }
MACOS_MAJOR=$(sw_vers -productVersion | cut -d. -f1)
if [ ! -d .venv ]; then
  python3 -m venv .venv
  .venv/bin/pip install -q --upgrade pip
  if [ "$MACOS_MAJOR" -lt 15 ]; then
    # macOS 13-14: le ultime versioni con pacchetti per questi sistemi (provate)
    .venv/bin/pip install -q "mlx==0.29.3" "mlx-lm==0.30.2" huggingface_hub
  else
    .venv/bin/pip install -q "mlx-lm>=0.32" huggingface_hub
  fi
fi
PY=.venv/bin

# 1) unisce tutti i dati: distillati dal modello insegnante, esportati dall'app (AirDrop in data/)
mkdir -p "$OUT/data"
cat data/*-train.jsonl data/canaliai-training*.jsonl 2>/dev/null | grep -v '^$' > "$OUT/data/all.jsonl" || true
cat data/*-valid.jsonl 2>/dev/null | grep -v '^$' > "$OUT/data/valid.jsonl" || true
N=$(wc -l < "$OUT/data/all.jsonl" | tr -d ' ')
[ "$N" -ge 20 ] || { echo "Solo $N esempi: genera prima dati con distill (vedi README)."; exit 1; }
# mescola e tiene una parte per la validazione se non c'e'
$PY/python - "$OUT/data" <<'PYCODE'
import json, random, sys, os
d = sys.argv[1]
rows = [l for l in open(os.path.join(d, "all.jsonl")) if l.strip()]
valid = [l for l in open(os.path.join(d, "valid.jsonl")) if l.strip()]
for l in rows + valid: json.loads(l)  # controlla che ogni riga sia JSON valido
random.Random(7).shuffle(rows)
if len(valid) < 5: valid, rows = rows[: max(5, len(rows) // 10)], rows[max(5, len(rows) // 10):]
open(os.path.join(d, "train.jsonl"), "w").write("".join(rows))
open(os.path.join(d, "valid.jsonl"), "w").write("".join(valid))
print(f"train: {len(rows)}  valid: {len(valid)}")
PYCODE

# 2) LoRA: --mask-prompt allena solo le risposte degli agenti, non le istruzioni
$PY/mlx_lm.lora --model "$BASE" --train --data "$OUT/data" \
  --iters "$ITERS" --batch-size 2 --num-layers 16 --learning-rate 1e-5 \
  --mask-prompt --steps-per-eval 100 --save-every 200 --adapter-path "$OUT/adapters"

# 3) prova veloce: il modello specializzato deve rispondere con JSON valido
PROMPT=$(head -1 "$OUT/data/valid.jsonl" | $PY/python -c "import json,sys; m=json.loads(sys.stdin.read())['messages']; print(m[1]['content'])")
echo "== prova del modello specializzato"
$PY/mlx_lm.generate --model "$BASE" --adapter-path "$OUT/adapters" --max-tokens 600 --prompt "$PROMPT /no_think" | tail -20

# 4) fonde l'adapter nel modello (pronto per l'iPhone) e, se richiesto, lo carica su Hugging Face
if [ -n "$HF_REPO" ]; then
  if [ -x $PY/hf ]; then $PY/hf auth whoami >/dev/null 2>&1 || $PY/hf auth login; else $PY/huggingface-cli whoami >/dev/null 2>&1 || $PY/huggingface-cli login; fi
  $PY/mlx_lm.fuse --model "$BASE" --adapter-path "$OUT/adapters" --save-path "$OUT/fused" \
    --upload-repo "$HF_REPO"
  echo "Caricato: $HF_REPO  ->  mettilo nell'app in Impostazioni > MLX > ID Hugging Face"
else
  $PY/mlx_lm.fuse --model "$BASE" --adapter-path "$OUT/adapters" --save-path "$OUT/fused"
  echo "Modello fuso in $OUT/fused. Per usarlo sull'iPhone caricalo su Hugging Face: HF_REPO=tuonome/nome ./train.sh"
fi
