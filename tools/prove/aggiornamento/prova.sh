#!/bin/bash
# Prova l'aggiornamento (Migrazione + StorageCleaner) dai dati di ogni versione pubblicata. Serve swiftc (o SWC="swiftc ...").
set -e
cd "$(dirname "$0")/../../.."
Q=tools/prove/aggiornamento; A=CanaliAI; O=$(mktemp -d)
fine() { [ -d "$O/piccola" ] && umount "$O/piccola" 2>/dev/null; rm -rf "$O"; }
trap fine EXIT
mkdir "$O/semi"
while read -r v _; do
  python3 $Q/semina.py "$O/semi/$v" "$v" > "$O/semi/$v.json"
done < $Q/versioni/elenco.txt
# i tipi di oggi, presi dal codice vero: messaggi, accessi e lettura del database
{ echo "import Foundation"
  sed -n '/^struct ChatMessage/,/^}/p' $A/Store/ChatStore.swift
  sed -n '/^struct ChatMedia:/,/^}/p' $A/Store/MediaFiles.swift
  sed -n '/^struct Tollerante/,/^}/p; /^struct Attivita/,/^}/p; /^enum ContestoChat/,/^}/p' $A/Store/Conversazioni.swift
  echo "enum GoogleAuth {"; sed -n '/^    struct Tokens/,/^    }/p' $A/YouTube/GoogleAuth.swift; echo "}"
  echo "enum PartnerDati { static let permesso = \"\" }; enum RuleBook { static let speechLead = 0.2 }"
  echo "enum LettoreDB {"; sed -n '/^    private struct DB:/,/^    func load/p' $A/Store/AppStore.swift | sed '$d; s/private //'; echo "}"
} > "$O/tipi.swift"
${SWC:-swiftc} -swift-version 5 "$O/tipi.swift" $A/Models/{Models,Duello}.swift $A/Agents/Curatore.swift $A/Store/{StorageCleaner,Migrazione}.swift $Q/main.swift -o "$O/prova"
P=""
if [ "$(uname)" = Linux ] && [ "$(id -u)" = 0 ] && mkdir "$O/piccola" && mount -t tmpfs -o size=1m tmpfs "$O/piccola" 2>/dev/null; then P="$O/piccola"; fi
"$O/prova" "$O/semi" "$O/lavoro" $P
