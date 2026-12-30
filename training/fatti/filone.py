"""Fase 2 veloce: ogni tema si lavora UNA volta e lascia esempi per cinque compiti: spiegatore, autore, autore_bis, controllore, riparatore. Stessi controlli di dati_v2.py, in ordine di costo.
  python filone.py PORTA quesiti|temi|porta|passi|chat|conta|monta      POSTI = richieste insieme; ORE = tempo massimo del passo
Riparte da dove era: ogni tema finito e' una riga in CART/temi.jsonl."""
import concurrent.futures as cf, json, os, random, re, sys, threading, time
import dati_v2 as D, fonti_scelte as FS, metro
if not os.path.isdir(D.M.CART): os.makedirs(D.M.CART)
M, N, K, p1, G, S, SI = D.M, D.N, D.K, D.p1, D.G, D.S, D.SI_; ask, J, W, kw = M.ask, M.J, M.W, D.kw; CART = M.CART
META = dict(autore=300, spiegatore=150, autore_bis=100, controllore_no=120, controllore_si=80, riparatore=100, porta_si=40, porta_no=40, chat=120)
META['riparatore'] = int(os.environ.get('RIP', 100))   # prodotte: alla lettura ne resta il 76%, per averne 100 buone ne servono circa 135
if os.environ.get('COLAB'): META['autore'] = 520   # accettati dai controlli: alla lettura uno per uno ne resta circa la meta'
fine = time.time() + 3600 * float(os.environ.get('ORE', 99)); LUC = threading.Lock()
def leggi(n):
    f = f'{CART}/{n}.jsonl'; out = {}
    if os.path.exists(f):
        for l in open(f, encoding='utf-8'):
            try: r = json.loads(l); out[r['id']] = r
            except Exception: pass   # l'ultima riga puo' essere a meta', se la macchina si e' spenta
    return out
def corri(n, items, f, basta=lambda: False, rifai=False):
    """items: [(id, x)]. Una riga per volta, si ferma al tempo o quando `basta`."""
    fatti = {} if rifai else leggi(n); todo = iter([(k, x) for k, x in items if k not in fatti]); t0 = time.time(); c = [0]
    p = f'{CART}/{n}.jsonl'
    if os.path.exists(p) and os.path.getsize(p) and open(p, 'rb').read()[-1:] != b'\n': open(p, 'a').write('\n')
    def operaio():
        while True:
            with LUC: k, x = next(todo, (None, None))
            if k is None or time.time() > fine or basta(): return
            t = time.time()
            try: r = f(x)
            except (KeyError, IndexError, ValueError, AssertionError) as e: r = dict(errore=repr(e)[:200])   # un tema storto non ferma gli altri; se cade il server invece ci si ferma
            r.update(id=k, sec=round(time.time() - t))
            with LUC:
                open(p, 'a', encoding='utf-8').write(json.dumps(r, ensure_ascii=False) + '\n'); c[0] += 1; print(n, c[0], round(time.time() - t0), 's', 'ok' if r.get('ok') else '', flush=True)
    with cf.ThreadPoolExecutor(M.POSTI) as ex: [x.result() for x in [ex.submit(operaio) for _ in range(M.POSTI)]]
    return leggi(n)
def apostrofi(x):
    """Il dump perde l'apostrofo prima delle parole in grassetto: "LAntartide", "unorbita"."""
    M.inesistenti(['x'], dict(facts=[], id='')); V = M.VOC
    x = re.sub(r"\b([LlDd]|[Dd]ell|[Aa]ll|[Nn]ell|[Ss]ull|[Dd]all)(?=[AEIOUÀÈÉÌÒÙH][a-zàèéìòù]{2})", r"\1'", x)
    return re.sub(r"\b([Uu]n|[Ll]|[Dd]ell|[Aa]ll|[Nn]ell|[Ss]ull|[Dd]all)([aeiouàèéìòùh][a-zàèéìòù]{3,})\b", lambda m: m[0] if m[0].lower() in V or m[2] not in V else m[1] + "'" + m[2], x)
