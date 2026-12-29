"""Difetti che i controlli non vedevano (lettura dei 37 copioni della T4, 29/12): la prudenza della fonte che sparisce, gli assoluti aggiunti, le parole che chi ascolta non conosce.
Solo codice: fermano in piu', non fanno passare niente."""
import json, os, re
PRUDENTE = re.compile(r"\b(?:si (?:ipotizza|pensa|ritiene|suppone|crede|presume)|ipotes\w+|ipotizza\w*|teori[ae]\b(?! della relativit)|probabil\w+|forse|potrebbe\w*|sembr\w+|pare\b|presumibil\w+|materia di dibattito|discuss[aoei]\b|dibattut\w+|in teoria|si dice|secondo (?:alcun|molt|divers)\w+|non è (?:ancora )?(?:chiar|cert)\w+|misterios\w+)", re.I)
ANCHE = re.compile(PRUDENTE.pattern + r"|\b(?:può|possono|gli studiosi|gli scienziati|secondo)\b", re.I)
ASSOLUTI = {'sempre': r'\bsempre\b|costante|in ogni caso|perenn', 'mai': r'\bmai\b|non .{0,25}(?:può|possono)|impossibil|senza', 'esclusivamente': r'esclusiv|unicament|\bsol[oaie]\b|soltanto', 'unicamente': r'esclusiv|unicament|\bsol[oaie]\b|soltanto', 'soltanto': r'esclusiv|unic|\bsol[oaie]\b|soltanto', 'perfettamente': r'perfett', 'completamente': r'complet|total|inter[oaie]\b|del tutto', 'totalmente': r'complet|total|inter[oaie]\b|del tutto', 'inevitabilmente': r'inevitab', 'drasticamente': r'drastic|centinaia|molto', 'istantaneamente': r'istant|immediat', 'immediatamente': r'istant|immediat|subito', 'incredibilmente': r'incredib', 'per sempre': r'per sempre', 'tutti': None}
C = json.load(open('dati/v2/parole_note.json')); NOTE = {}
for w, n in C.items():
    k = w[:max(5, len(w) - 2)]; NOTE[k] = NOTE.get(k, 0) + n
# il controllo sulle parole difficili e' spento dal 29/12 (si accende con PAROLE=1): nella prova su 17 temi buttava anche i copioni buoni
SOGLIA = 60   # articoli su un decimo di Wikipedia, sommando le forme della parola
def note(w):
    w = w.lower(); return len(w) < 6 or NOTE.get(w[:max(5, len(w) - 2)], 0) >= SOGLIA or any(NOTE.get(w[:max(5, len(w) - n)], 0) >= SOGLIA * 4 for n in (3, 4) if len(w) - n >= 5)
VOC = {x.strip() for x in open('vocabolario.txt', encoding='utf-8')}
def verbo(w):
    """I verbi comuni ("riscalda", "si piega") su Wikipedia compaiono poco: non sono parole difficili."""
    w = re.sub(r'(?:si|lo|la|li|le|ne)$', '', w.lower()) if re.search(r'(?:nd|ar|er|ir)o?(?:si|lo|la|li|le|ne)$', w.lower()) else w.lower()
    return any(w.endswith(f) and w[:-len(f)] + v in VOC for f, vv in (('a', ('are',)), ('e', ('ere', 'ire')), ('isce', ('ire',)), ('iscono', ('ire',)), ('ano', ('are', 'ere', 'ire')), ('ono', ('ere', 'ire')), ('iamo', ('are', 'iare', 'ere', 'ire')), ('ando', ('are',)), ('endo', ('ere', 'ire')), ('ar', ('are',)), ('er', ('ere',)), ('ir', ('ire',)), ('are', ('are',)), ('ere', ('ere',)), ('ire', ('ire',))) for v in vv)
SPIEGA = re.compile(r"\b(?:chiamat\w+|si chiama\w*|dett[aoie]\b|cioè|ovvero|ossia|significa|sono (?:dei|delle|degli|piccol\w+|sostanz\w+|protein\w+|cellul\w+)|è (?:un|una|uno|la|il|lo)\b)", re.I)
def difetti(domanda, F, fonte):
    """F: [(frase, [n])]; fonte: [testo della frase 1, 2, ...]"""
    d = []; tutto = ' '.join(fonte); difficili = {}
    for f, cit in F:
        if f.rstrip().endswith('?'): continue
        c = ' '.join(fonte[n - 1] for n in cit if 1 <= n <= len(fonte)); p = PRUDENTE.search(c)
        if p and not ANCHE.search(' '.join(x for x, _ in F)): d.append(f'la fonte e\' prudente ("{p[0]}") e il testo lo da\' per certo: "{f}"')
        for a, r in ASSOLUTI.items():
            if r and re.search(rf'\b{a}\b', f, re.I) and not re.search(r, c or tutto, re.I): d.append(f'"{a}" la fonte non lo dice: "{f}"')
        for w in re.findall(r"[^\W\d_]{6,}", f):
            if w[0].islower() and not note(w) and not verbo(w) and w.lower()[:6] not in domanda.lower(): difficili.setdefault(w.lower()[:-1], [w, False])[1] |= bool(SPIEGA.search(f))
    for w, ok in difficili.values():
        if not ok and os.environ.get('PAROLE'): d.append(f'chi ascolta non conosce la parola "{w}": spiegala o dilla in modo semplice')
    return list(dict.fromkeys(d))
