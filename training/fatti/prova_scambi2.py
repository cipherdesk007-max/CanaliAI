"""Il controllo in uso (grounding.verify) su casi_scambi2.txt: 20 scambi nuovi, scritti prima di provare la regola."""
import json, grounding as G
I = {i['topic']: i for f in ('prova.json', 'prova2.json') for i in json.load(open(f)) if i['task'] == 'short'}; a = b = 0
for l in open('casi_scambi2.txt'):
    t, v, f = l.strip().split(' | ')[:3]; F = [G.Fact(x, y, k) for k, (x, y) in enumerate(I[t]['facts'])]
    no = lambda s: any(p.startswith('numero') for p in G.verify(s, F, t, '', False, False))
    a += no(f); b += no(v)
    if not no(f): print('passa:', f)
    if no(v): print('bocciata, ma vera:', v)
print('false fermate', a, '/20, vere bocciate', b, '/20')
