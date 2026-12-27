"""Conto di P5, scritto PRIMA di generare. python p5_esito.py   (legge cieco/p5_1..3 e risposte/p5_ctrl_{base,maestro}.json)"""
import json, random
from math import comb
def segni(a, b): n = a + b; return min(1, 2 * sum(comb(n, i) for i in range(min(a, b) + 1)) / 2 ** n) if n else 1
D = {n: json.load(open(f'risposte/p5_ctrl_{n}.json')) for n in ('base', 'maestro')}; W = {}; T = []
for p in (1, 2, 3):
    K = json.load(open(f'cieco/p5_{p}/chiave.json')); nomi = {}
    for l in open(f'cieco/p5_{p}/foglio.txt'):
        if l.startswith('======== '): n, q = l[9:].strip().split('. ', 1); nomi[n] = q; T.append(q)
    for r in 'ab':
        for l in open(f'cieco/p5_{p}/voti-{r}.txt'):
            w = l.split(maxsplit=5)
            if len(w) >= 5 and w[0] + w[1] in K: W[r, nomi[w[0]], K[w[0] + w[1]]] = (int(w[2]), int(w[3]), float(w[4]))
assert len(T) == 90 and len(W) == 360, (len(T), len(W))
def intero(n, q): d = D[n].get(q); return bool(d and not d['dubbi'] and not any(x.startswith('tolta') for x in d['note']))
dif = [sum(W[r, q, 'maestro'][0] - W[r, q, 'base'][0] for r in 'ab') / 2 for q in T]; rnd = random.Random(1)
B = sorted(sum(rnd.choices(dif, k=90)) / 90 for _ in range(20000)); alto = B[int(.95 * 20000)]
for r in 'ab': print(r, {n: dict(falsi=sum(W[r, q, n][0] for q in T), spiega=sum(W[r, q, n][1] for q in T), voto=round(sum(W[r, q, n][2] for q in T) / 90, 2)) for n in D})
g, s = [sum(intero(x, q) and not intero(y, q) for q in T) for x, y in (('maestro', 'base'), ('base', 'maestro'))]; c = [alto <= .10]
print(f'1. falsi, differenza media {sum(dif) / 90:+.3f}, limite alto 95% {alto:+.3f} (massimo +0,10):', c[0])
c.append(g > s and segni(g, s) < .05); print('2. interi', {n: sum(intero(n, q) for q in T) for n in D}, f'guadagnati {g} persi {s} p {segni(g, s):.4f}:', c[1])
v = [(sum(W[r, q, 'maestro'][2] > W[r, q, 'base'][2] for q in T), sum(W[r, q, 'maestro'][2] < W[r, q, 'base'][2] for q in T)) for r in 'ab']
c.append(all(x > y and segni(x, y) < .05 for x, y in v)); print('3. preferiti', v, [round(segni(*x), 4) for x in v], c[2])
c.append(all(sum(W[r, q, 'maestro'][1] - W[r, q, 'base'][1] for q in T) >= 0 for r in 'ab')); print('4. rispondono non meno, tutti e due i lettori:', c[3])
print('ESITO:', 'PASSA' if all(c) else 'NON PASSA'); print('copioni mancanti', {n: [q for q in T if q not in D[n]] for n in D})
