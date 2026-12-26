#!/bin/bash
# Rifa CanaliAI/Resources/Scene/scene.bundle.js da lib/*.js + Three.js (un solo script classico:
# niente moduli ES, che WKWebView blocca quando arrivano da uno schema personalizzato come scene://).
# OUT=/percorso/file.js scrive altrove (per i test, senza toccare il bundle dell'app).
set -e
cd "$(dirname "$0")/../CanaliAI/Resources/Scene"
# Il nucleo di Three.js non e' nel repo (.gitignore esclude le cartelle build/): se manca si scarica la stessa versione da npm.
CORE=./vendor/three/build/three.module.min.js
if [ ! -f "$CORE" ]; then
  TMP="$(mktemp -d)"; (cd "$TMP" && npm pack --silent three@0.170.0 >/dev/null && tar xzf three-0.170.0.tgz package/build/three.module.min.js)
  mkdir -p ./vendor/three/build && cp "$TMP/package/build/three.module.min.js" "$CORE"; rm -rf "$TMP"
fi
ESB="${ESBUILD:-npx -y esbuild@0.24}"; MOD="--alias:three=$CORE --alias:three/addons=./vendor/three/examples/jsm"
# catalogo.json nasce dalle schede dei costruttori; la stessa impronta finisce nel bundle. Se scheda e codice non combaciano ci si ferma qui.
TMPC="$(mktemp -d)"; trap 'rm -rf "$TMPC"' EXIT
$ESB lib/costruttori.js --bundle --format=cjs --platform=node --log-level=warning $MOD --outfile="$TMPC/costruttori.cjs"
IMPRONTA="$(node ../../../tools/catalogo.mjs "$TMPC/costruttori.cjs" "${CATALOGO:-catalogo.json}")"
$ESB lib/ingresso.js --bundle --format=iife --minify --target=safari16 $MOD "--define:__IMPRONTA__=\"$IMPRONTA\"" --outfile="${OUT:-scene.bundle.js}"
echo "catalogo $IMPRONTA"
