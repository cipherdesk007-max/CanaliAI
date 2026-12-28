#!/bin/bash
# Lo scarico dei modelli dal nostro progetto, con un server finto. "prova.sh vero" guarda la release vera (elenco e due file piccoli). SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."; O=$(mktemp -d); S=; trap '[ -n "$S" ] && kill $S; rm -rf "$O"' EXIT
${SWC:-swiftc} -swift-version 5 CanaliAI/Agents/AINostra.swift CanaliAI/Store/Specchio.swift tools/prove/specchio/main.swift -o "$O/prova"
if [ "$1" = vero ]; then "$O/prova" vero CanaliAI/Store; exit; fi
python3 tools/prove/specchio/server.py > "$O/porta" & S=$!
for _ in $(seq 300); do [ -s "$O/porta" ] && break; sleep 0.1; done
no_proxy=127.0.0.1 TMPDIR=$O "$O/prova" "$(cat "$O/porta")"
