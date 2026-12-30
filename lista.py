"""Che cosa disegnare: lavori.json = [{"v": nome, "da": fotogramma, "a": fotogramma}]; senza da/a tutto il video. Un lavoro ogni 150 fotogrammi (5 secondi)."""
import json
out = []
for l in json.load(open("lavori.json")):
    tot = json.load(open(f"video/{l['v']}/lavoro/audio.json"))["fotogrammi"]
    for x in range(l.get("da", 0) // 150 * 150, min(tot, l.get("a", tot)), 150): out.append({"v": l["v"], "da": x, "a": min(tot, x + 150)})
print("pezzi=" + json.dumps(out))
