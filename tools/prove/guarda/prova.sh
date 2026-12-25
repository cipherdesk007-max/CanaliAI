#!/bin/bash
# Guardare un esempio, ricavarne la scaletta, rifarla, pulire e scegliere quando pubblicare (senza rete e senza telefono).
set -e
cd "$(dirname "$0")/../../.."; A=CanaliAI/Agents; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
${SWC:-swiftc} $A/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,Curatore,WebFinder,LinkReader,Storie,ChatBrain,BrowserPilot,BrowserCompiti,Occhiata,Scaletta,ScalettaProva}.swift $A/Fonti/*.swift CanaliAI/YouTube/LettoreYouTube.swift \
  CanaliAI/Models/{Models,Duello}.swift CanaliAI/Store/Diario.swift training/distill/Sources/distill/Platform.swift tools/prove/guarda/*.swift -o "$T/prova"
"$T/prova"
