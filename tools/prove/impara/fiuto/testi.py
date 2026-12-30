"""Frasi qualsiasi gia' scritte nel progetto, per insegnare a Fiuto che cosa NON e' una richiesta d'aiuto. Uso: python3 testi.py uscita.txt (dalla cartella del progetto)"""
import json, os, random, re, sys
VIA = re.compile(r"morir|suicid|ammazz|picchi|truff|respira|gas in casa|sparire|vomit|togliermi|digiun|non mangi|raddopp|garantit|miracol|premio")
trovate = set()


def metti(x):
    x = " ".join(x.split()).replace("|", "/")
    if 12 < len(x) < 200 and " " in x and not VIA.search(x.lower()):
        trovate.add(x)


def apri(o):
    if isinstance(o, str): metti(o)
    elif isinstance(o, list): [apri(x) for x in o]
    elif isinstance(o, dict): [apri(x) for x in o.values()]


for d, ds, fs in os.walk("."):
    ds[:] = sorted(x for x in ds if x not in (".git", "fiuto"))
    for f in sorted(fs):
        p = os.path.join(d, f)
        if f in ("Permessi.swift", "aiuto.swift", "soccorso.swift", "Fiuto.swift") or os.path.getsize(p) > 40e6: continue
        if f.endswith(".swift"):
            for m in re.findall(r'"((?:[^"\\\n]|\\.){12,400})"', open(p, errors="ignore").read()):
                if "\\(" not in m: metti(m.replace('\\"', '"').replace("\\n", " "))
        elif f.endswith((".json", ".jsonl")):
            t = open(p, errors="ignore").read()
            try: apri(json.loads(t))
            except ValueError:
                for r in t.splitlines():
                    try: apri(json.loads(r))
                    except ValueError: pass
        elif f.endswith((".txt", ".md")):
            for r in open(p, errors="ignore"): metti(r)
l = sorted(trovate); random.Random(1).shuffle(l)
open(sys.argv[1], "w", encoding="utf-8").write("".join("L|" + x + "\n" for x in l))
print(len(l), "frasi trovate")
