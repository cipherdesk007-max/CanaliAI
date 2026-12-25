#!/bin/bash
# Guardare un esempio, ricavarne la scaletta, rifarla, pulire e scegliere quando pubblicare (senza rete e senza telefono).
set -e
cd "$(dirname "$0")/../../.."; A=CanaliAI/Agents; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
${SWC:-swiftc} $A/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,Curatore,WebFinder,LinkReader,Storie,ChatBrain,BrowserPilot,BrowserCompiti,Occhiata,Scaletta,ScalettaProva,SceltaUscita}.swift $A/Fonti/*.swift CanaliAI/YouTube/LettoreYouTube.swift \
  CanaliAI/Models/{Models,Duello}.swift CanaliAI/Store/{Diario,PuliziaVideo}.swift training/distill/Sources/distill/Platform.swift tools/prove/guarda/*.swift -o "$T/prova"
"$T/prova"
# la pulizia uccisa davvero in momenti diversi, poi ripresa
for s in 0 0.1 0.2 0.3 0.45 0.7; do
  D=$T/i$s; mkdir -p "$D"
  "$T/prova" pulisci "$D" > "$D/f" & P=$!
  for _ in $(seq 200); do [ -s "$T/i$s/f" ] && break; sleep 0.02; done
  sleep $s; kill -9 $P 2>/dev/null || true; wait $P 2>/dev/null || true
  "$T/prova" riprendi "$T/i$s"
done
echo "PULIZIA INTERROTTA: 6 volte, sempre finita dopo"
# la pagina del lettore in un browser vero (solo dove c'e' Playwright)
if node -e "require('playwright')" 2>/dev/null && command -v ffmpeg >/dev/null; then node tools/prove/guarda/lettore.js "$T/prova" "$T"; else echo "(lettore in Chromium saltato: manca Playwright o ffmpeg)"; fi
