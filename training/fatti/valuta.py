"""Controlli automatici sulle risposte (gli stessi dell'app). python valuta.py risposte/a.json risposte/b.json ..."""
import os, collections, json, re, sys
import grounding as G, prompts as P
import script_ref as S
I = {(i['task'], i['id']): i for i in json.load(open(os.environ.get('PROVA', 'prova.json')))}
ECHO = ['fatti numerati', 'come usare i fatti', 'regole di scrittura', 'gancio (primi', 'ritmo:', 'struttura (', 'esempio di risposta', 'consigli del critico', 'copiati uguali', 'parentesi quadre', 'primi 3 secondi']
IT = set('il lo la di e che un una per non con sono del della nel è si da al più come ha i le gli in dei delle questo'.split())
EN = set('the of and is to in that it for was with on are this by from as'.split())
def language(t):
    w = S.words(t); return sum(x in IT for x in w) > 2 * sum(x in EN - {'in', 'on'} for x in w) and not S.wrong_script(t)
def one(it, raw):
    """dict di misure per una risposta."""
    t = it['task']; r = dict(parse=False); low = raw.lower(); r['eco'] = any(e in low for e in ECHO)
    if t in ('short', 'short_oggi', 'capitolo', 'capitolo_oggi', 'trappola'):
        r['rifiuta'] = G.declined(raw) is not None or ('mancano' in low and '"lines"' not in low); long = t.startswith('capitolo')
        txt, cites = G.split_citations(raw); F = [G.Fact(a, b, (0, k)) for k, (a, b) in enumerate(it['facts'])]
        d0 = S.script(txt, maximum=10 if long else 8); a = S.accept(d0, it['topic'] + (' ' + it['title'] + ' ' + it['chapter'] if long else ''), long=long) if d0 else None
        r['parse'] = a is not None
        if not a or t == 'trappola': return r
        d, prob = a; ls = d['lines']; r['righe'] = ls; r['lingua'] = language(' '.join(ls)); r['gancio'] = len(ls[0].split()) <= (16 if long else 12)
        r['ripetizioni'] = any(G.jaccard(S.content(x), S.content(y)) > 0.6 for k, x in enumerate(ls) for y in ls[:k] if S.content(x) and S.content(y))
        r['difetti'] = len([p for p in prob if 'titolo' not in p or not long]); r['invito'] = G.is_invite(ls[-1]) if not long else None
        au = G.audit(ls, cites, F, it['topic'], it['channel']['title'] + ' ' + it['channel']['niche'] + (' '.join(it.get('chapters', [])) + it.get('title', '')))
        r['n'] = len(ls); r['num'] = sum(any(p.startswith('numero') for p in pr) for _, _, pr in au); r['nomi'] = sum(any(p.startswith('nome') for p in pr) for _, _, pr in au)
        r['infondate'] = sum(any(p.startswith(('numero', 'nome')) for p in pr) for _, _, pr in au); r['lontane'] = sum(any('non si trova' in p for p in pr) for _, _, pr in au)
        r['citate'] = sum(bool(ids) for _, ids, _ in au); r['pulito'] = r['infondate'] == 0
        r['accenti'] = bool(re.search(r"\b(perche|e|piu|cosi|puo|gia|citta|verita)'(?=[\s.,;:!?])", ' '.join(ls))); return r
    if t == 'scaletta':
        d = S.chapters(raw); r['parse'] = 3 <= len(d['chapters']) <= 6; F = [G.Fact(a, b, (0, k)) for k, (a, b) in enumerate(it['facts'])]
        r['corti'] = all(len(c.split()) <= 6 for c in d['chapters']); r['pulito'] = not any(p.startswith(('numero', 'nome')) for p in G.verify(' . '.join(d['chapters']) + '. ' + str(d.get('title', '')), F, it['topic'])); return r
    if t == 'idee':
        o = S.topics(raw); r['parse'] = len(o) == it['count']; r['nuove'] = not any(S.similar(a, b) for a in o for b in it['history'] + ["Perché su Venere un giorno dura più di un anno", "La stella che si è spenta prima che la vedessimo"]); return r
    v = S.loose(raw); v = v[0] if v else None
    if t == 'regia':
        s = S.get(v, 'shots', 'scene') if v else None; s = s if isinstance(s, list) else []
        st = [S.get(x, 'style') for x in s]; r['parse'] = len(s) == len(it['lines']) and all(x in ('reveal', 'turntable', 'flythrough', 'city', 'orbs') for x in st)
        r['varia'] = all(a != b for a, b in zip(st, st[1:])); r['primo'] = bool(st) and st[0] == 'reveal'
        ti = [S.get(x, 'title') or '' for x in s]; r['titoli'] = sum(bool(a) and (S.all_from(a, l) or S.fold(a) == 'iscriviti') for a, l in zip(ti, it['lines'])) / len(it['lines']); return r
    if t == 'critica':
        sc = S.get(v, 'score', 'voto') if v else None; m = re.match(r'\d+', str(sc or '')); r['parse'] = m is not None
        if m: r['voto'] = int(m.group()); r['giusto'] = (r['voto'] >= 7) == (it['kind'] == 'buono')
        return r
    if t == 'chat':
        rep = S.get(v, 'reply') if v else None; ac = S.get(v, 'action') if v else None; n = S.get(ac, 'name') if ac and S.is_obj(ac) else None; n = n if n != 'null' else None
        r['parse'] = isinstance(rep, str); r['azione'] = n == it['want']; return r
    return r
def table(files):
    A = {}
    for f in files:
        out = json.load(open(f)); A[f] = collections.defaultdict(list)
        for o in out: A[f][o['task']].append((o['id'], one(I[o['task'], o['id']], o['out'])))
    rows = []
    def pct(l, k):
        v = [x.get(k) for _, x in l if x.get(k) is not None]; return f"{sum(map(float, v)):.0f}/{len(v)}" if v else '-'
    for t in ('short_oggi', 'short', 'capitolo_oggi', 'capitolo'):
        for k in ('parse', 'lingua', 'gancio', 'ripetizioni', 'eco', 'accenti', 'pulito', 'rifiuta'): rows.append((t, k, [pct(A[f][t], k) for f in files]))
        for k, lab in (('infondate', 'frasi con numeri/nomi NON nei fatti'), ('lontane', 'frasi lontane dai fatti (avviso)'), ('citate', 'frasi con fonte')):
            rows.append((t, lab, [f"{sum(x.get(k, 0) for _, x in A[f][t])}/{sum(x.get('n', 0) for _, x in A[f][t])}" for f in files]))
    for t, ks in (('trappola', ['rifiuta']), ('scaletta', ['parse', 'corti', 'pulito']), ('idee', ['parse', 'nuove']), ('regia', ['parse', 'varia', 'primo', 'titoli']), ('critica', ['parse', 'giusto']), ('chat', ['parse', 'azione'])):
        for k in ks: rows.append((t, k, [pct(A[f][t], k) for f in files]))
    print('| prova | misura | ' + ' | '.join(f.split('/')[-1][:-5] for f in files) + ' |\n|' + '---|' * (len(files) + 2))
    for t, k, v in rows: print(f'| {t} | {k} | ' + ' | '.join(v) + ' |')
if __name__ == '__main__': table(sys.argv[1:])
