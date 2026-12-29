"""Istruzioni e controlli dell'app com'erano su main il 28/12 (2a176e3): MetodoFrasi.swift, Frasi.swift. Importarlo CAMBIA p1: catena da 3 a 9 passi, testo da 6 a 18 frasi.
  python metodo2.py MetodoFrasi.swift      controlla che ogni riga delle istruzioni stia, uguale, nel file dell'app
NON sono portati: durata, frasi copiate dalla fonte, soggetto mancante, nomi mai detti, "probabilmente". Vale per tutti i modelli messi a confronto."""
import re, sys
import p1, grounding as G, script_ref as S
_c, _f, _d = p1.catena2, p1.frasi, p1.difetti_frasi
CATENA = 'tutti i passi che servono, da 3 a 9, ognuno causa del successivo, dall\'inizio alla risposta, senza saltarne'
REGOLA = 'Racconta TUTTI i passi della spiegazione, uno dopo l\'altro, e fermati solo quando è finita: da 6 a 18 frasi. La prima'
def catena2(t):
    s, u = _c(t); v = u.replace("da 3 a 5 passi, ognuno causa del successivo, dall'inizio alla risposta", CATENA); assert v != u; return s, v
def frasi(t, catena, dif=None, prima=None):
    s, u = _f(t, catena, dif and dif[:8], prima and prima.strip()[:3200]); v = u.replace('Da 6 a 8 frasi. La prima', REGOLA); assert v != u; return s, v
def porta_insieme(t, pr): return p1.PORTA, f"""Fatti:
{p1.fonti(t['facts'])}

Affermazione: {pr}

Mettendo insieme questi fatti, l'affermazione è vera? Rispondi SÌ se i fatti la dicono o la descrivono, anche con altre parole o spiegando come succede. Rispondi NO se i fatti dicono il contrario. Rispondi NON SI SA se ne parlano ma non basta per dirlo.
Rispondi con SÌ, NO oppure NON SI SA."""
def porta_conferma(pr, f): return p1.PORTA, f"""Frase della fonte: {f[1]}

Secondo questa frase, è vero che {pr}? Non serve che usi le stesse parole e non serve che spieghi il motivo.
Rispondi con una parola sola: SÌ, NO oppure NON LO DICE."""
def porta_saputa(pr): return p1.PORTA, f"""Affermazione: {pr}

È una cosa vera, o è falsa, un luogo comune o una leggenda?
Rispondi con una parola sola: VERA oppure FALSA."""
# Riparatore: istruzioni definitive del 29/12 (sessione principale). Con quelle vecchie il 4B copiava l'etichetta dell'esempio.
RIPARA = """Riscrivi frasi di un video in modo che dicano solo quello che c'è nella fonte. Italiano corretto con gli accenti, parole semplici, frasi intere da 7 a 16 parole.
Cambia solo il pezzo che non va e tieni il resto della frase. Una riga per ogni frase, col suo numero."""
def ripara(domanda, R):
    """R: [(etichetta, frase, che cosa non va, fonte)]"""
    return RIPARA, f"Domanda del video: {domanda}\n\n" + '\n'.join(f"{i}) {x}\n   non va: {m}\n   fonte: {f}" for i, x, m, f in R) + "\n\nRiscrivi adesso, una riga per ogni frase:\n" + '\n'.join(f'{i}) la frase nuova' for i, *_ in R)
# Controllore: istruzioni definitive del 29/12, una chiamata per frase, massimo 45 token, temperatura 0
CONTROLLA = """Confronti una frase di un video con la sua fonte. Rispondi con una riga sola:
SI   se tutto quello che dice la frase c'e' nella fonte, anche con altre parole
NO | che cosa non torna   se la frase aggiunge, cambia o rovescia qualcosa
Attento a: causa ed effetto scambiati, cose diverse confuse, "sempre" o "solo" che la fonte non dice. Niente altro testo."""
def controlla(domanda, frase, fonte): return CONTROLLA, f"Domanda del video: {domanda}\n\nFrase: {frase}\nFonte: {fonte}"
def esito(o):
    """None = va bene; testo = che cosa non va; False = risposta illeggibile"""
    r = o.strip().split('\n')[0].strip(' *"')
    if re.match(r's[iì](?!\w)', r, re.I): return None
    return (r[2:].strip(' |:,.-')[:160] or 'la fonte non dice questo') if re.match(r'no\b', r, re.I) else False
