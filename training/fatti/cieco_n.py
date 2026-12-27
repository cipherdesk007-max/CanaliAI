"""Lettura alla cieca con piu' versioni per tema.
  python cieco_n.py foglio TEMI CARTELLA nome=RISPOSTE.json:metodo ...    (metodo: vecchio | freddo | atti | frasi | ctrl = uscita di controllo.py)   SEME=n cambia il mescolamento
  python cieco_n.py conta CARTELLA [nuovo vecchio]
voti-*.txt, una riga per testo:  tema lettera falso(0/1) spiega(0/1) voto(0-10) nota      voto = quanto lo pubblicheresti; voti uguali = pari"""
import glob, json, os, random, re, sys
import p1, grounding as G
INV = re.compile(r'\s*(segui|iscriv|ti è più chiaro|scopri altr|(gira|guarda|registra)\b.*canale)', re.I)
def testo(r, t, m):
    L = r.get('righe') if m == 'ctrl' else p1.tieni(r, t) if m == 'frasi' and 'frasi1' in r else p1.finale(r['freddo'] if m == 'freddo' else r, t)[m == 'atti'] if m != 'frasi' and (m != 'freddo' or 'freddo' in r) and ('vecchio1' in r or 'freddo' in r) else None
    L = [re.sub(r'\s*\(\d+(?:,\s*\d+)*\)(?=\s*[.!?]?$)', '', x) for x in L or [] if not G.is_invite(x) and not INV.match(x)]   # inviti e numeri di fonte farebbero riconoscere il metodo
    return L
if sys.argv[1] == 'foglio':
    T = [t for t in json.load(open(sys.argv[2])) if t['tipo'] == 'vera']; d = sys.argv[3]; os.makedirs(d, exist_ok=True); rnd = random.Random(int(os.environ.get('SEME', 23))); rnd.shuffle(T)
    V = [(a.split('=')[0], json.load(open(a.split('=')[1].split(':')[0])), a.split(':')[1]) for a in sys.argv[4:]]; K = {}; out = []
    for n, t in enumerate(T, 1):
        v = V[:]; rnd.shuffle(v); out.append(f"\n======== {n}. {t['id']}\n{p1.fonti(t['facts'])}")
        for l, (nome, R, m) in zip('ABCDEFGH', v):
            K[f'{n}{l}'] = nome; L = testo(R.get(t['id'], {}), t, m); out.append(f"--- {n} {l}\n" + ('\n'.join('   ' + x for x in L) or '   (nessun copione)'))
    open(d + '/foglio.txt', 'w').write('\n'.join(out)); json.dump(K, open(d + '/chiave.json', 'w'), indent=0); print(len(T), 'temi,', len(K), 'testi')
else:
    d = sys.argv[2]; K = json.load(open(d + '/chiave.json')); nomi = sorted(set(K.values())); tutti = []
    for f in sorted(glob.glob(d + '/voti-*.txt')):
        W = {}
        for l in open(f):
            w = l.split(maxsplit=5)
            if len(w) >= 5 and w[0] + w[1] in K: W[int(w[0]), K[w[0] + w[1]]] = (int(w[2]), int(w[3]), float(w[4]))
        print(os.path.basename(f), len(W), 'di', len(K)); tutti.append(W)
        for x in nomi: r = [v for (n, y), v in W.items() if y == x]; print(f'  {x:14} con un falso {sum(a for a, _, _ in r):2} | spiega {sum(b for _, b, _ in r):2} | voto medio {sum(c for *_, c in r) / max(1, len(r)):.2f} su {len(r)}')
        for i, a in enumerate(nomi):
            for b in nomi[i + 1:]:
                q = [(W[n, a][2], W[n, b][2]) for n in {n for n, _ in W} if (n, a) in W and (n, b) in W]; print(f'  {a} contro {b}: {sum(x > y for x, y in q)} vinte, {sum(x == y for x, y in q)} pari, {sum(x < y for x, y in q)} perse')
