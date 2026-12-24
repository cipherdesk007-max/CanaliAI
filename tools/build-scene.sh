#!/bin/bash
# Rifa CanaliAI/Resources/Scene/scene.bundle.js da lib/main.js + lib/stage.js + Three.js (un solo script classico:
# niente moduli ES, che WKWebView blocca quando arrivano da uno schema personalizzato come scene://).
set -e
cd "$(dirname "$0")/../CanaliAI/Resources/Scene"
npx -y esbuild@0.24 lib/main.js --bundle --format=iife --minify --target=safari16 \
  --alias:three=./vendor/three/build/three.module.min.js --alias:three/addons=./vendor/three/examples/jsm \
  --outfile=scene.bundle.js
