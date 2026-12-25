#!/bin/bash
# Tutte le prove della logica in Swift, una alla volta (senza telefono e senza rete). Su Linux: SWC="percorso/swiftc ..." tools/prove/tutte.sh
cd "$(dirname "$0")/../.."; SWC="${SWC:-swiftc} -swift-version 5"; export SWC SWIFTC="$SWC"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; male=()
giro() { local n=$1; shift; echo "== $n"; if "$@" > "$T/uscita" 2>&1; then tail -1 "$T/uscita"; else male+=("$n"); grep -E "error:|^ *NO |^KO" "$T/uscita" | head -20; tail -5 "$T/uscita"; fi; }
sola() { $SWC "${@}" -o "$T/sola" && "$T/sola"; }
giro modelli sola CanaliAI/Agents/ModelTier.swift tools/prove/main.swift
giro fresco env HOME="$T" CFFIXED_USER_HOME="$T" bash -c "\$SWC CanaliAI/Agents/{ModelTier,FastGeneration,LLMEngine}.swift CanaliAI/Store/{Ritmo,RitmoVivo,DiarioCalore}.swift training/distill/Sources/distill/Platform.swift tools/prove/fresco/main.swift -o $T/fresco && $T/fresco"
giro browser sola CanaliAI/Agents/{BrowserPilot,BrowserCompiti}.swift tools/prove/browser/main.swift
giro pausa sola CanaliAI/Agents/{BrowserPilot,BrowserCompiti,BrowserPausa}.swift tools/prove/pausa/main.swift
giro memoria sola CanaliAI/Agents/Curatore.swift tools/prove/memoria/main.swift
giro pulizia sola CanaliAI/Store/StorageCleaner.swift tools/prove/pulizia/main.swift
giro primo-piano sola CanaliAI/Store/PrimoPiano.swift tools/prove/primo-piano/main.swift
for p in chat/prova.sh fonti/prova.sh sottofondo/prova.sh lingue/run.sh youtube/run.sh canale/prova.sh link/prova.sh; do giro "${p%/*}" bash tools/prove/$p; done
giro storie bash tools/tests/storie/run.sh
giro agenti bash tools/tests/run_agents.sh
[ ${#male[@]} = 0 ] && echo "TUTTE LE PROVE RIUSCITE" || { echo "FALLITE: ${male[*]}"; exit 1; }