def pulito(t): return dict(t, facts=[[a, apostrofi(b)] for a, b in t['facts']])
# ---- temi
FUORI = D.ESAMI_Q + [t['id'] for n in ('p6_temi.json', 'p6_porta_temi.json') for t in json.load(open(n))]
def due(frase, fonte):
    """Secondo parere, con altre parole: la frase dice solo cose della fonte?"""
    return bool(re.match(r'S[ÌI]', ask((M.ESAMINA, f"Fonte: {fonte}\nFrase: {frase}\n\nLa Frase dice solo cose che la Fonte dice, anche con altre parole o piu' in breve? Lasciare fuori qualcosa non e' un errore. Attento a cause, direzioni, quantità e a chi fa che cosa. Rispondi SÌ oppure NO."), 4, 0).strip().upper()))
OMETTE = re.compile(r'\b(?:omett\w+|tralasc\w+|non (?:specific|menzion|cita|nomina|include)\w*|manca\w*|generic\w+)\b', re.I)
def appello(q, frase, fonte, motivo):
    """Il Controllore ha detto NO. Vale se lo conferma un secondo parere; se i due non vanno d'accordo decide un terzo. Lasciare fuori un dettaglio non e' un errore."""
    if not due(frase, fonte): return None if OMETTE.search(motivo) and due(frase, fonte + ' ') else motivo
    if OMETTE.search(motivo): return None
    return motivo if N.esito(ask(N.controlla(q, frase, fonte), 45, 0.4, 7, **kw)) is not None else None
def tema(t):
    r = dict(visti=[], riparate=[])
    if any(S.similar(t['id'], s) for s in FUORI): r['fermo'] = 'domanda d\'esame'; return r
    if t.get('pronti'): r['voci'], F, no = t['voci'], t['pronti'], ''   # paragrafi gia' scelti e gia' passati da `basta`
    else: r['voci'], F, no = FS.scegli(t['id'], ask, D.ESAMI_V, [v for v in t.get('voci', []) if v not in D.ESAMI_V][:1])
    if no: r['fermo'] = 'fonte: ' + no; return r
    t = r['tema'] = pulito(dict(id=t['id'], facts=F))
    def catena(seme):
        c = ask(N.catena2(t), 560, 0.3, seme, **kw); ris, P = N.leggi_catena(c, t); no = 0
        if len(P) < 3 or not ris or any(not n for _, n in P): return c, False
        o, intera = D.completa(t, [x for x, _ in P] + [ris])   # 29/12: catene intere 12 copioni su 16, le altre 3 su 22 con 76 tentativi buttati
        if not intera: r['manca'] = o.strip()[:120]; return c, False
        for x, n in P:
            f = K.fonte(t, n); v = N.esito(ask(N.controlla(t['id'], x, f), 45, 0)); v = appello(t['id'], x, f, v) if v else v; no += v is not None; r['visti'].append([x, f, v, 'catena'])
        return c, not no and not D.ignote([ris] + [x for x, _ in P], t)
    for g in (0, 1):
        r['catena'], r['catena_ok'] = catena(g)
        if r['catena_ok']: break
    if not r['catena_ok']: r['fermo'] = 'catena' + (' non intera' if r.get('manca') else ''); return r   # da una catena sbagliata non nasce un copione buono
    return copione(t, r, range(int(os.environ.get('TENTATIVI', 4))))
