"""Dati del primo passo della 2.0: solo Riparatore e Controllore, solo esempi LETTI uno per uno (elenco in dati/v2/passo1/letti.json).
  python passo1.py leggere [rip no si]    mostra quelli non ancora letti, col numero (solo i tipi scritti)
  python passo1.py segna no:3,7 si:4 rip:2    scarta questi, approva tutti gli altri mostrati (l'elenco mostrato sta in CART/da_leggere.json)
  python passo1.py conta"""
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
if __name__ == '__main__': conta() if sys.argv[1] == 'conta' else {'leggere': leggere, 'segna': segna}[sys.argv[1]](sys.argv[2:])
