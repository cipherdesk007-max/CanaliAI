#!/bin/bash
# Dal browser al video: pagine finte (anche ostili) lette in Chromium con lo script dell'app, licenze, e la chat vera con archivi finti. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."; Q=tools/prove/immagine-web
O=$(mktemp -d); trap 'rm -rf "$O"' EXIT; export HOME=$O CFFIXED_USER_HOME=$O; mkdir -p $O/Documents $O/viste; APP=${APP:-$O}
NP=${NODE_PATH:-$(npm root -g 2>/dev/null)}; [ -d /opt/node-tools/node_modules/playwright ] && NP=$NP:/opt/node-tools/node_modules
if NODE_PATH=$NP node -e 'require("playwright")' 2>/dev/null; then NODE_PATH=$NP node $Q/pagine.js $O/viste; else echo "PAGINE NON PROVATE: manca playwright"; fi
bash tools/prove/chat/app.sh $APP
${SWC:-swiftc} -swift-version 5 -I $APP -L $APP -lApp -lFintoCombine -lFintoSwiftUI -o $O/prova $Q/main.swift 2>&1 | grep -E "error|warning: (var|unused)" || true
$O/prova $O/viste tools/tests/immagini/risposte