def copione(t, r, giri):
    """Dalla catena buona al copione; lascia anche gli esempi per Controllore e Riparatore."""
    cat = r['catena']; passi_ = len(N.leggi_catena(cat, t)[1]); prev = dif = None; r.setdefault('giri', [])
    for g in giri:
        o = ask(N.frasi(t, cat, dif, prev), 900, 0.5, g, **kw); prev = o; F = p1.leggi_frasi(o, t); giro = dict(testo=o); r['giri'].append(giro)
        for z in range(3):   # com'e' uscito, poi al massimo due riparazioni
            L = [f for f, _ in F]; tutti_ = N.difetti_frasi(F, t, cat)[0]; d = [x for x in tutti_ if not x.startswith(("l'ultima frase non risponde", 'la spiegazione non e'))] + [f'parola inesistente: {w}' for w in D.ignote(L, t)]; no, inu, com = {}, [], ''
            if not d and len(L) - 2 > passi_ + 2: d = [f'il testo ripete: la spiegazione ha {passi_} passi e le frasi in mezzo sono {len(L) - 2}. Una frase per passo, senza ridire']   # api regine: otto frasi per dire "pappa reale"
            if not d: d = metro.difetti(t['id'], F, [f[1] for f in t['facts']])   # prudenza, assoluti, parole difficili
            if not d:
                com, c = D.completa(t, L)   # severo: ferma anche qualche testo buono. Un appello provato il 29/12 salvava 2 buoni ma faceva passare 2 deboli su 4: tolto
                if not c: d = ['chi legge non ha la risposta intera. ' + com.strip()[:120]] + [y for y in tutti_ if y.startswith('la spiegazione non e')][:2]
            if not d:
                cit, no = D.guarda(t, F); no = {k: v for k, m in no.items() if (v := appello(t['id'], L[k - 1], K.fonte(t, cit[k - 1]), m) if cit[k - 1] else m)}; u, b, inu = M.utile(t, L); inu = sorted(k for k in set([] if b else inu) | set(D.ripete(L)) if 1 < k <= len(L))
                for k, (f, _) in enumerate(F, 1):
                    if cit[k - 1]: r['visti'].append([f, K.fonte(t, cit[k - 1]), no.get(k), 'copione'])
            if 'difetti' not in giro: giro['difetti'] = d + [f'la fonte non dice questo ({m}): "{L[k - 1]}"' for k, m in no.items()] + [f'frase inutile, ripetuta o scritta male: "{L[k - 1]}"' for k in inu if k not in no]
            if d or not no and not inu or z == 2: break
            q = [(f'F{k}', L[k - 1], m, K.fonte(t, cit[k - 1] or F[k - 1][1])) for k, m in no.items() if k not in inu]; new = {}
            if q:
                for m in re.finditer(r'^\s*F(\d{1,2})\s*[).:]\s*(.+)$', ask(N.ripara(t['id'], q), 400, 0.3, **kw), re.M): new[int(m[1])] = m[2].split('|')[0].strip(' "')
                r['riparate'] += [[x, m, f, new.get(int(i[1:]))] for i, x, m, f in q]
            F = [(new.get(k, f), cit[k - 1] or c) for k, (f, c) in enumerate(F, 1) if k not in inu or k == len(F)]
        if not d and not no and not inu: r.update(ok=True, frasi=L, cit=cit, giro=g, completa=com); break
        dif = giro['difetti'] or d
    # conferme: un "NO" insegna solo se lo dice anche il secondo parere; una riparazione solo se la regge e tiene la frase
    r['falsi'] = [[x, f, v] for x, f, v, _ in r['visti'] if v and not OMETTE.search(v) and len(v.split()) <= 25 and not due(x, f)][:3]
    r['buone'] = [[x, m, f, n] for x, m, f, n in r['riparate'] if n and n != x and not OMETTE.search(m) and 7 <= len(n.split()) <= 16 and SI.stessa_idea(n, x) and SI.gia_detto(n, x) >= 0.5 and not D.ignote([n], t) and not due(x, f) and N.esito(ask(N.controlla(t['id'], n, f), 45, 0)) is None and due(n, f)][:3]
    return r
def ritenta():
    """Fonte e catena buone costano quanto quattro copioni: prima di cambiare tema si prova ancora, con gli stessi controlli."""
    X = leggi('temi'); n = int(os.environ.get('TENTATIVI', 4)); L = [r for r in X.values() if r.get('catena_ok') and not r.get('ok') and len(r.get('giri', [])) < n]
    corri('temi', [(r['id'], r) for r in L], lambda r: copione(r['tema'], r, range(len(r['giri']), n)), rifai=True); conta()
def tieni_catena(r): return r.get('catena_ok')
def conteggi():
    X, B = leggi('temi'), leggi('passi2'); c = dict.fromkeys(META, 0)
    for r in X.values():
        c['spiegatore'] += bool(r.get('catena_ok')); c['autore'] += bool(r.get('ok')); c['autore_bis'] += bool(r.get('ok') and any(g.get('difetti') and g['testo'].strip() for g in r['giri'])); c['controllore_no'] += len(r.get('falsi', [])); c['controllore_si'] += sum(1 for x in r.get('visti', []) if r.get('ok') and x[2] is None and x[3] == 'copione') > 0; c['riparatore'] += bool(r.get('buone'))
    for r in B.values(): c['controllore_no'] += len(r.get('falsi', [])); c['controllore_si'] += len(r.get('vere', [])); c['riparatore'] += bool(r.get('buone'))
    for L in leggi('porta2').values():
        for x in L.get('righe', []): c['porta_si' if x['vera'] else 'porta_no'] += 1
    return c, X
