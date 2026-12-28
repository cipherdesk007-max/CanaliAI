"""Solo testo: tutte le varianti su molti argomenti, in un registro che si legge."""
import json, re, sys
from argomenti import *
from descrivi import *
import os
quali = [a for a in VECCHI + PROVA]
COL = r"\b(?:bianc\w+|ner[oaie]|ross[oaie]|rosat\w+|gial\w+|aranci\w+|marron\w*|brun\w+|grig\w+|blu|azzurr\w+|verd[ei]|dorat\w+|argentat\w+|traspar\w+|acciaio|ferro|rame|allumini\w+|ottone|bronzo|legno|pietra|calcare|mattoni|vetro|ceramica|gomma|plastica|granito|marmo)\b"
def fatti(testo, cosa):
    """Le frasi della fonte che dicono di che colore o materiale e' proprio questa cosa: al massimo due."""
    r = cosa.lower().split()[0][:-1]
    s = [x.strip() for x in re.split(r"(?<=[.!?])\s+|\n", re.sub(r"\([^()]*\)", "", testo)) if 30 < len(x) < 220]
    return [x for x in s if any(w.startswith(r) for w in re.findall(r"\w+", x.lower())[:3]) and re.search(COL, x.lower()) and re.search(r"\b(?:è|sono|ha|hanno)\b", x) and not re.search(r"\d{3}", x)][:1]
SI = "Rispondi solo SI o NO."
def GF(cosa): return f"Si puo' fotografare: {cosa}?"
GA = ("Scegli una voce della lista. Rispondi solo col suo numero.", "Che cos'e': {}?\n1. un oggetto, un animale, una pianta, un cibo, un edificio o un'altra cosa che si puo' fotografare\n2. una persona famosa\n3. una marca o un prodotto di una marca precisa\n4. un personaggio inventato (film, fumetti, giochi)\n5. un'idea, un sentimento o un fenomeno che non si puo' toccare")
S0 = "You find simple objects that explain ideas. Answer only with the requested line."
def PO(cosa, dom, voce): return f"""A video explains: "{dom}"
The narrator says: "{voce}"
"{cosa}" is an idea, it has no shape. Which one real thing, easy to recognize, shows what this sentence says: an everyday object or a part of the body? If the narrator names something you can touch, choose that or a thing made of it.
Write one line: English name of the object, with an adjective for how it looks in this sentence | its Italian name
Example, if the narrator says "the thin ice breaks under your feet": cracked ice | ghiaccio crepato"""
S1 = "Prepari le figure di un video che spiega. Rispondi solo con le righe chieste."
def P1(ogg, dom, voce): return f"""Un video spiega: "{dom}"
Mentre si vede la figura, la voce dice: "{voce}"
La figura e' una cosa sola: {ogg}.
Scrivi tre righe:
CAPIRE: che cosa deve capire chi guarda, in una frase corta
PARTI: due o tre pezzi veri di {ogg} che bisogna vedere per capirlo, prima quelli di cui parla la voce, separati da virgole
PARTI IN INGLESE: gli stessi pezzi in inglese, separati da virgole"""
S3 = "You describe real objects to an illustrator. You know their true colours. Answer only with the requested lines."
def PN(ogg, dom, voce, f, en=""): return f"""A video explains: "{dom}"
The narrator says: "{voce}"
The picture shows one thing, in Italian: "{ogg}"{f" (its encyclopedia page: {en})" if en else ""}.
""" + ("True facts:\n" + "\n".join("- " + x for x in f) + "\n" if f else "") + f"""Write two lines in English:
NAME: the common English name of this thing, one to three words
COLOUR: the main real colour and material of its outside, 2 to 5 words"""
def P3(nome, dom, parti, f, capire=""): return f"""A video explains: "{dom}"
The picture shows one {nome}.
""" + ("True facts:\n" + "\n".join("- " + x for x in f) + "\n" if f else "") + f"""For each part write one line in English: number. name of the part | its real colour and material, at most 4 words | where it is in the {nome}, at most 6 words
Example for a wine bottle: 1. cork | light brown bark | at the top of the neck
Parts hidden inside still have a colour. Only for an invisible gas, a force, an electric charge or something too tiny for the naked eye write TINY as its colour.
""" + (f"Parts of the {nome}:\n" + "\n".join(f"{i+1}. {p}" for i, p in enumerate(parti)) if parti else f"Choose the two or three parts of the {nome} that explain this: {capire}")
DENT = r"\b(?:inside|within|beneath|underneath|inner|deep|in the (?:center|centre|middle|core))\b"
def V3(nome, p): return f"Look at a normal whole {nome} from the outside, without opening or cutting it. Can you see its {p}?"
def V4(nome, p, dove): return f"The {p} of a {nome} ({dove}): is it on the outside, or hidden inside? Answer OUTSIDE or INSIDE."
def V5(nome, p): return f"On a normal {nome}, is the {p} at the back, so that you must look at it from behind?"
def V1(nome, P): return f"A whole, closed {nome} stands in front of you. You want to see these parts of it: " + "; ".join(f"{p[0]} ({p[2]})" for p in P) + f".\nWhat do you have to do?\n1. just look at it from the front or the side\n2. walk behind it and look at its back\n3. cut or open it, because the parts are inside\nAnswer only with the number."
def V2(ogg, parti): return f"Hai davanti {ogg}, intero e chiuso. Vuoi vedere: {', '.join(parti)}.\nChe cosa devi fare?\n1. basta guardare da davanti o di lato\n2. girare dietro\n3. tagliare o aprire, perche' stanno dentro\nRispondi solo col numero."
ATT = r"\b(?:water|sea|ocean|sky|ground|soil|seabed|grass|sand)\b"
VIA = r"\b(?:tiny$|invisible|colou?rless gas|microscopic|electrons?|protons?|particles?|energy|molecules?|not visible|none|n/a|varies|various|varied)\b"
def righe(t):
    """CHIAVE: valore, oppure numero. valore; un elenco sotto la chiave vale come le virgole."""
    v = {}; k = None
    for r in t.split("\n"):
        m = re.match(r"^[\s*#-]*([A-Z][A-Za-z ]*[A-Za-z]|\d+)[*]*\s*[:.)]\s*(.*)$", r)
        if m and (m[2].strip(" *") or not m[1].isdigit()):
            if m[1].isdigit() and k and not v[k]: v[k] = m[2].strip(" *"); continue
            if m[1].isdigit() and k and not k.isdigit(): v[k] += ", " + m[2].strip(" *"); continue
            k = m[1].upper()
            if k in v: k = None
            else: v[k] = m[2].strip(" *")
        elif k and not k.isdigit() and r.strip(" *-"): v[k] += (", " if v[k] else "") + r.strip(" *-")
    return v
