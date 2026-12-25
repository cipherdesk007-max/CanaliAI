#!/bin/bash
# Compila la logica vera dell'app (solo Foundation) e la prova. Serve swiftc; su Linux: SWIFTC="percorso/swiftc ..." tools/prove/canale/prova.sh
set -e
R="$(cd "$(dirname "$0")/../../.." && pwd)"; A="$R/CanaliAI"; T="$(mktemp -d)"; trap 'kill $P 2>/dev/null; rm -rf "$T"' EXIT
python3 "$R/tools/prove/canale/finto_youtube.py" > "$T/porta" & P=$!
until [ -s "$T/porta" ]; do sleep 0.1; done; N="$(cat "$T/porta")"
sed "s#https://www.googleapis.com/upload#http://127.0.0.1:$N/upload#" "$A/YouTube/YouTubeAPI.swift" > "$T/YouTubeAPI.swift"      # stesso codice, altro indirizzo
${SWIFTC:-swiftc} -swift-version 5 -O "$R/tools/prove/canale/main.swift" "$T/YouTubeAPI.swift" "$A"/YouTube/{Originalita,Partner,PartnerDati,RipresaCaricamento}.swift \
  "$A/Models/Models.swift" "$A/Voice/VoiceDisclosure.swift" "$A/Agents/RuleBook.swift" "$A/Agents/ScriptParser.swift" "$A/Agents/LLMEngine.swift" "$R/training/distill/Sources/distill/Platform.swift" -o "$T/prova"
NO_PROXY=127.0.0.1 no_proxy=127.0.0.1 "$T/prova" "$R" "$N"