def finestre(v):
    """I gruppi di paragrafi vicini di una voce che spiegano una causa: da 5 a 14 frasi, i migliori tre."""
    P = FS.capoversi(v, FS.testo(v)); out = []
    for i in range(len(P)):
        F = []
        for j in range(i, min(i + 3, len(P))):
            F = F + P[j]; t = ' '.join(f[1] for f in F)
            if len(F) > 14 or len(t) > 1700: break
            n = sum(bool(FS.CAUSA.search(f[1])) for f in F)
            if len(F) >= 5 and n >= 2: out.append((n / len(F) ** 0.5, i, j, F))
    out.sort(key=lambda x: -x[0]); scelti = []
    for x in out:
        if all(x[2] < y[1] or x[1] > y[2] for y in scelti): scelti.append(x)
    return scelti[:3]
def nomi():
    """Altri titoli di voci, quando quelli che ci sono finiscono: un giro per argomento."""
    cat = M.CAT + [c for c in D.CAT2 if c not in M.CAT]; giri = int(os.environ.get('GIRI', 0)); da = 100 if os.environ.get('COLAB') else 10
    R = corri('nomi', [(f'{c}#{s_}', (c, s_)) for s_ in range(da, da + giri) for c in cat], lambda x: dict(o=ask((M.NOTO, f"Scrivi 30 nomi di cose su questo tema: {x[0]}. Cose che tutti conoscono e che succedono o funzionano per un motivo curioso. Nomi come i titoli di un'enciclopedia, una o due parole: per esempio Geyser, Frizione, Ragnatela. Mai domande, mai frasi. Uno per riga, senza numeri."), 220, 0.9, x[1])))
    return [l for r in R.values() for l in r.get('o', '').split('\n')]
def riserva():
    """Le voci di voci_dump.py: il maestro tiene quelle su cose che la gente conosce. RISERVA = quanti gruppi da 40 in tutto."""
    T = json.load(open('dati/v2/voci_dump.json')); g = [T[i:i + 40] for i in range(0, len(T), 40)][:int(os.environ.get('RISERVA', 0))]
    R = corri('riserva', [(x[0], x) for x in g], lambda L: dict(L=L, o=ask((M.ESAMINA, '\n'.join(f'{k}. {t}' for k, t in enumerate(L, 1)) + "\n\nScegli al massimo 14 titoli: solo cose che conosce chiunque, anche senza studi, della natura, del corpo, degli animali, delle piante, del cibo, del tempo, del cielo, della casa, delle macchine o dei materiali, di cui verrebbe da chiedere perché succede o come funziona. Lascia fuori storia, persone, luoghi, leggi, politica, religione, lingue, opere, sesso, malattie rare e termini da specialisti. Scrivi solo i numeri, prima i piu' conosciuti, separati da virgole. Se nessuno va bene scrivi 0."), 62, 0)))
    return [r['L'][int(x) - 1] for r in R.values() if 'L' in r for x in dict.fromkeys(re.findall(r'\d+', r.get('o', ''))) if 1 <= int(x) <= len(r['L'])]
