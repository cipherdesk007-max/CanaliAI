#!/bin/bash
# Frasi, link, anti-copia, canale guidato e lavori su YouTube con la chat vera e un YouTube finto. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."
O=$(mktemp -d); python3 tools/prove/link/server.py > $O/porta & S=$!; trap 'kill $S; rm -rf "$O"' EXIT; export HOME=$O CFFIXED_USER_HOME=$O; mkdir -p $O/Documents; APP=${APP:-$O}
bash tools/prove/chat/app.sh $APP
${SWC:-swiftc} -swift-version 5 -I $APP -L $APP -lApp -lFintoCombine -lFintoSwiftUI -o $O/prova tools/prove/link/{frasi,lavori,rifai,main}.swift 2>&1 | grep -E "error|warning: (var|unused)" || true
# niente rete vera: le ricerche nel web falliscono subito
for _ in $(seq 300); do [ -s "$O/porta" ] && break; sleep 0.1; done
http_proxy= https_proxy=http://127.0.0.1:1 HTTPS_PROXY=http://127.0.0.1:1 no_proxy=127.0.0.1 $O/prova "$(cat $O/porta)"
