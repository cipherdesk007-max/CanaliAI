"""Solo testo: tutte le varianti su molti argomenti, in un registro che si legge."""
import json, re, sys
from argomenti import *
from descrivi import *
quali = [a for a in VECCHI + PROVA]
COL = r"\b(?:white|black|red|pink|yellow|orange|brown|grey|gray|blue|green|golden?|silver|cream|beige|purple|dark|pale|transparent|translucent|steel|iron|copper|alumini?um|brass|bronze|wood(?:en)?|stone|limestone|brick|glass|ceramic|rubber|plastic|granite|marble|ice|colou?r(?:ed)?)\b"
FOR = r"\b(?:shaped?|consists?|composed|made (?:of|from|up)|contains?|layers?|located|between|behind|inside|surrounds?|tube|sphere|spherical|cylind\w+|cone|conical|round|flat|long|curved|chamber|walls?|outer|inner)\b"
def fatti(testo, parti, tetto=700):
    testo = re.split(r"\n==+ *(?:See also|References|History|Etymology|Notes)", testo)[0]
    s = [x.strip() for x in re.split(r"(?<=[.!?])\s+|\n", re.sub(r"\([^()]*\)", "", testo)) if 30 < len(x) < 260 and not x.startswith("=")]
    P = [p.lower()[:max(4, len(p) - 2)] for p in parti if len(p) > 2]
    def v(x):
        y = x.lower(); return 2 * sum(p in y for p in P) + min(2, len(re.findall(COL, y))) * 1.5 + min(2, len(re.findall(FOR, y))) - (1 if re.search(r"\d{4}", y) else 0)
    k = sorted(range(len(s)), key=lambda i: (-v(s[i]), i)); out, n = [], 0
    for i in k:
        if not re.search(COL, s[i].lower()) or re.search(r'\d{4}', s[i]) or v(s[i]) < 2.5 or n + len(s[i]) > tetto: continue
        out.append(i); n += len(s[i])
        if len(out) >= 5: break
    return [s[i] for i in sorted(out)]
SI = "Rispondi solo SI o NO."
def GF(cosa): return f"Si puo' fotografare: {cosa}?"
GA = ("Scegli una voce della lista. Rispondi solo col suo numero.", "Che cos'e': {}?\n1. un oggetto, un animale, una pianta, un cibo, un edificio o un'altra cosa che si puo' fotografare\n2. una persona famosa\n3. una marca o un prodotto di una marca precisa\n4. un personaggio inventato (film, fumetti, giochi)\n5. un'idea, un sentimento o un fenomeno che non si puo' toccare")
S0 = "You find simple objects that explain ideas. Answer only with the requested line."
def PO(cosa, dom, voce): return f"""A video explains: "{dom}"
The narrator says: "{voce}"
"{cosa}" is an idea, it has no shape. Which one real everyday object, easy to recognize, shows what this sentence says? If the narrator names an object, use that one.
Write one line: English name of the object | its Italian name"""
S1 = "Prepari le figure di un video che spiega. Rispondi solo con le righe chieste."
def P1(ogg, dom, voce): return f"""Un video spiega: "{dom}"
Mentre si vede la figura, la voce dice: "{voce}"
La figura e' una cosa sola: {ogg}.
Scrivi due righe:
CAPIRE: che cosa deve capire chi guarda, in una frase corta
PARTI: due o tre pezzi veri di {ogg} che bisogna vedere per capirlo, prima quelli di cui parla la voce, separati da virgole"""
S3 = "You describe real objects to an illustrator. You know their true colours. Answer only with the requested lines."
def PN(ogg, dom, voce, f, en=""): return f"""A video explains: "{dom}"
The narrator says: "{voce}"
The picture shows one thing, in Italian: "{ogg}"{f" (its encyclopedia page: {en})" if en else ""}.
""" + ("True facts:\n" + "\n".join("- " + x for x in f) + "\n" if f else "") + f"""Write two lines in English:
NAME: the common English name of this thing, one to three words
COLOUR: its real outside colours and materials, at most 8 words"""
def P3(nome, dom, parti, f): return f"""A video explains: "{dom}"
The picture shows one {nome}.
""" + ("True facts:\n" + "\n".join("- " + x for x in f) + "\n" if f else "") + f"""For each part write one line in English: number. name of the part | its real colour and material, at most 4 words | where it is in the {nome}, at most 6 words
Example for "tappo" of a wine bottle: 1. cork | light brown bark | at the top of the neck
If a part cannot be seen by the naked eye, write INVISIBLE as its colour.
Parts of the {nome}:
""" + "\n".join(f"{i+1}. {p}" for i, p in enumerate(parti))
def V3(nome, p): return f"Look at a normal whole {nome} from the outside, without opening or cutting it. Can you see its {p}?"
def V4(nome, p, dove): return f"The {p} of a {nome} ({dove}): is it on the outside, or hidden inside? Answer OUTSIDE or INSIDE."
def V5(nome, p): return f"On a normal {nome}, is the {p} at the back, so that you must look at it from behind?"
def V1(nome, P): return f"A whole, closed {nome} stands in front of you. You want to see these parts of it: " + "; ".join(f"{p[0]} ({p[2]})" for p in P) + f".\nWhat do you have to do?\n1. just look at it from the front or the side\n2. walk behind it and look at its back\n3. cut or open it, because the parts are inside\nAnswer only with the number."
def V2(ogg, parti): return f"Hai davanti {ogg}, intero e chiuso. Vuoi vedere: {', '.join(parti)}.\nChe cosa devi fare?\n1. basta guardare da davanti o di lato\n2. girare dietro\n3. tagliare o aprire, perche' stanno dentro\nRispondi solo col numero."
VIA = r"\b(?:invisible|colou?rless gas|microscopic|electrons?|protons?|particles?|energy|molecules?|not visible|none|n/a|varies|various|varied)\b"
def righe(t):
    v = {}
    for r in t.split("\n"):
        m = re.match(r"^[\s*#-]*([A-Za-z]+|\d+)[*]*\s*[:.)]\s*(.+)$", r)
        if m: v.setdefault(m[1].strip().upper(), m[2].strip(" *"))
    return v
