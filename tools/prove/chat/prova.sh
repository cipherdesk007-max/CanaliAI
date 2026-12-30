#!/bin/bash
# Fa girare davvero la chat (ChatStore, ChatCoda, Conversazioni, Turno) con app, browser e modello finti. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."
O=$(mktemp -d); trap 'rm -rf "$O"' EXIT; export HOME=$O CFFIXED_USER_HOME=$O; mkdir -p $O/Documents; APP=${APP:-$O}
bash tools/prove/chat/app.sh $APP
${SWC:-swiftc} -swift-version 5 -I $APP -L $APP -lApp -lFintoCombine -lFintoSwiftUI -o $O/prova tools/prove/chat/main.swift tools/prove/chat/{componenti,tutorial,swift,aiuto,misurate,soccorso}.swift 2>&1 | grep -E "error|warning: (var|unused)" || true
$O/prova
