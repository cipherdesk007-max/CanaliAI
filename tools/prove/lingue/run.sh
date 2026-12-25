#!/bin/bash
# SWC="swiftc ..." ./run.sh
set -e
cd "$(dirname "$0")"; A=../../../CanaliAI; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
${SWC:-swiftc} $A/Agents/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,TestoCopertina,Traduttore}.swift $A/Models/Models.swift $A/Store/{Diario,Sottotitoli}.swift \
  $A/Render/{AudioPipeline,AudioMaster,MusicEngine,SFXEngine,SpeechEngine,Doppiaggio}.swift $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift ../../../training/distill/Sources/distill/Platform.swift doppiaggio.swift main.swift -o "$T/prova"
"$T/prova"
