"""Dimostra che nessuna domanda d'esame sta nei dati di addestramento. Esce con 1 se ne trova una.
  python controlla_esami.py [--altri FILE ...] DATI.jsonl ...
--altri: esami che qui non ci sono (per esempio quello da 280): .json o .txt, una domanda per riga. Si lancia dove sta quel file: non serve mandarlo a chi fa i dati.
Guarda domanda, richiesta, frase e risposta di ogni esempio: uguali, quasi uguali (stesse parole, S.similar) o meta' delle parole piene in comune; e la domanda d'esame scritta dentro un testo."""
import glob, json, re, sys
import grounding as G, script_ref as S   # grounding mette la strada per script_ref
CAMPI = ('id', 'q', 'topic', 'frase', 'domanda', 'richiesta')
def testi(d):
    if isinstance(d, dict): return [d[k] for k in CAMPI if isinstance(d.get(k), str)] + [x for k, v in d.items() if k not in ('facts', 'voci', 'storia') for x in (testi(v) if isinstance(v, (dict, list)) else [])]
    return [x for v in d for x in (testi(v) if isinstance(v, (dict, list)) else [v] if isinstance(v, str) else [])] if isinstance(d, list) else []
NOSTRI = ['p1_temi.json', 'p1b_temi.json', 'p3c_temi.json', 'p5_temi.json', 'p6_temi.json', 'p6_porta_temi.json', 'p6_chat.json', 'p6_passi.json', 'par_temi.json', 'sei.json', 'temi_prova.json', 'prova2.json', 'esame_si_no.json', 'esame_si_no_prova.json', 'dati/v2/gara_fuori.json']
def esami(altri=()):
    E = {}
    for f in NOSTRI + list(altri):
        L = testi(json.load(open(f))) if f.endswith('.json') else open(f).read().split('\n')
        for t in L:
            t = t.strip()
            if len(S.content(t)) >= (1 if t.endswith('?') else 2) and not re.fullmatch(r'(si|no|az|conv|del)\d+', t): E.setdefault(t, f)
    return E
def pulisci(o):
    """Le parti di un esempio che possono essere una domanda d'esame."""
    u = o['messages'][1]['content']; a = o['messages'][-1]['content']; out = [o['id']] + [m for m in re.findall(r'^(?:Domanda(?: del video)?|Frase|Affermazione|Utente|F\d+\)): ?(.+)$', u, re.M)] + re.findall(r'^F\d+\) (.+)$', u, re.M) + [l.split('|')[0] for l in a.split('\n')]
    return [x.strip() for x in out if len(S.content(x)) >= (1 if x.strip().endswith('?') else 2)]
# le frasi d'esempio fisse dentro le istruzioni dell'app stanno in ogni richiesta, non sono dati
def confronta(o, E):
    for x in pulisci(o):
        cx = set(S.content(x))
        for e, f in E.items():
            if x.lower().strip(' ?.') == e.lower().strip(' ?.') or S.similar(x, e) or len(cx) >= 3 and G.jaccard(cx, set(S.content(e))) >= 0.6: return x, e, f
if __name__ == '__main__':
    a = sys.argv[1:]; altri = []
    while a and a[0] == '--altri': altri.append(a[1]); a = a[2:]
    E = esami(altri); n = 0; male = []
    for f in a:
        for l in open(f, encoding='utf-8'):
            o = json.loads(l); n += 1; m = confronta(o, E)
            if m: male.append((f, o['task'], *m))
    for m in male: print('ESAME NEI DATI:', *m, sep=' | ')
    print(f'{n} esempi contro {len(E)} domande d\'esame da {len(NOSTRI) + len(altri)} file: {len(male)} trovate'); sys.exit(bool(male) or not n)
