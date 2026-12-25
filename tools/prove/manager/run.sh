#!/bin/bash
# Chi decide, piano, comandi, richieste, testi, commenti, quota, profilo: i file veri dell'app, con un YouTube finto. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."
O=$(mktemp -d); A=CanaliAI/Agents; Y=CanaliAI/YouTube; P=${PORTA:-8765}; export HOME=$O CFFIXED_USER_HOME=$O
echo 'import Foundation
enum YouTubeAPI { enum APIError: Error { case http(Int, String) } }' > "$O/finti.swift"
${SWC:-swiftc} $A/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,Regia,Indicazioni,TestiYouTube,Piano,ComandiPiano,Commenti}.swift $Y/{Quota,Profilo,YouTubeGestione}.swift \
  CanaliAI/Models/Models.swift CanaliAI/Store/Diario.swift training/distill/Sources/distill/Platform.swift "$O/finti.swift" tools/prove/manager/main.swift -o "$O/prova"
python3 tools/prove/manager/server.py "$P" & S=$!; trap 'kill $S; rm -rf "$O"' EXIT; sleep 1
"$O/prova" "$P"
