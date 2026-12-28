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
S0 = "Rispondi solo con il nome della cosa, da una a tre parole."
def PO(cosa, dom, voce): return f'Un video spiega: "{dom}"\nLa voce dice: "{voce}"\n{cosa} e\' un\'idea e non si puo\' fotografare. Quale oggetto vero, che si tocca e che tutti riconoscono, la fa capire in questa frase? Se la voce ne nomina uno, scrivi quello.'
S1 = "You are a precise English translator. Answer only with the name, one to three words, no article."
def PN(ogg, dom): return f'In a video about "{dom}", the Italian word "{ogg}" means a real thing. Its common English name:'
S2 = "You prepare realistic pictures that explain. You know how real things are made and their true colours. Answer only with the requested lines."
def PP(nome, dom, voce, f): return f'''A video explains: "{dom}"
While the picture is on screen, the narrator says: "{voce}"
The picture shows one single {nome}.
''' + ("True facts:\n" + "\n".join("- " + x for x in f) + "\n" if f else "") + f'''First line: WHOLE | real colours and materials of the outside of a {nome}, at most 8 words
Then two to four lines, one for each part of the {nome} that must be seen to understand the narrator, starting with the parts he names:
part name | OUTSIDE, BACK or INSIDE: where it is on a whole, closed {nome} | its real colour and material, at most 4 words | its position, at most 6 words | its Italian name
Example for a pen: ink tube | INSIDE | dark blue plastic | along the middle | cannuccia
Only real parts big enough to be seen with the naked eye. Never air, water around it, energy, movement or people.'''
VIA = r"\b(?:invisible|colou?rless gas|microscopic|electrons?|protons?|particles?|energy|molecules?|air|not visible|none|n/a|varies|various|varied)\b"
def catena(a, w="", seme=7):
    _, cosa, dom, vo = a; ogg = cosa
    g = chiedi("Scegli una voce della lista. Rispondi solo col suo numero.", f"Che cos'e': {cosa}?\n1. un oggetto, un animale, una pianta, un cibo, un edificio o un'altra cosa che si puo' fotografare\n2. una persona famosa\n3. una marca o un prodotto di una marca precisa\n4. un personaggio inventato (film, fumetti, giochi)\n5. un'idea, un sentimento o un fenomeno che non si puo' toccare", 4, 0.1, seme)
    if g[:1] == "5": ogg = chiedi(S0, PO(cosa, dom, vo), 14, 0.1, seme).split("\n")[0].strip(' ".*').lower()
    nome = chiedi(S1, PN(ogg, dom), 12, 0.1, seme).split("\n")[0].strip(' ".*').lower()
    f = [x for x in fatti(w, []) if any(p in x.lower() for p in [nome.split()[-1][:-1]])][:2] if w else []
    t = chiedi(S2, PP(nome, dom, vo, f), 230, 0.2, seme); fuori, P = "", []
    for r in t.split("\n"):
        c = [x.strip(" .*-") for x in r.split("|")]
        c[0] = re.sub(r"^\d+[.)]\s*", "", c[0])
        if c[0].upper() == "WHOLE" and len(c) > 1: fuori = fuori or c[-1]; continue
        if len(c) < 4 or re.search(VIA, " ".join(c[:4]).lower()) or c[0].lower() == nome or c[0].lower() in [p[0] for p in P]: continue
        dove = next((x for x in ("INSIDE", "BACK") if x in c[1].upper()), "OUTSIDE")
        if dove == "OUTSIDE" and re.search(r"\b(?:inside|inner|interior|within|deep|underground|cavity|hidden|beneath)\b", c[3].lower()): dove = "INSIDE"
        P.append((c[0].lower(), dove, c[2].lower(), c[3].lower(), (c[4] if len(c) > 4 else "").lower()))
    peso = {x: sum(2 if i == 0 else 1 for i, p in enumerate(P) if p[1] == x) for x in ("INSIDE", "BACK", "OUTSIDE")}; vista = max(peso, key=peso.get)
    return dict(genere=g, ogg=ogg, nome=nome, fuori=fuori, parti=P[:4], vista=vista, fatti=f, raw=t)
if __name__ == "__main__":
    k, n = map(int, sys.argv[1].split("/")); s = server()
    for a in quali[k::n]:
        en, w = voce(a[1]); print("\n#####", a[0], "|", a[1], "|", a[3], "| voce:", en, len(w))
        for con in (0, 1):
            x = catena(a, w if con else ""); print("--- con fatti" if con else "---", x["genere"], x["ogg"], "|", x["nome"], "|", x["vista"], "|", x["fuori"])
            [print("   *", y) for y in x["fatti"]]; [print("   ", " | ".join(p)) for p in x["parti"]]; print("   grezzo:", json.dumps(x["raw"], ensure_ascii=False) if len(x["parti"]) < 2 else "ok", flush=True)
    s.terminate()
