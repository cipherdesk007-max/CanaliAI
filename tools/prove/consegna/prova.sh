#!/bin/bash
# Quello che l'utente deve vedere (PROGETTO 3.8 septies): Studio e indice, fotogrammi guardati, miniature delle pagine, orari del canale.
# Con playwright installato prova anche la freccia vera in Chromium (NODE_PATH=$(npm root -g)).
set -e
cd "$(dirname "$0")/../../.."; A=CanaliAI/Agents; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
{ echo "import Foundation"; sed -n '/^struct Tollerante/,/^}/p' CanaliAI/Store/Conversazioni.swift; } > "$T/tipi.swift"
${SWC:-swiftc} "$T/tipi.swift" $A/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,Curatore,WebFinder,LinkReader,Storie,ChatBrain,BrowserPilot,BrowserCompiti,BrowserPausa,Occhiata,Scaletta,ScalettaProva,SceltaUscita,ModelTier,Studio,Visti}.swift $A/Fonti/*.swift \
  CanaliAI/Models/{Models,Duello}.swift CanaliAI/Store/{Diario,MiniaturaPagina}.swift training/distill/Sources/distill/Platform.swift tools/prove/consegna/main.swift -o "$T/prova"
if NODE_PATH=${NODE_PATH:-$(npm root -g 2>/dev/null)} node -e 'require("playwright")' 2>/dev/null; then NODE_PATH=${NODE_PATH:-$(npm root -g)} node tools/prove/consegna/freccia.js || M=1; else echo "FRECCIA NON PROVATA: manca playwright"; fi
"$T/prova" && exit ${M:-0}
