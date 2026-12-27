"""Il Controllore dell'app sui copioni di P1b, coi testi di MetodoFrasi.swift (telefono/blocco) copiati lettera per lettera.
  [ADATTATORE=cartella] [STESSA_IDEA=1] TEMI=p1b_temi.json python controllo.py MODELLO RISPOSTE.json USCITA.json
Fa: controllo del modello, richiesta di nuovo a chi non ha risposto, una riscrittura del Riparatore, secondo controllo, taglio.
NON fa i controlli di codice di Prove.swift (parole vicine alla fonte, ripetizioni, durata): l'app e' piu' severa di cosi'."""
import json, os, re, sys
import p1
from stessa_idea import stessa_idea
REGOLA = os.environ.get('STESSA_IDEA') == '1'   # la riscrittura che cambia discorso o aggiunge una causa non entra (app, 5c160a4)
CONTR = """Confronti le frasi di un video con la loro fonte. Per ogni frase scrivi una riga sola, col suo numero:
F2) SI   se tutto quello che dice la frase c'e' nella fonte, anche con altre parole
F2) NO | che cosa non torna   se la frase aggiunge, cambia o rovescia qualcosa
Attento a: causa ed effetto scambiati, cose diverse confuse, "sempre" o "solo" che la fonte non dice. Niente altro testo."""
RIPARA = """Riscrivi frasi di un video in modo che dicano solo quello che c'è nella fonte. Italiano corretto con gli accenti, parole semplici, frasi intere da 7 a 16 parole.
Per ogni frase scrivi una riga sola: F2) la frase nuova"""
MUTA = 'non sono riuscito a controllarla'
def ancora(ids): return "\n\nRispondi adesso, una riga per ogni frase, con SI oppure NO:\n" + '\n'.join(f'{i}) SI oppure {i}) NO | motivo' for i in ids)
def tenute(r, t):
    """Come p1.tieni, ma con le citazioni: [(frase, [n])]."""
    c = []
    for k in ('frasi1', 'frasi2'):
        if k in r: F = p1.leggi_frasi(r[k], t); d, b = p1.difetti_frasi(F, t); c.append((len(b) + (len(F) < 5) * 9, len(d), [x for i, x in enumerate(F) if i not in b]))
    c.sort(key=lambda x: x[:2]); return c[0][2] if c and len(c[0][2]) >= 4 else None
def fonte(t, c): return ' '.join(f"({t['facts'][i - 1][0]}) {t['facts'][i - 1][1]}" for i in c) or 'nessuna'
def leggi(raw, no):
    for r in raw.split('\n'):
        r = r.strip(); m = re.match(r'(F\d{1,2})(?=\s*[).:|-]|\s+(?:s[iì]|no)\b)', r, re.I)
        if not m or m[1] not in no: continue
        v = re.sub(r'^[ ).:|-]*(?:F\d{1,2}[ ).:|-]+)?', '', r[m.end():])
        if re.match(r's[iì](?!\w)', v, re.I): no[m[1]] = None
        elif re.match(r'no\b', v, re.I): no[m[1]] = v[2:].strip(' |:,.-')[:160] or 'la fonte non dice questo'
def confronta(L, go):
    """L: [(tema, {id: (frase, citate)})] -> [{id: motivo o None}]"""
    chiedi = lambda t, f: f"Domanda del video: {t['id']}\n\n" + '\n'.join(f'{i}) {x}\n   fonte: {fonte(t, c)}' for i, (x, c) in f.items())
    N = [{i: MUTA for i in f} for _, f in L]
    for giro in (0, 1):
        z = [(k, t, {i: x for i, x in f.items() if N[k][i] == MUTA}) for k, (t, f) in enumerate(L)]; z = [x for x in z if x[2]]
        for (k, _, _), o in zip(z, go([(CONTR, chiedi(t, f) + (ancora(f) if giro else '')) for _, t, f in z], 420, 0) if z else []): leggi(o, N[k])
    return N
if __name__ == '__main__':
    T = {t['id']: t for t in json.load(open(os.environ.get('TEMI', 'p1b_temi.json')))}; R = json.load(open(sys.argv[2])); go = p1.motore(sys.argv[1], 10); out = {}
    I = [i for i, r in R.items() if 'frasi1' in r and tenute(r, T[i])]; F = {i: tenute(R[i], T[i]) for i in I}
    dom = lambda x: x[0].rstrip().endswith('?')
    N = dict(zip(I, confronta([(T[i], {f'F{k}': x for k, x in enumerate(F[i], 1) if not dom(x)}) for i in I], go)))
    rotte = {i: [k for k, v in N[i].items() if v and v != MUTA] for i in I}; z = [i for i in I if rotte[i]]; nuove = {}
    for i, o in zip(z, go([(RIPARA, f"Domanda del video: {i}\n\n" + '\n'.join(f"{k}) {F[i][int(k[1:]) - 1][0]}\n   non va: {N[i][k]}\n   fonte: {fonte(T[i], F[i][int(k[1:]) - 1][1])}" for k in rotte[i])) for i in z], 400, 0.3, top_p=0.8, top_k=20) if z else []):
        for r in o.split('\n'):
            m = re.match(r'\s*(F\d{1,2})\s*[).:]\s*(.+)', r)
            if m and m[1] in rotte[i]:
                x = m[2].split('|')[0].strip(' "')
                v = F[i][int(m[1][1:]) - 1][0]
                if len(x.split()) >= 6 and x != v and (not REGOLA or int(m[1][1:]) == len(F[i]) or stessa_idea(x, v)): nuove.setdefault(i, {})[m[1]] = (x, F[i][int(m[1][1:]) - 1][1])
    J = list(nuove); N2 = dict(zip(J, confronta([(T[i], nuove[i]) for i in J], go) if J else []))
    for i in I:
        G = []; note = []
        for k, (x, c) in enumerate(F[i], 1):
            f = f'F{k}'; v = N[i].get(f)
            if f in nuove.get(i, {}): note.append(f'riscritta: {x} -> {nuove[i][f][0]} [{N2[i][f] or "SI"}]'); x = nuove[i][f][0]; v = N2[i][f]
            G.append([x, v])
        while True:   # via le bocciate di mezzo, dall'ultima; mai l'ultima, mai sotto 4
            k = next((k for k in range(len(G) - 2, 0, -1) if G[k][1] and G[k][1] != MUTA), None)
            if k is None or len(G) <= 4: break
            note.append('tolta: ' + G[k][0]); G.pop(k)
        out[i] = dict(righe=[x for x, _ in G], dubbi=[[x, v] for x, v in G if v], bocciate=[[F[i][int(k[1:]) - 1][0], v] for k, v in N[i].items() if v], note=note)
        json.dump(out, open(sys.argv[3], 'w'), ensure_ascii=False, indent=0)
    print(len(I), 'copioni | frasi bocciate', sum(len(o['bocciate']) for o in out.values()), '| copioni senza dubbi', sum(not o['dubbi'] for o in out.values()))