STILE = "Polished 3D render, smooth detailed materials, rich natural colors, plain blank surfaces, soft even studio lighting, isolated on a pure white seamless background"
def PF(n): return f"The overall shape of one whole {n}, as an illustrator sees it: 3 to 7 words, shape and proportions only, no colours.\nExample for a wine bottle: tall narrow cylinder with a slim neck"
def PR(n): return f"A picture shows one {n}. Which two or three visible parts make everybody recognize it? English names only, separated by commas."
def frase(x, forma=False):
    """Nome, vista e nomi dei pezzi. Colori e posti dei pezzi rovinano forme che chi disegna sa gia': l'ape senza ali, il Colosseo bicolore."""
    n, P = x["nome"], ", ".join(p[0] for p in x["parti"]); I = "the entire object centered and fully visible with white margin on every side"
    a = {"DENTRO": f"Detailed textbook cutaway illustration of a single {n}, side view, half of it removed so the whole inside is exposed, {I}",
         "DIETRO": f"Rear view of a single {n}, seen from behind, its back facing the viewer, {I}", "FUORI": f"A single {n}, {I}, slight three-quarter view"}[x["vista"]]
    return ". ".join(y for y in [a, x.get("forma", "") if forma else "", {"DENTRO": "Inside: ", "DIETRO": "On the back: ", "FUORI": "Clearly visible: "}[x["vista"]] + P if P else "", STILE] if y) + "."
def colori(raw):
    u = {}
    for r in raw.split("\n"):
        m = re.match(r"^\W*(\d)\W+(.+)$", r)
        if m: u.setdefault(int(m[1]), [x.strip(" .*").lower() for x in m[2].split("|")])
    return u
