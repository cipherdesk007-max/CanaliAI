import json, os
print("pezzi=" + json.dumps([{"v": v, "da": x, "a": min(n, x + 300)} for v in sorted(os.listdir("dati")) for n in [json.load(open(f"dati/{v}/lavoro/audio.json"))["fotogrammi"]] for x in range(0, n, 300)]))
