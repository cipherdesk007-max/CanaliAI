#!/bin/bash
# Monetizza, originalita', ripresa dei caricamenti e la decisione unica sui video veri. SWC = il comando swiftc.
set -e
R="$(cd "$(dirname "$0")/../../.." && pwd)"; cd "$R"; O=$(mktemp -d); python3 tools/prove/canale/finto_youtube.py > $O/porta & P=$!; trap 'kill $P 2>/dev/null; rm -rf "$O"' EXIT
export HOME=$O CFFIXED_USER_HOME=$O; mkdir -p $O/Documents; APP=${APP:-$O}
bash tools/prove/chat/app.sh $APP
${SWC:-swiftc} -swift-version 5 -O -I $APP -L $APP -lApp -lFintoCombine -lFintoSwiftUI -o $O/prova tools/prove/canale/main.swift 2>&1 | grep -E "error|warning: (var|unused)" || true
for _ in $(seq 300); do [ -s "$O/porta" ] && break; sleep 0.1; done
NO_PROXY=127.0.0.1 no_proxy=127.0.0.1 $O/prova "$R" "$(cat $O/porta)"
