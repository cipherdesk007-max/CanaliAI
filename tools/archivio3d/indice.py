#!/usr/bin/env python3
"""Rifa CanaliAI/Resources/Scene/archivio3d.txt: quali modelli 3D liberi ci sono per ogni nome inglese.

Fonte: Objaverse 1.0 (allenai, su Hugging Face; la raccolta e' ODC-By 1.0, ogni modello ha la sua licenza scritta nella sua scheda).
Qui restano solo CC0 e CC BY, senza armi, persone, personaggi, contenuti per adulti, modelli animati o pesanti.
Una riga: nome<TAB>cartella/codice<spazio>cartella/codice... Niente autori: il nome da citare e la licenza si rileggono dalla scheda del modello quando si usa.
I nomi sono solo quelli che WordNet 3.0 (Princeton, licenza libera) mette fra cose, animali, piante, cibi, parti del corpo e luoghi: cosi' nomi di persona, marche e personaggi scritti nei titoli non entrano.
Uso: python3 -I indice.py CARTELLA_TEMPORANEA CARTELLA_WORDNET USCITA   (scarica circa 600 MB, una cartella alla volta, senza tenerli)
"""
import gzip, json, os, re, sys, time, urllib.error, urllib.request
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
B = "https://huggingface.co/datasets/allenai/objaverse/resolve/main/"
TMP, WN, OUT = sys.argv[1:4]
QUANTI, GRUPPO = 6, 2
VIA_CATEGORIE = {"weapons-military", "people", "characters-creatures"}
VIA_PAROLE = set("""gun pistol rifle sword dagger knife machine_gun bow grenade bomb missile weapon weapons katana axe ammo bullet tank army shotgun revolver cannon
soldier person man woman girl boy baby doll figurine action_figure sculpture statue bust superhero puppet mannequin character human body nude head face
lego ipod bible hookah cigarette tobacco_pipe cigar_box underwear brassiere test untitled scene model scan room house1 low_poly lowpoly asset assets object objects final project export sketchfab""".split())
def leggi(p):
    for k in range(5):
        try:
            with urllib.request.urlopen(B + p, timeout=120) as r: return json.loads(gzip.decompress(r.read()))
        except urllib.error.HTTPError as e:
            if e.code in (401, 403): raise
            time.sleep(20 * (k + 1))
        except Exception: time.sleep(5 * (k + 1))
    raise SystemExit("non scaricato: " + p)
def nome(s):
    s = re.sub(r"\(.*?\)|\[.*?\]", " ", s.lower()).replace("_", " ").replace("-", " ")
    s = re.sub(r"\b(low ?poly|lowpoly|free|download|3d|model|pbr|game ready|gameready|asset|simple|stylized|cartoon|old|vintage|antique|realistic|the|a|an|my|v?\d+)\b", " ", s)
    s = " ".join(s.split())
    return s if re.fullmatch(r"[a-z]{3,16}( [a-z]{2,14}){0,2}", s) else None
def vietato(n): w = n.replace(" ", "_"); return w in VIA_PAROLE or any(x in VIA_PAROLE for x in n.split())
LVIS = {}
for c, U in leggi("lvis-annotations.json.gz").items():
    n = re.sub(r"_?\(.*?\)", "", c).replace("_", " ").replace("-", " ").lower().strip()
    if not vietato(n):
        for u in U: LVIS[u] = n
def cartella(i):
    d = "000-%03d" % i; f = os.path.join(TMP, d + ".json")
    if os.path.exists(f): return json.load(open(f))
    out = []
    for u, m in leggi(f"metadata/{d}.json.gz").items():
        g = (m.get("archives") or {}).get("glb") or {}
        if m.get("license") not in ("by", "cc0") or m.get("isAgeRestricted") or m.get("animationCount") or not (120 <= (g.get("faceCount") or 0) <= 150000) or (g.get("size") or 9e9) > 8e6: continue
        if VIA_CATEGORIE & {c["name"] for c in m.get("categories") or []}: continue
        t = nome(m["name"]); l = LVIS.get(u)
        if t and vietato(t): continue
        if not (t or l): continue
        # buono: piace, non troppo povero, e pesa poco
        voto = min(m.get("likeCount") or 0, 60) / 60 + (0.3 if g["faceCount"] >= 800 else 0) - g["size"] / 4e7
        out.append([t, l, f"{i}/{u}", round(voto + (0.5 if l and t and l in t else 0), 3)])
    json.dump(out, open(f, "w")); return out