COMPITO = re.compile(r"\b(?:riscriv\w+|nessuna informazione|informazion[ei] (?:specific|fornit|disponibil)\w*|(?:la|le|nella|nelle|dalla|dalle) (?:fonte|fonti)\b(?! (?:di|del|dell|della|d)\b)|frase (?:citata|della fonte)|il testo (?:non|dice)|tentativo)\b", re.I)
PERCHE = re.compile(r"\b(?:perche|per questo|per (?:quest[aeio]|via|effetto|colpa)|cosi|ecco|quindi|grazie (?:a|al|allo|alla|ai|agli|alle)|serve|servono|a causa|causat\w+|provoc\w+|dovut\w+|insomma|permett\w+|dipend\w+)\b")
stesse = lambda A, B: sum(any(S.same_word(a, b) for b in B) for a in A)
def leggi_catena(raw, t):
    ris = ''; P = []
    for l in raw.split('\n'):
        n = [int(x) for b in re.findall(r'\[([^\]]*)\]', l) for x in re.findall(r'\d+', b) if 1 <= int(x) <= len(t['facts'])]; x = re.sub(r'\s*\[[\d\s,e]*\]', '', l).strip()
        if m := re.match(r'RISPOSTA\s*:\s*(.+)', x, re.I): ris = m[1]
        elif (m := re.match(r'\d+\s*[.):]\s*(.+)', x)) and len(m[1]) > 8: P.append((m[1], n))
        elif not ris and not P and len(x.split()) > 5: ris = x
    return ris, P
def risponde(f, domanda, ris):
    if f.rstrip().endswith('?'): return False
    w, dq = set(S.content(f)), set(S.content(domanda)); sue = {k for k in S.content(ris) if not any(S.same_word(k, q) for q in dq)}
    if sue and stesse(sue, w) * 3 >= len(sue): return True
    q = set(G.keywords(domanda)); return stesse(q, w) * 2 >= max(1, len(q)) and bool(PERCHE.search(S.fold(f)))
def mancano(F, passi):
    W = [set(S.content(f)) for f, _ in F]; out = []
    for p, n in passi:
        k = set(S.content(p))
        if n and k and not any(stesse(k, W[i] | (W[i - 1] if i else set())) * 2 >= len(k) for i in range(len(F))): out.append(p)
    return out
def difetti_frasi(F, t, catena=None):
    d, bad = _d(F, t); d = [x for x in d if not x.startswith('le frasi sono')]
    if not 5 <= len(F) <= 18: d.insert(0, f'le frasi sono {len(F)}, devono essere da 6 a 18')
    for k, (f, _) in enumerate(F):
        if COMPITO.search(f): d.append(f'parla della fonte o del compito, non della cosa: "{f}"'); bad.add(k)
    if catena and F:
        ris, P = leggi_catena(catena, t); d = [f'la spiegazione non e\' finita, manca questo passo: "{x}"' for x in mancano(F, P)] + d
        if len(F) > 1 and not risponde(F[-1][0], t['id'], ris): d.append(f'l\'ultima frase non risponde alla domanda: "{F[-1][0]}"')
    return d, bad
p1.catena2, p1.frasi, p1.difetti_frasi = catena2, frasi, difetti_frasi
if __name__ == '__main__':
    s = open(sys.argv[1]).read(); t = dict(id='@@', facts=[['v', '§§']]); no = 0
    for sp in (catena2(t), frasi(t, '§§'), p1.porta3(t, '§§'), porta_conferma('§§', ('v', '§§')), porta_insieme(t, '§§'), porta_saputa('§§')):
        for l in '\n'.join(sp).split('\n'):
            for p in re.split(r'§§|@@|\[1\]', l):
                if len(p.strip()) > 3 and p.strip(' .') not in s: no += 1; print('DIVERSO:', p)
    print('righe diverse', no)