def idea(c, seme=7):
    if chiedi("Rispondi con una parola sola.", f'"{c}" e\' una cosa che esiste davvero e ha una forma, oppure un concetto astratto? Rispondi COSA o CONCETTO.', 5, 0, seme).upper().startswith("COSA"): return False
    return not chiedi(SI, f"{c}: e' una parte del corpo di una persona, di un animale o di una pianta?", 3, 0, seme).upper().startswith("SI")
def catena(a, w="", en="", seme=7):
    _, cosa, dom, vo = a; R = {}
    g = [chiedi(GA[0], GA[1].format(cosa), 4, 0.1, seme)[:1], chiedi(SI, GF(cosa), 3, 0, seme)]; R["genere"] = g; ogg = cosa
    if g[0] == "5" and idea(cosa, seme):
        t = chiedi(S0, PO(cosa, dom, vo), 24, 0.1, seme); R["idea"] = t; c = [x.strip(' ".*').lower() for x in t.split("\n")[0].split("|")]
        if len(c) == 2: ogg, en = c[-1], re.sub(r'^(?:an?|the) | (?:that|which|with|of) .*$', '', c[0])
    if "idea" in R and ogg != cosa:
        P = [(p.strip(" .*").lower(), "", "", "", "", "") for p in re.split(r"[,;\n]", chiedi(S3, PR(en), 24, 0.1, seme)) if p.strip(" .*")][:3]
        R.update(ogg=ogg, nome=en, fuori="", vista="FUORI", parti=P, via=[], fatti=[], forma=chiedi(S3, PF(en), 20, 0.1, seme).split("\n")[0].strip(" .").lower()); R["frase"] = frase(R); return R
    raw1 = chiedi(S1, P1(ogg, dom, vo), 130, 0, seme); v = righe(raw1); parti = []; it = re.split(r"[,;]", v.get("PARTI", "")); ing = re.split(r"[,;]", v.get("PARTI IN INGLESE", ""))
    f = fatti(w, cosa) if w and ogg == cosa else []
    n = righe(chiedi(S3, PN(ogg, dom, vo, f, en), 50, 0, seme)); nome = en if "idea" in R and ogg != cosa else n.get("NAME", en or "?").strip(' ".').lower()
    if en and nome.startswith(en.lower() + "'s "): nome = en.lower()   # "saturn's rings": la cosa e' Saturno, gli anelli sono un pezzo
    for i, p in enumerate(ing):
        p = re.sub(r"\(.*", "", p).strip(" .*").lower()
        if len(p) > 2 and p != nome and p not in [x[0] for x in parti]: parti.append((p, it[i].strip(" .*").lower() if i < len(it) else ""))
    parti = parti[:3]; R.update(ogg=ogg, capire=v.get("CAPIRE"), nome=nome, fuori=n.get("COLOUR", "").strip(" ."), fatti=f)
    raw = chiedi(S3, P3(nome, dom, [p[0] for p in parti], [], ""), 130, 0, seme) if parti else ""; u = colori(raw)
    def leggi(parti, u):
        P = []; via = []
        for i, (p, ita) in enumerate(parti):
            c = u.get(i + 1, [])
            if len(c) < 3: via.append((p, "senza riga")); continue
            if re.search(VIA, p + " " + c[1]) or re.search(ATT, p) and re.search(r"\b(?:around|surrounding|under|below|outside)\b", c[2]) or re.search(r"\b(?:hand|hands|finger|fingers)\b", p) and "skin" in c[1]: via.append((p, c[1])); continue
            P.append((p, c[1], c[2], ita, chiedi("Answer with one word.", V4(nome, p, c[2]), 4, 0, seme).upper()[:7] if not re.search(DENT + r"|\bmouth\b", c[2]) else "OUTSIDE" if "mouth" in c[2] else "INSIDE", chiedi("Answer only YES or NO.", V5(nome, p), 3, 0, seme).upper()[:3]))
        return P, via
    P, via = leggi(parti, u) if parti else ([], [])
    if not P:   # nessuno dei pezzi chiesti si puo' disegnare: li sceglie lui, sapendo che cosa si deve capire
        u = colori(chiedi(S3, P3(nome, dom, [], [], v.get("CAPIRE", "")), 130, 0, seme)); P, v2 = leggi([(u[k][0], "") for k in sorted(u) if len(u[k]) > 2 and u[k][0] != nome][:3], {n + 1: u[k] for n, k in enumerate([k for k in sorted(u) if len(u[k]) > 2 and u[k][0] != nome])}); via += v2
    d = sum(p[4].startswith("INSIDE") for p in P); chiaro = re.search(r"\b(?:clear|transparent)\b", R["fuori"].lower())
    b = sum(p[5].startswith("YES") for p in P); R["vista"] = "DIETRO" if b and not any(p[4].startswith("OUTSIDE") and not p[5].startswith("YES") for p in P) and sum(p[4].startswith("INSIDE") and not p[5].startswith("YES") for p in P) < 2 else "DENTRO" if not chiaro and (d * 2 > len(P) or d >= 2 or d and re.search(r"\b(?:all.interno)\b", vo.lower())) else "FUORI"
    P = [p for p in P if p[5].startswith("YES") or not p[4].startswith("INSIDE")] if R["vista"] == "DIETRO" else [p for p in P if not p[4].startswith("INSIDE") or chiaro] or P if R["vista"] == "FUORI" else P
    R["parti"] = P; R["via"] = via
    if not P: R["grezzo"] = raw1 + " //// " + raw
    R["forma"] = chiedi(S3, PF(nome), 20, 0.1, seme).split("\n")[0].strip(" .").lower(); R["corpo"] = chiedi(SI, f"{cosa}: e' una parte del corpo di una persona, di un animale o di una pianta?", 3, 0, seme)
    R["frase"] = frase(R)
    return R
