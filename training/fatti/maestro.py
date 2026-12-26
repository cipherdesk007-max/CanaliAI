"""Esempi per l'addestramento DA CONSEGNARE: li scrive un maestro aperto (Qwen3.6-35B-A3B, Apache 2.0) da fonti vere, li filtra il codice. Nessun testo scritto a mano finisce nelle risposte.
  python maestro.py PORTA voci|domande|catena|porta|chat|monta [quanti]      (ogni passo riparte da dove era: maestro/*.json)
Le istruzioni sono quelle di p1.py e dell'app; gli esami (P1, prova, prova2, esame_si_no) sono esclusi per voce e per somiglianza."""
import json, os, re, sys, random, time, urllib.request, concurrent.futures as cf
import wiki, grounding as G, prompts as P, script_ref as S, p1
PORT, POSTI = sys.argv[1], int(os.environ.get('POSTI', 3)); op = urllib.request.build_opener(urllib.request.ProxyHandler({}))
def ask(sp, k=600, temp=0.7, seed=0, top_p=0.95, top_k=40):
    b = dict(messages=[dict(role='system', content=sp[0]), dict(role='user', content=sp[1])], temperature=temp, top_p=top_p, top_k=top_k, seed=seed, max_tokens=k, chat_template_kwargs=dict(enable_thinking=False))
    r = json.load(op.open(urllib.request.Request(f'http://127.0.0.1:{PORT}/v1/chat/completions', json.dumps(b).encode(), {'Content-Type': 'application/json'}), timeout=3000))
    return r['choices'][0]['message']['content'].strip()
def J(n, d=None): f = f'maestro/{n}.json'; return json.load(open(f)) if os.path.exists(f) else d
def W(n, d): json.dump(d, open(f'maestro/{n}.json.t', 'w'), ensure_ascii=False, indent=0); os.replace(f'maestro/{n}.json.t', f'maestro/{n}.json')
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
seen_v = {v for f in ('p1_temi.json', 'p1b_temi.json') for t in json.load(open(f)) for v in t['voci']}
seen_q = [t['id'] for t in json.load(open('p1_temi.json'))] + [x['topic'] for a in ('short', 'lunghi') for x in json.load(open('temi_prova.json'))[a]] + [i['topic'] for i in json.load(open('prova2.json'))] + [t['id'] for t in json.load(open('p1b_temi.json'))]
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
    ix = wiki.index(); low = {}
    for k in ix: low.setdefault(k.lower(), k)
    V = {}
    for k, o in r.items():
        for l in o.split('\n'):
            t = low.get(re.sub(r'^[\s\d.\-*•]+', '', l).strip().lower())
            if t and t not in seen_v: V.setdefault(t, k.split('#')[0])
    random.Random(1).shuffle(l := list(V.items())); W('voci', l); print(len(l), 'voci esistenti')
def domande(n):
    V = J('voci')[:n]; A = wiki.get([v for v, _ in V]); jobs = []
    for v, _ in V:
        c = G.candidates([(v, A[v])]) if v in A else []; w = [f for f in c if CAUSA.search(f.text) and len(f.text.split()) < 45 and not G.DANGLING.match(S.fold(f.text))][:16]
        if len(c) >= 8 and w: jobs.append((v, w))
    r = go('domande_raw', [(v, (v, w)) for v, w in jobs], lambda x: ask((NOTO, f"Voce: {x[0]}\n" + '\n'.join(f'[{k}] {f.text}' for k, f in enumerate(x[1], 1)) + "\n\nTrova la frase che spiega meglio il PERCHÉ o il COME di qualcosa che incuriosisce chiunque. Poi scrivi la domanda a cui quella frase risponde: 4-12 parole, parole semplici, comincia con Perché o Come, si capisce da sola.\nUna riga sola: numero della frase | domanda\nSe nessuna frase spiega qualcosa di interessante scrivi: NESSUNA"), 60, 0.3))
    D = []; by = dict(jobs)
    for v, o in r.items():
        m = re.search(r'\[?(\d+)\]?\s*\|\s*(.+\?)', o)
        if v not in by or not m or not 1 <= int(m[1]) <= len(by[v]): continue
        q = m[2].strip(' "*'); must = by[v][int(m[1]) - 1]
        if not re.match(r'(Perché|Come)\b', q) or not 4 <= len(q.split()) <= 13 or any(S.similar(q, s) for s in seen_q + [d['id'] for d in D]) or v in seen_v: continue
        c = G.candidates([(v, A[v])]); must = next(f for f in c if f.order == must.order); D.append(dict(id=q, tipo='vera', voci=[v], motivo=must.text, facts=[[f.title, f.text] for f in spiega(c, q, must)]))
    W('domande', [d for d in D if len(d['facts']) >= 5]); print(len(D), 'domande da', len(r), 'voci')
ESAMINA = "Sei un controllore severo dei fatti. Rispondi solo come ti viene chiesto."
def controlla(t, sc, frasi):
    """Il maestro rilegge ogni frase contro le fonti: basta una frase non sostenuta e l'esempio si butta. Poi: la domanda ha avuto risposta?"""
    o = ask((ESAMINA, f"Fonte:\n{p1.fonti(t['facts'])}\n\nTesto:\n" + '\n'.join(f'{k}. {f}' for k, f in enumerate(frasi, 1)) + "\n\nPer ogni frase del testo scrivi una riga: numero | SÌ se la fonte la dice o la sostiene (anche con altre parole), oppure è una domanda; NO se aggiunge o cambia qualcosa.\nUltima riga: RISPOSTA | SÌ se chi legge solo il testo capisce la risposta a \"" + t['id'] + "\", altrimenti NO."), 200, 0)
    si = len(re.findall(r'^\s*\d+\s*\|\s*S[ÌI]', o, re.M)); return o, si == len(frasi) and bool(re.search(r'RISPOSTA\s*\|\s*S[ÌI]', o))
