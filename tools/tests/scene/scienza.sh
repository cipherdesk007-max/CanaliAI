#!/bin/bash
# Prova del modulo "scienza spiegata" senza schermo (Node).
set -e
cd "$(dirname "$0")"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
V=../../../CanaliAI/Resources/Scene/vendor/three
npx -y esbuild@0.24 scienza.mjs --bundle --platform=node --format=cjs --log-level=error --alias:three=$V/build/three.module.min.js --alias:three/addons=$V/examples/jsm --outfile="$T/s.cjs"
node "$T/s.cjs"
