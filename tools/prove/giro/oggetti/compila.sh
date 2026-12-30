#!/bin/bash
# Gli oggetti nuovi degli schemi col modello vero (serve un modello GGUF con l'occhio e llama-server): compila.sh uscita. Vedi main.swift per l'uso.
set -e
cd "$(dirname "$0")/../../../.."; A=CanaliAI
${SWC:-swiftc} -swift-version 5 $A/Agents/Giro/*.swift $A/Agents/{FonteMandata,CopioneMio,CopioneScene,Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,ChatBrain,Storie,Racconti,Curatore,WebFinder,LinkReader}.swift \
  $A/Agents/Fonti/*.swift $A/Agents/Immagini/*.swift $A/Models/{Models,Duello,ImmagineVera}.swift $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift $A/Render/{SpeechEngine,AudioMaster,MusicEngine,SFXEngine,AudioPipeline}.swift training/distill/Sources/distill/Platform.swift \
  tools/prove/giro/oggetti/main.swift -o "$1"
