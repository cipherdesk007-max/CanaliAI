"""Parole italiane viste almeno 4 volte in un campione della Wikipedia italiana gia' usata per le fonti: serve a scartare le parole inventate dal maestro."""
import collections, glob, re, sys, pyarrow.parquet as pq
C = collections.Counter(); n = 0
for f in sys.argv[2:]:
    for b in pq.ParquetFile(f).iter_batches(500, columns=['text']):
        for x in b.column(0).to_pylist(): C.update(re.findall(r'\b[a-zàèéìíòóùú]{3,}\b', x[:6000])); n += 1
        if n > 120000: break
    n = 0
L = [w for w, k in C.items() if k >= 4]; open(sys.argv[1], 'w').write('\n'.join(sorted(L))); print(len(L))
