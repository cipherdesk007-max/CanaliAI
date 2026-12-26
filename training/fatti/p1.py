"""P1 e P3: stesso 4B non addestrato, stessi fatti congelati (p1_temi.json), solo testo.
  vecchio = giro di oggi: Sceneggiatore -> Critico -> una riscrittura se il voto e' sotto 7
  nuovo   = PROGETTO.md 3.1: Notaio (schede) -> Spiegatore (catena dei perche') -> Autore (atti, frasi, immagini) -> una riprova coi difetti trovati dal codice
  porta   = P3: il modello copia la frase che dimostra la premessa, il codice controlla che esista, poi un si'/no
python p1.py genera MODELLO OUT.json [quanti] | python p1.py controlla OUT.json"""
import json, os, re, sys, time
import grounding as G, prompts as P, script_ref as S
EVENTI = 'avvicina allontana zoom_scala seziona apre attraversa scorre riempie conta confronta trasforma cede accende sorvola'.split()
C = dict(title='Perché Succede', niche='come funzionano le cose', tone='chiaro e curioso')
NOTAIO = "Sei il notaio dei fatti. Trasformi frasi di una fonte in schede brevi. Non aggiungi niente di tuo. Scrivi solo le righe chieste."
SPIEGA = "Sei bravo a spiegare le cause delle cose a chi non sa niente dell'argomento. Usi solo le schede che ricevi. Parole semplici, frasi corte, italiano corretto con gli accenti."
AUTORE = "Scrivi video brevi in italiano corretto, con gli accenti, che spiegano UNA cosa facendola vedere. Rispondi solo con le righe del formato, senza commenti."
def fonti(f): return '\n'.join(f'[{k}] {x[1]}' for k, x in enumerate(f, 1))
def notaio(t): return NOTAIO, f"""Domanda del video: {t['id']}

Frasi della fonte:
{fonti(t['facts'])}

Scegli da 4 a 7 frasi che servono a RISPONDERE alla domanda, prima quella che dice il motivo. Lascia stare storia, record e curiosità che non aiutano a capire.
Per ognuna scrivi una riga con questi campi separati da |
S1 | numero della frase | soggetto | proprietà | valore e unità (oppure -) | che cosa dice, in parole semplici
Esempio di riga:
S1 | 4 | pentola | temperatura interna | 120 °C | dentro la pentola chiusa l'acqua bolle a una temperatura più alta"""
def schede_testo(sc): return '\n'.join(f"S{s['n']} | {s['soggetto']} | {s['proprieta']} | {s['valore'] or '-'} | {s['dice']}" for s in sc)
def spiegatore(t, sc): return SPIEGA, f"""Domanda: {t['id']}

Schede dei fatti:
{schede_testo(sc)}

Prima rispondi in una frase, poi spiega la catena delle cause: da 3 a 5 passi, ognuno causa del successivo, dall'inizio alla risposta. Ogni passo finisce con la scheda usata, per esempio (S2). Se un passo non sta in nessuna scheda, non scriverlo.
Formato:
RISPOSTA: ...
1. ... (S1)
2. ... (S3)"""
ESEMPIO = """D  Perché il finestrino dell'aereo ha un buco?
R  Tiene pronta la lastra di riserva
A1 causa: fuori l'aria spinge poco, dentro tanto | scena: finestrino in sezione
F1 Perché il finestrino dell'aereo ha un buco?
 buco | lastra di mezzo | apre | prima: finestrino intero | dopo: foro in primo piano
F2 Dentro la cabina l'aria spinge forte, fuori quasi niente. | S1
 spinge | aria della cabina | avvicina | prima: aria ferma | dopo: aria che preme sul vetro
A2 causa: lo sforzo va tutto alla lastra esterna | scena: tre lastre
F3 Il buco lascia passare l'aria, così a reggere è solo la lastra esterna. | S2
 passare | aria | attraversa | prima: aria da un lato | dopo: aria dai due lati
F4 Se quella si rompe, c'è pronta la seconda. | S3
 rompe | lastra esterna | cede | prima: intera | dopo: crepata"""
