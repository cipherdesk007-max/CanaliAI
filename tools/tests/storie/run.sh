#!/bin/bash
# Prove di storie e duelli con i file veri dell'app. Serve swiftc (o SWC="swiftc ..."). Uso: run.sh [spec.json]
set -e
cd "$(dirname "$0")"; SWC=${SWC:-swiftc}; A=../../../CanaliAI; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
$SWC $A/Agents/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,ChatBrain,Storie,Racconti,Curatore,WebFinder,LinkReader,Studio}.swift $A/Agents/Fonti/*.swift $A/Models/{Models,Duello,ImmagineVera}.swift $A/Store/{Diario,MediaScena}.swift \
  $A/Render/{SFXEngine,AudioMaster,MusicEngine}.swift ../../../training/distill/Sources/distill/Platform.swift finti.swift main.swift -o "$T/prova"
HOME="$T" CFFIXED_USER_HOME="$T" "$T/prova" "${1:-$T/spec.json}" "$T/tempi.json"
node tempi.mjs "$T/tempi.json"
# il programma del Mac accetta le stesse scene
PYTHONDONTWRITEBYTECODE=1 python3 - "${1:-$T/spec.json}" <<'P'
import json, sys
sys.path.insert(0, "../../../training/pc/studio")
import protocollo
s = json.load(open(sys.argv[1])); v = protocollo._spec(s)
assert [x.get("duel") for x in v["shots"]] == [x.get("duel") for x in s["shots"]] and any(x.get("duel") for x in v["shots"]), "duello perso per strada"
for k, x in (("a", "naruto"), ("arena", "../x"), ("hpA", 7), ("beats", [{"chi": "a", "mossa": "laser"}])):
    m = json.loads(json.dumps(s)); m["shots"][1]["duel"][k] = x
    try: protocollo._spec(m); raise SystemExit(f"accettato {k}={x}")
    except protocollo.NonValido: pass
print("programma del Mac: ok")
P