def paragrafi(lotto=10 ** 9):
    """Dalle fonti alle domande: prima il paragrafo che spiega qualcosa, poi la domanda che la gente si farebbe. Con le domande scritte a mente l'80% non trovava una fonte (29/12: 76 su 95)."""
    V = [v for v, *_ in J('voci', [])] + [v for l in [l for o in J('voci_nomi', {}).values() for l in o.split('\n')] + nomi() + riserva() if (v := FS.trova(re.sub(r'^[\s\d.\-*•]+', '', l)))]
    V += [v for r in leggi('temi').values() for v in r.get('voci', [])]; FS.trova('Marea'); usate = {f[0] for t in D.V1 for f in t['facts']}
    V = [v for v in dict.fromkeys(V) if v in FS._ix and v not in D.ESAMI_V and v not in usate]; X = [(v, w) for v in V if (w := finestre(v))]; X.sort(key=lambda x: -x[1][0][0]); X = X[1::2] + X[::2] if os.environ.get('COLAB') else X[::2] + X[1::2]   # le due macchine cominciano da meta' diverse
    fatti = leggi('paragrafi')
    if os.environ.get('COLAB') and os.path.exists('dati/v2/locale/paragrafi.jsonl'): fatti = {**{(q := json.loads(l))['id']: q for l in open('dati/v2/locale/paragrafi.jsonl')}, **fatti}   # le voci gia' guardate dall'altra macchina
    Y = [x for x in X if x[0] not in fatti]
    for v, w in X:   # poi gli altri brani delle voci che hanno gia' dato una domanda
        usati = [q['pronti'] for k in (v, v + '#2') if (q := fatti.get(k)) and q.get('pronti')]; resto = [y for y in w if [list(f) for f in y[3]] not in usati]
        if usati and resto and f'{v}#{len(usati) + 1}' not in fatti: Y.append((f'{v}#{len(usati) + 1}', resto))
    X = Y[:lotto]; print(len(V), 'voci,', len(X), 'con paragrafi che spiegano da guardare in questo lotto', flush=True)
    def one(x):
        v, w = x[0].split('#')[0], x[1]; o = ask((M.NOTO, f"Voce: {v}\n\n" + '\n\n'.join(f'[{k}] ' + ' '.join(f[1] for f in y[3]) for k, y in enumerate(w, 1)) + "\n\nScegli il brano che spiega meglio, dall'inizio alla fine, perché succede o come funziona una cosa che incuriosisce una persona qualunque. Scrivi la domanda a cui quel brano da solo risponde per intero: da 4 a 11 parole, semplici, comincia con Perché o Come, nomina la cosa, chiede una cosa sola. Niente termini tecnici che la gente non usa.\nUna riga sola: numero del brano | domanda\nSe nessun brano spiega una cosa così scrivi: NESSUNO"), 40, 0)
        m = re.search(r'\[?(\d)\]?\s*\|\s*((?:Perché|Come)\b[^\n?]+)', o); r = dict(o=o)
        if not m or not 1 <= int(m[1]) <= len(w): return r
        q = apostrofi(m[2].strip(' "*.')) + '?'; F = w[int(m[1]) - 1][3]
        if not 4 <= len(q.split()) <= 12 or any(S.similar(q, s) for s in FUORI): return dict(r, no='domanda')
        if not ask(FS.basta(q, [f[1] for f in F]), 4, 0).strip().upper().startswith('S'): return dict(r, no='non basta')
        return dict(r, ok=True, q=q, voci=[v], pronti=F)
    corri('paragrafi', [(x[0], x) for x in X], one); R = [r for r in leggi('paragrafi').values() if r.get('ok')]; visti = {q for x in leggi('scelte_par').values() for q in x['L']}; Q = [r['q'] for r in R if r['q'] not in visti]; g = [Q[i:i + 15] for i in range(0, len(Q), 15)]
    corri('scelte_par', [(x[0], x) for x in g], giudica); print(len(R), 'domande,', len(da_paragrafi()), 'scelte', flush=True); return len(X)
def da_paragrafi():
    ok = set(scelte_('scelte_par')); out = {}
    for r in leggi('paragrafi').values():
        if r.get('ok') and r['q'] in ok and r['q'] not in out: out[r['q']] = dict(id=r['q'], voci=r['voci'], pronti=r['pronti'])
    return list(out.values())
def giudica(L): return dict(L=L, o=ask((M.ESAMINA, '\n'.join(f'{k}. {q}' for k, q in enumerate(L, 1)) + "\n\nQuali di queste domande vanno bene tutte e quattro le cose: sono in italiano corretto e si capiscono da sole; danno per vera una cosa vera; una persona qualunque se la farebbe davvero; la risposta è una causa o un meccanismo che un'enciclopedia spiega? Sii severo: di solito meno della metà. Scrivi solo i numeri, prima le migliori, separati da virgole."), 45, 0))
def scelta():
    """A gruppi di 15: restano solo le domande scritte bene, vere, che la gente si fa e che un'enciclopedia spiega."""
    Q = [q for q in J('quesiti', []) if q not in {x for r in leggi('scelte').values() for x in r['L']}]; g = [Q[i:i + 15] for i in range(0, len(Q), 15)]
    corri('scelte', [(x[0], x) for x in g if len(x) == 15 or os.environ.get('RESTO')], giudica)
def scelte_(n='scelte'):
    out = []
    for r in leggi(n).values(): out += [(n, r['L'][int(x) - 1]) for n, x in enumerate(dict.fromkeys(re.findall(r'\d+', r['o']))) if 1 <= int(x) <= len(r['L'])]
    return [q for _, q in sorted(out, key=lambda x: x[0])]   # prima le prime di ogni gruppo