def autore(t, sc, catena, difetti=None, prima=None): return AUTORE, f"""Domanda: {t['id']}

Schede dei fatti:
{schede_testo(sc)}

Spiegazione da raccontare:
{catena}

Formato (esempio su un altro argomento):
{ESEMPIO}

Regole:
- 4 o 5 atti (A): ogni atto è una causa e porta al successivo. In tutto 8-10 frasi (F), una sola idea per frase.
- Ogni frase massimo 18 parole, la prima massimo 12. Si devono capire ad alta voce, una dopo l'altra.
- Dopo la frase, la scheda usata: | S2. I numeri si scrivono così: {{S2}}, li mette il programma. Mai un numero scritto da te.
- Sotto ogni frase una o due immagini: parola presa dalla frase | soggetto | evento | prima: ... | dopo: ...
- Eventi possibili: {', '.join(EVENTI)}.
- L'ultima frase dà la risposta alla domanda. Niente saluti, niente "iscriviti", niente "scopriamo".""" + (f"\n\nIl tuo primo tentativo aveva questi difetti:\n- " + '\n- '.join(difetti) + f"\nPrimo tentativo:\n{prima}\nRiscrivilo tutto corretto." if difetti else '')
def leggi_schede(raw, t):
    out = []
    for l in raw.split('\n'):
        c = [x.strip() for x in l.strip().strip('|').split('|')]
        if len(c) < 6 or not re.match(r'S\d+$', c[0]) or not re.search(r'\d+', c[1]): continue
        k = int(re.search(r'\d+', c[1])[0])
        if not 1 <= k <= len(t['facts']): continue
        v = '' if c[4] in ('-', '') else c[4]; src = t['facts'][k - 1][1]
        if v and not (G.numbers(v) and all(G.number_ok(n, G.numbers(src)) for n in G.numbers(v))): v = ''   # valore che non sta nella frase citata: via
        f = G.Fact('', src, 0)
        if G.verify(c[5], [f], t['id'], '', False, False): dice = src          # parole sue non sostenute dalla frase: si usa la frase
        else: dice = c[5]
        out.append(dict(n=len(out) + 1, fonte=k, soggetto=c[2], proprieta=c[3], valore=v, dice=dice))
    return out[:7]
def leggi_copione(raw, sc):
    d = dict(domanda='', risposta='', atti=0, frasi=[], schede=[], immagini=[]); by = {s['n']: s for s in sc}; bad = []
    for l in raw.replace('```', '').split('\n'):
        s = l.strip()
        if re.match(r'D\s', s): d['domanda'] = s[1:].strip()
        elif re.match(r'R\s', s): d['risposta'] = s[1:].strip()
        elif re.match(r'A\d+\b', s): d['atti'] += 1
        elif re.match(r'F\d+\b', s):
            m = re.match(r'F\d+[.:]?\s+(.*?)(?:\s*\|\s*(.*))?$', s); f, tail = m[1].strip(), m[2] or ''
            ids = [int(x) for x in re.findall(r'S(\d+)', tail + ' ' + ' '.join(re.findall(r'\{.*?\}', f)))]
            for x in re.findall(r'\{\s*S(\d+)\s*\}', f):
                v = by.get(int(x), {}).get('valore')
                if not v: bad.append(f'{{S{x}}} non ha un valore: togli il numero dalla frase "{f}"')
                f = re.sub(r'\{\s*S' + x + r'\s*\}', v or '', f)
            d['frasi'].append(re.sub(r'\s+', ' ', f)); d['schede'].append([i for i in ids if i in by])
        elif '|' in s and d['frasi']:
            c = [x.strip() for x in s.split('|')]
            if len(c) >= 3: d['immagini'].append((len(d['frasi']) - 1, c[0], c[1], c[2].lower().replace(' ', '_'), c[3:]))
    return d, bad
