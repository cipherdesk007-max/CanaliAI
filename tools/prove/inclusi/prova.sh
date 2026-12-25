#!/bin/bash
# Prove di quello che si mette dentro l'app (tools/inclusi.py, tools/peso_ipa.sh, ModelloIncluso.swift). Serve swiftc (o SWC="swiftc ...").
set -e
cd "$(dirname "$0")/../../.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 tools/prove/inclusi/prova.py "$T/a" >"$T/log" 2>&1 || { cat "$T/log"; exit 1; }
tail -1 "$T/log"
${SWC:-swiftc} -swift-version 5 CanaliAI/Agents/ModelTier.swift CanaliAI/Store/ModelloIncluso.swift tools/prove/inclusi/main.swift -o "$T/prova"
"$T/prova" "$T/a/progetto/CanaliAI/Resources/ModelloIncluso"
printf '12345' > "$T/x.ipa"
./tools/peso_ipa.sh "$T/x.ipa" 5 >/dev/null
if ./tools/peso_ipa.sh "$T/x.ipa" 3 > "$T/peso"; then echo "NO  peso_ipa non si ferma"; exit 1; fi
grep -q "2 piu' del limite" "$T/peso"
echo "peso_ipa: bene"
