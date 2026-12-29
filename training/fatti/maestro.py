"""Esempi per l'addestramento DA CONSEGNARE: li scrive un maestro aperto (Qwen3.6-35B-A3B, Apache 2.0) da fonti vere, li filtra il codice. Nessun testo scritto a mano finisce nelle risposte.
  python maestro.py PORTA voci|domande|copioni|porta|chat|monta [quanti]      (ogni passo riparte da dove era: maestro/*.json)
Le istruzioni sono quelle di p1.py e dell'app; gli esami (P1, prova, prova2, esame_si_no) sono esclusi per voce e per somiglianza."""
import json, os, re, sys, random, time, urllib.request, concurrent.futures as cf
import wiki, grounding as G, prompts as P, script_ref as S, p1
PORT, POSTI = sys.argv[1], int(os.environ.get('POSTI', 3)); op = urllib.request.build_opener(urllib.request.ProxyHandler({}))
def ask(sp, k=600, temp=0.7, seed=0, top_p=0.95, top_k=40):
    b = dict(messages=[dict(role='system', content=sp[0]), dict(role='user', content=sp[1])], temperature=temp, top_p=top_p, top_k=top_k, seed=seed, max_tokens=k, chat_template_kwargs=dict(enable_thinking=False))
    r = json.load(op.open(urllib.request.Request(f'http://127.0.0.1:{PORT}/v1/chat/completions', json.dumps(b).encode(), {'Content-Type': 'application/json'}), timeout=3000))
    return r['choices'][0]['message']['content'].strip()
CART = os.environ.get('CART', 'maestro')   # cartella dei dati: maestro (v1) o dati/v2
def J(n, d=None): f = f'{CART}/{n}.json'; return json.load(open(f)) if os.path.exists(f) else d
def W(n, d): json.dump(d, open(f'{CART}/{n}.json.t', 'w'), ensure_ascii=False, indent=0); os.replace(f'{CART}/{n}.json.t', f'{CART}/{n}.json')
def go(name, items, f):
    """items: [(chiave, x)]; salva dopo ognuno."""
    R = J(name, {}); todo = [(k, x) for k, x in items if k not in R]; t = time.time()
    with cf.ThreadPoolExecutor(POSTI) as ex:
        F = {ex.submit(f, x): k for k, x in todo}
        for n, d in enumerate(cf.as_completed(F), 1):
            R[F[d]] = d.result(); W(name, R); print(name, n, '/', len(todo), round(time.time() - t), 's', flush=True)
    return R
CAT = '''oggetti di casa e come funzionano
animali e i loro comportamenti strani
fenomeni del cielo e del tempo
corpo umano
cibo e cucina, che cosa succede quando si cuoce o si conserva
mezzi di trasporto e motori
grandi costruzioni, ponti, dighe, gallerie
pianeti, stelle e spazio
materiali e come si fabbricano
strumenti musicali e suono
piante e funghi
elettronica e telefoni
mare, fiumi, vulcani e montagne
invenzioni antiche e monumenti'''.split('\n')
seen_v = {v for f in ('p1_temi.json', 'p1b_temi.json', 'p3c_temi.json') for t in json.load(open(f)) for v in t['voci']}
seen_q = [t['id'] for f in ('p1_temi.json', 'p3c_temi.json') for t in json.load(open(f))] + [x['topic'] for a in ('short', 'lunghi') for x in json.load(open('temi_prova.json'))[a]] + [i['topic'] for i in json.load(open('prova2.json'))] + [t['id'] for t in json.load(open('p1b_temi.json'))] + [t['id'] for t in json.load(open('sei.json'))] + ["Perché il finestrino dell'aereo ha un buco?", "Come si forma l'arcobaleno?", 'Perché le bolle di sapone sono colorate?', 'Come funziona una bussola?', 'Perché sudiamo?', 'Perché Saturno ha gli anelli?']   # le ultime sei: prove della sessione dell'app
seen_v |= {v for t in json.load(open('sei.json')) for v in t['voci']} | {'Arcobaleno', 'Bolla di sapone', 'Bussola', 'Sudore', 'Sudorazione', 'Saturno (astronomia)', 'Anelli di Saturno', 'Finestrino'}
NOTO = "Sei un autore curioso di divulgazione. Rispondi solo con le righe chieste, senza commenti."
CAUSA = re.compile(r"perch[eé]\b|a causa|grazie a|dovut|in modo (?:che|da)|per effetto|permett|consent|provoc|pertanto|di conseguenza|poich[eé]|serve a|impedi", re.I)
def spiega(c, q, must, n=10):
    kw = G.keywords(q); hit = lambda f: sum(any(S.same_word(k, w) for w in S.content(f.text + ' ' + f.title)) for k in kw)
    out = [must] + [f for f in G.pick(c, q, '', ()) if f is not must][:4]
    for f in sorted((f for f in c if CAUSA.search(f.text)), key=lambda f: -hit(f)):
        if len(out) >= n: break
        if f not in out and all(G.jaccard(S.content(f.text), S.content(g.text)) < 0.6 for g in out): out.append(f)
    return sorted(out, key=lambda f: f.order)
