#!/bin/bash
# Frasi, link, anti-copia, canale guidato e lavori su YouTube con la chat vera e un YouTube finto. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."
O=$(mktemp -d); python3 tools/prove/link/server.py > $O/porta & S=$!; trap 'kill $S; rm -rf "$O"' EXIT; F=tools/prove/chat/finti; A=CanaliAI; export HOME=$O CFFIXED_USER_HOME=$O; mkdir -p $O/Documents
for m in SwiftUI Combine; do ${SWC:-swiftc} -emit-module -emit-library -static -parse-as-library -module-name $m -I $O -emit-module-path $O/$m.swiftmodule -o $O/lib$m.a $F/$m.swift; done
# gli indirizzi fissi di YouTubeAPI vanno al server finto
sed 's#"https://www.googleapis.com/#"\\(YouTubeExtra.base)/#' $A/YouTube/YouTubeAPI.swift > $O/YouTubeAPI.swift
${SWC:-swiftc} -I $O -L $O -lCombine -lSwiftUI -o $O/prova $F/App.swift $A/Store/{ChatStore,ChatCoda,Conversazioni,ChatMediaActions,LavoriStore,Sottotitoli,Diario,MediaScena,MemoriaCanale,UscitaChat,RifaiStore}.swift \
  $A/Agents/{ComandiYouTube,CanaleGuidato,ChatBrain,Turno,LLMEngine,LinkReader,Curatore,ScriptParser,RuleBook,Grounding,Agents,Research,LookPicker,ScheduleStudy,WebFinder,Traduttore,Storie,Racconti,BrowserPilot,BrowserCompiti,TestoCopertina,Occhiata,Scaletta,ScalettaProva,SceltaUscita}.swift \
  $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift $O/YouTubeAPI.swift $A/YouTube/{YouTubeExtra,RipresaCaricamento,SchedaVideo,Rifacimento,LavoriYouTube,Originalita}.swift training/distill/Sources/distill/Platform.swift \
  $A/Agents/Fonti/*.swift $A/Models/{Models,Duello}.swift tools/prove/link/{finti,frasi,lavori,rifai,main}.swift 2>&1 | grep -E "error|^/.*warning: (var|unused)" || true
# niente rete vera: le ricerche nel web falliscono subito
http_proxy= https_proxy=http://127.0.0.1:1 HTTPS_PROXY=http://127.0.0.1:1 no_proxy=127.0.0.1 $O/prova "$(cat $O/porta)"
