"""Fa le domande a un modello (llama-server) e stampa una riga R|{...} per risposta. Non da' voti: quelli li da' correggi.py.
Uso: gara.py URL nome lavoro [lavoro...]   lavoro = compito:condizione:pensa[:seme[:pezzo/quanti]]   es. chat:migl:1:7:0/3
Il ragionamento e' fatto come nell'app (FastGeneration.swift): al massimo 400 token, temperatura almeno 0,6, poi si chiude e si risponde."""
import json, re, sys, time, urllib.request, hashlib
import istruzioni as I, esame_chat as C, esame_altri as X
URL, NOME = sys.argv[1:3]
_op = urllib.request.build_opener(urllib.request.ProxyHandler({}))
def post(p, b, t=1500): return json.load(_op.open(urllib.request.Request(URL + p, json.dumps(b).encode(), {"Content-Type": "application/json"}), timeout=t))
def tok(s): return post("/tokenize", {"content": s, "add_special": False, "parse_special": True})["tokens"]
FINE = tok("</think>"); assert len(FINE) == 1
_pronti = set()
def prefisso(sis, tpl):
    """Le istruzioni si leggono una volta sola e si tengono da parte, come fa l'app."""
    k = hashlib.sha1(sis.encode()).hexdigest()[:12]; i = tpl.index("<|im_start|>user"); t = tok(tpl[:i])
    if k not in _pronti:
        post("/slots/0?action=erase", {}); post("/completion", {"prompt": t, "n_predict": 0, "cache_prompt": True, "id_slot": 0}); post("/slots/0?action=save", {"filename": k}); _pronti.add(k)
    else: post("/slots/0?action=restore", {"filename": k})
    return t, tok(tpl[i:])
def chiedi(sis, dom, P, pensa, seme, schema=None):
    """-> testo, misure"""
    tpl = post("/apply-template", {"messages": [{"role": "system", "content": sis}, {"role": "user", "content": dom}], "chat_template_kwargs": {"enable_thinking": bool(pensa)}})["prompt"]
    a, b = prefisso(sis, tpl); t = a + b; m = {"let": 0, "sl": 0., "scr": 0, "ss": 0., "pen": 0}
    def giro(t, **k):
        r = post("/completion", {"prompt": t, "cache_prompt": True, "id_slot": 0, "seed": seme, "return_tokens": True, "repeat_penalty": 1.0, "min_p": 0.0, **k}); z = r["timings"]
        m["let"] += z["prompt_n"]; m["sl"] += z["prompt_ms"] / 1000; m["scr"] += z["predicted_n"]; m["ss"] += z["predicted_ms"] / 1000; return r
    if pensa:
        assert tpl.rstrip().endswith("<think>"), tpl[-60:]
        r = giro(t, n_predict=400, temperature=max(P["temperature"], .6), top_p=.95, top_k=20, stop=["</think>"]); p = r["tokens"]; m["pen"] = len(p); m["pensiero"] = r["content"][-160:]
        chiuso = r.get("stop_type") == "word" or FINE[0] in p
        if chiuso:
            if FINE[0] in p: p = p[:p.index(FINE[0])]
            t = t + p + FINE + tok("\n\n")
        else: t = t + p + tok("\n</think>\n\n")
        m["tagliato"] = not chiuso
    k = dict(P); k.update({"json_schema": schema} if schema else {})
    r = giro(t, **k); m["fine"] = r.get("stop_type")
    return r["content"], {x: round(y, 1) if isinstance(y, float) else y for x, y in m.items()}
def leggi(s):
    a, z = s.find("{"), s.rfind("}")
    if a < 0 or z < a: return None
    try: return json.loads(s[a:z+1], strict=False)
    except ValueError: return None
def fuori(**k): print("R|" + json.dumps({**{("z" if a == "m" else a): b for a, b in k.items()}, "m": NOME}, ensure_ascii=False, separators=(",", ":")), flush=True)
TAGLIO = {"top_p": .8, "top_k": 20}

def chat(casi, cond, pensa, seme):
    casi = sorted(casi, key=lambda c: c[2])
    for c in casi:
        id, _, stato, storia, msg = c[:5]; dom = I.chat_domanda(storia, msg); detto = [t for _, t in storia] + [msg]; T = time.time(); r2 = None; dico = None
        if cond.startswith("oggi"):
            # i numeri che l'app usa oggi: 0,7 senza taglio, col taglio 0,8/20 solo per il 9B. "oggit" = col taglio per tutti
            P = {"n_predict": 1000, "temperature": .7, **(TAGLIO if NOME.startswith("b9") or cond == "oggit" else {"top_p": 1.0, "top_k": 0})}
            s, m = chiedi(I.chat_oggi(C.OGGI[stato]), dom, P, pensa, seme)
        else:
            sis, sc = I.chat_migliorata(C.MIGLIORATA[stato]), None if cond.startswith("miglsenza") else I.CHAT_SCHEMA; P = {"n_predict": 500, "temperature": .3, **TAGLIO}
            s, m = chiedi(sis, dom, P, pensa, seme, sc); e = I.problema_chat(leggi(s), detto)
            if e:
                r2, m2 = chiedi(sis, dom + I.RIPROVA_CHAT % e[0], P, pensa, seme, sc); m["due"] = m2; e2 = I.problema_chat(leggi(r2), detto); dico = e2[1] or "Non ho capito bene. Me lo ridici?" if e2 else None
        fuori(k="chat", c=cond, p=pensa, s=seme, id=id, r=s, r2=r2, d=dico, m=m, t=round(time.time() - T, 1))
