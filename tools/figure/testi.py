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
S0 = "Rispondi solo con il nome della cosa, da una a tre parole."
def PO(cosa, dom, voce): return f'Un video spiega: "{dom}"\nLa voce dice: "{voce}"\nQuale oggetto vero, che si tocca e che tutti riconoscono, fa capire questa frase? Se la voce ne nomina uno, scrivi quello.'
S1 = "Prepari le figure di un video che spiega. Rispondi solo con le righe chieste."
def P1(ogg, dom, voce): return f"""Un video spiega: "{dom}"
Mentre si vede la figura, la voce dice: "{voce}"
La figura e' una cosa sola: {ogg}.
Scrivi due righe:
CAPIRE: che cosa deve capire chi guarda, in una frase corta
PARTI: da due a quattro pezzi veri di {ogg} che bisogna vedere per capirlo, prima quelli di cui parla la voce, separati da virgole"""
S3 = "You describe real objects to an illustrator. You know their true colours. Answer only with the requested lines."
def PN(ogg, dom, f): return f"""A video explains: "{dom}"
The picture shows: {ogg}.
""" + ("True facts:\n" + "\n".join("- " + x for x in f) + "\n" if f else "") + f"""Write two lines in English:
NAME: the English name of {ogg}, one to three words
COLOUR: the real colours and materials of its outside, at most 8 words"""
def P3(nome, dom, parti, f): return f"""A video explains: "{dom}"
The picture shows one {nome}.
""" + ("True facts:\n" + "\n".join("- " + x for x in f) + "\n" if f else "") + f"""For each part write one line in English:
number. English name | its real colour and material, at most 4 words | where it is in the {nome}, at most 6 words
If a part cannot be seen by the naked eye, write INVISIBLE as its colour.
Parts:
""" + "\n".join(f"{i+1}. {p}" for i, p in enumerate(parti))
def V1(nome, P): return f"A whole, closed {nome} stands in front of you. You want to see these parts of it: " + "; ".join(f"{p[0]} ({p[2]})" for p in P) + f".\nWhat do you have to do?\n1. just look at it from the front or the side\n2. walk behind it and look at its back\n3. cut or open it, because the parts are inside\nAnswer only with the number."
def V2(ogg, parti): return f"Hai davanti {ogg}, intero e chiuso. Vuoi vedere: {', '.join(parti)}.\nChe cosa devi fare?\n1. basta guardare da davanti o di lato\n2. girare dietro\n3. tagliare o aprire, perche' stanno dentro\nRispondi solo col numero."
VIA = r"\b(?:invisible|colou?rless gas|microscopic|electrons?|protons?|particles?|energy|molecules?|not visible|none|n/a|varies|various|varied)\b"
def righe(t):
    v = {}
    for r in t.split("\n"):
        m = re.match(r"^[\s*#-]*([A-Za-z]+|\d+)[*]*\s*[:.)]\s*(.+)$", r)
        if m: v.setdefault(m[1].strip().upper(), m[2].strip(" *"))
    return v
def catena(a, w="", seme=7):
    _, cosa, dom, vo = a; R = {}
    R["genere"] = [chiedi(GA[0], GA[1].format(cosa), 4, 0.1, seme), chiedi(SI, GF(cosa), 3, 0, seme)]
    ogg = cosa
    if R["genere"][1].upper().startswith("NO"): ogg = chiedi(S0, PO(cosa, dom, vo), 14, 0.1, seme).split("\n")[0].strip(' ".*').lower()
    v = righe(chiedi(S1, P1(ogg, dom, vo), 110, 0.2, seme)); parti = []
    for p in re.split(r"[,;]", v.get("PARTI", "")):
        p = p.strip(" .").lower()
        if len(p) > 2 and p not in parti and p != ogg.lower(): parti.append(p)
    parti = parti[:4]; n = righe(chiedi(S3, PN(ogg, dom, []), 50, 0.1, seme)); nome = n.get("NAME", "?").strip(' ".').lower()
    f = [x for x in fatti(w, []) if nome.split()[-1][:-1] in x.lower()][:3] if w else []
    R.update(ogg=ogg, capire=v.get("CAPIRE"), nome=nome, fuori=n.get("COLOUR", "?")); R["fuori con fatti"] = righe(chiedi(S3, PN(ogg, dom, f), 50, 0.1, seme)).get("COLOUR") if f else None; R["fatti"] = f
    u = righe(chiedi(S3, P3(nome, dom, parti, f), 150, 0.2, seme)); P = []
    for i, p in enumerate(parti):
        c = [x.strip(" .*") for x in u.get(str(i+1), "").lower().split("|")]
        if len(c) >= 3 and c[0] not in [x[0] for x in P] and c[0] != nome: P.append((c[0], c[1], c[2], p, "VIA" if re.search(VIA, " ".join(c)) else ""))
    R["parti"] = P; B = [p for p in P if not p[4]]
    R["vista"] = [chiedi("Answer only with a number.", V1(nome, B), 3, 0, seme), chiedi("Rispondi solo con un numero.", V2(ogg, [p[3] for p in B]), 3, 0, seme), "".join("3" if re.search(r"\b(?:inside|inner|interior|within|deep|underground|cavity|hidden|beneath|between|lining|behind the)\b", p[2]) else "2" if re.search(r"\b(?:back|rear|behind)\b", p[2]) else "1" for p in B)]
    return R
if __name__ == "__main__":
    k, n = map(int, sys.argv[1].split("/")); s = server()
    for a in quali[k::n]:
        en, w = voce(a[1]); x = catena(a, w); print("\n#####", a[0], "|", a[1], "|", a[3], "| voce:", en, len(w))
        for c, y in x.items():
            if c == "parti": [print("     ", " | ".join(p)) for p in y]
            else: print("  ", c, y, flush=True)
    s.terminate()