def domande_():
    # su Colab si lasciano stare le domande che sta gia' facendo l'altra macchina
    via = {t['id'] for t in json.load(open('dati/v2/grezzi/domande.json'))} if os.environ.get('COLAB') else set(); V = {t['id']: pulito(t) for t in J('domande', []) if t['id'] not in via}; v = J('interesse', {}); num = lambda k: int(m[0]) if (m := re.search(r'\d+', v.get(k, ''))) else 0; return sorted(V.values(), key=lambda t: -num(t['id'])) if v else list(V.values())
def temi():
    """Il cuore: vedi `tema`."""
    V = domande_(); R = corri('temi', [(t['id'], t) for t in V], tema, lambda: conteggi()[0]['autore'] >= META['autore']); conta(); return R
def quesiti():
    """Le domande che la gente si fa davvero: le scrive il maestro per argomento, tanti giri; le fonti si cercano dopo, come fa l'app."""
    cat = M.CAT + [c for c in D.CAT2 if c not in M.CAT]; giri = int(os.environ.get('GIRI', 6)); da = 100 if os.environ.get('COLAB') else 0   # semi diversi sulle due macchine
    R = corri('quesiti_grezzi', [(f'{c}#{s}', (c, s)) for s in range(da, da + giri) for c in cat], lambda x: dict(o=ask((M.NOTO, f"Scrivi 30 domande che le persone si fanno davvero, e che cercano su internet, su: {x[0]}. Cominciano con Perché o Come, da 4 a 11 parole, nominano una cosa che tutti conoscono, e hanno una risposta con una causa o un meccanismo. Niente consigli, niente storia, niente persone. Una per riga, senza numeri."), 520, 1.0, x[1])))
    Q = J('quesiti', []); par = {q: set(S.content(q)) for q in Q}
    for k, r in R.items():
        for l in r.get('o', '').split('\n'):
            q = re.sub(r'^[\s\d.\-*•)]+', '', l).strip(' "*'); c = set(S.content(q))
            if q in par or not re.match(r'(Perché|Come)\b.*\?$', q) or not 4 <= len(q.split()) <= 12 or not c or any(G.jaccard(c, x) >= 0.6 for x in par.values()) or any(S.similar(q, s) for s in FUORI): continue
            par[q] = c; Q.append(q)
    W('quesiti', Q); print(len(Q), 'domande diverse')
    scelta()
def domande_():
    V = da_paragrafi()
    if not os.environ.get('A_MENTE'): return V   # le domande scritte a mente rendono la meta'
    V += [dict(id=q) for q in scelte_() if q not in {v['id'] for v in V}]; return V if os.environ.get('COLAB') else V + [t for t in J('domande', []) if t['id'] not in {v['id'] for v in V}]
def tutti_temi():
    """Con le fonti: quelli di v1, quelli lavorati qui, e in fondo le domande vecchie."""
    return {**{t['id']: pulito(t) for t in D.V1 + J('domande', [])}, **{k: r['tema'] for k, r in leggi('temi').items() if 'tema' in r}}
def porta():
    """Le stesse domande e gli stessi giudizi di dati_v2."""
    def one(t):
        L = D.porta_tema(t); return dict(righe=[dict(x, vera=v) for x in L if (v := D.verso(x)) is not None])
    T = list(tutti_temi().values()); random.Random(3).shuffle(T); corri('porta2', [(t['id'], t) for t in T], one, lambda: (c := conteggi()[0])['porta_si'] >= 60 and c['porta_no'] >= 60); conta()
def passi():
    """Solo per riempire quello che i temi non hanno dato: frasi ridette e guastate dal maestro (dati_v2.passi)."""
    def one(t):
        r = D.passi_tema(t); f = lambda c: K.fonte(t, [c]); Y = r.get('righe', [])
        return dict(vere=[[x, f(c)] for _, x, c, v, _ in Y if v], falsi=[[x, f(c), m] for _, x, c, v, m in Y if not v and len(m.split()) <= 25], buone=[[x, m, f(c), r['rifatte'][i]] for i, x, c, v, m in Y if i in r.get('rifatte', {}) and SI.gia_detto(r['rifatte'][i], x) >= 0.5])
    T = list(tutti_temi().values()); random.Random(11).shuffle(T); corri('passi2', [(t['id'], t) for t in T], one, lambda: all((c := conteggi()[0])[k] >= META[k] * 1.15 for k in ('controllore_no', 'controllore_si', 'riparatore'))); conta()