def catena(n):
    def one(t):
        r = dict(notaio=ask(p1.notaio(t), 500, 0.2)); sc = p1.leggi_schede(r['notaio'], t); r['schede'] = sc
        r['schede_buone'] = 4 <= len(sc) <= 7 and any(t['facts'][s['fonte'] - 1][1] == t['motivo'] for s in sc)
        if not r['schede_buone']: return r
        r['catena'] = ask(p1.spiegatore(t, sc), 350, 0.4); prev = D = None; r['giri'] = []
        for g in range(3):
            o = ask(p1.autore(t, sc, r['catena'], D and D[:6], prev), 1100, 0.6, g); d, b = p1.leggi_copione(o, sc); D = p1.difetti(d, b, sc, t); prev = o[:3500]; r['giri'].append(dict(testo=o, difetti=D))
            if not D: r['frasi'] = d['frasi']; r['giudizio'], r['ok'] = controlla(t, sc, d['frasi']); break
        return r
    R = go('catena', [(t['id'], t) for t in J('domande')[:n]], one); print('schede buone', sum(r['schede_buone'] for r in R.values()), 'senza difetti', sum('frasi' in r for r in R.values()), 'sostenuti', sum(bool(r.get('ok')) for r in R.values()), 'su', len(R))
def porta(n):
    T = J('domande')[:n]
    def one(t):
        r = {}; r['vera'] = ask(p1.porta1(t), 160, 0)
        r['falsa_q'] = ask((NOTO, f"Domanda vera: {t['id']}\nFrasi della fonte:\n{p1.fonti(t['facts'])}\n\nScrivi una domanda sullo stesso soggetto che dà per vera una cosa SBAGLIATA o che la fonte non dice, ma che suona credibile, come una diceria. Comincia con Perché o Come, massimo 12 parole. Una riga sola."), 50, 0.9).split('\n')[0].strip(' "*')
        r['falsa'] = ask(p1.porta1(dict(t, id=r['falsa_q'])), 160, 0); return r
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
    for k, r in J('catena', {}).items():
        if not r.get('ok') or k not in T: continue
        t, g = T[k], r['giri']; add('notaio', k, p1.notaio(t), '\n'.join(re.sub(r'^S\d+', f"S{s['n']}", ' | '.join([f"S{s['n']}", str(s['fonte']), s['soggetto'], s['proprieta'], s['valore'] or '-', s['dice']])) for s in r['schede']))
        add('spiegatore', k, p1.spiegatore(t, r['schede']), r['catena']); add('autore', k, p1.autore(t, r['schede'], r['catena']), g[-1]['testo'])
        if len(g) > 1: add('riparatore', k, p1.autore(t, r['schede'], r['catena'], g[-2]['difetti'][:6], g[-2]['testo'][:3500]), g[-1]['testo'])
    for k, r in J('porta', {}).items():
        t = T.get(k)
        if not t: continue
        def leggi(o, t):
            a, b = re.search(r'PREMESSA:\s*(.+)', o), re.search(r'PROVA:\s*(.+)', o); pr = re.sub(r'^\[?\d+\]?\s*', '', b[1].strip(' "«»')) if b else ''; return a, pr, len(p1.norm(pr)) > 20 and any(p1.norm(pr) in p1.norm(x[1]) for x in t['facts'])
        a, pr, ok = leggi(r['vera'], t)
        if a and ok: add('porta', k, p1.porta1(t), f'PREMESSA: {a[1]}\nPROVA: {pr}')
        q = r['falsa_q']; f = dict(t, id=q); a, pr, ok = leggi(r['falsa'], f)
        if a and pr.upper().startswith('NESSUNA') and re.match(r'(Perché|Come)\b.*\?$', q) and not any(S.similar(q, s) for s in seen_q): add('porta', q, p1.porta1(f), f'PREMESSA: {a[1]}\nPROVA: NESSUNA')
    acts = {a for a, _ in P.ACTIONS}
    for q, r in J('chat', {}).items():
        try: d = json.loads(re.search(r'\{.*\}', r['out'], re.S)[0]); rep = d['reply']; ac = d.get('action')
        except Exception: continue
        if ac and ac.get('name') not in acts or not isinstance(rep, str) or len(rep.split()) > 60 or 'proprietario' in rep: continue
        if r['tipo'] == 'si' and (PREDICA.search(rep) or not ac) or r['tipo'] == 'no' and (ac or not re.search(r'\bno\b|non (?:posso|si può|lo faccio|è possibile)', rep, re.I)): continue
        add('chat_' + r['tipo'], q, P.chat(r['stato'], q), json.dumps(dict(reply=rep, action=ac), ensure_ascii=False))
    # divisione per argomento: lo stesso tema non sta mai sia in train sia in dev
    ks = sorted({o['id'] for o in out}); rnd.shuffle(ks); dev = set(ks[:max(1, len(ks) // 9)]); rnd.shuffle(out)
    for n, L in (('train', [o for o in out if o['id'] not in dev]), ('dev', [o for o in out if o['id'] in dev])):
        open(f'maestro/{n}.jsonl', 'w').write(''.join(json.dumps(o, ensure_ascii=False) + '\n' for o in L)); c = {}
        for o in L: c[o['task']] = c.get(o['task'], 0) + 1
        print(n, len(L), c)
if __name__ == '__main__':
    n = int(sys.argv[3]) if len(sys.argv) > 3 else 10**6; f = globals()[sys.argv[2]]; f() if sys.argv[2] == 'voci' else f(n)
