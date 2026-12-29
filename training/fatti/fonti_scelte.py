"""Come l'app cerca le fonti (FontiScelte.swift, main 28/12): il modello dice quali voci spiegano la cosa, sceglie i paragrafi, il codice li copia interi; poi `basta`.
Qui le voci vengono dal dump di Wikipedia in italiano invece che dalla rete: niente ricerca per parole e niente pagine web."""
import os, re, threading
import pyarrow.parquet as pq
import wiki, grounding as G, script_ref as S
SIS = "Aiuti a trovare la pagina di enciclopedia che spiega una cosa. Non rispondi alla domanda. Segui il formato chiesto, senza altro testo."
def _num(L): return '\n'.join(f'[{k}] {x}' for k, x in enumerate(L, 1))
def cerca(q): return SIS, f"""Domanda: {q}

Spesso la spiegazione non sta nella pagina della cosa, ma in quella della funzione, del comportamento o del meccanismo che c'è dietro, con parole diverse da quelle della domanda.
Esempio: "Perché le lucertole stanno ferme al sole?" si trova in Eterotermia e Termoregolazione, cercando "lucertola calore temperatura corporea".
Rispondi con queste righe:
IPOTESI: a che cosa serve o che cosa lo provoca, in massimo dodici parole
VOCI: tre o quattro titoli in italiano, separati da ; prima il meccanismo"""
def paragrafi(q, L): return SIS, f"""Domanda: {q}

Paragrafi:
{_num(L)}

Quali paragrafi spiegano la causa o il meccanismo, cioè rispondono proprio a questa domanda? Un paragrafo che parla dell'argomento ma non spiega questo non va bene.
Scrivi da uno a quattro numeri, prima quello che risponde meglio, separati da virgola. Se nessuno risponde scrivi 0."""
def basta(q, L): return SIS, f"""Domanda: {q}

Testo:
""" + '\n'.join(L) + """

Chi legge solo questo testo sa rispondere alla domanda? Rispondi SÌ se nel testo c'è la causa o il meccanismo di quello che si chiede, anche spiegato in più frasi. Rispondi NO se il testo parla dell'argomento ma non dice perché, o se spiega un'altra cosa.
Rispondi con una parola sola: SÌ oppure NO."""
_ix = _low = None; LUC = threading.Lock(); _tenute = {}
def trova(titolo):
    """Il titolo vero: uguale, con la maiuscola, o seguito da una parentesi ("Marea", "Pila (chimica)")."""
    global _ix, _low
    with LUC:
        if _ix is None:
            _ix = wiki.index(); _low = {}
            for k in _ix: _low.setdefault(k.lower(), k)
            for k in _ix:
                if k.endswith(')') and not re.search(r'\((?:film|album|singolo|brano|romanzo|serie|gruppo|programma|videogioco|personaggio|nome|cognome|comune|famiglia|rivista|azienda)\b', k): _low.setdefault(k.lower().split(' (')[0], k)
    x = titolo.strip(' ."*«»[]').lower(); f = [x] + [x[:-1] + b for a, b in (('i', 'e'), ('i', 'o'), ('e', 'a'), ('i', 'a')) if x.endswith(a)]
    return next((_low[y] for y in f if y in _low), None)
def testo(v):
    with LUC:
        if v in _tenute: return _tenute[v]
    f, g, i = _ix[v]; x = pq.ParquetFile(wiki.D / f).read_row_group(g, columns=['text']).column(0)[i].as_py()
    with LUC:
        if len(_tenute) > 300: _tenute.clear()
        _tenute[v] = x
    return x
def capoversi(v, x):
    """[[Fact, ...], ...]: i paragrafi interi, con le stesse frasi buone di grounding.sentences"""
    out = []
    for p in x.split('\n'):
        if G.CUT.match(p.strip('= ')): break
        s = G.sentences(p)
        if s and len(p.split()) >= 18: out.append([[G.Fact(v, '', 0).title, y] for y in s])
    return out
CAUSA = re.compile(r"perch[eé]\b|a causa|grazie a|dovut|in modo (?:che|da)|per effetto|permett|consent|provoc|pertanto|di conseguenza|poich[eé]|serve a|impedi", re.I)
def scegli(q, ask, vietate=(), extra=()):
    """-> (voci, facts, perche' no). `ask`: quello del maestro."""
    o = ask(cerca(q), 110, 0); m = re.search(r'VOCI\s*:\s*(.+)', o); V = list(extra)
    for t in re.split(r'[;,|]', m[1] if m else '')[:5]:
        v = trova(t) if len(t.strip()) > 1 else None
        if v and v not in V: V.append(v)
    V = [v for v in V if v not in vietate][:4]
    if not V: return [], [], 'nessuna voce'
    P = [(v, p, k) for v in V for k, p in enumerate(capoversi(v, testo(v)))]; W = [w for w in S.content(q + ' ' + (re.search(r'IPOTESI\s*:\s*(.+)', o) or [0, ''])[1])]
    def voto(x): t = ' '.join(f[1] for f in x[1]); c = S.content(t); return sum(any(S.same_word(w, z) for z in c) for w in set(W)) + 1.5 * min(2, len(CAUSA.findall(t))) + (x[2] == 0)
    P = sorted(sorted(P, key=lambda x: -voto(x))[:14], key=lambda x: (V.index(x[0]), x[2]))
    if not P: return V, [], 'voci vuote'
    def mostra(p):
        t = sorted(range(len(p)), key=lambda i: (not CAUSA.search(p[i][1]), i)); pr = []; n = 0
        for i in t:
            if not pr or n + len(p[i][1]) <= 330: pr.append(i); n += len(p[i][1]) + 1
        x = ' '.join(p[i][1] for i in sorted(pr)); return x if len(x) <= 330 else x[:330].rsplit(' ', 1)[0] + '...'
    r = ask(paragrafi(q, [f'({p[0][0]}) {mostra(p)}' for _, p, _ in P]), 14, 0); n = [int(x) for x in re.findall(r'\d+', r)]
    n = [] if not n or n[0] == 0 else [x for x in dict.fromkeys(n) if 1 <= x <= len(P)][:4]
    if not n: return V, [], 'nessun paragrafo'
    F, c = [], 0; presi = set()
    for x in n:   # interi, il migliore per primo, finche' ci stanno: 16 frasi, 2600 caratteri
        k = sum(len(f[1]) for f in P[x - 1][1])
        if not presi or len(F) + len(P[x - 1][1]) <= 16 and c + k <= 2600: presi.add(x - 1); c += k; F += P[x - 1][1]
    F = [f for i in sorted(presi) for f in P[i][1]][:16]
    if len(F) < 3: return V, F, 'meno di tre frasi'
    if not ask(basta(q, [f[1] for f in F]), 4, 0).strip().upper().startswith('S'): return V, F, 'non basta'
    return sorted({P[i][0] for i in presi}), F, ''
