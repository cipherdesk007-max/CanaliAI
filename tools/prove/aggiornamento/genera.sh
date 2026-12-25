#!/bin/bash
# Rifa' versioni/<commit>/: canali, video, chat e accesso scritti con i tipi VERI delle versioni pubblicate, presi dalla storia git.
# Serve solo se si aggiunge una versione. SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."
Q=tools/prove/aggiornamento; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 $Q/pieno.py > "$T/pieno.json"
# ogni IPA pubblicata, dalla prima; una cartella per ogni gruppo con lo stesso formato
TUTTE="44e2bc4 f1f0ed3 87775e4 6b6b3cc 51a8136 0e32daf d4a60b2 4c6c062 518e38e ec29a37 926b9e0 8be990d e091222 261c05a a20ffcc cc53655 c6ab3bb 405d3ee 004e32f 475f3b5 36c15d0 1b3d7ca fbc4752 381b457 695dfa8 891b64c 1a504d0 3d25d61 0eda9fd 617e757 a054332 247915d f32ce2c 346d629"
pezzo() { git show "$1:CanaliAI/$2" 2>/dev/null | sed -n "$3" || true; }
rm -rf $Q/versioni; mkdir $Q/versioni; prima=""
for c in $TUTTE; do
  { echo "import Foundation"; git show "$c:CanaliAI/Models/Models.swift"; pezzo $c Store/ChatStore.swift '/^struct ChatMessage/,/^}/p'; pezzo $c Store/MediaFiles.swift '/^struct ChatMedia:/,/^}/p'
    echo "enum GoogleAuth {"; pezzo $c YouTube/GoogleAuth.swift '/^    struct Tokens/,/^    }/p'; echo "}"; } > "$T/tipi.swift"
  if [ -n "$prima" ] && cmp -s "$T/tipi.swift" "$T/prima.swift"; then echo "$c $prima" >> $Q/versioni/elenco.txt; continue; fi
  cp "$T/tipi.swift" "$T/prima.swift"; prima=$c; echo "$c $c" >> $Q/versioni/elenco.txt
  CHAT=""; grep -q "^struct ChatMessage" "$T/tipi.swift" && CHAT='rifai([ChatMessage].self, "chat", "canaliai-chat.json")'
  cat > "$T/main.swift" <<S
import Foundation
enum RuleBook { static let speechLead = 0.2 }
struct DB: Codable { var channels: [Channel]; var projects: [VideoProject] }
let pieno = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
func rifai<T: Codable>(_ t: T.Type, _ k: String, _ nome: String) {
    let v = try! JSONDecoder().decode(t, from: JSONSerialization.data(withJSONObject: pieno[k]!))
    try! JSONEncoder().encode(v).write(to: URL(fileURLWithPath: CommandLine.arguments[2] + "/" + nome))
}
rifai(DB.self, "db", "canaliai.json"); rifai(GoogleAuth.Tokens.self, "tokens", "accesso.json"); $CHAT
S
  mkdir "$Q/versioni/$c"
  ${SWC:-swiftc} -swift-version 5 "$T/tipi.swift" "$T/main.swift" -o "$T/genera" 2>&1 | grep error: || true
  "$T/genera" "$T/pieno.json" "$Q/versioni/$c"
  echo "$c: $(ls "$Q/versioni/$c" | tr '\n' ' ')"
done
