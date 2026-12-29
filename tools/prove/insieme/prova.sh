#!/bin/bash
# Telefono e Mac insieme, con due macchine finte. GIORNI=250: piu' giornate a caso. TIENI=percorso: lascia li' il programma (serve a test_insieme.py). Su Linux: SWIFTC="percorso/swiftc ..." tools/prove/insieme/prova.sh
set -e
R="$(cd "$(dirname "$0")/../../.." && pwd)"; A="$R/CanaliAI"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
${SWIFTC:-swiftc} -swift-version 5 -O "$R/tools/prove/insieme/main.swift" "$A"/Store/{Direttore,LavoriInsieme,CodaMac,MacProtocollo}.swift "$A/Render/ProvaUguali.swift" "$A"/Agents/{ModelTier,Curatore}.swift "$A"/Models/{Models,Duello,ImmagineVera}.swift "$A/Agents/RuleBook.swift" \
  "$A/Agents/ScriptParser.swift" "$A/Agents/LLMEngine.swift" "$R/training/distill/Sources/distill/Platform.swift" "$A"/Render/{AudioMaster,MusicEngine,SFXEngine,SpeechEngine,AudioPipeline}.swift "$A/Voice/ItalianTextNormalizer.swift" -o "$T/prova"
if [ -n "$TIENI" ]; then cp "$T/prova" "$TIENI"; fi
if [ -w /dev/shm ]; then export TMPDIR=/dev/shm; fi          # migliaia di file piccoli: in memoria
"$T/prova"
