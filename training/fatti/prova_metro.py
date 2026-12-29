"""Prima/dopo di metro.py: stessi temi gia' letti, stesse catene, copione rifatto coi controlli di oggi. Non tocca temi.jsonl.  python prova_metro.py 8101"""
import json, random
import filone as f, metro
X = f.leggi('temi'); et = set(sum(json.load(open(f.CART + '/etichette.json')).values(), [])); no = set(json.load(open(f.CART + '/letti_no.json')))
seg = lambda r: bool(metro.difetti(r['id'], [(a, b or []) for a, b in zip(r['frasi'], r['cit'])], [z[1] for z in r['tema']['facts']]))
ok = [r for r in X.values() if r.get('ok') and seg(r)]
B = sorted((r for r in ok if r['id'] in et), key=lambda r: r['id']); C = sorted((r for r in ok if r['id'] in no), key=lambda r: r['id']); random.Random(29).shuffle(C)
L = [x for p in zip(C[:5], B) for x in p] + C[5:12]
f.corri('prova_metro', [(r['id'], r) for r in L], lambda r: dict(f.copione(r['tema'], dict(tema=r['tema'], voci=r['voci'], catena=r['catena'], catena_ok=True, visti=[], riparate=[]), range(4)), prima=r['frasi'], era='buono' if r['id'] in et else 'no'))