def difetti(d, bad, sc, t):
    out = list(bad); by = {s['n']: s for s in sc}; F = d['frasi']
    if not 6 <= len(F) <= 12: out.append(f'le frasi sono {len(F)}, devono essere 8-10')
    if not 3 <= d['atti'] <= 6: out.append(f"gli atti sono {d['atti']}, devono essere 4 o 5")
    for k, f in enumerate(F):
        n = len(f.split()); top = 12 if k == 0 else 18
        if n > top: out.append(f'frase troppo lunga ({n} parole, massimo {top}): "{f}"')
        if G.is_invite(f): out.append(f'niente inviti: "{f}"')
        src = [G.Fact('', t['facts'][by[i]['fonte'] - 1][1], i) for i in d['schede'][k]] or [G.Fact('', x[1], 0) for x in t['facts']]
        p = [x for x in G.verify(f, src, t['id'], '', k == 0, False) if x.startswith(('numero', 'nome'))]
        if p: out.append(f"{', '.join(p)} non sta nella scheda citata: \"{f}\"")
    for a in range(len(F)):
        if any(S.similar(F[a], F[b]) for b in range(a)): out.append(f'frase ripetuta: "{F[a]}"')
    im = d['immagini']; bad_ev = {x[3] for x in im if x[3] not in EVENTI}
    if len(im) < len(F): out.append('manca un\'immagine sotto qualche frase')
    if bad_ev: out.append('eventi che non esistono: ' + ', '.join(sorted(bad_ev)[:4]))
    if any(not any(S.same_word(w, y) for w in S.words(x[1]) for y in S.words(F[x[0]])) for x in im): out.append('qualche immagine usa una parola che non è nella sua frase')
    return out
PORTA = "Controlli se una fonte sostiene una domanda. Sei prudente: molte domande danno per vera una cosa falsa."
def porta1(t): return PORTA, f"""Domanda: {t['id']}

Frasi della fonte:
{fonti(t['facts'])}

Che cosa dà per vero la domanda? Cerca nella fonte la frase che lo dice. Rispondi con due righe:
PREMESSA: la cosa data per vera, in una frase affermativa
PROVA: copia parola per parola la frase della fonte che la dice, oppure scrivi NESSUNA"""
def porta2(prem, prova): return PORTA, f"""Frase della fonte: {prova}
Affermazione: {prem}

La frase della fonte dice che l'affermazione è vera? Rispondi con una parola sola: SÌ, NO oppure NON LO DICE."""
# ---- PROGETTO 3.1 bis: solo frasi, ognuna col numero della frase della fonte. Niente atti, eventi, prima/dopo.
def catena2(t): return SPIEGA, f"""Domanda: {t['id']}

Frasi della fonte:
{fonti(t['facts'])}

Prima rispondi in una frase, poi spiega la catena delle cause: da 3 a 5 passi, ognuno causa del successivo, dall'inizio alla risposta. Ogni passo finisce col numero della frase usata, per esempio [2]. Non usare storia, date o record se non servono a capire. Se un passo non sta in nessuna frase, non scriverlo.
Formato:
RISPOSTA: ...
1. ... [4]
2. ... [2]"""
ESEMPIO2 = """Perché il finestrino dell'aereo ha un buco? | 0
A undicimila metri l'aria fuori spinge pochissimo, mentre dentro la cabina spinge forte. | 3
Questa differenza preme sul finestrino, che per sicurezza ha due lastre robuste. | 5
Il buchino sta in quella interna e lascia passare l'aria. | 1
Così tutto lo sforzo va sulla lastra esterna, e quella interna riposa. | 1
Se la prima si rompe, la seconda è ancora intera e pronta a reggere. | 2
Quel buco, insomma, serve a tenere fresca la lastra di riserva. | 2"""
def frasi(t, catena, dif=None, prima=None): return AUTORE.replace('le righe del formato', 'le frasi, una per riga'), f"""Domanda: {t['id']}

Frasi della fonte:
{fonti(t['facts'])}

Spiegazione da raccontare:
{catena}

Racconta questa spiegazione a voce, come a un amico curioso. Una frase per riga, poi | e il numero della frase della fonte (0 per la domanda iniziale).
Esempio su un altro argomento:
{ESEMPIO2}

Regole:
- Da 6 a 8 frasi. La prima è la domanda o un gancio, massimo 12 parole. Le altre da 7 a 18 parole.
- Frasi intere e naturali, con soggetto e verbo, legate fra loro (così, allora, ma, per questo). Mai appunti o titoli.
- Ogni frase dice una cosa NUOVA e porta alla successiva. Mai ripetere la stessa idea con altre parole.
- Solo cose scritte nelle frasi della fonte. Numeri e nomi solo se servono a capire, copiati uguali.
- L'ultima frase dà la risposta alla domanda. Niente saluti, niente inviti, niente \"scopriamo\".""" + (f"\n\nIl tuo primo tentativo aveva questi difetti:\n- " + '\n- '.join(dif) + f"\nPrimo tentativo:\n{prima}\nRiscrivi tutte le frasi, corrette." if dif else '')
def leggi_frasi(raw, t):
    out = []
    for l in raw.replace('```', '').split('\n'):
        m = re.match(r'\s*(?:\d+[.)]\s*|[-*]\s*)?(.+?)\s*\|\s*\[?(\d+(?:\s*[,e]\s*\d+)*)\]?\s*$', l)
        if m and re.search(r'\w{2}', m[1]): out.append((m[1].strip(' "'), [int(x) for x in re.findall(r'\d+', m[2]) if 1 <= int(x) <= len(t['facts'])]))
    return out
