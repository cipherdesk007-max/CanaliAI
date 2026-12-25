#!/bin/bash
# La chat vera (ChatStore, ChatGestione, Gestione) con app e modello finti e un YouTube finto. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."
O=$(mktemp -d); A=CanaliAI/Agents; F=tools/prove/manager; P=${PORTA:-8766}; export HOME=$O CFFIXED_USER_HOME=$O TMPDIR=$O; mkdir -p "$O/Documents"
for m in Combine SwiftUI; do
  [ $m = SwiftUI ] && echo '@_exported import Combine' > $O/SwiftUI.swift || cp $F/chat/Combine.swift $O/
  ${SWC:-swiftc} -emit-module -emit-library -static -parse-as-library -module-name $m -I $O -emit-module-path $O/$m.swiftmodule -o $O/lib$m.a $O/$m.swift; done
${SWC:-swiftc} -swift-version 5 -I $O -L $O -lSwiftUI -lCombine -o $O/prova $F/chat/App.swift $F/chat/main.swift CanaliAI/Store/{ChatStore,ChatGestione,Gestione,Diario}.swift \
  $A/{Agents,ChatBrain,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,Regia,Indicazioni,TestiYouTube,Piano,ComandiPiano,Commenti}.swift \
  CanaliAI/YouTube/{Quota,Profilo,YouTubeGestione}.swift CanaliAI/Models/Models.swift training/distill/Sources/distill/Platform.swift 2>&1 | grep -E "error" || true
python3 $F/server.py "$P" & S=$!; trap 'kill $S; rm -rf "$O"' EXIT; sleep 1
"$O/prova" "$P"
