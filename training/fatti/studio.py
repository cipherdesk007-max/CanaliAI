"""Fatti numerati per i temi di studio (stessa scelta di frasi che fa l'app)."""
import sys, wiki, grounding as G
from pathlib import Path
CH = dict(
 cosmo=dict(title="Cosmo in 30 secondi", niche="astronomia e spazio per curiosi", tone="meravigliato e preciso"), natura=dict(title="Pianeta Curioso", niche="animali, piante e fenomeni naturali", tone="stupito e chiaro"),
 storia2=dict(title="Storia Nascosta", niche="curiosità di storia vera", tone="narrativo e coinvolgente"), antico=dict(title="Mondi Antichi", niche="civiltà antiche e monumenti", tone="misterioso ma preciso"),
 chimica=dict(title="Materia Prima", niche="di cosa sono fatte le cose", tone="semplice e concreto"), corpo=dict(title="Corpo Umano Curioso", niche="curiosità sul corpo umano", tone="divertente e semplice"),
 cucina=dict(title="Cucina Lampo", niche="storia e segreti del cibo", tone="simpatico e veloce"), denaro=dict(title="Due Soldi", niche="soldi ed economia per principianti", tone="chiaro, senza gergo"),
 oggetti=dict(title="Tech Spiegata", niche="tecnologia di tutti i giorni", tone="veloce e ironico"), numeri=dict(title="Conti Strani", niche="matematica curiosa", tone="giocoso"),
 rete=dict(title="Rete Sicura", niche="internet e sicurezza", tone="pratico"), arte=dict(title="Dietro l'Opera", niche="arte, musica e libri", tone="caldo e narrativo"))
def temi():
    out = []
    for l in Path('temi_studio.txt').read_text().splitlines():
        if l and l[0] != '#': t, v, c, h, n = l.split('|'); out.append(dict(topic=t, voci=v.split(';'), ch=CH[c], hook=h, n=int(n)))
    return out
_A = None
def facts(x, focus='', used=(), n=None):
    global _A
    if _A is None: _A = wiki.get(sorted({v for y in temi() for v in y['voci']}))
    return G.pick(G.candidates([(v, _A[v]) for v in x['voci'] if v in _A]), x['topic'], focus, used, n or x['n'])
if __name__ == '__main__':
    a, b = int(sys.argv[1]), int(sys.argv[2])
    for i, x in list(enumerate(temi()))[a:b]: print(f"\n#{i} {x['topic']} <{x['hook']}>" + G.block(facts(x)).replace(G.HEADER, '\n'))