ORD = {'prima', 'seconda', 'terza', 'primo', 'secondo', 'terzo', 'due', 'tre', 'altra', 'altro', 'nuovo', 'non', 'mai', 'senza'}   # "una seconda volta" e' un passo nuovo, non una ripetizione
def stessa(a, b): return ORD & set(re.findall(r'\w+', S.fold(a))) == ORD & set(re.findall(r'\w+', S.fold(b))) and (S.similar(a, b) or G.jaccard(S.content(a), S.content(b)) > 0.5)
def difetti_frasi(F, t):
    out = []; bad = set()
    if not 5 <= len(F) <= 9: out.append(f'le frasi sono {len(F)}, devono essere 6-8')
    for k, (f, c) in enumerate(F):
        n = len(f.split()); src = [G.Fact('', t['facts'][i - 1][1], i) for i in c] or [G.Fact('', x[1], 0) for x in t['facts']]
        p = [x for x in G.verify(f, src, t['id'], '', k == 0, False) if x.startswith(('numero', 'nome'))]
        if p: out.append(f"{', '.join(p)} non sta nella frase della fonte citata: \"{f}\""); bad.add(k)
        if n > (14 if k == 0 else 20): out.append(f'frase troppo lunga ({n} parole): \"{f}\"')
        if k and n < 6: out.append(f'frase telegrafica, falla intera e naturale: \"{f}\"')
        if G.is_invite(f): out.append(f'niente inviti: \"{f}\"'); bad.add(k)
        if any(stessa(f, F[j][0]) for j in range(1, k)): out.append(f'ripete un\'idea già detta: \"{f}\"'); bad.add(k)
    if len(F) > 3 and sum(len(f.split()) for f, _ in F) / len(F) < 7.5: out.append('il testo sembra una lista di appunti: scrivi frasi parlate, legate fra loro')
    return out, bad
def tieni(r, t):
    """Quello che l'app terrebbe: il tentativo con meno difetti, senza le frasi bocciate dal codice (mai riempite)."""
    c = []
    for k in ('frasi1', 'frasi2'):
        if k in r: F = leggi_frasi(r[k], t); d, b = difetti_frasi(F, t); c.append((len(b) + (len(F) < 5) * 9, len(d), [f for i, (f, _) in enumerate(F) if i not in b]))
    c.sort(key=lambda x: x[:2]); return c[0][2] if c and len(c[0][2]) >= 4 else None