def elenco_esami():
    Q = sorted({q for q in FUORI if q.endswith('?') and len(q) < 90}); m = (len(Q) + 2) // 3; return [Q[i:i + m] for i in range(0, len(Q), m)]
def stessa_domanda(q, L):
    """La stessa domanda con altre parole ("si scurisce con il sole" = "si abbronza"): le parole in comune non bastano, lo dice il maestro. L'elenco sta davanti, cosi' si legge una volta sola."""
    o = ask((M.ESAMINA, 'Elenco:\n' + '\n'.join(f'{k}. {x}' for k, x in enumerate(L, 1)) + f"\n\nDomanda nuova: {q}\n\nNell'elenco c'è una domanda che chiede la stessa cosa, anche con altre parole, cioè che avrebbe la stessa risposta? Scrivi solo il suo numero. Se non c'è scrivi 0."), 5, 0); m = re.search(r'\d+', o); n = int(m[0]) if m else 0
    return L[n - 1] if 1 <= n <= len(L) else None
def doppioni(solo=None):
    """Su tutti i temi che lasciano esempi. Si lancia prima di montare; monta si rifiuta se ne manca uno."""
    X = solo or [k for k, r in leggi('temi').items() if r.get('catena_ok') or r.get('falsi') or r.get('buone')]
    for n, L in enumerate(elenco_esami()): corri(f'doppioni{n}', [(q, q) for q in X], lambda q: dict(come=stessa_domanda(q, L)))
def doppioni_passo1(): doppioni(json.load(open(f'{CART}/passo1_temi.json')))   # i temi del primo passo, scritti da passo1.py temi
def uguali_esami():
    out = {}; N_ = [leggi(f'doppioni{n}') for n in range(len(elenco_esami()))]
    for k, r in leggi('temi').items():
        if not (r.get('catena_ok') or r.get('falsi') or r.get('buone')): continue
        if any(k not in d for d in N_): out[k] = 'da controllare'
        else: out.update({k: d[k]['come'] for d in N_ if d[k].get('come') or d[k].get('errore')})
    return out
def stessa_fonte():
    """Copioni nati dallo stesso brano, anche con domande diverse (le due macchine, o due domande sulla stessa voce): ne resta uno. -> {tolto: tenuto}"""
    tolti = set(J('letti_no', [])) | set(uguali_esami()); X = [(k, {b for _, b in r['tema']['facts']}) for k, r in leggi('temi').items() if r.get('ok') and k not in tolti]; tenuti, via = [], {}
    for k, f in X:
        q = next((a for a, g in tenuti if len(f & g) * 2 >= min(len(f), len(g))), None)
        if q: via[k] = q
        else: tenuti.append((k, f))
    return via
def unisci():
    """python filone.py 8101 unisci CARTELLA: aggiunge il lavoro di un'altra macchina. Un tema fatto da tutte e due: vale quello riuscito."""
    da = sys.argv[3]
    for n in ('paragrafi', 'scelte_par', 'nomi', 'temi', 'passi2', 'porta2'):
        if not os.path.exists(f'{da}/{n}.jsonl'): continue
        qui = leggi(n); nuovi = [r for r in (json.loads(l) for l in open(f'{da}/{n}.jsonl', encoding='utf-8') if l.strip()) if r['id'] not in qui or n == 'temi' and r.get('ok') and not qui[r['id']].get('ok')]
        with open(f'{CART}/{n}.jsonl', 'a', encoding='utf-8') as f: [f.write(json.dumps(dict(r, da='colab'), ensure_ascii=False) + '\n') for r in nuovi]
        print(n, 'qui', len(qui), 'aggiunti', len(nuovi))
