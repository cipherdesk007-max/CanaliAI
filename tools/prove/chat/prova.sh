#!/bin/bash
# Fa girare davvero la chat (ChatStore, ChatCoda, Conversazioni, Turno) con app, browser e modello finti. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."
O=$(mktemp -d); trap 'rm -rf "$O"' EXIT; F=tools/prove/chat/finti; A=CanaliAI; export HOME=$O CFFIXED_USER_HOME=$O
for m in SwiftUI Combine; do ${SWC:-swiftc} -emit-module -emit-library -static -parse-as-library -module-name $m -I $O -emit-module-path $O/$m.swiftmodule -o $O/lib$m.a $F/$m.swift; done
${SWC:-swiftc} -I $O -L $O -lCombine -lSwiftUI -o $O/prova $F/{App,SoloChat}.swift $A/Store/{ChatStore,ChatCoda,Conversazioni,ChatMediaActions,MediaScena,StorieStore,MemoriaCanale,UscitaChat}.swift \
  $A/Agents/{ChatBrain,Turno,LLMEngine,LinkReader,Agents,Curatore,RuleBook,ScriptParser,LookPicker,Research,Grounding,ScheduleStudy,WebFinder,Storie,Racconti,BrowserPilot,BrowserCompiti,TestoCopertina,Traduttore,Occhiata,SceltaUscita,ComandiYouTube,CanaleGuidato}.swift $A/Agents/Fonti/*.swift $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift $A/YouTube/{YouTubeAPI,YouTubeExtra,RipresaCaricamento}.swift $A/Store/Diario.swift training/distill/Sources/distill/Platform.swift $A/Models/{Models,Duello}.swift tools/prove/chat/main.swift 2>&1 | grep -E "error|^/.*warning: (var|unused)" || true
$O/prova