def catena(a, w="", en="", seme=7):
    _, cosa, dom, vo = a; R = {}
    R["genere"] = [chiedi(GA[0], GA[1].format(cosa), 4, 0.1, seme)[:1], chiedi(SI, GF(cosa), 3, 0, seme)]; ogg = cosa
    if R["genere"][0] == "5" and R["genere"][1].upper().startswith("NO"):
        t = chiedi(S0, PO(cosa, dom, vo), 24, 0.1, seme); R["idea"] = t; c = [x.strip(' ".*').lower() for x in t.split("\n")[0].split("|")]; ogg = c[-1] if len(c) > 1 else cosa; en = c[0] if len(c) > 1 else en
    v = righe(chiedi(S1, P1(ogg, dom, vo), 110, 0.2, seme)); parti = []
    for p in re.split(r"[,;]", v.get("PARTI", "")):
        p = p.strip(" .").lower()
        if len(p) > 2 and p not in parti and p != ogg.lower(): parti.append(p)
    parti = parti[:3]; f = fatti(w, [])[:2] if w and ogg == cosa else []
    n = righe(chiedi(S3, PN(ogg, dom, vo, f, en), 50, 0.1, seme)); nome = n.get("NAME", en or "?").strip(' ".').lower()
    R.update(ogg=ogg, capire=v.get("CAPIRE"), PARTI=v.get("PARTI"), nome=nome, fuori=n.get("COLOUR", "?")); R["fatti"] = f
    raw = chiedi(S3, P3(nome, dom, parti, f), 150, 0.2, seme); u = righe(raw); P = []
    for i, p in enumerate(parti):
        c = [x.strip(" .*") for x in u.get(str(i+1), "").lower().split("|")]
        if len(c) >= 3 and c[0] not in [x[0] for x in P] and c[0] != nome: P.append((c[0], c[1], c[2], p, "VIA" if re.search(VIA, " ".join(c)) else ""))
    if not P: R["grezzo"] = raw
    R["parti"] = [x + (chiedi("Answer only YES or NO.", V3(nome, x[0]), 3, 0, seme), chiedi("Answer with one word.", V4(nome, x[0], x[2]), 4, 0, seme), chiedi("Answer only YES or NO.", V5(nome, x[0]), 3, 0, seme)) for x in P]
    return R
if __name__ == "__main__":
    k, n = map(int, sys.argv[1].split("/")); s = server()
    for a in quali[k::n]:
        en, w = voce(a[1]); x = catena(a, w, en); print("\n#####", a[0], "|", a[1], "|", a[3], "| voce:", en, len(w))
        for c, y in x.items():
            if c == "parti": [print("     ", " | ".join(p)) for p in y]
            else: print("  ", c, y, flush=True)
    s.terminate()