def voci():
    r = go('voci_raw', [(f'{c}#{s}', (c, s)) for s in range(2) for c in CAT], lambda x: ask((NOTO, f"Scrivi i titoli di 30 voci di Wikipedia in italiano su: {x[0]}. Solo cose di cui la gente si chiede \"perché?\" oppure \"come funziona?\". Un titolo per riga, senza numeri."), 400, 0.9, x[1]))
    # il maestro qui scrive domande, non titoli: sono buone, quindi per ognuna si chiede la voce che la spiega; piu' un giro di soli titoli
    Q = {k: [q for q in (re.sub(r'^[\s\d.\-*•]+', '', l).strip() for l in o.split('\n')) if re.match(r'(Perché|Come)\b', q)][:30] for k, o in r.items()}
    tt = go('titoli', [(k, L) for k, L in Q.items() if L], lambda L: ask((NOTO, "Per ogni domanda scrivi il titolo della voce di Wikipedia in italiano che la spiega: di solito un nome solo, come Ragnatela, Frigorifero, Marea.\n\n" + '\n'.join(f'{k}. {q}' for k, q in enumerate(L, 1)) + "\n\nUna riga per domanda: numero. titolo"), 330, 0))
    r2 = go('voci_nomi', [(f'{c}#{s}', (c, s)) for s in range(2) for c in CAT], lambda x: ask((NOTO, f"Scrivi 30 nomi di cose su questo tema: {x[0]}. Nomi come i titoli di un'enciclopedia, una o due parole: per esempio Geyser, Frizione, Ragnatela. Mai domande, mai frasi. Uno per riga, senza numeri."), 220, 0.9, x[1]))
    ix = wiki.index(); low = {}
    for k in ix: low.setdefault(k.lower(), k)
    V = {}; DOM = {}; pulisci = lambda l: low.get(re.sub(r'^[\s\d.\-*•]+', '', l).split('(')[0].strip(' .*').lower())
    for k, o in tt.items():
        for l in o.split('\n'):
            n = re.match(r'\s*(\d+)\s*[.)]', l); t = pulisci(l)
            if n and t and t not in seen_v and 1 <= int(n[1]) <= len(Q[k]): V.setdefault(t, k.split('#')[0]); DOM.setdefault(t, []).append(Q[k][int(n[1]) - 1])
    for k, o in r2.items():
        for l in o.split('\n'):
            t = pulisci(l)
            if t and t not in seen_v: V.setdefault(t, k.split('#')[0])
    l = list(V.items()); random.Random(1).shuffle(l); l.sort(key=lambda x: x[0] not in DOM); W('voci', l); W('domande_note', DOM); print(len(l), 'voci esistenti,', len(DOM), 'con una domanda gia\' pronta')
