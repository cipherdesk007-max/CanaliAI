#!/bin/bash
# Il progetto scritto dalla prova si legge davvero coi tipi dell'app? Basta swiftc (Mac o Linux), pochi secondi.
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/main.swift" <<'S'
import Foundation
enum JSONExtract { static func object<T: Decodable>(_ t: T.Type, from s: String) throws -> T { try JSONDecoder().decode(t, from: Data(s.utf8)) } }
struct DB: Codable { var channels: [Channel]; var projects: [VideoProject] }
let frasi = [("Il polpo ha tre cuori.", "Tre cuori"), ("E il suo sangue è blu.", "Sangue blu")]
let d = try JSONSerialization.data(withJSONObject: Copione.db(id: "00000000-0000-4000-8000-0000000000A1", titolo: "Il polpo ha tre cuori", look: "documentary", frasi: frasi))
var p = try JSONDecoder().decode(DB.self, from: d)
let canale = p.channels[0], problemi = RuleBook.enforce(&p.projects[0], channel: canale)
precondition(problemi.isEmpty && p.projects[0].look == .documentary && !ScriptParser.isTemplateScript(p.projects[0].shots.map(\.narration)), "\(problemi)")
let q = try JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as! [String: Any]
let primo = (q["projects"] as! [[String: Any]])[0]
precondition(primo["id"] as? String == "00000000-0000-4000-8000-0000000000A1" && primo["status"] as? String == "draft")
print("copione: a posto")
S
read -r -a SWIFTC <<< "${SWC:-swiftc}"
"${SWIFTC[@]}" "$T/main.swift" tools/telefono/Prova/Copione.swift CanaliAI/Models/Models.swift CanaliAI/Agents/{RuleBook,ScriptParser}.swift -o "$T/prova" && "$T/prova"
