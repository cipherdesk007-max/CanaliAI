#!/bin/bash
# chat.sh CARTELLA uscita.json: le domande al modello della chat di quella copia dell'app. SWC = il comando swiftc.
set -e
B=$(cd "$1" && pwd); USC=$2; QUI=$(cd "$(dirname "$0")" && pwd); O=$(mktemp -d); trap 'rm -rf "$O"' EXIT; export HOME=$O CFFIXED_USER_HOME=$O; mkdir -p $O/Documents
bash "$B/tools/prove/chat/app.sh" $O; mkdir $O/m; cp $QUI/chat.swift $O/m/main.swift
${SWC:-swiftc} -swift-version 5 -I $O -L $O -lApp -lCombine -lSwiftUI -o $O/conta $O/m/main.swift; $O/conta "$USC"
