#!/bin/bash
# Piano, ok prima di pubblicare, profilo, commenti e autopilota dalla chat vera, con modello e YouTube finti. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."
O=$(mktemp -d); P=${PORTA:-8766}; export HOME=$O CFFIXED_USER_HOME=$O TMPDIR=$O; mkdir -p "$O/Documents"; APP=${APP:-$O}
bash tools/prove/chat/app.sh $APP
${SWC:-swiftc} -swift-version 5 -I $APP -L $APP -lApp -lFintoCombine -lFintoSwiftUI -o $O/prova tools/prove/manager/chat/*.swift 2>&1 | grep -E "error|warning: (var|unused)" || true
python3 tools/prove/manager/server.py "$P" & S=$!; trap 'kill $S; rm -rf "$O"' EXIT; for _ in $(seq 300); do (exec 3<>/dev/tcp/127.0.0.1/$P) 2>/dev/null && break; sleep 0.1; done
http_proxy= https_proxy=http://127.0.0.1:1 HTTPS_PROXY=http://127.0.0.1:1 no_proxy=127.0.0.1 "$O/prova" "$P"
