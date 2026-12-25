#!/bin/bash
# Prove delle immagini vere. Node: inquadrature (sempre). Swift (SWC="swiftc ..."): licenze, archivi, scelta, attribuzioni, cassetto.
set -e
cd "$(dirname "$0")"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; A=../../../CanaliAI
node inquadra.mjs
SWC=${SWC:-$(command -v swiftc || true)}; [ -n "$SWC" ] || { echo "(niente swiftc)"; exit 0; }
D=../../../training/distill/Sources/distill
$SWC $A/Agents/Immagini/*.swift $(ls $D/*.swift | grep -v main.swift) $A/Store/Diario.swift main.swift -o "$T/prova"
"$T/prova" "$PWD/risposte"
