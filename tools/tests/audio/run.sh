#!/bin/bash
# Compila il codice audio dell'app e lo prova. Serve swiftc (Mac con Xcode, o Swift per Linux):
#   bash tools/tests/audio/run.sh [voce.wav cartella-uscita]
# Con una voce (tre frasi) crea anche i video di prova solo audio e li misura con ffmpeg.
set -e
cd "$(dirname "$0")/../../.."
SWIFTC=${SWIFTC:-swiftc}
command -v ${SWIFTC%% *} >/dev/null || { echo "swiftc non trovato: prova saltata"; exit 0; }
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
R=CanaliAI/Render
$SWIFTC -swift-version 5 -O tools/tests/audio/main.swift $R/AudioMaster.swift $R/MusicEngine.swift $R/SFXEngine.swift $R/SpeechEngine.swift $R/AudioPipeline.swift CanaliAI/Models/Duello.swift CanaliAI/Voice/ItalianTextNormalizer.swift -o "$TMP/audio-test"
"$TMP/audio-test" check
[ -n "$1" ] || exit 0
OUT=${2:-$TMP/demo}; mkdir -p "$OUT"
ffmpeg -v error -y -i "$1" -ar 48000 -ac 1 -f f32le "$TMP/voce.f32"
seed=0; : > "$OUT/report.jsonl"
for c in neon:energetic cinematic:epic cinematic:tense documentary:calm pastel:warm synthwave:energetic nature:calm blueprint:mysterious luxury:warm; do
  seed=$((seed + 31)); "$TMP/audio-test" demo "$TMP/voce.f32" "$OUT" ${c%:*} ${c#*:} $seed musica | tee -a "$OUT/report.jsonl"
done
python3 tools/tests/audio/test_audio.py "$OUT"