def browser(casi, cond, pensa, seme):
    for p in casi:
        T = time.time(); r2 = None; dom = I.browser_domanda(p); no = False
        P = {"n_predict": 160 if cond == "oggi" else 220, "temperature": .2, **(TAGLIO if cond != "oggi" or NOME.startswith("b9") else {"top_p": 1.0, "top_k": 0})}
        sis, sc = (I.BROWSER_OGGI, None) if cond == "oggi" else (I.BROWSER_MIGL, None if cond.startswith("miglsenza") else I.browser_schema(p)); s, m = chiedi(sis, dom, P, pensa, seme, sc)
        if cond != "oggi" and (e := I.problema_browser(leggi(s), p)):
            r2, m["due"] = chiedi(sis, dom + I.RIPROVA_BROWSER % e, P, pensa, seme, sc); no = bool(I.problema_browser(leggi(r2), p))
        fuori(k="browser", c=cond, p=pensa, s=seme, id=p["id"], r=s, r2=r2, d=no, m=m, t=round(time.time() - T, 1))
def scrittura(pensa, seme, da=0):
    for t in X.SCRITTURA[da:]:
        T = time.time(); a, m = chiedi(I.SPIEGATORE, I.spiega(t["domanda"], t["fonti"]), {"n_predict": 560, "temperature": .3, **TAGLIO}, pensa, seme)
        b, m["due"] = chiedi(I.AUTORE, I.racconta(t["domanda"], t["fonti"], a.strip()), {"n_predict": 900, "temperature": .5, **TAGLIO}, pensa, seme)
        fuori(k="scrittura", c="oggi", p=pensa, s=seme, id=t["id"], cat=a, r=b, m=m, t=round(time.time() - T, 1))
def elenchi(quale, pensa, seme):
    for i, (d, fr) in enumerate(X.VERITA if quale == "verita" else X.FIGURE):
        T = time.time(); sis, dom, n = (I.CONTROLLORE, I.controlla(d, fr), 420) if quale == "verita" else (I.IMMAGINI, I.figure(d, fr), 80)
        s, m = chiedi(sis, dom, {"n_predict": n, "temperature": 0.0}, pensa, seme); fuori(k=quale, c="oggi", p=pensa, s=seme, id=str(i), r=s, m=m, t=round(time.time() - T, 1))

def porta(pensa, seme):
    """Come Porta.controlla: quale frase la conferma? la conferma davvero? se no, tutte insieme e un secondo parere."""
    F = {t["id"]: t["fonti"] for t in X.SCRITTURA}
    for i, (t, a, _) in enumerate(X.PORTA):
        T = time.time(); passi = []; f = F[t]
        def d(q, x): s, m = chiedi(I.PORTA, I.porta(q, a, x), {"n_predict": 6, "temperature": 0.0}, pensa, seme); passi.append([q, s, m]); return s.strip().upper()
        n = re.search(r"\d+", d("portaCerca", f)); k = int(n.group(0)) if n else 0
        ok = 0 < k <= len(f) and d("portaConferma", f[k-1]).startswith("S") or d("portaInsieme", f).startswith("S") and d("portaSaputa", "").startswith("VER")
        fuori(k="porta", c="oggi", p=pensa, s=seme, id=str(i), r=bool(ok), passi=[[q, s] for q, s, _ in passi], m={"pen": sum(m["pen"] for *_, m in passi)}, t=round(time.time() - T, 1))

def richieste(nome, seme, a, n):
    """Domande gia' scritte dall'app (richieste/NOME.json): si mandano come sono."""
    import os
    d = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "richieste", nome + ".json"), encoding="utf-8"))
    for x in d["r"][len(d["r"]) * a // n: len(d["r"]) * (a + 1) // n]:
        T = time.time(); s, m = chiedi(d["sistemi"][x["s"]], x["d"], x["P"], 0, seme); fuori(k="rich", c=nome, p=0, s=seme, id=x["i"], r=s, m=m, t=round(time.time() - T, 1))

for l in sys.argv[3:]:
    q, c, p, *z = l.split(":"); seme = int(z[0]) if z else 7; p = int(p); a, n = map(int, z[1].split("/")) if len(z) > 1 else (0, 1)
    if q == "rich": richieste(c, seme, a, n)
    elif q == "chat": chat(C.CHAT[a::n], c, p, seme)
    elif q == "chatpunto": chat(C.MESSA_A_PUNTO, c, p, seme)
    elif q == "browser": browser(X.BROWSER, c, p, seme)
    elif q == "browserpunto": browser(X.BROWSER_PUNTO, c, p, seme)
    elif q == "scrittura": scrittura(p, seme, a)
    elif q == "porta": porta(p, seme)
    else: elenchi(q, p, seme)
