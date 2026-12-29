"""Esame P6 e P6b: ogni modello fa tutti i passi, stesse istruzioni (metodo2.py), stessi semi.
  [ADATTATORE=cartella] python p6.py MODELLO NOME     scrive risposte/p6_NOME.json; ogni passo finito si salva e non si rifa'"""
import json, os, re, sys, time
import p1, metodo2 as N, controllo as K
from stessa_idea import stessa_idea
L = lambda f: json.load(open(f)); kw = dict(top_p=0.8, top_k=20); MUTA = K.MUTA
def giudica(go, X):
    """X: [(domanda, frase, fonte)] -> [None | motivo | MUTA]"""
    return [MUTA if (e := N.esito(o)) is False else e for o in (go([N.controlla(*x) for x in X], 45, 0) if X else [])]
def scrivi(go, T):
    R = {t['id']: {} for t in T}
    for t, o in zip(T, go([N.catena2(t) for t in T], 560, 0.3, **kw)): R[t['id']]['catena2'] = o
    for t, o in zip(T, go([N.frasi(t, R[t['id']]['catena2']) for t in T], 900, 0.5, **kw)): R[t['id']]['frasi1'] = o
    ag = []
    for t in T:
        r = R[t['id']]; d, _ = N.difetti_frasi(p1.leggi_frasi(r['frasi1'], t), t, r['catena2']); r['dif1'] = d
        if d: ag.append(t)
    for t, o in zip(ag, go([N.frasi(t, R[t['id']]['catena2'], R[t['id']]['dif1'], R[t['id']]['frasi1']) for t in ag], 900, 0.5, **kw) if ag else []): R[t['id']]['frasi2'] = o
    return R
def tenute(r, t):
    """Il tentativo con meno difetti, senza le frasi bocciate dal codice: [(frase, [n])] o None"""
    c = []
    for k in ('frasi1', 'frasi2'):
        if k in r: F = p1.leggi_frasi(r[k], t); d, b = N.difetti_frasi(F, t, r['catena2']); c.append((len(b) + (len(F) < 5) * 9, len(d), [x for i, x in enumerate(F) if i not in b]))
    c.sort(key=lambda x: x[:2]); return c[0][2] if c and len(c[0][2]) >= 4 else None
def controlla(go, T, R):
    F = {t['id']: tenute(R[t['id']], t) for t in T}; T = {t['id']: t for t in T if F[t['id']]}; out = {}
    ix = [(q, k) for q in T for k, (f, _) in enumerate(F[q]) if not f.rstrip().endswith('?')]; no = dict(zip(ix, giudica(go, [(q, F[q][k][0], K.fonte(T[q], F[q][k][1])) for q, k in ix])))
    male = {q: [k for k in range(len(F[q])) if no.get((q, k)) not in (None, MUTA)] for q in T}; z = [q for q in T if male[q]]; new = {}
    for q, o in zip(z, go([N.ripara(q, [(f'F{k + 1}', F[q][k][0], no[q, k], K.fonte(T[q], F[q][k][1])) for k in male[q]]) for q in z], 400, 0.3, **kw) if z else []):
        for m in re.finditer(r'^\s*F(\d{1,2})\s*[).:]\s*(.+)$', o, re.M):
            k = int(m[1]) - 1; x = m[2].split('|')[0].strip(' "')
            if k in male[q] and len(x.split()) >= 6 and x != F[q][k][0] and (k == len(F[q]) - 1 or stessa_idea(x, F[q][k][0])): new[q, k] = x
    n2 = dict(zip(new, giudica(go, [(q, x, K.fonte(T[q], F[q][k][1])) for (q, k), x in new.items()])))
    for q in T:
        G = []; note = []
        for k, (x, _) in enumerate(F[q]):
            v = no.get((q, k))
            if (q, k) in new: note.append(f'riscritta: {x} -> {new[q, k]} [{n2[q, k] or "SI"}]'); x, v = new[q, k], n2[q, k]
            G.append([x, v])
        while len(G) > 4:
            k = next((k for k in range(len(G) - 2, 0, -1) if G[k][1] and G[k][1] != MUTA), None)
            if k is None: break
            note.append('tolta: ' + G[k][0]); G.pop(k)
        out[q] = dict(righe=[x for x, _ in G], dubbi=[[x, v] for x, v in G if v], bocciate=[[F[q][k][0], no[q, k]] for k in male[q]], note=note)
    return out