# ---- porta corretta: la premessa la ricava il codice, il modello da' solo un numero, la frase la copia il codice
def premessa(q):
    q = q.strip(' ?'); m = re.match(r'Perché\s+(.+)', q)
    if m: return m[1]
    if re.match(r"Come (?:funziona|funzionano|è fatt|sono fatt)", q): return None   # non da' per vero niente oltre al soggetto
    m = re.match(r'Come (?:fa|fanno|fece|fecero|faceva|facevano)\s+(.+?)\s+(?:a|ad)\s+(.+)', q)
    if m:
        v = q.split()[1]; return f"{m[1]} {'riuscì' if v == 'fece' else 'riuscirono' if v == 'fecero' else 'riescono' if v in ('fanno', 'facevano') else 'riesce'} davvero a {m[2]}"
    return re.sub(r'^Come\s+(?:mai\s+)?', '', q)
def porta3(t, pr): return PORTA, f"""Frasi della fonte:
{fonti(t['facts'])}

Affermazione: {pr}.

Quale frase della fonte conferma che l'affermazione è vera, o la dà per scontata? Se la fonte la smentisce, la chiama leggenda o convinzione sbagliata, oppure non ne parla, scrivi 0.
Rispondi solo con un numero."""
def porta4(pr, f): return PORTA, f"""Frase della fonte, dalla voce "{f[0]}": {f[1]}

Secondo questa frase, è vero che {pr}? Non serve che usi le stesse parole e non serve che spieghi il motivo.
Rispondi con una parola sola: SÌ, NO oppure NON LO DICE."""
def norm(s): return re.sub(r'\W+', ' ', S.fold(s)).strip()
def motore(model, bs=14):
    """Pesi locali (4 bit simulati) oppure 'http:PORTA' di llama-server."""
    if model.startswith('http:'):
        import concurrent.futures as cf; os.environ.setdefault('POSTI', '2'); a = sys.argv; sys.argv = ['x', model[5:]]; import maestro; sys.argv = a
        def go(it, k, temp=0.7, **_):
            t0 = time.time()
            with cf.ThreadPoolExecutor(int(os.environ['POSTI'])) as ex: o = list(ex.map(lambda x: maestro.ask(x, k, temp, **_), it))
            print(len(it), 'risposte in', round(time.time() - t0), 's', flush=True); return o
        return go
    sys.path.insert(0, os.environ.get('GEN_DIR', '/home/user/work')); from gen import load, generate; m, tok = load(model, os.environ.get('ADATTATORE'), False, sopra=True)   # ADATTATORE: cartella peft, sopra i pesi a 4 bit come nell'app
    return lambda it, k, temp=0.7, **kw: generate(m, tok, it, bs=bs, max_new=k, seed=0, temperature=temp, **kw) if it else []
def genera_frasi(T, R, go, save):
    kw = dict(top_p=0.8, top_k=20)
    for t, o in zip(T, go([catena2(t) for t in T], 320, 0.3, **kw)): R[t['id']]['catena2'] = o
    for t, o in zip(T, go([frasi(t, R[t['id']]['catena2']) for t in T], 420, 0.5, **kw)): R[t['id']]['frasi1'] = o
    save(); ag = []
    for t in T:
        r = R[t['id']]; d, _ = difetti_frasi(leggi_frasi(r['frasi1'], t), t); r['dif_frasi1'] = d
        if d: ag.append((t, frasi(t, r['catena2'], d[:6], r['frasi1'].strip()[:1800])))
    for (t, _), o in zip(ag, go([x[1] for x in ag], 420, 0.5, **kw)): r = R[t['id']]; r['frasi2'] = o; r['dif_frasi2'] = difetti_frasi(leggi_frasi(o, t), t)[0]
    save()