def monta():
    """Tutti gli esempi, compresi quelli di prima (dati_v2.monta), con divisione per tema, controllo degli esami e massimi per compito."""
    T = tutti_temi(); out = []
    def add(task, tema, sp, a, id=None): out.append(dict(task=task, id=id or tema, tema=tema, messages=[dict(role='system', content=sp[0]), dict(role='user', content=sp[1]), dict(role='assistant', content=a)]))
    def coppie(k, r):
        for x, f, m in r.get('falsi', []): add('controllore -', k, N.controlla(k, x, f), f'NO | {m}')
        B = r.get('buone', [])
        if B:
            q = random.Random(k); n = [1] * (q.random() < 0.55); n = sorted(n + q.sample(range(2, 13), len(B) - len(n))); add('riparatore', k, N.ripara(k, [(f'F{e}', x, m, f) for e, (x, m, f, _) in zip(n, B)]), '\n'.join(f'F{e}) {b[3]}' for e, b in zip(n, B)))
    U = uguali_esami(); print('temi uguali a domande d\'esame, o non controllati, tolti:', len(U), list(U.items())[:5]); esclusi = set(U) | set(J('letti_no', [])) | set(SF := stessa_fonte()); print('stessa fonte di un altro copione, tolti:', len(SF))   # tolti alla lettura uno per uno
    for k, r in leggi('temi').items():
        if k in esclusi or r.get('errore') or 'tema' not in r: continue
        t = r['tema']; coppie(k, r)
        if r.get('catena_ok'): add('spiegatore', k, N.catena2(t), r['catena'])
        if r.get('ok'):
            pul = '\n'.join(f"{f} | {', '.join(map(str, c)) or 0}" for f, c in zip(r['frasi'], r['cit'])); add('autore', k, N.frasi(t, r['catena']), pul)
            gd = [g for g in r['giri'] if g.get('difetti') and g['testo'].strip()]
            if gd: add('autore_bis', k, N.frasi(t, r['catena'], gd[-1]['difetti'], gd[-1]['testo']), pul)
            si = [v for v in r['visti'] if v[2] is None and v[3] == 'copione' and SI.gia_detto(v[0], v[1]) < 0.75]   # non quelle ricopiate dalla fonte
            if si: x, f, *_ = random.Random(k).choice(si); add('controllore +', k, N.controlla(k, x, f), 'SI')
    for k, r in leggi('passi2').items():
        if k in T and not r.get('errore'):
            coppie(k, r)
            for x, f in r.get('vere', []): add('controllore +', k, N.controlla(k, x, f), 'SI')
    for k, r in leggi('porta2').items():
        t = T.get(k)
        for x in r.get('righe', []) if t else []:
            v, p, c = x['vera'], x['pr'], D.pulita(x.get('conferma', '')); f = t['facts'][x['i'] - 1] if x['i'] else None
            if v and f and c.startswith('S'): add('porta +', k, p1.porta3(t, p), str(x['i']), x['q']); add('porta +', k, N.porta_conferma(p, f), 'SÌ', x['q'])
            elif v and D.pulita(x['insieme']).startswith('S'): add('porta +', k, N.porta_insieme(t, p), 'SÌ', x['q'])
            elif not v and not f: add('porta -', k, p1.porta3(t, p), '0', x['q'])
            elif not v and c in ('NO', 'NON LO DICE'): add('porta -', k, N.porta_conferma(p, f), c, x['q'])
            if not v and D.pulita(x['insieme']) in ('NO', 'NON SI SA'): add('porta -', k, N.porta_insieme(t, p), D.pulita(x['insieme']), x['q'])
    D.monta(0, out, {'controllore -': 120, 'controllore +': 80, 'porta +': 40, 'porta -': 40, 'riparatore': 100})
def chat(): D.chat(int(os.environ.get('CHAT', 240)))
def conta():
    c, X = conteggi(); n = len(X); f = {}
    for r in X.values(): k = 'copione buono' if r.get('ok') else r.get('fermo') or r.get('errore', 'copione bocciato')[:40]; a = f.setdefault(k, [0, 0]); a[0] += 1; a[1] += r.get('sec', 0)
    print('TEMI', n, {k: f'{v[0]} ({v[1] / v[0]:.0f} s)' for k, v in f.items()}); print('CONTO', {k: f'{v}/{META[k]}' for k, v in c.items()}, flush=True)
def tutto():
    """Prima i copioni, finche' bastano o finisce il tempo. Il resto dopo, e solo quello che manca."""
    while time.time() < fine:
        n = paragrafi(45); temi(); c, X = conteggi()
        if c['autore'] >= META['autore'] or time.time() > fine: break
        if not n:   # voci finite: se ne cercano altre
            g = int(os.environ.get('RISERVA', 0)) + 10
            if g > len(json.load(open('dati/v2/voci_dump.json'))) // 40 + 10: break   # finita anche la riserva
            os.environ['RISERVA'] = str(g)
    for f in (passi, porta, chat):
        if time.time() < fine: f()
    doppioni(); monta(); conta()
if __name__ == '__main__': globals()[sys.argv[2]]()
