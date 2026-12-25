#!/bin/bash
# Guardare un esempio, ricavarne la scaletta, rifarla, pulire e scegliere quando pubblicare (senza rete e senza telefono).
set -e
cd "$(dirname "$0")/../../.."; A=CanaliAI/Agents; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
${SWC:-swiftc} $A/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,Curatore,WebFinder,LinkReader,Storie,ChatBrain,BrowserPilot,BrowserCompiti,Occhiata,Scaletta,ScalettaProva,SceltaUscita}.swift $A/Fonti/*.swift CanaliAI/YouTube/LettoreYouTube.swift \
  CanaliAI/Models/{Models,Duello}.swift CanaliAI/Store/{Diario,PuliziaVideo}.swift training/distill/Sources/distill/Platform.swift tools/prove/guarda/*.swift -o "$T/prova"
"$T/prova"
# la pulizia uccisa davvero in momenti diversi, poi ripresa
for s in 0 0.05 0.08 0.1 0.12 0.15; do
  D=$T/i$s; mkdir -p "$D"; mkfifo "$D/f"; "$T/prova" pulisci "$D" > "$D/f" & P=$!; read -r _ < "$D/f"; sleep $s; kill -9 $P 2>/dev/null || true; wait $P 2>/dev/null || true
  "$T/prova" riprendi "$D"
done
echo "PULIZIA INTERROTTA: 6 volte, sempre finita dopo"
