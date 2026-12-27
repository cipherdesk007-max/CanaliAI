#!/bin/bash
# Senza Mac: il progetto scritto dalla prova si legge davvero coi tipi dell'app, e il controllo dell'aggiornamento vede i guai
# (con un simulatore finto). Serve swiftc (o SWC="swiftc ..."). APP = l'app gia' compilata da tools/prove/chat/app.sh.
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 tools/telefono/prova_aggiornamento.py
# le schede che la prova apre ci sono davvero nell'app, e i passi attesi sono quelli che la prova fa
python3 - <<'P'
import re, sys
leggi = lambda f: open(f, encoding="utf-8").read()
app, prova = leggi("CanaliAI/App/CanaliAIApp.swift"), leggi("tools/telefono/Prova/ProvaTelefono.swift") + leggi("tools/telefono/Prova/Attrezzi.swift")
ci_sono = set(re.findall(r'tabItem \{ Label\("([^"]+)"', app)) | set(re.findall(r'accessibilityLabel\("([^"]+)"', app))
usate = set(re.findall(r'\bapri\("([^"]+)"\)', prova)) | set(re.findall(r'\bscheda\("([^"]+)"\)', prova))
no = sorted(usate - ci_sono)
viste = "".join(leggi(f) for f in __import__("glob").glob("CanaliAI/Views/*.swift"))
no += [t for t in re.findall(r'navigationBars\["([^"]+)"\]', prova) if f'navigationTitle("{t}")' not in viste]
passi, attesi = set(re.findall(r'T\.passo\("([^"]+)"', prova)), leggi("tools/telefono/riassunto.py").split("]")[0]
no += [f"passo non atteso: {p}" for p in sorted(passi) if f'"{p}"' not in attesi]
if not usate or no: print("copione: la prova del telefono cerca cose che nell'app non ci sono:", no); sys.exit(1)
print("copione: schede e pagine della prova ci sono")
P
APP=${APP:-$T/app}; bash tools/prove/chat/app.sh "$APP"
cat > "$T/main.swift" <<'S'
import Foundation
@testable import App
let frasi = [("Il polpo ha tre cuori.", "Tre cuori"), ("E il suo sangue è blu.", "Sangue blu")]
let d = try JSONSerialization.data(withJSONObject: Copione.db(id: "00000000-0000-4000-8000-0000000000A1", titolo: "Il polpo ha tre cuori", look: "documentary", frasi: frasi))
var p = try JSONDecoder().decode(Archivio.self, from: d)
let canale = p.channels[0], problemi = RuleBook.enforce(&p.projects[0], channel: canale)
guard problemi.isEmpty && p.projects[0].look == .documentary && !ScriptParser.isTemplateScript(p.projects[0].shots.map(\.narration)) else { print("copione: \(problemi)"); exit(1) }
let q = try JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as! [String: Any]
let primo = (q["projects"] as! [[String: Any]])[0]
guard primo["id"] as? String == "00000000-0000-4000-8000-0000000000A1" && primo["status"] as? String == "draft" else { print("copione: stato"); exit(1) }
// la domanda seminata per la prova dei tasti e' quella che scrive l'app
let m = [ChatMessage].leggi(try JSONSerialization.data(withJSONObject: Copione.chat(domanda: "I topi", messaggio: "00000000-0000-4000-8000-0000000000D4")))?.first
let vera = TastiChat.per(.crea(.init(name: "crea_short", channel: "Canale di prova", topic: "I topi", value: PortaUtente.valore), detto: "fammi uno Short: I topi"))
guard m?.tasti == vera else { print("copione: i tasti della prova non sono quelli dell'app: \(m?.tasti as Any)"); exit(1) }
print("copione: a posto")
S
read -r -a SWIFTC <<< "${SWC:-swiftc}"
"${SWIFTC[@]}" -swift-version 5 -I "$APP" "$T/main.swift" tools/telefono/Prova/Copione.swift -L "$APP" -lApp -lFintoSwiftUI -lFintoCombine -o "$T/prova" && "$T/prova"
