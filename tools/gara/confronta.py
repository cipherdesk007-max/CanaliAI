"""Test di segno sugli stessi casi: quante volte uno e' giusto dove l'altro sbaglia, e quanto e' probabile che sia il caso (due code).
Uso: confronta.py file...   Confronta i modelli fra loro in ogni compito, e per ogni modello OGGI -> MIGLIORATA e senza -> con ragionamento."""
import sys, itertools
from math import comb
from correggi import tutti
def segno(a, b):
    c = [i for i in a if i in b]; x = sum(a[i][0] and not b[i][0] for i in c); y = sum(b[i][0] and not a[i][0] for i in c); n = x + y
    return x, y, min(1., 2 * sum(comb(n, k) for k in range(min(x, y) + 1)) / 2**n) if n else 1., len(c)
def riga(t, a, b):
    x, y, p, n = segno(a, b); print(f"{t:60} solo il primo {x:3}  solo il secondo {y:3}  p {p:.3f}{' *' if p < .05 else ''}  casi {n}")
if __name__ == "__main__":
    T = {k: v for k, v in tutti(sys.argv[1:]).items() if k[0] != "scrittura"}
    print("== modelli"); 
    for g in sorted({(k[0], k[1], k[2], k[4]) for k in T}):
        for m, n in itertools.combinations(("q4", "holo", "b9", "b4"), 2):
            a, b = T.get((*g[:3], m, g[3])), T.get((*g[:3], n, g[3]))
            if a and b: riga(f"{g} {m} / {n}", a, b)
    print("== condizioni e ragionamento, stesso modello")
    for k in sorted(T):
        for l in sorted(T):
            if k < l and k[0] == l[0] and k[3] == l[3] and sum(k[i] != l[i] for i in (1, 2, 4)) == 1: riga(f"{k[0]} {k[3]} {k[1]},{k[2]},{k[4]} / {l[1]},{l[2]},{l[4]}", T[k], T[l])
