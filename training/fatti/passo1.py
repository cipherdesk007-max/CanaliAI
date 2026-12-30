"""Dati del primo passo della 2.0: solo Riparatore e Controllore, solo esempi LETTI uno per uno (elenco in dati/v2/passo1/letti.json).
  python passo1.py leggere [rip no si]    mostra quelli non ancora letti, col numero (solo i tipi scritti)
  python passo1.py segna no:3,7 si:4 rip:2    scarta questi, approva tutti gli altri mostrati (l'elenco mostrato sta in CART/da_leggere.json)
  python passo1.py conta
  python passo1.py temi       scrive in CART/passo1_temi.json i temi da confrontare con le domande d'esame (poi: python filone.py 8101 doppioni_passo1)
  python passo1.py monta [prova]    dati/v2/passo1/{train,dev}.jsonl; si rifiuta sotto le soglie, con esempi non letti o temi non confrontati. "prova" scrive solo in CART/passo1_prova"""
import json, os, random, sys
os.environ.setdefault('CART', '/home/user/work/v2dati'); C = os.environ['CART']; E = 'dati/v2/passo1/letti.json'
def righe(n):
    f = f'{C}/{n}.jsonl'; return [json.loads(l) for l in open(f, encoding='utf-8')] if os.path.exists(f) else []
def candidati():
    """(tipo, tema, frase, fonte, motivo, riscritta), senza doppi."""
    out = {}
    def add(*x): out.setdefault((x[0], x[2], x[5]), x)
    for r in righe('temi'):
        k = r['id']
        for x, f, m in r.get('falsi', []): add('no', k, x, f, m, None)
        for x, m, f, n in r.get('buone', []): add('rip', k, x, f, m, n)
        si = [v for v in r.get('visti', []) if r.get('ok') and v[2] is None and v[3] == 'copione']
        if si: x, f, *_ = random.Random(k).choice(si); add('si', k, x, f, None, None)
    for r in righe('passi2'):
        for x, f in r.get('vere', []): add('si', r['id'], x, f, None, None)
        for x, f, m in r.get('falsi', []): add('no', r['id'], x, f, m, None)
        for x, m, f, n in r.get('buone', []): add('rip', r['id'], x, f, m, n)
    return out
chiave = lambda x: ' || '.join((x[0], x[2], x[5] or ''))
def letti(): return json.load(open(E)) if os.path.exists(E) else {}
def conta():
    L = letti(); T = {}
    for x in candidati().values(): v = L.get(chiave(x)); T.setdefault(x[0], {'buoni': 0, 'scartati': 0, 'da leggere': 0})['da leggere' if v is None else 'buoni' if v else 'scartati'] += 1
    print(T); return T
def leggere(tipi=()):
    L = letti(); n = {}; F = {}
    for x in candidati().values():
        if chiave(x) in L or tipi and x[0] not in tipi: continue
        n[x[0]] = n.get(x[0], 0) + 1; i = f'{x[0]}:{n[x[0]]}'; F[i] = chiave(x)
        print(f'{i} | {x[2]}' + (f' -> {x[5]}' if x[5] else '') + f' | FONTE {x[3][:420]}' + (f' | MOTIVO {x[4]}' if x[0] == 'no' else ''))
    json.dump(F, open(f'{C}/da_leggere.json', 'w'), ensure_ascii=False)
def segna(a):
    F = json.load(open(f'{C}/da_leggere.json')); via = {f'{t}:{n}' for z in a for t, v in [z.split(':')] for n in v.split(',') if n}; assert via <= set(F), via - set(F)
    L = letti(); L.update({k: i not in via for i, k in F.items()}); os.makedirs(os.path.dirname(E), exist_ok=True); json.dump(L, open(E, 'w'), ensure_ascii=False, indent=0); conta()
SOGLIE = {'rip': 100, 'no': 120, 'si': 80}
def usabili():
    """Approvati alla lettura e scrivibili come risposta. Via, senza correggerli a mano: i motivi tagliati a 160 caratteri (insegnerebbero a fermarsi a meta') e le frasi vere ricopiate dalla fonte."""
    import stessa_idea as SI
    L = letti(); out = []; via = {}
    for x in candidati().values():
        if not L.get(chiave(x)): continue
        m = 'motivo tagliato' if x[0] == 'no' and len(x[4]) >= 158 else 'vera ricopiata' if x[0] == 'si' and SI.gia_detto(x[2], x[3]) >= 0.75 else ''
        if m: via[m] = via.get(m, 0) + 1
        else: out.append(x)
    return out, via
