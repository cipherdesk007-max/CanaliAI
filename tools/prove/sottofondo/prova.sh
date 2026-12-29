#!/bin/bash
# Serve swiftc; su Linux: SWIFTC="percorso/swiftc ..." tools/prove/sottofondo/prova.sh
set -e
R="$(cd "$(dirname "$0")/../../.." && pwd)"; A="$R/CanaliAI"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
${SWIFTC:-swiftc} -swift-version 5 -O "$R/tools/prove/sottofondo/main.swift" "$A"/Store/{Notte,CodaMac,MacProtocollo}.swift "$A"/Agents/{ModelTier,Curatore}.swift "$A"/Models/{Models,Duello,ImmagineVera}.swift "$A/Agents/RuleBook.swift" \
  "$A/Agents/ScriptParser.swift" "$A/Agents/LLMEngine.swift" "$R/training/distill/Sources/distill/Platform.swift" "$A"/Render/{AudioMaster,MusicEngine,SFXEngine,SpeechEngine,AudioPipeline}.swift "$A/Voice/ItalianTextNormalizer.swift" -o "$T/prova"
"$T/prova"
