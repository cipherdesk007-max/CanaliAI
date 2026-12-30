#!/bin/bash
# Caricamenti e scritta "occupata" con le funzioni vere di AppStore. Serve swiftc (o SWC="swiftc ...").
set -e
Q="$(cd "$(dirname "$0")" && pwd)"; R="$(cd "$Q/../../.." && pwd)"; A="$R/CanaliAI"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 "$Q/estrai.py" "$R" "$Q" "$T/Store.swift"
${SWC:-swiftc} "$T/Store.swift" "$Q/main.swift" "$A"/Store/{Cartello,Diario}.swift "$A/Agents/CapireVideo.swift" "$A"/Agents/{Permessi,Fiuto}.swift "$A"/YouTube/{Originalita,Pubblicazione,RipresaCaricamento}.swift "$A"/Models/{Models,Duello,ImmagineVera}.swift "$A/Voice/VoiceDisclosure.swift" \
  "$A"/Agents/{Agents,RuleBook,ScriptParser,LLMEngine,LookPicker,Research,Grounding,ScheduleStudy,Curatore,WebFinder,LinkReader,ChatBrain,Storie,Turno,Studio}.swift "$A"/Agents/Fonti/*.swift "$A"/Agents/Immagini/Attribuzioni.swift "$R/training/distill/Sources/distill/Platform.swift" -o "$T/prova"
"$T/prova"