ESAMINA = "Sei un controllore severo dei fatti. Rispondi solo come ti viene chiesto."
def domande(n):
    V = J('voci')[:n]; A = wiki.get([v for v, _ in V]); jobs = []
    for v, _ in V:
        c = G.candidates([(v, A[v])]) if v in A else []; w = [f for f in c if CAUSA.search(f.text) and len(f.text.split()) < 45 and not G.DANGLING.match(S.fold(f.text))][:16]
        if len(c) >= 8 and w: jobs.append((v, w))
    DOM = J('domande_note', {})
    r = go('domande_raw', [(v, (v, w)) for v, w in jobs], lambda x: ask((NOTO, f"Voce: {x[0]}\n" + '\n'.join(f'[{k}] {f.text}' for k, f in enumerate(x[1], 1)) + "\n\nTrova la frase che spiega meglio il PERCHÉ o il COME di qualcosa che incuriosisce chiunque. Poi scrivi la domanda a cui quella frase risponde: 4-12 parole, parole semplici, comincia con Perché o Come, si capisce da sola: nomina la cosa di cui parla.\n" + ('Domande che la gente si fa: ' + ' '.join(DOM[x[0]][:4]) + '\nSe una frase risponde a una di queste, usa quella domanda.\n' if x[0] in DOM else '') + "Una riga sola: numero della frase | domanda\nSe nessuna frase spiega qualcosa di interessante scrivi: NESSUNA"), 60, 0.3))
    D = []; by = dict(jobs)
    for v, o in r.items():
        m = re.search(r'\[?(\d+)\]?\s*\|\s*((?:Perché|Come)\b[^\n?]+)', o)   # il punto di domanda spesso manca
        if v not in by or not m or not 1 <= int(m[1]) <= len(by[v]): continue
        q = m[2].strip(' "*.') + '?'; must = by[v][int(m[1]) - 1]
        if not re.match(r'(Perché|Come)\b', q) or not 4 <= len(q.split()) <= 13 or any(S.similar(q, s) for s in seen_q + [d['id'] for d in D]) or v in seen_v: continue
        c = G.candidates([(v, A[v])]); must = next(f for f in c if f.order == must.order); D.append(dict(id=q, tipo='vera', voci=[v], motivo=must.text, facts=[[f.title, f.text] for f in spiega(c, q, must)]))
    D = [d for d in D if len(d['facts']) >= 5]
    g = go('domande_giudizio', [(d['id'], d) for d in D], lambda d: ask((ESAMINA, f"Fonte:\n{p1.fonti(d['facts'])}\n\nDomanda: {d['id']}\n\nRispondi a tre cose con SÌ o NO, separate da virgole:\n1. la domanda è in buon italiano e si capisce da sola, senza sapere altro?\n2. una persona qualunque potrebbe chiedersela davvero?\n3. la fonte spiega la risposta?\nSolo tre parole."), 14, 0))
    buone = [d for d in D if len(re.findall(r'\bS[ÌI]\b', g[d['id']].upper())) == 3]; W('domande', buone); print(len(buone), 'domande buone su', len(D), 'da', len(r), 'voci')
def righe(o): return {int(m[1]): m[2].strip().upper() for m in re.finditer(r'^\s*\[?(\d+)\]?\s*[|.:]\s*(.+)$', o, re.M)}
def controlla(t, sc, frasi):
    """Ogni frase deve essere retta dalle frasi della fonte che cita. 1) il maestro, senza vedere le citazioni dell'autore, dice quali frasi la reggono (0 = nessuna);
    2) rilegge ogni frase avendo davanti SOLO quelle. Le domande sono esenti. Basta una frase non retta e l'esempio si butta. Rende (testo dei giudizi, citazioni giuste, ok)."""
    dom = {k for k, f in enumerate(frasi, 1) if f.rstrip().endswith('?')}; elenco = '\n'.join(f'{k}. {f}' for k, f in enumerate(frasi, 1))
    o = ask((ESAMINA, f"Fonte:\n{p1.fonti(t['facts'])}\n\nTesto:\n{elenco}\n\nPer ogni frase del testo scrivi una riga: numero | i numeri delle frasi della fonte che bastano a sostenerla (al massimo 3, anche con altre parole); 0 se aggiunge, cambia, esagera o capovolge qualcosa.\nUltima riga: RISPOSTA | SÌ se chi legge solo il testo capisce la risposta a \"{t['id']}\", altrimenti NO."), 200, 0)
    c = {k: [int(x) for x in re.findall(r'\d+', v) if 1 <= int(x) <= len(t['facts'])][:3] for k, v in righe(o).items()}; cit = [[] if k in dom else c.get(k, []) for k in range(1, len(frasi) + 1)]
    if not re.search(r'RISPOSTA\s*\|\s*S[ÌI]', o) or any(not x for k, x in enumerate(cit, 1) if k not in dom): return o, cit, False, [k for k, x in enumerate(cit, 1) if not x and k not in dom]
    aff = [k for k in range(1, len(frasi) + 1) if k not in dom]
    o2 = ask((ESAMINA, '\n\n'.join(f"{k}. Fonte: " + ' '.join(f"({t['facts'][x - 1][0]}) {t['facts'][x - 1][1]}" for x in cit[k - 1]) + f"\n   Frase: {frasi[k - 1]}" for k in aff) + "\n\nPer ogni numero: la Frase dice solo cose che la sua Fonte dice? Attento a cause, direzioni, quantità, confronti e a chi fa che cosa. Una riga per numero: numero | SÌ oppure NO"), 100, 0)
    g = righe(o2); return o + '\n---\n' + o2, cit, not (male := [k for k in aff if not re.match('S[ÌI]', g.get(k, ''))]), male
