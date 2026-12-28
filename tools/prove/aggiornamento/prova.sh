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
# i tipi di oggi, presi dal codice vero: messaggi e accessi
{ echo "import Foundation"
  sed -n '/^struct ChatMessage/,/^}/p' $A/Store/ChatStore.swift
  sed -n '/^struct SchedaAiuto/,/Il testo da copiare/p' $A/Agents/ChiediAiuto.swift | sed '$d'; echo '}'      # solo i dati, non il testo della domanda
  sed -n '/^struct ChatMedia:/,/^}/p' $A/Store/MediaFiles.swift
  sed -n '/^struct FotogrammaVisto/,/^}/p' $A/Agents/Visti.swift
  sed -n '/^struct Tollerante/,/^}/p; /^struct Attivita/,/^}/p; /^enum ContestoChat/,/^}/p' $A/Store/Conversazioni.swift
  sed -n '/^struct Visione/,/^}/p' $A/Agents/Occhiata.swift; echo 'enum SceltaUscita {'; sed -n '/^    struct Proposta/,/^    }/p' $A/Agents/SceltaUscita.swift; echo '}'
  echo "enum GoogleAuth {"; sed -n '/^    struct Tokens/,/^    }/p' $A/YouTube/GoogleAuth.swift; echo "}"
  echo "struct TastiChat: Codable, Hashable {}; struct Tocco: Sendable { var messaggio = UUID() }"
  echo "enum PartnerDati { static let permesso = \"\" }; enum RuleBook { static let speechLead = 0.2 }"
} > "$O/tipi.swift"
${SWC:-swiftc} -swift-version 5 "$O/tipi.swift" $A/Models/{Models,Duello,ImmagineVera}.swift $A/Agents/Curatore.swift $A/Store/{StorageCleaner,Migrazione,Archivio,Ripartenza}.swift $Q/{main,ripartenza}.swift -o "$O/prova"
P=""
if [ "$(uname)" = Linux ] && [ "$(id -u)" = 0 ] && mkdir "$O/piccola" && mount -t tmpfs -o size=1m tmpfs "$O/piccola" 2>/dev/null; then P="$O/piccola"; fi
"$O/prova" "$O/semi" "$O/lavoro" $P