def base(a):
    """La richiesta di prima, tutta insieme: serve a confrontare."""
    _, cosa, dom, vo = a
    t = chiedi("Descrivi un oggetto a chi lo deve disegnare. Rispondi solo con le quattro righe chieste.", f'''Un video spiega: "{dom}"
Serve la figura di una cosa sola: {cosa}.
Mentre si vede, la voce dice: "{vo}"
Scrivi quattro righe:
NOME: il nome inglese della cosa, da una a tre parole, col significato che ha in questo video
VISTA: FUORI, oppure DENTRO se per capire bisogna vederla tagliata a meta'
ASPETTO: in inglese, da 15 a 35 parole: forma, parti che si vedono, colori veri, materiali. Una cosa sola, niente altro attorno
PARTI: in italiano, da due a quattro parti che si vedono, separate da virgole''', 220, 0.3, 7)
    v = {k.upper(): x.strip(" *") for k, x in re.findall(r"(?mi)^\W*(nome|vista|aspetto)\W*:\s*(.+)$", t)}
    return f"A single {v.get('NOME', cosa)}, the entire object centered and fully visible with margin on every side, slight three-quarter view. " + ("Cutaway view: the front half is cleanly sliced away to reveal the internal structure. " if v.get("VISTA", "").upper().startswith("DENTRO") else "") + v.get("ASPETTO", "").rstrip(".") + ". Polished 3D render, smooth detailed materials, rich natural colors, plain blank surfaces, soft even studio lighting, isolated on a plain pure white seamless background."
if __name__ == "__main__":
    k, n = map(int, sys.argv[1].split("/")); s = server()
    if os.environ.get("VOTI"):
        E = [("libertà",), ("amore",), ("tempo",), ("gravità",), ("intelligenza artificiale",), ("vento",), ("elettricità",), ("luce",), ("terremoto",), ("sangue",), ("fegato",), ("foglia",), ("ala",), ("coraggio",), ("evoluzione",), ("denaro",), ("sonno",)]
        for a in ([(x[1],) for x in TUTTI.values()] + E)[k::n]:
            c = a[0]; print("VOTI", c, "|", chiedi(GA[0], GA[1].format(c), 4, 0.1)[:1], "idea", idea(c), flush=True)
    voluti = [x for x in os.environ.get('SOLO', '').split(',') if x]
    for a in ([TUTTI[x] for x in voluti] or quali)[k::n]:
        if os.environ.get("BASE"): print("BASE", a[0], json.dumps(base(a), ensure_ascii=False), flush=True); continue
        en, w = voce(a[1]); x = catena(a, w, en); print("\n#####", a[0], "|", a[1], "|", a[3], "| voce:", en, len(w))
        for c, y in x.items():
            if c == "parti": [print("     ", " | ".join(p)) for p in y]
            else: print("  ", c, y, flush=True)
        print("DATI", a[0], json.dumps(x, ensure_ascii=False), flush=True)
    s.terminate()