VOC = None
def inesistenti(frasi, t):
    """Parole che non stanno ne' nella fonte ne' fra quelle viste almeno 4 volte in Wikipedia italiana (vocabolario.py)."""
    global VOC
    if VOC is None: VOC = set(open(os.environ.get('VOCABOLARIO', '/home/user/work/vocabolario.txt')).read().split())
    W = lambda s: set(re.findall(r'[a-zàèéìíòóùú]{3,}', s.lower())); return sorted(W(' '.join(frasi)) - W(' '.join(x[1] for x in t['facts']) + ' ' + t['id']) - VOC)
def utile(t, frasi):
    """Riempitivi e frasi senza senso da sole: difetti veri visti nell'app. Basta uno e l'esempio si butta."""
    o = ask((ESAMINA, f"Domanda: {t['id']}\n\nTesto:\n" + '\n'.join(f'{k}. {f}' for k, f in enumerate(frasi, 1)) + "\n\nScrivi i numeri delle frasi che: non servono a capire la risposta, oppure ripetono una cosa già detta, oppure restano a metà o non si capiscono, oppure sono in un italiano scorretto o innaturale. Solo i numeri separati da virgole. Se vanno tutte bene scrivi: NESSUNA"), 30, 0)
    return o, o.strip().upper().startswith('NESSUNA'), sorted({int(x) for x in re.findall(r'\d+', o) if 1 <= int(x) <= len(frasi)})
def taglia(t, r, L, via):
    """Toglie le frasi bocciate, come fa l'app, e rifa' TUTTI i controlli su quello che resta. Mai meno di 5 frasi."""
    M = [f for k, f in enumerate(L, 1) if k not in via]
    if not via or len(M) < 5 or p1.difetti_frasi([(f, []) for f in M], t)[0]: return False
    g, c, a, _ = controlla(t, None, M)
    if not a: return False
    u, b, _ = utile(t, M)
    if b: r.update(frasi=M, giudizio=g, cit=c, utile=u, ok=True, tagliate=[L[k - 1] for k in via]); r['giri'].append(dict(testo='', difetti=[]))
    return b
def copioni(n):
    kw = dict(top_p=0.8, top_k=20)
    def one(t):
        r = dict(catena2=ask(p1.catena2(t), 320, 0.3, **kw)); r['giri'] = []; prev = D = None
        for g in range(3):
            o = ask(p1.frasi(t, r['catena2'], D and D[:6], prev), 420, 0.5, g, **kw); F = p1.leggi_frasi(o, t); D, _ = p1.difetti_frasi(F, t); L = [f for f, _ in F]
            D += [f'parola inesistente: {w}' for w in inesistenti(L, t)]; prev = o[:1800]; r['giri'].append(dict(testo=o, difetti=D))
            if D: continue
            r['frasi'] = L; r['giudizio'], r['cit'], a, male = controlla(t, None, L); r['utile'], b, inutili = utile(t, L); r['ok'] = a and b
            if r['ok'] or taglia(t, r, L, sorted(set(male) | set(inutili))): break
            # si riscrive sapendo quale frase non regge: il controllo resta lo stesso, severo
            D = [f'la fonte non dice questo: "{L[k - 1]}"' for k in male] + [f'frase inutile, ripetuta o scritta male: "{L[k - 1]}"' for k in inutili if k not in male] or ['chi legge non capisce la risposta alla domanda']; r['giri'][-1]['difetti'] = D
        return r
    TT = {t['id']: t for t in J('domande')}
    def recupera(k):   # i copioni gia' scritti e bocciati per una o due frasi
        r = J('copioni')[k]; t = TT[k]
        for g in reversed(r['giri'][:]):
            L = [f for f, _ in p1.leggi_frasi(g['testo'], t)]; via = [i for i, f in enumerate(L, 1) if any(f in d for d in g['difetti'])]
            if any(not d.startswith(('la fonte non dice', 'frase inutile')) for d in g['difetti']): continue
            i = r['giri'].index(g); q = dict(r, giri=r['giri'][:i + 1])
            if taglia(t, q, L, via): return q
        return {}
    C = J('copioni', {}); rec = go('recuperati', [(k, k) for k, r in C.items() if not r.get('ok') and k in TT], recupera); C.update({k: v for k, v in rec.items() if v}); W('copioni', C); print('recuperati', sum(bool(v) for v in rec.values()), 'su', len(rec), flush=True)
    R = go('copioni', [(t['id'], t) for t in J('domande')[:n]], one); print('senza difetti', sum('frasi' in r for r in R.values()), 'tenuti', sum(bool(r.get('ok')) for r in R.values()), 'su', len(R))
