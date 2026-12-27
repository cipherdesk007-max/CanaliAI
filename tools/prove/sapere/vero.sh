#!/bin/bash
# Le stesse cose col modello vero e la ricerca vera di GitHub; il resto del web e' una copia finta (VERO=1: internet vero).   SERVER=http://127.0.0.1:PORTA (llama-server) APP=cartella bash tools/prove/sapere/vero.sh [richieste|misura]
set -e
cd "$(dirname "$0")/../../.."
O=$(mktemp -d); trap 'rm -rf "$O"' EXIT; export HOME=$O CFFIXED_USER_HOME=$O; mkdir -p $O/Documents; APP=${APP:-$O}
bash tools/prove/chat/app.sh $APP
mkdir $O/s; cp tools/prove/sapere/vero.swift $O/s/main.swift
${SWC:-swiftc} -swift-version 5 -I $APP -L $APP -lApp -lFintoCombine -lFintoSwiftUI -o $O/prova $O/s/main.swift 2>&1 | grep -E "error" || true
$O/prova "${1:-richieste}" CanaliAI/Resources/strumenti-web.json tools/prove/sapere/pagine/web.json
