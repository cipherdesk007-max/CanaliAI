#!/bin/bash
# Rifa' i pesi di CanaliAI/Agents/Fiuto.swift dalle frasi di questa cartella. Serve numpy. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../../.."; F=tools/prove/impara/fiuto; O=$(mktemp -d); trap 'rm -rf "$O"' EXIT
cp $F/norma.swift $O/main.swift
echo 'protocol LLMEngine: Sendable { var name: String { get }; func complete(system: String, prompt: String) async throws -> String }
enum LLMError: Error { case vietato(String), nonCiRiesce(String) }' > $O/finto.swift
${SWC:-swiftc} -swift-version 5 -O -o $O/norma CanaliAI/Agents/{Permessi,Fiuto}.swift $O/{finto,main}.swift
python3 $F/testi.py $O/testi.txt
$O/norma $F/frasi.txt > $O/frasi.n; $O/norma $O/testi.txt > $O/testi.n
python3 $F/addestra.py $O/frasi.n $O/testi.n CanaliAI/Agents/Fiuto.swift
