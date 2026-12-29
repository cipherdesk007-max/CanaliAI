"""Fase 2 veloce: ogni tema si lavora UNA volta e lascia esempi per cinque compiti: spiegatore, autore, autore_bis, controllore, riparatore. Stessi controlli di dati_v2.py, in ordine di costo.
  python filone.py PORTA voci|domande|temi|porta|passi|chat|conta|monta      POSTI = richieste insieme; ORE = tempo massimo del passo
Riparte da dove era: ogni tema finito e' una riga in CART/temi.jsonl."""
import concurrent.futures as cf, json, os, random, re, sys, threading, time
import dati_v2 as D
if not os.path.isdir(D.M.CART): os.makedirs(D.M.CART)
M, N, K, p1, G, S, SI = D.M, D.N, D.K, D.p1, D.G, D.S, D.SI_; ask, J, W, kw = M.ask, M.J, M.W, D.kw; CART = M.CART
META = dict(autore=300, spiegatore=150, autore_bis=100, controllore_no=120, controllore_si=80, riparatore=100, porta_si=40, porta_no=40, chat=120)
fine = time.time() + 3600 * float(os.environ.get('ORE', 99)); LUC = threading.Lock()
def leggi(n):
    f = f'{CART}/{n}.jsonl'; out = {}
    if os.path.exists(f):
        for l in open(f, encoding='utf-8'):
            try: r = json.loads(l); out[r['id']] = r
            except Exception: pass   # l'ultima riga puo' essere a meta', se la macchina si e' spenta
    return out
def corri(n, items, f, basta=lambda: False):
    """items: [(id, x)]. Una riga per volta, si ferma al tempo o quando `basta`."""
    fatti = leggi(n); todo = iter([(k, x) for k, x in items if k not in fatti]); t0 = time.time(); c = [0]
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
def ricca(t):
    o = ask((M.ESAMINA, f"Fonte:\n{p1.fonti(t['facts'])}\n\nDomanda: {t['id']}\n\nPer spiegare la risposta a chi non sa niente servono almeno tre passi diversi, ognuno scritto nella fonte, dalla causa al risultato. Scrivi solo i numeri delle frasi che danno i passi, nell'ordine giusto. Se i passi non bastano, o la fonte parla d'altro, scrivi: POVERA"), 24, 0)
    return o, 'POVERA' not in o.upper() and len(set(re.findall(r'\d+', o))) >= 3
def due(frase, fonte):
    """Secondo parere, con altre parole: la frase dice solo cose della fonte?"""
    return bool(re.match(r'S[ÌI]', ask((M.ESAMINA, f"Fonte: {fonte}\nFrase: {frase}\n\nLa Frase dice solo cose che la Fonte dice, anche con altre parole o piu' in breve? Lasciare fuori qualcosa non e' un errore. Attento a cause, direzioni, quantità e a chi fa che cosa. Rispondi SÌ oppure NO."), 4, 0).strip().upper()))
OMETTE = re.compile(r'\b(?:omett\w+|tralasc\w+|non (?:specific|menzion|cita|nomina|include)\w*|manca\w*|generic\w+)\b', re.I)
def tema(t):
    r = dict(voce=t['voci'][0]); r['passi'], a = ricca(t); r['visti'] = []; r['riparate'] = []
    if not a: r['fermo'] = 'fonte povera'; return r
    def catena(seme):
        c = ask(N.catena2(t), 560, 0.3, seme, **kw); ris, P = N.leggi_catena(c, t); no = 0
        if len(P) < 3 or not ris or any(not n for _, n in P): return c, False
        for x, n in P:
            f = K.fonte(t, n); v = N.esito(ask(N.controlla(t['id'], x, f), 45, 0)); no += v is not None; r['visti'].append([x, f, v, 'catena'])
        return c, not no and not D.ignote([ris] + [x for x, _ in P], t)
    for g in (0, 1):
        r['catena'], r['catena_ok'] = catena(g)
        if r['catena_ok']: break
    if not r['catena_ok']: r['fermo'] = 'catena'; return r   # da una catena sbagliata non nasce un copione buono
    cat = r['catena']; passi_ = len(N.leggi_catena(cat, t)[1]); prev = dif = None; r['giri'] = []
    for g in (0, 1):
        o = ask(N.frasi(t, cat, dif, prev), 900, 0.5, g, **kw); prev = o; F = p1.leggi_frasi(o, t); giro = dict(testo=o); r['giri'].append(giro)
        for z in range(3):   # com'e' uscito, poi al massimo due riparazioni
            L = [f for f, _ in F]; tutti_ = N.difetti_frasi(F, t, cat)[0]; d = [x for x in tutti_ if not x.startswith(("l'ultima frase non risponde", 'la spiegazione non e'))] + [f'parola inesistente: {w}' for w in D.ignote(L, t)]; no, inu, com = {}, [], ''
            if not d and len(L) - 2 > passi_ + 2: d = [f'il testo ripete: la spiegazione ha {passi_} passi e le frasi in mezzo sono {len(L) - 2}. Una frase per passo, senza ridire']   # api regine: otto frasi per dire "pappa reale"
            if not d:
                com, c = D.completa(t, L)
                if not c: d = ['chi legge non ha la risposta intera. ' + com.strip()[:120]] + [y for y in tutti_ if y.startswith('la spiegazione non e')][:2]
            if not d:
                cit, no = D.guarda(t, F); u, b, inu = M.utile(t, L); inu = sorted(k for k in set([] if b else inu) | set(D.ripete(L)) if 1 < k <= len(L))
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
def tieni_catena(r): return r.get('catena_ok')
def conteggi():
    X, B = leggi('temi'), leggi('passi2'); c = dict.fromkeys(META, 0)
    for r in X.values():
        c['spiegatore'] += bool(r.get('catena_ok')); c['autore'] += bool(r.get('ok')); c['autore_bis'] += bool(r.get('ok') and any(g.get('difetti') and g['testo'].strip() for g in r['giri'])); c['controllore_no'] += len(r.get('falsi', [])); c['controllore_si'] += sum(1 for x in r.get('visti', []) if r.get('ok') and x[2] is None and x[3] == 'copione') > 0; c['riparatore'] += bool(r.get('buone'))
    for r in B.values(): c['controllore_no'] += len(r.get('falsi', [])); c['controllore_si'] += len(r.get('vere', [])); c['riparatore'] += bool(r.get('buone'))
    for L in leggi('porta2').values():
        for x in L.get('righe', []): c['porta_si' if x['vera'] else 'porta_no'] += 1
    return c, X
