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
S1 = "Prepari le figure di un video che spiega. Rispondi solo con le righe chieste."
def P1(cosa, dom, voce): return f'''Un video spiega: "{dom}"
Mentre si vede la figura, la voce dice: "{voce}"
Scrivi tre righe:
OGGETTO: che cosa si disegna. Se {cosa} si puo' vedere o toccare scrivi "{cosa}". Se e' un'idea scrivi un oggetto semplice di tutti i giorni che la fa capire, meglio se lo nomina la voce
CAPIRE: che cosa deve capire chi guarda quell'oggetto, in una frase corta
PARTI: da due a quattro pezzi veri di quell'oggetto che bisogna vedere per capirlo, prima quelli di cui parla la voce, separati da virgole'''
def P2(ogg, parti): return f"Hai davanti {ogg}, chiuso e intero. Per ogni parte scrivi una riga col suo numero e una parola sola:\nDAVANTI se si vede gia' da davanti o di lato\nDIETRO se sta sul retro\nDENTRO se e' nascosta e per vederla bisogna aprire o tagliare\n" + "\n".join(f"{i+1}. {p}" for i, p in enumerate(parti))
S3 = "You describe real objects to an illustrator. You know their true colours. Answer only with the requested lines."
def P3(ogg, dom, parti, vista, f): return f'''A video explains: "{dom}"
The picture shows: {ogg}, {dict(DENTRO="cut in half to show the inside", DIETRO="seen from behind", DAVANTI="seen from outside")[vista]}.
''' + ("True facts:\n" + "\n".join("- " + x for x in f) + "\n" if f else "") + f'''Write these lines in English:
NAME: the English name of {ogg}, one to three words
COLOUR: the real colours and materials of its outside, at most 8 words
''' + "".join(f"{i+1}. English name of \"{p}\" | its real colour and material, at most 4 words | where it is, at most 6 words\n" for i, p in enumerate(parti)) + "If a part cannot be seen by the naked eye, write INVISIBLE as its colour."
def righe(t):
    v = {}
    for r in t.split("\n"):
        m = re.match(r"^[\s*#-]*([A-Za-z]+|\d+)[*]*\s*[:.)]\s*(.+)$", r)
        if m: v.setdefault(m[1].strip().upper(), m[2].strip(" *"))
    return v
def catena(a, w="", seme=7):
    _, cosa, dom, vo = a
    t1 = chiedi(S1, P1(cosa, dom, vo), 130, 0.2, seme); v = righe(t1)
    ogg = v.get("OGGETTO", cosa).strip(' ".').lower(); parti = [p.strip(" .").lower() for p in v.get("PARTI", "").split(",") if p.strip(" .")][:4]
    t2 = chiedi(S1, P2(ogg, parti), 40, 0.1, seme); u = righe(t2); q = [next((x for x in ("DENTRO", "DIETRO") if x in u.get(str(i+1), "").upper()), "DAVANTI") for i in range(len(parti))]
    peso = {x: sum(2 if i == 0 else 1 for i, y in enumerate(q) if y == x) for x in ("DENTRO", "DIETRO", "DAVANTI")}; vista = max(peso, key=peso.get)
    f = fatti(w, []) if w else []
    t3 = chiedi(S3, P3(ogg, dom, parti, vista, f), 200, 0.2, seme)
    return dict(ogg=ogg, capire=v.get("CAPIRE", ""), parti=parti, dove=q, vista=vista, fatti=f, t3=t3)
if __name__ == "__main__":
    k, n = map(int, sys.argv[1].split("/")); s = server()
    for a in quali[k::n]:
        en, w = voce(a[1]); print("\n#####", a[0], "|", a[1], "|", a[3], "| voce:", en, len(w))
        x = catena(a); print(x["ogg"], "|", x["capire"], "|", list(zip(x["parti"], x["dove"])), "->", x["vista"]); print(x["t3"])
        x = catena(a, w); print("--- con fatti"); [print("   *", y) for y in x["fatti"]]; print(x["t3"], flush=True)
    s.terminate()
