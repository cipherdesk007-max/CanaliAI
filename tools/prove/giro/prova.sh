#!/bin/bash
# Prove del giro che scrive gli Short, con modello e pagina finti. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."; A=CanaliAI; O=${TIENI:-$(mktemp -d)}; [ -n "$TIENI" ] || trap 'rm -rf "$O"' EXIT; export HOME=$O CFFIXED_USER_HOME=$O
${SWC:-swiftc} -swift-version 5 $A/Agents/Giro/*.swift $A/Agents/{FonteMandata,Permessi,Fiuto,CopioneMio,CopioneScene,Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,ChatBrain,Storie,Racconti,Curatore,WebFinder,LinkReader}.swift \
  $A/Agents/Fonti/*.swift $A/Agents/Immagini/*.swift $A/Models/{Models,Duello,ImmagineVera}.swift $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift $A/Render/{SpeechEngine,AudioMaster,MusicEngine,SFXEngine,AudioPipeline}.swift training/distill/Sources/distill/Platform.swift $A/Store/AppStore+Regista.swift \
  tools/prove/giro/*.swift -o "$O/giro"
"$O/giro" tools/prove/giro/contratto tools/prove/giro/contratto
