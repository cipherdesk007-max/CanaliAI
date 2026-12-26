"""P1 alla cieca: coppie vecchio/nuovo. python cieco_p1.py foglio RISPOSTE.json CARTELLA | conta CARTELLA   (voti-*.txt: numero A|B|= falsi_in_A(0/1) falsi_in_B(0/1) spiega_A(0/1) spiega_B(0/1) nota)"""
import glob, json, os, random, re, sys
import p1, grounding as G
INV = re.compile(r'\s*(segui|iscriv|scopri altr|(gira|guarda|registra)\b.*canale)', re.I)   # inviti anche storpiati: farebbero riconoscere il metodo vecchio
T = {t['id']: t for t in json.load(open('p1_temi.json'))}
if sys.argv[1] == 'foglio':
    R = json.load(open(sys.argv[2])); d = sys.argv[3]; os.makedirs(d, exist_ok=True); rnd = random.Random(11); K = {}; out = []; ids = [i for i, r in R.items() if r['tipo'] == 'vera']; rnd.shuffle(ids)
    for n, i in enumerate(ids, 1):
        v, w = p1.finale(R[i], T[i]); sw = rnd.random() < .5; K[n] = dict(id=i, A='nuovo' if sw else 'vecchio', B='vecchio' if sw else 'nuovo'); f = lambda L: '\n'.join('   ' + x for x in L if not G.is_invite(x) and not INV.match(x)) if L else '   (nessun copione)'
        out.append(f"\n======== {n}. {i}\n{p1.fonti(T[i]['facts'])}\n--- A\n{f(w if sw else v)}\n--- B\n{f(v if sw else w)}")
    open(d + '/foglio.txt', 'w').write('\n'.join(out)); json.dump(K, open(d + '/chiave.json', 'w'), ensure_ascii=False, indent=0); print(len(K), 'coppie')
else:
    d = sys.argv[2]; K = json.load(open(d + '/chiave.json')); V = {}
    for f in sorted(glob.glob(d + '/voti-*.txt')):
        c = dict(nuovo=0, vecchio=0, pari=0); fa = dict(nuovo=0, vecchio=0); sp = dict(nuovo=0, vecchio=0)
        for l in open(f):
            w = l.split(maxsplit=6)
            if len(w) < 6: continue
            k = K[w[0]]; g = 'pari' if w[1] == '=' else k[w[1]]; c[g] += 1; V.setdefault(w[0], []).append(g)
            for x, a, b in (('A', w[2], w[4]), ('B', w[3], w[5])): fa[k[x]] += int(a); sp[k[x]] += int(b)
        print(os.path.basename(f), 'preferito', c, '| con un falso', fa, '| spiega la risposta', sp)
    print('tutti e due scelgono nuovo', sum(set(v) == {'nuovo'} for v in V.values()), 'vecchio', sum(set(v) == {'vecchio'} for v in V.values()), 'su', len(V))
