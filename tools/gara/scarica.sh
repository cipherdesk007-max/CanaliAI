# scarica.sh nome cartella: il modello alla revisione fissa, con l'impronta controllata
set -euo pipefail
M="$(dirname "$0")/modelli.json"; g(){ jq -r ".\"$1\".$2" "$M"; }
mkdir -p "$2"; curl -sSfL --retry 5 --retry-all-errors "https://huggingface.co/$(g $1 repo)/resolve/$(g $1 rev)/$(g $1 file)" -o "$2/$1.gguf"
echo "$(g $1 sha256)  $2/$1.gguf" | sha256sum -c -
