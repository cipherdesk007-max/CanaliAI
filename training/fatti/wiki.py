"""Voci di Wikipedia dal dump ufficiale (wikimedia/wikipedia su Hugging Face, 20231101.it), per creare gli esempi senza rete."""
import json, os, pickle, sys
from pathlib import Path
import pyarrow.parquet as pq
D = Path(os.environ.get('WIKI_IT', '/home/user/work/wiki_it')); IDX = D / 'titoli.pkl'

def index():
    if IDX.exists(): return pickle.load(open(IDX, 'rb'))
    ix = {}
    for f in sorted(D.glob('*.parquet')):
        p = pq.ParquetFile(f)
        for g in range(p.num_row_groups):
            for i, t in enumerate(p.read_row_group(g, columns=['title']).column(0).to_pylist()): ix[t] = (f.name, g, i)
    pickle.dump(ix, open(IDX, 'wb')); return ix

def get(titles):
    ix = index(); cache = D / 'cache.json'; c = json.load(open(cache)) if cache.exists() else {}
    need = {}
    for t in titles:
        if t in c: continue
        if t not in ix: print('manca la voce:', t, '| simili:', [k for k in ix if k.lower().startswith(t.lower()[:max(4, len(t) - 3)])][:6], file=sys.stderr); continue
        f, g, i = ix[t]; need.setdefault((f, g), []).append((i, t))
    for (f, g), l in sorted(need.items()):
        col = pq.ParquetFile(D / f).read_row_group(g, columns=['text']).column(0)
        for i, t in l: c[t] = col[i].as_py()
    if need: json.dump(c, open(cache, 'w'), ensure_ascii=False)
    return {t: c[t] for t in titles if t in c}
