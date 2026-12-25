#!/bin/bash
# Prove della scena senza telefono. Sempre: numeri e oggetti (Node). Con Playwright e Chrome: anche i fotogrammi veri (fotogrammi.js).
set -e
cd "$(dirname "$0")"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
V=../../../CanaliAI/Resources/Scene/vendor/three
npx -y esbuild@0.24 numeri.mjs --bundle --platform=node --format=cjs --log-level=error --alias:three=$V/build/three.module.min.js --alias:three/addons=$V/examples/jsm --outfile="$T/n.cjs"
node "$T/n.cjs"
[ -n "$PLAYWRIGHT" ] || { echo "(fotogrammi: imposta PLAYWRIGHT=/percorso/node_modules/playwright e CHROME=/percorso/chrome)"; exit 0; }
node storie.js
node fotogrammi.js