def doppi():
    """tema -> domanda d'esame uguale, None se nessuna; i temi mai confrontati con tutti e tre gli elenchi mancano"""
    D = [{r['id']: r for r in righe(f'doppioni{n}') if not r.get('errore')} for n in range(3)]
    return {k: next((d[k]['come'] for d in D if d[k].get('come')), None) for k in D[0] if all(k in d for d in D)}
def temi(_=()):
    X = sorted({x[1] for x in usabili()[0]}); json.dump(X, open(f'{C}/passo1_temi.json', 'w'), ensure_ascii=False); d = doppi(); print(len(X), 'temi, da confrontare', sum(k not in d for k in X))
def monta(a=()):
    import metodo2 as N
    prova = 'prova' in a; X, via = usabili(); d = doppi(); manca = {x[1] for x in X if x[1] not in d}; esame = {x[1] for x in X if d.get(x[1])}
    import controlla_esami as CE
    f280 = os.environ.get('E280', '/home/user/work/e280.txt'); assert os.path.exists(f280), 'manca l\'esame da 280'; E_ = CE.esami([f280])
    esame |= {x[1] for x in X if CE.confronta(dict(id=x[1], messages=[{}, dict(content=f'Frase: {x[2]}'), dict(content=x[5] or '')]), E_)}   # stesse parole, anche nelle frasi
    X = [x for x in X if x[1] not in esame and (prova or x[1] not in manca)]; n = {t: sum(x[0] == t for x in X) for t in SOGLIE}
    print('tolti:', via, '| temi uguali a un esame:', len(esame), '| temi non confrontati:', len(manca), '| restano:', n)
    if not prova and (manca or any(n[t] < s for t, s in SOGLIE.items())): sys.exit(f'Non monto: servono {SOGLIE} e tutti i temi confrontati.')
    per = {}
    for x in X: per.setdefault(x[1], []).append(x)
    K = sorted(per); random.Random(13).shuffle(K); dev = set(); q = dict.fromkeys(SOGLIE, 0)   # un decimo di ogni tipo, per tema intero
    for k in K:
        c = {t: sum(x[0] == t for x in per[k]) for t in SOGLIE}
        if any(c[t] and q[t] < n[t] / 10 for t in c) and all(q[t] + c[t] <= n[t] / 10 + 1 for t in c): dev.add(k); q = {t: q[t] + c[t] for t in q}
    out = {'train': [], 'dev': []}
    for k in K:
        f = out['dev' if k in dev else 'train']; r = random.Random(k)
        def add(task, sp, risp): f.append(dict(task=task, id=k, messages=[dict(role='system', content=sp[0]), dict(role='user', content=sp[1]), dict(role='assistant', content=risp)]))
        for t, _, x, fo, m, _ in per[k]:
            if t == 'no': add('controllore -', N.controlla(k, x, fo), f'NO | {m}')
            if t == 'si': add('controllore +', N.controlla(k, x, fo), 'SI')
        B = [x for x in per[k] if x[0] == 'rip']
        if B: e = sorted(r.sample(range(1, 13), len(B))); add('riparatore', N.ripara(k, [(f'F{i}', x[2], x[4], x[3]) for i, x in zip(e, B)]), '\n'.join(f'F{i}) {x[5]}' for i, x in zip(e, B)))
    d_ = f'{C}/passo1_prova' if prova else 'dati/v2/passo1'; os.makedirs(d_, exist_ok=True)
    for nome, R in out.items():
        random.Random(3).shuffle(R)
        with open(f'{d_}/{nome}.jsonl', 'w', encoding='utf-8') as f: f.writelines(json.dumps(o, ensure_ascii=False) + '\n' for o in R)
        print(nome, len(R), {t: sum(o['task'] == t for o in R) for t in ('controllore -', 'controllore +', 'riparatore')})
    print('in', d_)
if __name__ == '__main__': conta() if sys.argv[1] == 'conta' else {'leggere': leggere, 'segna': segna, 'temi': temi, 'monta': monta}[sys.argv[1]](sys.argv[2:])
