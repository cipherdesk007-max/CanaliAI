#!/bin/bash
# Le regole dell'utente: quaderno, lettura, protezioni, precedenze, chat vera, e il file scambiato col programma vero del Mac. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."
O=$(mktemp -d); trap 'rm -rf "$O"' EXIT; export HOME=$O CFFIXED_USER_HOME=$O; mkdir -p $O/Documents; APP=${APP:-$O}
bash tools/prove/chat/app.sh $APP
${SWC:-swiftc} -swift-version 5 -I $APP -L $APP -lApp -lFintoCombine -lFintoSwiftUI -o $O/prova tools/prove/regole/{leggi,main}.swift 2>&1 | grep -E "error|warning: (var|unused)" || true
# i pezzi delle istruzioni da togliere quando una regola dell'app e' spenta devono esserci davvero
python3 tools/prove/regole/pezzi.py
CANALIAI_HOME=$O/mac $O/prova "$PWD/tools/prove/regole/mac.py"
# le stesse regole dentro il giro vero degli Short
bash tools/prove/regole/giro.sh $O $APP