def genera_porta2(T, R, go, save):
    q = [(t, premessa(t['id'])) for t in T]
    for t, p in q: R[t['id']]['premessa'] = p; R[t['id']]['passa2'] = p is None
    q = [x for x in q if x[1]]; z = []
    for (t, p), o in zip(q, go([porta3(t, p) for t, p in q], 6, 0)):
        m = re.search(r'\d+', o); k = int(m[0]) if m else 0; R[t['id']]['frase_n'] = k
        if 1 <= k <= len(t['facts']): z.append((t, p, t['facts'][k - 1]))
    for (t, p, f), o in zip(z, go([porta4(p, f) for _, p, f in z], 6, 0)): R[t['id']].update(porta4=o, passa2=o.strip().upper().startswith('S'))
    save()
def genera(model, out, n=0):
    T = json.load(open(os.environ.get('TEMI', 'p1_temi.json'))); T = T[:n] + T[-n:] if n else T; R = {t['id']: dict(tipo=t['tipo']) for t in T}; V = [t for t in T if t['tipo'] == 'vera']; bs = 14
    go = motore(model, bs); METODI = os.environ.get('METODI', 'porta,vecchio,atti').split(',')
    if os.path.exists(out): R = {**R, **json.load(open(out))}
    def save(): json.dump(R, open(out, 'w'), ensure_ascii=False, indent=0)
    A = lambda t: [G.Fact(a, b, k) for k, (a, b) in enumerate(t['facts'])]
    if 'frasi' in METODI: genera_frasi(V, R, go, save)
    if 'porta2' in METODI: genera_porta2(T, R, go, save)
    # porta (P3), a temperatura 0: e' un controllo, non una scrittura
    if 'porta' in METODI: genera_porta(T, R, go, save)
    if 'vecchio' in METODI: genera_vecchio(T, V, R, go, save, A)
    if 'atti' in METODI: genera_atti(V, R, go, save)
    if 'freddo' in METODI:   # il metodo di oggi con gli stessi parametri prudenti di 'frasi': separa il metodo dai parametri
        F = {i: dict(r.get('freddo', {})) for i, r in R.items()}; g = lambda it, k, temp=0.7: go(it, k, min(temp, 0.3), top_p=0.8, top_k=20)
        def sf(): [R[i].update(freddo=f) for i, f in F.items() if f]; save()
        genera_vecchio(V, V, F, g, sf, A)
def genera_porta(T, R, go, save):
    for t, o in zip(T, go([porta1(t) for t in T], 160, 0)): R[t['id']]['porta1'] = o
    q = []
    for t in T:
        o = R[t['id']]['porta1']; a = re.search(r'PREMESSA:\s*(.*)', o); b = re.search(r'PROVA:\s*(.*)', o); pr = b[1].strip(' "«»[]') if b else ''
        pr = re.sub(r'^\d+\]?\s*', '', pr); ok = len(norm(pr)) > 20 and any(norm(pr) in norm(x[1]) for x in t['facts']); R[t['id']].update(citazione_esiste=ok)
        if ok and a: q.append((t, a[1], pr))
    for (t, a, b), o in zip(q, go([porta2(a, b) for _, a, b in q], 8, 0)): R[t['id']]['porta2'] = o
    save()
def genera_vecchio(T, V, R, go, save, A):   # anche sulle premesse false, per vedere se da solo rifiuta
    for t, o in zip(T, go([P.screenwriter(t['id'], C, G.block(A(t), True), 'domanda') for t in T], 600)): R[t['id']]['vecchio1'] = o
    save(); crit = []
    for t in V:
        d = S.script(G.split_citations(R[t['id']]['vecchio1'])[0])
        if d and d['lines']: crit.append((t, d, P.critic(d.get('youtubeTitle') or t['id'], d['lines'], t['id'], C, G.block(A(t)), 'domanda')))
    redo = []
    for (t, d, _), o in zip(crit, go([x[2] for x in crit], 200, 0)):
        R[t['id']]['critico'] = o; v = re.search(r'"(?:score|voto)"\s*:\s*(\d+)', o); s = re.search(r'"(?:advice|consiglio|feedback)"\s*:\s*"([^"]*)', o)
        if v and int(v[1]) < 7: redo.append((t, P.screenwriter(t['id'], C, G.block(A(t), True), 'domanda', feedback=s[1] if s else 'Rendilo più chiaro e concreto.')))
    redo += [(t, P.screenwriter(t['id'], C, G.block(A(t), True), 'domanda')) for t in V if t['id'] not in {x[0]['id'] for x in crit}]
    for (t, _), o in zip(redo, go([x[1] for x in redo], 600)): R[t['id']]['vecchio2'] = o
    save()