def domande_():
    # su Colab si lasciano stare le domande che sta gia' facendo l'altra macchina
    via = {t['id'] for t in json.load(open('dati/v2/grezzi/domande.json'))} if os.environ.get('COLAB') else set(); V = {t['id']: pulito(t) for t in J('domande', []) if t['id'] not in via}; v = J('interesse', {}); num = lambda k: int(m[0]) if (m := re.search(r'\d+', v.get(k, ''))) else 0; return sorted(V.values(), key=lambda t: -num(t['id'])) if v else list(V.values())
def temi():
    V = domande_(); R = corri('temi', [(t['id'], t) for t in V], tema, lambda: conteggi()[0]['autore'] >= META['autore']); conta(); return R
def voci():
    """Nomi di voci dal maestro, tanti giri con semi diversi; restano solo quelle vere e mai viste negli esami."""
    ix = D.wiki.index(); low = {}
    for k in ix: low.setdefault(k.lower(), k)
    cat = M.CAT + [c for c in D.CAT2 if c not in M.CAT]; giri = int(os.environ.get('GIRI', 8))
    R = corri('nomi', [(f'{c}#{s}', (c, s)) for s in range(2, 2 + giri) for c in cat], lambda x: dict(o=ask((M.NOTO, f"Scrivi 40 nomi di cose su questo tema: {x[0]}. Solo cose che tutti hanno visto o sentito nominare, e che hanno un funzionamento o una causa da spiegare. Nomi come i titoli di un'enciclopedia, una o due parole: per esempio Geyser, Frizione, Ragnatela. Mai domande, mai persone o luoghi. Uno per riga, senza numeri."), 300, 1.0, x[1])))
    V = dict(map(tuple, J('voci', [])))
    for k, r in R.items():
        for l in r.get('o', '').split('\n'):
            t = low.get(re.sub(r'^[\s\d.\-*•]+', '', l).split('(')[0].strip(' .*').lower())
            if t and t not in M.seen_v: V.setdefault(t, k.split('#')[0])
    W('voci', list(V.items())); print(len(V), 'voci')
def domande(n=10**6):
    M.domande(n); M.go('interesse', [(t['id'], t) for t in J('domande')], lambda t: ask((M.ESAMINA, f"Domanda per un video breve: {t['id']}\n\nDa 1 a 10, quanta gente comune se la farebbe davvero, e capirebbe subito di che cosa parla? Solo il numero."), 4, 0))
def tutti_temi(): return {t['id']: pulito(t) for t in D.V1 + J('domande', [])}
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
def monta():
    """Tutti gli esempi, compresi quelli di prima (dati_v2.monta), con divisione per tema, controllo degli esami e massimi per compito."""
    T = tutti_temi(); out = []
    def add(task, tema, sp, a, id=None): out.append(dict(task=task, id=id or tema, tema=tema, messages=[dict(role='system', content=sp[0]), dict(role='user', content=sp[1]), dict(role='assistant', content=a)]))
    def coppie(k, r):
        for x, f, m in r.get('falsi', []): add('controllore -', k, N.controlla(k, x, f), f'NO | {m}')
        B = r.get('buone', [])
        if B:
            q = random.Random(k); n = [1] * (q.random() < 0.55); n = sorted(n + q.sample(range(2, 13), len(B) - len(n))); add('riparatore', k, N.ripara(k, [(f'F{e}', x, m, f) for e, (x, m, f, _) in zip(n, B)]), '\n'.join(f'F{e}) {b[3]}' for e, b in zip(n, B)))
    esclusi = set(J('letti_no', []))   # tolti alla lettura uno per uno
    for k, r in leggi('temi').items():
        if k not in T or k in esclusi or r.get('errore'): continue
        t = T[k]; coppie(k, r)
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
    """Prima i copioni: a blocchi di voci, finche' bastano o finisce il tempo. Il resto dopo, e solo quello che manca."""
    voci(); tot = len(J('voci')); n = 420
    while True:
        n = min(n, tot); domande(n); temi(); c, X = conteggi()
        if c['autore'] >= META['autore'] or n >= tot or time.time() > fine: break
        n += 300
    if time.time() < fine: passi()
    if time.time() < fine: porta()
    if time.time() < fine: chat()
    monta(); conta()
if __name__ == '__main__': globals()[sys.argv[2]]()
