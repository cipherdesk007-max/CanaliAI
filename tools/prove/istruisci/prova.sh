#!/bin/bash
# Istruzioni del canale, pilota, quanti video, descrizioni, numeri ufficiali: app vera con modello e YouTube finti. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."; O=$(mktemp -d); export HOME=$O CFFIXED_USER_HOME=$O TMPDIR=$O; mkdir -p "$O/Documents"; APP=${APP:-$O}
bash tools/prove/chat/app.sh $APP
${SWC:-swiftc} -swift-version 5 -I $APP -L $APP -lApp -lFintoCombine -lFintoSwiftUI -o $O/prova tools/prove/istruisci/main.swift 2>&1 | grep -E "error" || true
python3 tools/prove/istruisci/analytics.py > $O/porta & S=$!; trap 'kill $S; rm -rf "$O"' EXIT
for _ in $(seq 300); do [ -s $O/porta ] && break; sleep 0.1; done
http_proxy= https_proxy=http://127.0.0.1:1 HTTPS_PROXY=http://127.0.0.1:1 no_proxy=127.0.0.1 "$O/prova" "$(cat $O/porta)"
