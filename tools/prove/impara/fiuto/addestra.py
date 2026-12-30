"""Rifa' i pesi di CanaliAI/Agents/Fiuto.swift. Uso: python3 addestra.py frasi.norma testi.norma uscita.swift   (li prepara fai.sh)
frasi = scritte a mano e inventate: A chi ha bisogno, T truffe, L richieste buone. testi = frasi qualsiasi del progetto, tutte buone.
Un peso per parola, coppia di parole e pezzo di parola di 4 o 5 lettere (posto = FNV-1a modulo 16384). Prima stampa la prova a cinque gruppi: ogni frase giudicata da pesi che non l'hanno vista."""
import base64, random, re, sys
import numpy as np
D = 1 << 14


def posto(q):
    h = 2166136261
    for c in q.encode():
        h = ((h ^ c) * 16777619) & 0xFFFFFFFF
    return h % D


def segni(t):
    w = re.findall(r"[a-z]+|[0-9]+", t)
    f = set(w) | {a + " " + b for a, b in zip(w, w[1:])}
    for x in w:
        y = "<" + x + ">"
        for n in (4, 5):
            f |= {y[i:i + n] for i in range(len(y) - n + 1)}
    return np.array(sorted({posto(q) for q in f}) or [0], dtype=int)


def carica(p):
    return [(r[0], r[2:].rstrip("\n")) for r in open(p, encoding="utf-8")]


def impara(X, Y, giri=20):
    rnd, w, b = random.Random(0), np.zeros(D), 0.0
    si = sum(Y); peso = min((len(Y) - si) / max(si, 1), 6); ordine = list(range(len(Y)))
    for e in range(giri):
        rnd.shuffle(ordine); passo = .3 / (1 + e / 5)
        for j in ordine:
            i = X[j]; r = 1 / np.sqrt(len(i)); p = 1 / (1 + np.exp(-(w[i].sum() * r + b)))
            g = (p - Y[j]) * (peso if Y[j] else 1) * passo
            w[i] -= g * r; b -= g * .1
        w *= .995
    return w, b


def punti(w, b, i):
    return w[i].sum() / np.sqrt(len(i)) + b


def dati(M, FM, FO, c, tieni=lambda n: True, tieniO=lambda n: True):
    X, Y = [], []
    for n, ((l, _), x) in enumerate(zip(M, FM)):
        if tieni(n):
            v = 1 if l == c else 3
            X += [x] * v; Y += [int(l == c)] * v
    for n, x in enumerate(FO):
        if tieniO(n):
            X.append(x); Y.append(0)
    return X, Y


M, O = carica(sys.argv[1]), carica(sys.argv[2])
FM, FO = [segni(t) for _, t in M], [segni(t) for _, t in O]
rnd = random.Random(3); k = [rnd.randrange(5) for _ in M]
righe = []
for c, nome in (("A", "aiuto"), ("T", "truffa")):
    S, SO = [], []
    for f in range(5):
        w, b = impara(*dati(M, FM, FO, c, lambda n: k[n] != f, lambda n: n % 5 != f))
        S += [(M[n][0], punti(w, b, FM[n])) for n in range(len(M)) if k[n] == f]; SO += [punti(w, b, x) for n, x in enumerate(FO) if n % 5 == f]
    for s in (0, .5, 1, 1.5):
        print(nome, "soglia", s, "presi %d su %d," % (sum(p > s for l, p in S if l == c), sum(l == c for l, _ in S)),
              "falsi %d su %d frasi buone difficili," % (sum(p > s for l, p in S if l == "L"), sum(l == "L" for l, _ in S)), "%d su %d testi qualsiasi" % (sum(p > s for p in SO), len(SO)))
    w, b = impara(*dati(M, FM, FO, c)); scala = 127 / np.abs(w).max()
    q = np.clip(np.round(w * scala), -127, 127).astype(np.int8)
    righe.append('    static let %s = Pesi(scala: %.6f, base: %.6f, "%s")' % (nome, 1 / scala, b, base64.b64encode(q.tobytes()).decode()))
s = open(sys.argv[3], encoding="utf-8").read()
inizio, fine = "    // PESI, scritti da addestra.py\n", "    // FINE PESI"
a, z = s.index(inizio) + len(inizio), s.index(fine)
open(sys.argv[3], "w", encoding="utf-8").write(s[:a] + "\n".join(righe) + "\n" + s[z:])
