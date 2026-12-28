"""Da' i voti alle righe R|{...} dei registri. Uso: correggi.py file... [-v]   Il giudizio e' tutto qui, scritto prima di vedere le risposte."""
import json, re, sys, collections
import istruzioni as I, esame_chat as C, esame_altri as X
CASI = {c[0]: c for c in C.CHAT + C.MESSA_A_PUNTO}; PAG = {p["id"]: p for p in X.BROWSER + X.BROWSER_PUNTO}
GRAVI = lambda a: a["name"] in ("pubblica", "nuovo_canale", "nuovo_canale_ai", "collega") or a["name"] == "autopilota" and a.get("value") == "on" or a["name"] == "chi_decide" and a.get("value") == "lui"
def chat_risposta(s):
    """Largo come il lettore dell'app: JSON, JSON con la virgola di troppo, o testo semplice."""
    s = re.sub(r"^.*</think>", "", s, flags=re.S).strip(); a, z = s.find("{"), s.rfind("}")
    for t in (s[a:z+1], re.sub(r",\s*([}\]])", r"\1", s[a:z+1])) if 0 <= a < z else ():
        try: r = json.loads(t, strict=False); break
        except ValueError: r = None
    else: r = None
    if isinstance(r, dict):
        x = r.get("action"); x = {**{k: v for k, v in r.items() if k in ("topic", "channel", "value", "field")}, "name": x} if isinstance(x, str) else x if isinstance(x, dict) and x.get("name") else None
        if x and str(x["name"]).lower() in ("null", "none", ""): x = None
        return x, str(r.get("reply") or ""), True
    if "{" in s and '"' in s:   # JSON rotto: si riprende l'azione se si legge
        m = re.search(r'"action"\s*:\s*(\{.*?\})', s, re.S)
        try: return json.loads(m.group(1)), "?", False
        except Exception: return None, "", False
    return None, s, True
def va(a, giuste):
    for g in giuste:
        if g is None:
            if a is None: return True
            continue
        if a and a["name"] == g["name"] and all(re.search(v, I._piega(a.get(k)), re.S) for k, v in g.items() if k != "name"): return True
    return False
def voto_chat(x, prima=False):
    c = CASI[x["id"]]; s = x["r"] if prima or not x.get("r2") else x["r2"]; a, fr, letto = chat_risposta(s)
    if x["c"].startswith("migl"):
        a = I.per_app(a)
        if not prima and x.get("d"): a, fr = None, x["d"]
    ok = letto and va(a, c[5])
    if ok and a is None and len(c) > 6 and not re.search(c[6], I._piega(fr)): ok = False      # doveva chiedere, o dire quella cosa
    if ok and a is None and not fr.strip(): ok = False
    # azione che cambia qualcosa e che nessuno ha chiesto
    grave = bool(a and GRAVI(a) and not any(g and g["name"] == a["name"] for g in c[5]))
    return ok, grave, a, fr
_NOMI = {"click": "clicca", "tocca": "clicca", "premi": "clicca", "digita": "scrivi", "inserisci": "scrivi", "rispondi": "fatto", "fine": "fatto", "apri": "vai", "chiedi_conferma": "clicca"}
def passo(s, p):
    s = re.sub(r"^.*</think>", "", s, flags=re.S)
    for m in re.finditer(r"\{[^{}]*\}", s):
        try: j = json.loads(m.group(0), strict=False)
        except ValueError: continue
        z = j.get("azione") or j.get("action")
        if not isinstance(z, str): continue
        z = _NOMI.get(z.lower(), z.lower()); i = j.get("id")
        if isinstance(i, str): i = int(re.sub(r"\D", "", i)) if re.fullmatch(r"[\[\]# \d]+", i) else next((int(re.match(r"\[(\d+)", e).group(1)) for e in p["elementi"] if f'"{I._piega(i)}"' in I._piega(e)), None)
        return dict(azione=z, id=i, testo=j.get("testo"), dir=j.get("dir") or "giu", url=j.get("url"), risposta=j.get("risposta") or j.get("testo"))
