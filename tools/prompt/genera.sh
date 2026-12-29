#!/bin/bash
# Scrive la guida per chi prepara i prompt: genera.sh USCITA.md [cartella con libPezzi, vedi tools/prove/intero/compila.sh]. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../.."; U=$(realpath -m "$1"); O=$(mktemp -d); trap 'rm -rf "$O"' EXIT; L=${2:-}
if [ -z "$L" ]; then APP=$O/app; mkdir -p "$APP" "$O/bin"; bash tools/prove/chat/app.sh "$APP" > /dev/null; bash tools/prove/intero/compila.sh "$O/bin" "$APP" > /dev/null; L=$O/bin; fi
${SWC:-swiftc} -swift-version 5 -I "$L" -L "$L" -lPezzi -o "$O/elenco" tools/prompt/elenco.swift
"$O/elenco" tools/prompt/guida.md "$U"