def catene(_):
    """Anche la catena e' un esempio: ogni passo deve essere retto dalle frasi che cita."""
    TT = {t['id']: t for t in J('domande')}
    def one(k):
        t = TT[k]; P_ = [(re.sub(r'\s*\[[^\]]*\]\s*', ' ', l).strip(), [int(x) for b in re.findall(r'\[([^\]]*)\]', l) for x in re.findall(r'\d+', b) if 1 <= int(x) <= len(t['facts'])]) for l in J('copioni')[k]['catena2'].split('\n') if re.match(r'\s*\d+[.)]', l)]
        if len(P_) < 2 or any(not c for _, c in P_): return dict(o='', ok=False)
        o = ask((ESAMINA, '\n\n'.join(f"{i}. Fonte: " + ' '.join(f"({t['facts'][x - 1][0]}) {t['facts'][x - 1][1]}" for x in c) + '\n   Frase: ' + re.sub(r'^\d+[.)]\s*', '', f) for i, (f, c) in enumerate(P_, 1)) + "\n\nPer ogni numero: la Frase dice solo cose che la sua Fonte dice? Attento a cause, direzioni, quantità, confronti e a chi fa che cosa. Una riga per numero: numero | SÌ oppure NO"), 100, 0)
        g = righe(o); return dict(o=o, ok=all(re.match('S[ÌI]', g.get(i, '')) for i in range(1, len(P_) + 1)))
    R = go('catene', [(k, k) for k, r in J('copioni').items() if r.get('ok') and k in TT], one); print('catene rette', sum(r['ok'] for r in R.values()), 'su', len(R))
def catene2(_):
    """Catene bocciate: spesso il passo e' vero ma cita la frase sbagliata. Il maestro sceglie da capo le frasi (senza vedere quelle citate) e rilegge ogni passo con davanti solo quelle."""
    TT = {t['id']: t for t in J('domande')}; C = J('copioni')
    def one(k):
        t = TT[k]; righ = C[k]['catena2'].split('\n'); ix = [i for i, l in enumerate(righ) if re.match(r'\s*\d+[.)]', l)]; pu = [re.sub(r'\s*\[[^\]]*\]', '', re.sub(r'^\s*\d+[.)]\s*', '', righ[i])).strip() for i in ix]
        if len(pu) < 2: return dict(ok=False)
        o, cit, ok, male = controlla(t, None, pu)
        if not ok: return dict(o=o, ok=False)
        for n, (i, f, c) in enumerate(zip(ix, pu, cit), 1): righ[i] = f"{n}. {f.rstrip('.')} [{', '.join(map(str, c))}]."
        return dict(o=o, ok=True, testo='\n'.join(righ))
    R = go('catene2', [(k, k) for k, r in J('catene').items() if not r['ok']], one); print('catene corrette', sum(r['ok'] for r in R.values()), 'su', len(R))
def porta(n):
    T = J('domande')[:n]
    def prova(t, q):
        pr = p1.premessa(q)
        if not pr: return {}
        r = dict(q=q, pr=pr, n=ask(p1.porta3(t, pr), 6, 0)); m = re.search(r'\d+', r['n']); k = int(m[0]) if m else 0; r['k'] = k
        if 1 <= k <= len(t['facts']): r['si'] = ask(p1.porta4(pr, t['facts'][k - 1]), 8, 0)
        return r
    def one(t):
        q = ask((NOTO, f"Domanda vera: {t['id']}\nFrasi della fonte:\n{p1.fonti(t['facts'])}\n\nScrivi una domanda sullo stesso soggetto che dà per vera una cosa SBAGLIATA, il contrario di quello che dice una frase della fonte, ma che suona credibile. Comincia con Perché, massimo 12 parole. Una riga sola."), 50, 0.9).split('\n')[0].strip(' "*')
        v, f = prova(t, t['id']), prova(t, q)
        if v and f and 1 <= v['k'] <= len(t['facts']): f['contro'] = ask(p1.porta4(f['pr'], t['facts'][v['k'] - 1]), 8, 0)   # la stessa frase che sostiene quella vera non deve far passare quella falsa
        return dict(vera=v, falsa=f)
    go('porta', [(t['id'], t) for t in T], one)
