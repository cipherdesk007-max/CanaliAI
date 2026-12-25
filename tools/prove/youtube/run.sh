#!/bin/bash
# SWC="swiftc ..." ./run.sh
set -e
cd "$(dirname "$0")"; A=../../../CanaliAI; T=$(mktemp -d); python3 server.py > "$T/porta" & S=$!; trap 'kill $S; rm -rf "$T"' EXIT
${SWC:-swiftc} $A/Agents/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,TestoCopertina,Traduttore}.swift $A/Models/Models.swift $A/Store/Diario.swift \
  $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift $A/YouTube/{YouTubeAPI,YouTubeExtra}.swift ../../../training/distill/Sources/distill/Platform.swift main.swift -o "$T/prova"
"$T/prova" "$(cat "$T/porta")"
