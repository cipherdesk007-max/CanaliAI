"""Foglio per la lettura alla cieca (vedi RUBRICA.md).
  python cieco.py foglio risposte/a.json risposte/b.json ... --short 12 --capitoli 5 --out cieco/      -> foglio.txt, chiave.json
  python cieco.py conta cieco/      (voti.txt: numero vero italiano filo interesse [nota], oppure numero R)"""
import argparse, collections, json, os, random
import grounding as G, script_ref as S
def sheet(a):
    I = json.load(open(os.environ.get('PROVA', 'prova.json'))); R = {f: {(o['task'], o['id']): o['out'] for o in json.load(open(f))} for f in a.files}
    r = random.Random(a.seed); pick = r.sample([i for i in I if i['task'] == 'short'], a.short) + r.sample([i for i in I if i['task'] == 'capitolo'], a.capitoli)
    key = {}; txt = []; n = 0
    for i in pick:
        txt.append(f"\n======== {i['task']}: {i['topic']}" + (f" | {i['chapter']}" if i['task'] == 'capitolo' else ''))
        txt += [f'  [{k}] {t}: {x}' for k, (t, x) in enumerate(i['facts'], 1)]
        fs = list(a.files); r.shuffle(fs)
        for f in fs:
            n += 1; raw = R[f].get((i['task'], i['id'])); key[n] = dict(file=f, task=i['task'], id=i['id'])
            if raw is None: txt.append(f'--- {n}: (manca)'); continue
            d = S.script(G.split_citations(raw)[0], maximum=10 if i['task'] == 'capitolo' else 8)
            txt.append(f'--- {n}'); txt += ['   ' + l for l in d['lines']] if d and d['lines'] else ['   NON LEGGIBILE: ' + raw[:300].replace('\n', ' ')]
    os.makedirs(a.out, exist_ok=True); open(a.out + '/foglio.txt', 'w').write('\n'.join(txt)); json.dump(key, open(a.out + '/chiave.json', 'w'), ensure_ascii=False, indent=0); print(n, 'copioni')
def count(d):
    K = json.load(open(d + '/chiave.json')); A = collections.defaultdict(list); R = collections.Counter()
    for l in open(d + '/voti.txt'):
        w = l.split()
        if not w: continue
        k = K[w[0]]; f = os.path.basename(k['file'])[:-5]
        if w[1] == 'R': R[f] += 1; A[f]
        else: A[f].append([int(x) for x in w[1:5]])
    print('| modello | letti | vero | italiano | filo | interesse | totale su 8 | con falsi (vero=0) | rinunce |\n|' + '---|' * 9)
    for f, v in sorted(A.items(), key=lambda x: -sum(map(sum, x[1])) / max(1, len(x[1]))):
        n = max(1, len(v)); m = [sum(c) / n for c in zip(*v)] or [0] * 4; print(f'| {f} | {len(v)} | ' + ' | '.join(f'{x:.2f}' for x in m) + f' | {sum(m):.2f} | {sum(x[0] == 0 for x in v)} | {R[f]} |')
if __name__ == '__main__':
    p = argparse.ArgumentParser(); s = p.add_subparsers(dest='c'); q = s.add_parser('foglio'); q.add_argument('files', nargs='+'); q.add_argument('--short', type=int, default=12); q.add_argument('--capitoli', type=int, default=5); q.add_argument('--out', default='cieco'); q.add_argument('--seed', type=int, default=1)
    q = s.add_parser('conta'); q.add_argument('dir'); a = p.parse_args(); sheet(a) if a.c == 'foglio' else count(a.dir)
