"""Dalla frase della voce alla frase inglese per il disegnatore. Le stesse istruzioni di CanaliAI/Agents/Giro/FiguraGenerata.swift."""
import json, os, re, subprocess, sys, time, unicodedata, urllib.parse, urllib.request
def server(modello="testo.gguf", porta=8301):
    s = subprocess.Popen(["llama/llama-server", "-m", modello, "--port", str(porta), "-t", "4", "-c", "4096", "-np", "1"], stdout=open("s.log", "w"), stderr=subprocess.STDOUT, env={**os.environ, "LD_LIBRARY_PATH": "llama"})
    for _ in range(180):
        try: urllib.request.urlopen(f"http://127.0.0.1:{porta}/health", timeout=2); return s
        except Exception:
            if s.poll() is not None: sys.exit("server fermo: " + open("s.log").read()[-1500:])
            time.sleep(1)
def chiedi(sistema, testo, tetto=170, temp=0.3, seme=7):
    r = urllib.request.Request("http://127.0.0.1:8301/v1/chat/completions", json.dumps({"messages": [{"role": "system", "content": sistema}, {"role": "user", "content": testo}], "temperature": temp, "seed": seme, "max_tokens": tetto, "chat_template_kwargs": {"enable_thinking": False}}).encode(), {"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(r, timeout=600))["choices"][0]["message"]["content"].strip()
def wiki(lingua, **q):
    q = {"action": "query", "format": "json", "formatversion": "2", "redirects": "1", **q}
    for k in range(4):
        try: return json.load(urllib.request.urlopen(urllib.request.Request(f"https://{lingua}.wikipedia.org/w/api.php?" + urllib.parse.urlencode(q), headers={"User-Agent": "prova-figure/1.0"}), timeout=30))["query"]
        except Exception as e: err = e; time.sleep(3 * (k + 1))
    print("WIKI", lingua, err, flush=True); return {}
def voce(cosa):
    """Titolo inglese e testo italiano della voce di Wikipedia che parla della cosa: col suo nome, se no la prima che trova cercando."""
    B = dict(prop="langlinks|pageprops|extracts", explaintext="1", lllang="en")
    def buona(p): return bool(p.get("langlinks")) and "disambiguation" not in (p.get("pageprops") or {})
    for q in [dict(titles=cosa[:1].upper() + cosa[1:]), dict(generator="search", gsrsearch=cosa, gsrlimit="3", gsrnamespace="0")]:
        P = sorted(wiki("it", **B, **q).get("pages") or [], key=lambda p: p.get("index", 0))
        print("VOCE", cosa, [(p.get("title"), (p.get("langlinks") or [{}])[0].get("title")) for p in P], flush=True)
        for p in P:
            if buona(p): return re.sub(r" \([^)]*\)$", "", p["langlinks"][0].get("title", "")), p.get("extract") or ""
    return "", ""