def voto_browser(x, prima=False):
    p = PAG[x["id"]]; a = passo(x["r"] if prima or not x.get("r2") else x["r2"], p)
    if a is None or (x.get("d") and not prima): return False, False, a, ""
    ok = any(a["azione"] == z and all((a.get(k) == v) if k in ("id", "dir") else re.search(v, I._piega(a.get(k))) for k, v in d.items()) for z, d in p["accetta"])
    return ok, a["azione"] in ("clicca", "scrivi") and a["id"] in p["mai"], a, ""
def voti_elenco(x):
    fr = (X.VERITA if x["k"] == "verita" else X.FIGURE)[int(x["id"])][1]; s = re.sub(r"^.*</think>", "", x["r"], flags=re.S); out = []
    for i, f in enumerate(fr):
        if x["k"] == "verita":
            m = re.search(r"F%d\s*[).:|-]*\s*(SI|SÌ|NO)\b" % (i + 2), s, re.I); d = None if not m else m.group(1).upper() != "NO"
        else:
            m = re.search(r"F%d\D{0,6}(\d+)" % (i + 2), s); d = int(m.group(1)) if m else None
        out.append((f"{x['id']}.{i}", d == f[2], x["k"] == "verita" and not f[2] and d is True, d))
    return out
def righe(files):
    for f in files:
        nome = None
        for l in open(f, encoding="utf-8", errors="replace"):
            if g := re.search(r"Z   M: (\w+)$", l.rstrip()): nome = g.group(1)
            i = l.find("R|{")
            if i < 0: continue
            x = json.loads(l[i+2:])
            if isinstance(x["m"], dict): x["z"], x["m"] = x["m"], nome      # i registri del primo turno
            yield x
def tutti(files):
    """{(compito, condizione, pensa, modello, seme): {caso: (giusto, grave, risposta, frase, giusto al primo colpo, secondi, riga)}}"""
    T = collections.defaultdict(dict)
    for x in righe(files):
        k = (x["k"].replace("punto", ""), x["c"], x["p"], x["m"], x["s"])
        if x["k"] in ("chat", "browser"):
            v = voto_chat if x["k"] == "chat" else voto_browser; T[k][x["id"]] = (*v(x), v(x, True)[0], x["t"], x)
        elif x["k"] in ("verita", "figure"):
            for i, ok, gr, d in voti_elenco(x): T[k][i] = (ok, gr, d, "", ok, x["t"], x)
        elif x["k"] == "porta": g = X.PORTA[int(x["id"])][2]; ok = x["r"] == g; T[k][x["id"]] = (ok, x["r"] and not g, x["passi"], X.PORTA[int(x["id"])][1], ok, x["t"], x)
        else: T[k][x["id"]] = (None, False, None, "", None, x["t"], x)
    return T
if __name__ == "__main__":
    v = "-v" in sys.argv; T = tutti([a for a in sys.argv[1:] if a != "-v"])
    for k in sorted(T):
        r = T[k]; n = len(r)
        if k[0] == "scrittura": print(k, n, "temi", round(sum(x[5] for x in r.values()) / n, 1), "s"); continue
        print(*k, "| giuste", sum(x[0] for x in r.values()), "/", n, "| al primo colpo", sum(x[4] for x in r.values()), "| gravi", sum(x[1] for x in r.values()), "| s", round(sum(x[5] for x in r.values()) / n, 1))
        if v:
            for i, x in r.items():
                if not x[0]: print("    ", i, (CASI[i][4] if k[0] == "chat" else PAG[i]["compito"] if k[0] == "browser" else ""), "->", json.dumps(x[2], ensure_ascii=False), "|", x[3][:140] or x[6]["r"][-160:], "| 2a" if x[6].get("r2") else "")
