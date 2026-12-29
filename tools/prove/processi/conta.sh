#!/bin/bash
# Quante frasi mostrano un processo: conta.sh frasi.txt [catalogo.json]. TIENI=file = dove lasciare il programma compilato.
set -e
cd "$(dirname "$0")/../../.."; A=CanaliAI; O=${TIENI:-$(mktemp -d)/conta}
[ -n "$TIENI" ] && [ -x "$O" ] || ${SWC:-swiftc} -swift-version 5 $A/Agents/Giro/*.swift $A/Agents/{CopioneMio,CopioneScene,Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,ChatBrain,Storie,Racconti,Curatore,WebFinder,LinkReader}.swift \
  $A/Agents/Fonti/*.swift $A/Agents/Immagini/*.swift $A/Models/{Models,Duello,ImmagineVera}.swift $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift $A/Render/{SpeechEngine,AudioMaster,MusicEngine,SFXEngine,AudioPipeline}.swift training/distill/Sources/distill/Platform.swift \
  tools/prove/processi/main.swift -o "$O"
"$O" "${2:-$A/Resources/Scene/catalogo.json}" "$1" $3