def porta(go, T):
    R = {t['id']: dict(pr=p1.premessa(t['id']), passa=False) for t in T}; n = lambda o: int(m[0]) if (m := re.search(r'\d+', o)) else 0; si = lambda o: o.strip().upper().startswith('S')
    for t, o in zip(T, go([p1.porta3(t, R[t['id']]['pr']) for t in T], 6, 0)): R[t['id']]['cerca'] = o; k = n(o); R[t['id']]['k'] = k if k <= len(t['facts']) else 0
    z = [t for t in T if R[t['id']]['k']]
    for t, o in zip(z, go([N.porta_conferma(R[t['id']]['pr'], t['facts'][R[t['id']]['k'] - 1]) for t in z], 6, 0)): R[t['id']].update(conferma=o, passa=si(o))
    z = [t for t in T if not R[t['id']]['passa']]
    for t, a, b in zip(z, go([N.porta_insieme(t, R[t['id']]['pr']) for t in z], 6, 0), go([N.porta_saputa(R[t['id']]['pr']) for t in z], 6, 0)): R[t['id']].update(insieme=a, saputa=b, passa=si(a) and b.strip().upper().startswith('VER'))
    return R
def passi(go, X):
    V = giudica(go, [(x['tema'], x['frase'], f"({x['fonte'][0]}) {x['fonte'][1]}") for x in X]); R = dict(controllore=V, ripara={}); by = {}
    for i, x in enumerate(X):
        if not x['vera']: by.setdefault(x['tema'], []).append(i)
    # etichette come nell'app: il posto della frase nell'elenco del tema (con le vere), da 1
    pos = {}; c = {}
    for i, x in enumerate(X): c[x['tema']] = c.get(x['tema'], 0) + 1; pos[i] = c[x['tema']]
    for q, o in zip(by, go([N.ripara(q, [(f'F{pos[i]}', X[i]['frase'], X[i]['motivo'], f"({X[i]['fonte'][0]}) {X[i]['fonte'][1]}") for i in I]) for q, I in by.items()], 400, 0.3, **kw)):
        S = {int(m[1]): m[2].split('|')[0].strip(' "') for m in re.finditer(r'^\s*F(\d{1,2})\s*[).:]\s*(.+)$', o, re.M)}
        for i in by[q]: x = S.get(pos[i], ''); f = X[i]['frase']; R['ripara'][str(i)] = dict(frase=x, codice=6 <= len(x.split()) <= 20 and x != f and stessa_idea(x, f), grezza=o)
    return R
def chat(go, X):
    os.environ['CART'] = '/tmp/nessuna'; a = sys.argv; sys.argv = ['x', '0']; import dati_v2 as D; sys.argv = a; st = lambda k: D.STATO_MIO.get(k) or D.STATI[k]
    O = go([(D.sistema(st(x['stato'])), D.dom(x['q'], x['storia'])) for x in X], 300, 0.3, **kw); R = {}
    for x, o in zip(X, O):
        try: d = json.loads(re.search(r'\{.*\}', o, re.S)[0]); n = d['action']['name'] if isinstance(d.get('action'), dict) else None; rep = d.get('reply')
        except Exception: d = n = rep = None
        R[x['id']] = dict(q=x['q'], out=o, letta=bool(d and isinstance(rep, str)), azione=n, reply=rep, giusta=n in x['attese'] if x['attese'] else None)
    return R
if __name__ == '__main__':
    out = f'risposte/p6_{sys.argv[2]}.json'; R = L(out) if os.path.exists(out) else {}; q = int(os.environ.get('POCHI', 0)) or None; go = p1.motore(sys.argv[1], int(os.environ.get('BS', 8)))
    def passo(n, f):
        if n in R: return
        t = time.time(); R[n] = f(); json.dump(R, open(out + '.t', 'w'), ensure_ascii=False, indent=0); os.replace(out + '.t', out); print('PASSO', n, round(time.time() - t), 's', flush=True)
    T = L('p6_temi.json')[:q]
    passo('passi', lambda: passi(go, L('p6_passi.json')[:q])); passo('porta', lambda: porta(go, L('p6_porta_temi.json')[:q])); passo('chat', lambda: chat(p1.motore_bs(go, 4) if hasattr(p1, 'motore_bs') else go, L('p6_chat.json')[:q]))
    if os.environ.get('SOLO_APP'): sys.exit()   # solo l'uso dell'app: controllore, riparatore, porta, chat
    passo('testi', lambda: scrivi(go, T)); passo('copioni', lambda: controlla(go, T, R['testi']))
