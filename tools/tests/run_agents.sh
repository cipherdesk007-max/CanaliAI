#!/bin/bash
# Prove degli agenti. Python sempre; con un compilatore Swift (SWC="swiftc ...") prova anche i file veri dell'app.
set -e
cd "$(dirname "$0")"; export PYTHONDONTWRITEBYTECODE=1
python3 test_script.py | tail -1
python3 lookpicker_ref.py | tail -1
python3 check_palettes.py
python3 check_scene_contract.py
SWC=${SWC:-$(command -v swiftc || true)}
[ -z "$SWC" ] && { echo "(niente swiftc: provato solo il riferimento Python)"; exit 0; }
A=../../CanaliAI/Agents; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 agents/dump.py "$T/casi.json"
cp ../../CanaliAI/Resources/Rules/looks.json fixtures/casi_grounding.json "$T/"
$SWC $A/{Agents,Curatore,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,WebFinder,LinkReader}.swift $A/Fonti/*.swift ../../CanaliAI/Models/{Models,Duello,ImmagineVera}.swift \
  ../../CanaliAI/Store/Diario.swift ../../training/distill/Sources/distill/Platform.swift agents/main.swift -o "$T/prova"
"$T/prova" "$T/casi.json"