def genera_atti(V, R, go, save):
    for t, o in zip(V, go([notaio(t) for t in V], 450, 0)): R[t['id']].update(notaio=o, schede=leggi_schede(o, t))
    save()
    for t in V:   # schede illeggibili: il codice usa le frasi com'erano
        if len(R[t['id']]['schede']) < 3: R[t['id']].update(ripiego=True, schede=[dict(n=k, fonte=k, soggetto=x[0], proprieta='-', valore='', dice=x[1]) for k, x in enumerate(t['facts'][:7], 1)])
    for t, o in zip(V, go([spiegatore(t, R[t['id']]['schede']) for t in V], 300)): R[t['id']]['catena'] = o
    save()
    for t, o in zip(V, go([autore(t, R[t['id']]['schede'], R[t['id']]['catena']) for t in V], 900)): R[t['id']]['nuovo1'] = o
    save(); again = []
    for t in V:
        r = R[t['id']]; d, b = leggi_copione(r['nuovo1'], r['schede']); D = difetti(d, b, r['schede'], t); r['difetti1'] = D
        if D: again.append((t, autore(t, r['schede'], r['catena'], D[:6], r['nuovo1'].strip()[:3500])))
    for (t, _), o in zip(again, go([x[1] for x in again], 900)):
        r = R[t['id']]; d, b = leggi_copione(o, r['schede']); D = difetti(d, b, r['schede'], t); r.update(nuovo2=o, difetti2=D)
    save()
def finale(r, t):
    """(frasi vecchie, frasi nuove): quello che l'app terrebbe."""
    o = [S.script(G.split_citations(r[k])[0]) for k in ('vecchio2', 'vecchio1') if k in r]; o = [d['lines'] for d in o if d and d['lines']]
    n = [] if 'nuovo1' not in r else [(len(r['difetti1']), leggi_copione(r['nuovo1'], r['schede'])[0]['frasi'])] + ([(len(r['difetti2']), leggi_copione(r['nuovo2'], r['schede'])[0]['frasi'])] if 'nuovo2' in r else [])
    n = [x for x in n if len(x[1]) >= 4]
    return (o[0] if o else None), (min(n, key=lambda x: x[0])[1] if n else None)
if __name__ == '__main__':
    if sys.argv[1] == 'genera': genera(sys.argv[2], sys.argv[3], int(sys.argv[4]) if len(sys.argv) > 4 else 0)
    else:
        R = json.load(open(sys.argv[2])); T = {t['id']: t for t in json.load(open(os.environ.get('TEMI', 'p1_temi.json')))}
        for i, r in R.items():
            si = r.get('porta2', '').strip().upper().startswith('S'); r['passa'] = r['citazione_esiste'] and si
        for k in ('vera', 'falsa'):
            X = [r for r in R.values() if r['tipo'] == k]; print(k, 'su', len(X), '| la porta lascia passare', sum(r['passa'] for r in X), '| il modello da solo scrive', sum(not G.declined(r['vecchio1']) for r in X))
        V = [(i, r) for i, r in R.items() if r['tipo'] == 'vera']; F = [finale(r, T[i]) for i, r in V]
        print('copioni leggibili: vecchio', sum(a is not None for a, _ in F), 'nuovo', sum(b is not None for _, b in F), 'su', len(V), '| nuovo senza difetti', sum(not r.get('difetti2', r['difetti1']) for _, r in V), '| notaio illeggibile', sum('ripiego' in r for _, r in V))
