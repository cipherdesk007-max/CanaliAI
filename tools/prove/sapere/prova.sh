#!/bin/bash
# Quello che l'app legge e impara: video, strumenti gratis, GitHub, studio, domande di oggi, "risolve prima di chiedere". Chat vera, internet, browser e modello finti. SWC = il comando swiftc.
# La pagina di YouTube salvata (finta) si prova con Chromium in tools/prove/sapere/pagina.js.   Col modello vero: tools/prove/sapere/vero.sh
set -e
cd "$(dirname "$0")/../../.."
O=$(mktemp -d); trap 'rm -rf "$O"' EXIT; export HOME=$O CFFIXED_USER_HOME=$O; mkdir -p $O/Documents; APP=${APP:-$O}
bash tools/prove/chat/app.sh $APP
${SWC:-swiftc} -swift-version 5 -I $APP -L $APP -lApp -lFintoCombine -lFintoSwiftUI -o $O/prova tools/prove/sapere/main.swift 2>&1 | grep -E "error|warning: (var|unused)" || true
https_proxy=http://127.0.0.1:1 HTTPS_PROXY=http://127.0.0.1:1 $O/prova CanaliAI/Resources/strumenti-web.json
