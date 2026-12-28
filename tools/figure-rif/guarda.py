"""Il modello che guarda sceglie fra le foto trovate, con le domande dell'app (FotoCreata.domandaCiecaInglese). Miniature e crediti nel registro."""
import base64, io, json, subprocess, sys, time, urllib.request
from PIL import Image
S = {x["id"]: x for x in json.load(open("soggetti.json"))}; F = json.load(open("cand/elenco.json"))
def mini(f, lato, q=80):
    b = io.BytesIO(); i = Image.open(f).convert("RGB"); i.thumbnail((lato, lato)); i.save(b, "JPEG", quality=q); return base64.b64encode(b.getvalue()).decode()
p = subprocess.Popen(["./llama/llama-server", "-m", "testo.gguf", "--mmproj", "occhio.gguf", "--port", "8123", "-c", "4096", "--jinja", "-t", "4"], stdout=open("server.log", "w"), stderr=subprocess.STDOUT, env={"LD_LIBRARY_PATH": "llama"})
for _ in range(120):
    try: urllib.request.urlopen("http://127.0.0.1:8123/health", timeout=2); break
    except Exception: time.sleep(1)
def chiedi(img, t, n):
    r = {"messages": [{"role": "user", "content": [{"type": "image_url", "image_url": {"url": "data:image/jpeg;base64," + img}}, {"type": "text", "text": t}]}], "temperature": 0, "max_tokens": n, "chat_template_kwargs": {"enable_thinking": False}}
    q = urllib.request.Request("http://127.0.0.1:8123/v1/chat/completions", json.dumps(r).encode(), {"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(q, timeout=300))["choices"][0]["message"]["content"].strip()
scelte = {}
for f in F:
    if sum(x["vista"] and x["ok"] for x in scelte.get(f["id"], [])) >= 3: continue
    s = S[f["id"]]; i = mini(f["file"], 640); n = s["nome"]
    try:
        cieca = chiedi(i, "What is shown in this image? Answer only with the English name of the thing, one or two words.", 12)
        vista = chiedi(i, f"Is the {n} in this picture cut open, so that you can see what is inside it? Answer YES or NO." if s["dentro"] else f"Does this picture show one whole {n}, not only a part of it? Answer YES or NO.", 4)
    except Exception as e: print("OCCHIO errore", f["file"], e, flush=True); continue
    print("OCCHIO", f["file"], "|", cieca, "|", vista, "|", f["titolo"][:60], flush=True); print("IMMAGINE", f"{f['id']}-{f['n']}", mini(f["file"], 300, 70), flush=True)
    w = cieca.lower().replace("-", " "); ok = any(x.rstrip("s") in w for x in n.lower().split()[-1:] + s.get("altri", []))
    scelte.setdefault(f["id"], []).append({**f, "cieca": cieca, "vista": vista.upper().startswith("YES"), "ok": ok})
p.kill()
for k, v in scelte.items():
    # prima chi si riconosce ed e' aperta (o intera) come serve; poi chi fa vedere quello che serve; le altre no
    v.sort(key=lambda x: (not (x["ok"] and x["vista"]), not x["vista"], x["n"])); scelte[k] = [x for x in v if x["vista"] or x["ok"]]
    print("SCELTE", k, [(x["n"], x["cieca"]) for x in scelte[k]], flush=True)
json.dump(scelte, open("cand/scelte.json", "w"))
