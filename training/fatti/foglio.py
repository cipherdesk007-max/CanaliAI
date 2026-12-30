"""Il foglio da telefono per i due lettori umani del Riparatore (P6b), alla cieca.
  python foglio.py fai BASE.json NUOVO.json CARTELLA    -> foglio-1.html, foglio-2.html (uno per lettore, ordini diversi) e chiave.json
  python foglio.py conta CARTELLA "RIGA 1" "RIGA 2"     le due righe che i lettori copiano in fondo al foglio
La chiave NON si pubblica e non si manda ai lettori prima che abbiano finito: sta fuori dal progetto. BASE e NUOVO sono i file di p6.py.
Le regole sono quelle di P6b: riuscita = passa il controllo del codice E il lettore dice che dice solo quello che dice la fonte. Non si leggono i casi che non possono contare: risposte identiche, o fermate dal codice per tutti e due."""
import hashlib, json, os, random, sys
from math import comb
SEMI = (611, 612); ESITI = {'A': (1, 0), 'B': (0, 1), '2': (1, 1), '0': (0, 0)}
def p_segni(a, b): n = a + b; return min(1, 2 * sum(comb(n, i) for i in range(min(a, b) + 1)) / 2 ** n) if n else 1
def fai(base, nuovo, dove):
    leggi = lambda f: json.load(open(f, encoding='utf-8'))['passi']['ripara']; b, n = leggi(base), leggi(nuovo); X = json.load(open('p6_passi.json', encoding='utf-8')); assert set(b) == set(n) == {str(i) for i, x in enumerate(X) if not x['vera']}
    pari = lambda s: ' '.join(s.split()).lower().strip(' .'); casi = []; fermi = dict(uguali=[], codice=[])
    for i in sorted(b, key=int):
        if not b[i]['codice'] and not n[i]['codice']: fermi['codice'].append(i)
        elif b[i]['codice'] and n[i]['codice'] and pari(b[i]['frase']) == pari(n[i]['frase']): fermi['uguali'].append(i)
        else: casi.append(i)
    os.makedirs(dove, exist_ok=True); chiave = dict(fermi=fermi, fogli={}); T = open('foglio.html', encoding='utf-8').read()
    for l, seme in enumerate(SEMI, 1):
        r = random.Random(seme); L = casi[:]; r.shuffle(L); K = []; C = []
        for i in L:
            due = ['base', 'nuovo']; r.shuffle(due); chi = [w for w in due if dict(base=b, nuovo=n)[w][i]['codice']]
            K.append([i, chi]); C.append(dict(t=X[int(i)]['tema'], p=X[int(i)]['frase'], f=X[int(i)]['fonte'][1], c=[dict(base=b, nuovo=n)[w][i]['frase'] for w in chi]))
        s = f'{l}-' + hashlib.sha256(json.dumps([K, C]).encode()).hexdigest()[:6]; chiave['fogli'][s] = K
        # "<" scritto \u003c: nessuna frase puo' chiudere lo script
        open(f'{dove}/foglio-{l}.html', 'w', encoding='utf-8').write(T.replace('/*DATI*/null', json.dumps(dict(id=s, casi=C), ensure_ascii=False).replace('<', '\\u003c')))
    json.dump(chiave, open(f'{dove}/chiave.json', 'w'), ensure_ascii=False, indent=1); par = sum(len(' '.join([c['t'], c['p'], c['f'], *c['c']]).split()) for c in C)
    print(len(casi), 'casi da leggere,', len(fermi['uguali']), 'identici e', len(fermi['codice']), "fermati dal codice per tutti e due; circa", round(par / 180 + len(casi) * 15 / 60), 'minuti a testa (180 parole al minuto e 15 secondi per decidere)')
def conta(dove, *righe):
    k = json.load(open(f'{dove}/chiave.json')); tutti = True; assert len({r.split(':')[0].strip() for r in righe}) == 2, 'servono i due fogli, uno per lettore'
    for riga in righe:
        s, v = (x.strip() for x in riga.split(':')); K = k['fogli'][s]; assert len(v) == len(K) and set(v) <= set('AB20'), 'riga incompleta'
        su = giu = 0; giuste = dict(base=0, nuovo=0)
        for (i, chi), x in zip(K, v):
            e = dict(base=0, nuovo=0); e.update(zip(chi, ESITI[x])); su += e['nuovo'] > e['base']; giu += e['base'] > e['nuovo']
            for w in e: giuste[w] += e[w]
        p = p_segni(su, giu); ok = su > giu and p < 0.05; tutti &= ok
        print(f"foglio {s}: giuste fra quelle lette base {giuste['base']}, nuovo {giuste['nuovo']}; solo il nuovo {su}, solo la base {giu}, p = {p:.3f} -> {'migliora' if ok else 'non dimostrato'}")
    print('Riparatore:', 'migliora per tutti e due i lettori' if tutti else 'NON basta')
if __name__ == '__main__': dict(fai=fai, conta=conta)[sys.argv[1]](*sys.argv[2:])
