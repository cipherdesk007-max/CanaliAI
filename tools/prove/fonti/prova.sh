#!/bin/bash
# Prove delle fonti con pagine salvate (niente rete): SWC="swiftc ..." tools/prove/fonti/prova.sh
set -e
cd "$(dirname "$0")/../../.."; A=CanaliAI/Agents; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
${SWC:-swiftc} $A/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,Curatore,WebFinder,LinkReader}.swift $A/Fonti/*.swift CanaliAI/Models/{Models,Duello,ImmagineVera}.swift \
  CanaliAI/Store/Diario.swift training/distill/Sources/distill/Platform.swift tools/prove/fonti/{main,largo}.swift -o "$T/prova"
"$T/prova" tools/prove/fonti/pagine
