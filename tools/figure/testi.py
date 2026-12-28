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
        if v(s[i]) < 3 or n + len(s[i]) > tetto: continue
        out.append(i); n += len(s[i])
        if len(out) >= 5: break
    return [s[i] for i in sorted(out)]
S1 = "Prepari le figure di un video che spiega. Rispondi solo con le righe chieste."
def P1(cosa, dom, voce): return f'''Un video spiega: "{dom}"
Mentre si vede la figura, la voce dice: "{voce}"
La figura e' una cosa sola: {cosa}.
Scrivi cinque righe:
CAPIRE: che cosa deve capire chi guarda, in una frase corta
PARTI: da due a quattro parti di {cosa} che bisogna vedere per capirlo, prima quelle di cui parla la voce, separate da virgole
DOVE: DENTRO se quelle parti stanno dentro e per vederle bisogna tagliare, DIETRO se stanno sul retro, FUORI se si vedono gia' da fuori
NOME: il nome inglese di {cosa}, da una a tre parole. Se e' un'idea che non si puo' toccare, il nome inglese di un oggetto che la fa capire
PARTI IN INGLESE: le stesse parti, in inglese'''
S2 = "You describe real objects to an illustrator. You know their true colours and shapes. Answer only with the requested lines."
def P2(d, f): return f'''The picture shows one {d["nome"]}, {dict(DENTRO="cut in half to show the inside", DIETRO="seen from behind", FUORI="seen from outside")[d["dove"]]}. The viewer must understand: {d["capire"]}
''' + ("True facts:\n" + "\n".join("- " + x for x in f) + "\n" if f else "") + f'''Write:
WHOLE: real shape, real colour and material of the {d["nome"]}, 6 to 14 words
Then one line for each of these parts: {d["parti_en"]}
PART: name | its real colour and material | its shape | where it is in the {d["nome"]}
Only what can be seen. No water, sky, ground or light around it.'''
def righe(t):
    v = {}
    for r in t.split("\n"):
        m = re.match(r"^[\s\d.)*#-]*([A-Za-z' ]+?)\**\s*:\s*(.+)$", r)
        if m: v.setdefault(m[1].strip().upper(), []).append(m[2].strip(" *"))
    return v
def due(a, seme, wik):
    _, cosa, dom, vo = a
    t1 = chiedi(S1, P1(cosa, dom, vo), 200, 0.3, seme); v = righe(t1); g = lambda k: (v.get(k) or [""])[0]
    dove = next((x for x in ("DENTRO", "DIETRO", "FUORI") if g("DOVE").upper().startswith(x)), "FUORI")
    d = dict(nome=g("NOME").strip(" .").lower(), dove=dove, capire=g("CAPIRE"), parti_en=g("PARTI IN INGLESE"))
    f = fatti(wik, re.split(r",\s*", d["parti_en"])) if wik else []
    return t1, f, chiedi(S2, P2(d, f), 220, 0.3, seme)
if __name__ == "__main__":
    k, n = map(int, sys.argv[1].split("/")); s = server()
    for a in quali[k::n]:
        en, w = voce(a[1]); print("\n#####", a[0], "|", a[1], "|", a[3], "| voce:", en, len(w))
        for con in (0, 1):
            t1, f, t2 = due(a, 7, w if con else "")
            if not con: print(t1)
            print(f"--- {'con' if con else 'senza'} fatti"); [print("   *", x) for x in f]; print(t2, flush=True)
    s.terminate()
