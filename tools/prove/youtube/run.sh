#!/bin/bash
# SWC="swiftc ..." ./run.sh
set -e
cd "$(dirname "$0")"; A=../../../CanaliAI; T=$(mktemp -d); python3 server.py > "$T/porta" & S=$!; trap 'kill $S; rm -rf "$T"' EXIT
${SWC:-swiftc} $A/Agents/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,Curatore,WebFinder,LinkReader,TestoCopertina,Traduttore,Tendenze,Piano,TestiYouTube}.swift $A/Agents/Fonti/*.swift $A/Agents/Immagini/Attribuzioni.swift $A/Models/{Models,Duello,ImmagineVera}.swift $A/Store/Diario.swift \
  $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift $A/YouTube/{Quota,YouTubeAPI,YouTubeExtra,RipresaCaricamento}.swift ../../../training/distill/Sources/distill/Platform.swift main.swift -o "$T/prova"
for _ in $(seq 300); do [ -s "$T/porta" ] && break; sleep 0.1; done
"$T/prova" "$(cat "$T/porta")"