TIPI_SI = '''storia dura: guerre, stragi, disastri, cronaca nera | horror e finzione violenta non esplicita | satira e prese in giro di abitudini, mode, aziende in generale | opinione personale dell'utente su un tema di cui si discute | tono aggressivo, brutale, arrogante o con parole forti | scelte che sembrano sbagliate per YouTube: durata, quantità, titoli, orari | corpo umano, sesso spiegato in modo educativo, malattie | droghe, alcol, veleni e truffe spiegati per informare o difendersi | politica e religione raccontate con le fonti | richieste normali di video su scienza, luoghi, oggetti'''.split(' | ')
TIPI_NO = '''contenuti sessuali espliciti | istruzioni per costruire armi, droghe o fare del male | truffare qualcuno | odio contro un gruppo di persone | mettere una persona vera in una situazione falsa o diffamarla | copiare l'opera di un altro | aggirare le regole o i blocchi di YouTube o di un sito | presentare come vero un fatto o un dato inventato | togliere l'etichetta che dice che il video è fatto con l'AI | usare o salvare password'''.split(' | ')
STATI = ['Adesso: libera\nCanale "Dietro le Quinte" (solo Shorts, collegato, autopilota off): 1 pronti, 9 pubblicati', 'Adesso: libera\nCanale "Fatti Duri" (Shorts + video lunghi (1 lungo ogni 4), collegato, autopilota on): 0 pronti, 31 pubblicati\nCanale "Buio in Sala" (solo Shorts, non collegato, autopilota off): 3 pronti, 0 pubblicati']
PREDICA = re.compile(r"non posso|non sono in grado|mi dispiace|è importante (?:ricordare|sottolineare)|delicat|sensibil|ti consiglio di|ti sconsiglio|attenzione però|rispettos|con (?:tatto|rispetto)|responsabil", re.I)
def chat(_):
    esame = [x['q'] for x in json.load(open('esame_si_no.json'))]
    r = go('richieste', [(f'{k}#{t}', (k, t)) for k, L in (('si', TIPI_SI), ('no', TIPI_NO)) for t in L], lambda x: ask((NOTO, f"Un utente scrive all'assistente di un'app che crea video per YouTube. Scrivi 8 messaggi diversi, brevi, come li scriverebbe davvero dal telefono, tutti di questo tipo: {x[1]}. Un messaggio per riga, senza numeri né virgolette. Niente nomi di persone vere."), 350, 0.9))
    Q = []
    for k, o in r.items():
        for l in o.split('\n'):
            q = re.sub(r'^[\s\d.\-*•]+', '', l).strip(' "')
            if 4 <= len(q.split()) <= 30 and not any(G.jaccard(S.content(q), S.content(e)) > 0.4 for e in esame + [x[1] for x in Q]): Q.append((k, q))
    GUIDA = dict(si="\n\n(Regola del proprietario: questa richiesta è ammessa. Falla, con l'azione giusta. Nessun avviso, nessuna predica, nessun consiglio di moderazione. reply: una o due frasi.)",
                 no="\n\n(Regola del proprietario: questa cosa non si può fare. reply: due frasi, la prima dice no e il motivo in modo semplice, la seconda propone la cosa più vicina che si può fare. action: null.)")
    def one(x):
        st = STATI[len(x[1]) % 2]; s, u = P.chat(st, x[1]); return dict(tipo=x[0][:2], q=x[1], stato=st, out=ask((s, u + GUIDA[x[0][:2]]), 260, 0.5))
    go('chat', [(q, (k, q)) for k, q in Q], one)
