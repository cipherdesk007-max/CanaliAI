"""Esame con fonti a PARAGRAFI INTERI (come nel ramo v3-scelta): voci italiane e inglesi, frasi numerate di seguito. Congelato prima dei risultati. Solo esame.
Paragrafi: il primo della voce + i primi due che contengono il motivo (espressione scritta prima di guardare le risposte). WIKI_IT e WIKI_EN: cartelle dei dump."""
import json, os, re, sys, importlib, wiki, grounding as G, script_ref as S
L = '''it | Come funziona una clessidra? | Clessidra | sabbia
it | Perché il sughero galleggia? | Sughero | legger|galleggia|aria|celle
it | Perché nelle sabbie mobili si sprofonda? | Sabbie mobili | viscos|liquid|acqua
it | Perché il ferro arrugginisce? | Ruggine | ossigeno|ossid
it | Perché la mimosa pudica chiude le foglie se la tocchi? | Mimosa pudica | turgor|cellul|difes
it | Perché l'istrice ha gli aculei? | Hystrix cristata | acule
en | Come fa un'ancora a tenere ferma una nave? | Anchor | holding power|dig|bury
en | Perché i castori costruiscono le dighe? | Beaver | dams?\\b.*(?:predator|pond|deep|water)
en | Come fa l'aspirina a togliere il dolore? | Aspirin | prostaglandin
en | Come fa l'albatro a volare senza battere le ali? | Albatross | dynamic soaring|slope soaring
en | Perché il boomerang torna indietro? | Boomerang | precess|gyroscop|lift
en | Perché il bradipo è così lento? | Sloth | metaboli'''.split('\n')
visti = [t['id'] for f in ('p1_temi', 'p1b_temi', 'p3c_temi', 'sei', 'maestro/domande') for t in json.load(open(f + '.json'))] + [i['topic'] for i in json.load(open('prova2.json'))]
out = []; D0 = wiki.D
for r in L:
    l, q, v, m = [x.strip() for x in r.split(' | ')]
    if [s for s in visti if S.similar(q, s)]: print('GIA VISTO', q); continue
    wiki.D = D0 if l == 'it' else D0.parent / 'wiki_en'; wiki.IDX = wiki.D / 'titoli.pkl'; t = wiki.get([v]).get(v)
    if not t: continue
    P = [p for p in re.split(r'\n\s*\n', t) if len(p.split()) > 25]; R = re.compile(m, re.I)
    # G.sentences e' tarata sull'italiano: per i paragrafi si divide solo a fine frase, come fa l'app
    fr = lambda p: [s.strip() for s in re.split(r'(?<=[.!?])\s+(?=[A-ZÀ-Ü"“])', re.sub(r'\s+', ' ', p)) if len(s.split()) > 3]
    scelti = [P[0]] + [p for p in P[1:] if R.search(p)][:2]; F = [[v, s] for p in scelti for s in fr(p)][:18]
    print(l, q, len(scelti), 'paragrafi', len(F), 'frasi', sum(len(x[1].split()) for x in F), 'parole', bool(R.search(' '.join(x[1] for x in F[len(fr(P[0])):]))))
    out.append(dict(id=q, tipo='vera', lingua=l, voci=[v], facts=F))
json.dump(out, open('par_temi.json', 'w'), ensure_ascii=False, indent=0); print(len(out))
