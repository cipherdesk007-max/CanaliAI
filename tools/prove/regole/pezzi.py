"""Ogni pezzo di RegolaDiSerie.pezzi si trova nelle istruzioni vere: se un testo cambia, la regola spenta resterebbe dentro."""
import re, sys
from pathlib import Path

A = Path(__file__).resolve().parents[3] / "CanaliAI"
pulito = lambda s: re.sub(r"\n\s*", "\n", s.replace("\\n", "\n").replace('\\"', '"')).strip("\n")
serie = (A / "Agents/RegoleDiSerie.swift").read_text()
tutto = pulito("".join(f.read_text() for f in sorted(A.rglob("*.swift")) if f.name != "RegoleDiSerie.swift"))
tutto = tutto.replace('" : "massimo 12 parole") + ", si capisce da solo', "massimo 16 parole, si capisce da solo massimo 12 parole, si capisce da solo")
pezzi = [tuple(map(pulito, p)) for p in re.findall(r'^        \("(\w+)", "((?:[^"\\]|\\.)*)", "((?:[^"\\]|\\.)*)"\)', serie, re.M)]
# un pezzo puo' anche venire da quello messo al posto di un altro
persi = [c for _, c, _ in pezzi if c not in tutto and not any(c == m for _, _, m in pezzi)]
print("ok   i pezzi di serie ci sono tutti" if pezzi and not persi else f"NO   pezzi che non esistono piu': {persi}", f"({len(pezzi)})")
sys.exit(bool(persi or not pezzi))