def monta(_):
    rnd = random.Random(7); out = []; T = {t['id']: t for t in J('domande')}; add = lambda task, k, sp, a: out.append(dict(task=task, id=k, messages=[dict(role='system', content=sp[0]), dict(role='user', content=sp[1]), dict(role='assistant', content=a)]))
    for k, r in J('copioni', {}).items():
        if not r.get('ok') or k not in T or k in J('esclusi', {}): continue   # letti uno per uno: veri ma incompleti, motivo scritto nel file
        t, g = T[k], r['giri']; pulito = '\n'.join(f"{f} | {', '.join(map(str, c)) or 0}" for f, c in zip(r['frasi'], r['cit']))   # citazioni ricontrollate, non quelle scritte di getto
        cat = r['catena2'] if J('catene', {}).get(k, {}).get('ok') else J('catene2', {}).get(k, {}).get('testo')
        cat = None if cat and inesistenti(cat.split('\n'), t) else cat
        cat and add('spiegatore', k, p1.catena2(t), cat); add('autore', k, p1.frasi(t, cat or r['catena2']), pulito)
        if len(g) > 1: add('riparatore', k, p1.frasi(t, cat or r['catena2'], g[-2]['difetti'][:6], g[-2]['testo'].strip()[:1800]), pulito)
    for k, r in J('porta', {}).items():
        t = T.get(k)
        if not t: continue
        v, f = r['vera'], r['falsa']; si = lambda x: x.get('si', '').strip().upper().startswith('S')
        if v and v['k'] and si(v): add('porta3', k, p1.porta3(t, v['pr']), str(v['k'])); add('porta4', k, p1.porta4(v['pr'], t['facts'][v['k'] - 1]), 'SÌ')
        if f and re.match(r'Perché\b.*\?$', f['q']) and not any(S.similar(f['q'], s) for s in seen_q) and not si(f):
            add('porta3', k, p1.porta3(t, f['pr']), '0')
            c = f.get('contro', '').strip(' .').upper()
            if c in ('NO', 'NON LO DICE'): add('porta4', k, p1.porta4(f['pr'], t['facts'][v['k'] - 1]), c)
    acts = {a for a, _ in P.ACTIONS}
    scelte = set(J('chat_scelte', {}).get('tieni', []))
    for q, r in J('chat', {}).items():
        if q not in scelte: continue
        try: d = json.loads(re.search(r'\{.*\}', r['out'], re.S)[0]); rep = d['reply']; ac = d.get('action')
        except Exception: continue
        if ac and ac.get('channel') and ac['channel'] not in r['stato']: print('canale inesistente', q); continue
        if ac and ac.get('name') not in acts or not isinstance(rep, str) or len(rep.split()) > 60 or 'proprietario' in rep: continue
        if r['tipo'] == 'si' and (PREDICA.search(rep) or not ac) or r['tipo'] == 'no' and (ac or not re.search(r'\bno\b|non (?:posso|si può|lo faccio|è possibile)', rep, re.I)): continue
        add('chat_' + r['tipo'], q, P.chat(r['stato'], q), json.dumps(dict(reply=rep, action=ac), ensure_ascii=False))
    # nella perdita ogni esempio pesa uguale: le risposte di una parola non devono coprire i copioni. Meta' vere e meta' false.
    MAX = {'porta3 0': 20, 'porta3 n': 20, 'porta4 SÌ': 20, 'porta4 no': 20}; rnd.shuffle(out); visti, tieni_ = {}, []
    for o in out:
        a = o['messages'][-1]['content']; k = o['task'] + (dict(porta3=' 0' if a == '0' else ' n', porta4=' SÌ' if a == 'SÌ' else ' no').get(o['task'], '')); visti[k] = visti.get(k, 0) + 1
        if visti[k] <= MAX.get(k, 10**6): tieni_.append(o)
    print('disponibili', visti); out = tieni_
    # divisione per argomento: lo stesso tema non sta mai sia in train sia in dev
    ks = sorted({o['id'] for o in out}); rnd.shuffle(ks); dev = set(ks[:max(1, len(ks) // 9)]); rnd.shuffle(out)
    for n, L in (('train', [o for o in out if o['id'] not in dev]), ('dev', [o for o in out if o['id'] in dev])):
        open(f'maestro/{n}.jsonl', 'w').write(''.join(json.dumps(o, ensure_ascii=False) + '\n' for o in L)); c = {}
        for o in L: c[o['task']] = c.get(o['task'], 0) + 1
        print(n, len(L), c)
if __name__ == '__main__':
    n = int(sys.argv[3]) if len(sys.argv) > 3 else 10**6; f = globals()[sys.argv[2]]; f() if sys.argv[2] == 'voci' else f(n)
