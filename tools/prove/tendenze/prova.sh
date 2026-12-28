#!/bin/bash
# Studio delle tendenze, hashtag, descrizione, "pronto a pubblicare" e suono consigliato, con un YouTube finto. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."
O=$(mktemp -d); export HOME=$O CFFIXED_USER_HOME=$O; mkdir -p $O/Documents; APP=${APP:-$O}
bash tools/prove/chat/app.sh $APP
${SWC:-swiftc} -swift-version 5 -I $APP -L $APP -lApp -lFintoCombine -lFintoSwiftUI -o $O/prova tools/prove/tendenze/main.swift 2>&1 | grep -E "error|warning: (var|unused)" || true
python3 tools/prove/tendenze/server.py > $O/porta & S=$!; trap 'kill $S; rm -rf "$O"' EXIT
for _ in $(seq 300); do [ -s "$O/porta" ] && break; sleep 0.1; done
no_proxy=127.0.0.1 "$O/prova" "$(cat $O/porta)"