# WordNet: le classi buone, e via tutto quello che discende da arma, mezzo militare, persona
SYN, PER = {}, {}
for r in open(os.path.join(WN, "data.noun"), encoding="utf8"):
    if r[0] == " ": continue
    w = r.split("|")[0].split(); n = int(w[3], 16); p = 4 + 2 * n
    SYN[w[0]] = (int(w[1]), [w[4 + 2 * k] for k in range(n)], [w[p + 2 + 4 * k] for k in range(int(w[p])) if w[p + 1 + 4 * k] in ("@", "@i")])
for r in open(os.path.join(WN, "index.noun"), encoding="utf8"):
    if r[0] != " ": w = r.split(); PER[w[0]] = w[-int(w[2]):]
def sopra(o, v=None):
    v = v if v is not None else set()
    if o not in v:
        v.add(o)
        for h in SYN[o][2]: sopra(h, v)
    return v
MALE = {o for o, (_, W, _) in SYN.items() if {"weapon", "weaponry", "ammunition", "military_vehicle", "person", "explosive_device", "drug", "undergarment", "sex_organ", "pornography", "Nazism", "instrument_of_punishment", "smoking_implement"} & set(W)}
def cosa(o): return SYN[o][0] in (5, 6, 8, 13, 17, 20, 25) and not sopra(o) & MALE
def sensi(n):
    # il significato della parola minuscola: "crane" e' la gru, non lo scrittore Crane
    k = n.replace(" ", "_"); return [o for o in PER.get(k, []) if k in SYN[o][1]][:3]
GENTE = {o for o in MALE if "person" in SYN[o][1]}
def buono(n):
    # "ancora" vuol dire anche conduttore: una persona conta solo se e' il primo significato, un'arma sempre
    s = sensi(n); return not vietato(n) and any(map(cosa, s)) and not any(sopra(o) & (MALE - GENTE) for o in s) and not (sopra(s[0]) & GENTE and not any(SYN[o][0] == 5 for o in s))
G = defaultdict(dict)
with ThreadPoolExecutor(4) as X:
    for i, R in enumerate(X.map(cartella, range(160))):
        for t, l, u, v in R:
            if l and not any(sopra(o) & MALE for o in sensi(l)[:1]): G[l][u] = v + 2
            if t and buono(t): G[t][u] = max(G[t].get(u, 0), v)
        if i % 20 == 0: print(i, len(G), flush=True)
# i nomi diversi della stessa cosa (fridge, refrigerator) mettono insieme i loro modelli: l'elenco uguale dice all'app che sono la stessa cosa
S = defaultdict(list)
for k in PER:
    n = k.replace("_", " "); s = sensi(n)[:1]
    if s and cosa(s[0]) and not sopra(s[0]) & MALE and not vietato(n) and re.fullmatch(r"[a-z]+( [a-z]+){0,2}", n): S[s[0]].append(n)
for N in S.values():
    tutti = {}
    for n in N:
        for u, v in G.get(n, {}).items(): tutti[u] = max(v, tutti.get(u, 0))
    if tutti:
        for n in N: G[n] = tutti
T = {k: sorted(v, key=lambda u: -v[u])[:QUANTI] for k, v in G.items() if len(v) >= GRUPPO or max(v.values()) >= 2}
with open(OUT, "w") as f:
    for k in sorted(T): f.write(k + "\t" + " ".join(T[k]) + "\n")
print(len(T), "nomi", os.path.getsize(OUT), "byte")
