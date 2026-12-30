#!/bin/bash
# La prova intera: domanda, fonti, soggetti creati, testo, controllo, scena (serve un modello GGUF con la vista e llama-server): compila.sh uscita. Vedi main.swift per l'uso.
set -e
cd "$(dirname "$0")/../../../.."; A=CanaliAI
${SWC:-swiftc} -swift-version 5 $A/Agents/Giro/*.swift $A/Agents/{CopioneMio,CopioneScene,Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,ChatBrain,Storie,Racconti,Curatore,WebFinder,LinkReader}.swift \
  $A/Agents/Fonti/*.swift $A/Agents/Immagini/*.swift $A/Models/{Models,Duello,ImmagineVera}.swift $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift $A/Render/{SpeechEngine,AudioMaster,MusicEngine,SFXEngine,AudioPipeline}.swift training/distill/Sources/distill/Platform.swift \
  tools/prove/giro/intera/main.swift -o "$1"
