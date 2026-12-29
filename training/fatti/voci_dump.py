"""Riserva di voci per filone.paragrafi: tutto il dump, senza maestro. Restano i titoli fatti solo di parole comuni (niente persone, luoghi, opere) con almeno un gruppo di paragrafi che spiega una causa.
  python voci_dump.py USCITA.json"""
import collections, json, multiprocessing as mp, re, sys
import pyarrow.parquet as pq
import wiki
VOC = {x.strip() for x in open('vocabolario.txt', encoding='utf-8')}
CORTE = {'di', 'del', 'della', 'dei', 'delle', 'dello', 'degli', 'a', 'al', 'alla', 'da', 'in', 'e', 'con', 'per'}
SI = re.compile(r'\((?:biologia|fisica|chimica|medicina|meccanica|astronomia|anatomia|botanica|zoologia|geologia|meteorologia|apparecchio|informatica|elettronica|elettrotecnica|strumento|strumento musicale|gastronomia|alimento|fisiologia|ottica|idraulica|metallurgia|tecnologia|edilizia|architettura|trasporti|geografia)\)', re.I)
NO = re.compile(r'\((?:film|album|singolo|brano|romanzo|serie|gruppo|programma|videogioco|personaggio|nome|cognome|comune|famiglia|rivista|azienda|disambigua|mitologia|araldica|unità)|^(?:lista|elenco|storia|campionat|stagione|anni|secolo|diritto|partito|ministero|chiesa|provincia|lingua|bandiera|governo)', re.I)
def comune(t):
    p = re.findall(r"[^\W\d_]+", re.sub(r'\(.*', '', t)); return 1 <= len(p) <= 4 and ('(' not in t or SI.search(t)) and not NO.search(t) and not re.search(r'\d', t) and all(w[0].islower() for w in p[1:]) and all(w.lower() in VOC or w in CORTE for w in p) and any(len(w) > 3 for w in p)
def pezzo(a):
    import fonti_scelte as FS
    f, g = a; T = pq.ParquetFile(f).read_row_group(g, columns=['title', 'text']); out = []
    for t, x in zip(T.column(0).to_pylist(), T.column(1).to_pylist()):
        if len(x) < 3000 or not comune(t): continue
        n = len(FS.CAUSA.findall(x))
        if n >= 6: out.append((t, len(x), n))
    return out
PAR = re.compile(r"[^\W\d_]+")
def nominati(a):
    """In quanti articoli compare ogni titolo: le cose che la gente conosce sono nominate dappertutto."""
    f, g, TT = a; c = collections.Counter()
    for x in pq.ParquetFile(f).read_row_group(g, columns=['text']).column(0).to_pylist():
        p = PAR.findall(x.lower()); v = set()
        for i in range(len(p)):
            for n in (1, 2, 3, 4):
                k = ' '.join(p[i:i + n])
                if k in TT: v.add(k)
        c.update(v)
    return c
def chiave(t): return ' '.join(PAR.findall(re.sub(r'\(.*', '', t).lower()))
MINIMO = 12   # articoli su un decimo del dump
if __name__ == '__main__':
    J = [(str(f), g) for f in sorted(wiki.D.glob('*.parquet')) for g in range(pq.ParquetFile(f).num_row_groups)]
    with mp.Pool(3) as p: L = [x for r in p.imap_unordered(pezzo, J) for x in r]
    TT = {chiave(t) for t, _, _ in L}; c = collections.Counter()
    with mp.Pool(3) as p:
        for r in p.imap_unordered(nominati, [(f, g, TT) for f, g in J[::10]]): c.update(r)
    L = [(c[chiave(t)], t) for t, _, _ in L if c[chiave(t)] >= MINIMO]; L.sort(key=lambda x: (-x[0], x[1])); json.dump([t for _, t in L], open(sys.argv[1], 'w'), ensure_ascii=False, indent=0); print(len(L)); print([L[i] for i in range(0, len(L), max(1, len(L) // 60))])
