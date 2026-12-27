#!/bin/bash
# Il laboratorio: la pagina chiusa e il giro del programmino. Senza Playwright con Chromium si salta, e lo si dice.
set -e
cd "$(dirname "$0")/../../.."; Q=tools/prove/laboratorio; T=$(mktemp -d); P=; trap '[ -n "$P" ] && kill $P 2>/dev/null; rm -rf "$T"' EXIT
${SWC:-swiftc} CanaliAI/Agents/Laboratorio.swift CanaliAI/Agents/Componenti.swift CanaliAI/Agents/ComponentiDiSerie.swift $Q/main.swift $Q/vero.swift $Q/componenti.swift -o "$T/prova"
command -v node > /dev/null || { echo "SALTATA: manca node (la parte in Swift si compila)"; exit 0; }
[ -z "$MODELLO" ] && { node $Q/pagina.js | tee "$T/pagina"; grep -q "^SALTATA" "$T/pagina" && exit 0; grep -q riusciti "$T/pagina"; }
PIGRO=$MODELLO node $Q/banco.js servi "$T/porta" & P=$!
for _ in $(seq 100); do [ -s "$T/porta" ] && break; kill -0 $P 2>/dev/null || { echo "il banco non parte"; exit 1; }; sleep 0.1; done
# MODELLO=http://127.0.0.1:8199 FUORI=/cartella : gli otto compiti col modello vero (COSA=componenti: i dieci componenti per i video)
if [ -n "$MODELLO" ]; then "$T/prova" "$T/porta" ${COSA:-vero} "$MODELLO" $FUORI; else "$T/prova" "$T/porta"; fi
