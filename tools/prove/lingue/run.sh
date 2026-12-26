#!/bin/bash
# SWC="swiftc ..." ./run.sh
set -e
cd "$(dirname "$0")"; A=../../../CanaliAI; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
${SWC:-swiftc} $A/Agents/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,Curatore,WebFinder,LinkReader,TestoCopertina,Traduttore}.swift $A/Agents/Fonti/*.swift $A/Models/{Models,Duello,ImmagineVera}.swift $A/Store/{Diario,Sottotitoli}.swift \
  $A/Render/{AudioPipeline,AudioMaster,MusicEngine,SFXEngine,SpeechEngine,Doppiaggio}.swift $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift ../../../training/distill/Sources/distill/Platform.swift doppiaggio.swift main.swift -o "$T/prova"
"$T/prova"
