"""Crea dati/train.jsonl e dati/dev.jsonl: domande identiche a quelle dell'app (prompts.py legge i file Swift) + risposte scritte a mano e controllate.
Gli argomenti di prova (temi_prova.json) non entrano mai: il controllo ferma la creazione se ne trova uno."""
import collections, hashlib, json, re, sys
from pathlib import Path
import grounding as G, prompts as P, studio, lunghi as L, esempi as E
import script_ref as S
T = studio.temi(); R = []; WARN = []
def h(s, n): return int(hashlib.md5(s.encode()).hexdigest(), 16) % n
def add(task, topic, sp, out): R.append(dict(task=task, topic=topic, messages=[dict(role='system', content=sp[0]), dict(role='user', content=sp[1]), dict(role='assistant', content=out)]))
J = lambda o: json.dumps(o, ensure_ascii=False)
def cta(l, key):
    k = h(key, 5)
    return re.sub(r'\b([Ss])egui il canale per\b', lambda m: {0: 'iscriviti per', 1: 'seguimi per', 2: 'iscriviti per'}.get(k, 'segui il canale per').replace('i', 'I', 1) if m.group(1) == 'S' and k in (0, 2) else {0: 'iscriviti per', 1: 'seguimi per', 2: 'iscriviti per'}.get(k, m.group(0)), l)
def remap(line, a, b):
    """Le citazioni [n] passano dalla scelta di fatti `a` a quella piu' lunga `b`."""
    pos = {f.text: i + 1 for i, f in enumerate(b)}
    return re.sub(r'\[(\d+)\]', lambda m: f'[{pos[a[int(m.group(1)) - 1].text]}]', line)
plain = lambda l: re.sub(r'\s*\[\d+\]', '', l)
scripts = {int(e['id']): e for e in E.load()}
byid = {}
for i, e in scripts.items():
    x = T[i]; f7 = studio.facts(x); f = f7
    if h(x['topic'] + 'n', 3) == 0:
        g = studio.facts(x, n=10)
        if all(k.text in {y.text for y in g} for k in f7): f = g
    ls = [cta(remap(l, f7, f), x['topic']) for l in e['lines']]
    byid[i] = (x, f, ls, e)
    add('copione', x['topic'], P.screenwriter(x['topic'], x['ch'], G.block(f, True), x['hook']), E.answer(e, ls))
    if h(x['topic'] + 'p', 6) == 0:  # secondo tentativo dell'app: righe numerate invece del JSON
        add('copione semplice', x['topic'], P.screenwriter_plain(x['topic'], x['ch'], G.block(f, True)), f"TITOLO: {e['T']}\n" + '\n'.join(f'{k+1}. {l}' for k, l in enumerate(ls)))
for l in Path('scritti/mancano.txt').read_text().strip().split('\n'):
    i, why = l.split('|')
    if '.' in i:
        i, k = map(int, i.split('.')); x = T[i]; t, ch, _ = L.LUNGHI[i]
        add('mancano', x['topic'], P.chapter(x['topic'], t, ch, k, x['ch'], None, G.block(L.fatti(i, k), True)), J(dict(mancano=why)))
    else:
        x = T[int(i)]; add('mancano', x['topic'], P.screenwriter(x['topic'], x['ch'], G.block(studio.facts(x), True), x['hook']), J(dict(mancano=why)))
for topic, i, ch in [("Come si addestra un cane guida", 53, 'natura'), ("La storia dell'ombrello", 11, 'storia2'), ("Perché il pane diventa duro", 82, 'cucina'), ("Come funziona l'ascensore", 26, 'oggetti'), ("Chi inventò gli occhiali", 105, 'storia2'), ("Come si accorda una chitarra", 0, 'oggetti'), ("Perché le cipolle fanno piangere", 110, 'cucina'), ("La storia del semaforo", 28, 'storia2')]:  # la ricerca ha trovato voci che non c'entrano
    add('mancano', topic, P.screenwriter(topic, studio.CH[ch], G.block(studio.facts(T[i]), True), 'domanda'), J(dict(mancano=f"i fatti parlano di {dict([(53, 'carte di credito'), (11, 'diamanti'), (82, 'vichinghi'), (26, 'api'), (105, 'barriere coralline'), (0, 'anelli di Saturno'), (110, 'cifre e numeri'), (28, 'zanzare')])[i]}, non di questo argomento")))
caps = E.chapters(); prev = {}
for l in Path('scritti/scalette.txt').read_text().strip().split('\n'):
    i, d, tags = l.split('|'); i = int(i); t, ch, _ = L.LUNGHI[i]; x = T[i]
    add('scaletta', x['topic'], P.outliner(x['topic'], x['ch'], G.block(studio.facts(x, n=10))), J(dict(youtubeTitle=t, description=d, tags=[y.strip() for y in tags.split(',')], chapters=ch)))
for (i, k), ls in caps.items():
    x = T[i]; t, ch, _ = L.LUNGHI[i]; pv = plain(caps[i, k - 1][-1]) if (i, k - 1) in caps else None
    add('capitolo', x['topic'], P.chapter(x['topic'], t, ch, k, x['ch'], pv, G.block(L.fatti(i, k), True), x['hook'] if k == 0 else None), J(dict(lines=ls)))
# regia
STY = dict(r='reveal', t='turntable', f='flythrough', c='city', o='orbs')
for l in Path('scritti/regia.txt').read_text().strip().split('\n')[1:]:
    i, rest = l.split(': ', 1); x, f, ls, e = byid[int(i)]; sh = []
    for p in rest.split(' ; '):
        m = re.match(r'(\w)(?:\.(\w+))? (.*?)(?: / (.*))?$', p.strip()); s = dict(style=STY[m.group(1)])
        if s['style'] in ('reveal', 'turntable'): s['hero'] = m.group(2) or 'knot'
        s['title'] = m.group(3); s['subtitle'] = m.group(4) or ''; sh.append(s)
    n = [plain(y) for y in ls]
    assert len(sh) == len(n), (i, len(sh), len(n))
    for a, (s, y) in enumerate(zip(sh, n)):
        if a and s['style'] == sh[a - 1]['style']: WARN.append(f'regia {i}: stile ripetuto')
        if s['title'] != 'Iscriviti' and not S.all_from(s['title'], y + ' ' + (e['T'] if a == 0 else '')): WARN.append(f"regia {i}.{a}: '{s['title']}' non e' nella frase: {y}")
        if s['subtitle'] and not S.all_from(s['subtitle'], y + ' ' + (e['T'] if a == 0 else '')): WARN.append(f"regia {i}.{a}: sottotitolo '{s['subtitle']}' non e' nella frase: {y}")
    add('regia', x['topic'], P.director(n), J(dict(shots=sh)))
# critica + correzione di una frase + riscrittura con i consigli
for l in Path('scritti/critica.txt').read_text().strip().split('\n')[1:]:
    q = l.split('|'); i, kind, n, wrong, vote, adv = [y.strip() for y in q[:6]]; x, f, ls, e = byid[int(i)]
    f7 = studio.facts(x); good = [plain(y) for y in ls]; bad = list(good)
    if kind != 'buono': bad[int(n) - 1] = plain(wrong)
    add('critica', x['topic'], P.critic(e['T'], bad, x['topic'], x['ch'], G.block(f), x['hook'], S.hook_problems(bad, e['T'], x['topic'])), J(dict(score=int(vote), feedback=adv)))
    if kind == 'falso':
        right = q[6].strip(); fact = f7[int(re.search(r'\[(\d+)\]', wrong).group(1)) - 1]; pr = G.verify(plain(wrong), [fact], '') or ["non si trova nei fatti"]
        vr = [p for p in G.verify(right, [fact], x['topic']) if not p.startswith('non si')]
        if vr: WARN.append(f'correzione {i}: {vr} {right} <> {fact.text[:120]}')
        add('correzione', x['topic'], (G.REWRITE_SYSTEM, G.rewrite_prompt(plain(wrong), pr, fact)), right)
        if h(x['topic'] + 'f', 4) == 0: add('copione rifatto', x['topic'], P.screenwriter(x['topic'], x['ch'], G.block(f, True), x['hook'], feedback=adv), E.answer(e, ls))
for l in Path('scritti/idee.txt').read_text().strip().split('\n')[1:]:
    c, ni, to, k, done, tr, out = l.split('|'); o = out.split(';')
    add('idee', c + out, P.strategist(dict(title=c, niche=ni, tone=to), [y for y in done.split(';') if y], len(o), trending=[y for y in tr.split(';') if y], long=k == 'l'), J(dict(topics=o)))
ST = ["Adesso: libera\nCanale \"Pianeta Curioso\" (Shorts + video lunghi (1 lungo ogni 3), collegato, autopilota off): 3 pronti, 21 pubblicati\nCanale \"Due Soldi\" (Shorts, non collegato, autopilota off): 0 pronti, 0 pubblicati"]
for l in Path('scritti/chat.txt').read_text().strip().split('\n')[1:]:
    m, r = l.split(' => ', 1); r, a = r.split(' ||', 1); a = a.strip()
    act = json.loads(a) if a else None
    if act and act['name'] not in {n for n, _ in P.ACTIONS}: WARN.append(f'azione sconosciuta {act}')
    add('chat', m, P.chat(ST[0], m), J(dict(reply=r.strip(), action=act)))
for l in Path('scritti/altri.txt').read_text().strip().split('\n'):
    q = l.split('|')
    if q[0] == 'brand':
        add('brand', q[1], P.brand(dict(title=q[1], niche=q[2], tone=q[3]), q[4].split(';'), [y for y in q[5].split(';') if y]), J(dict(description=q[6], keywords=q[7].split(';'))))
    elif q[0] == 'analista':
        ti = [y.strip() for y in q[3:-5] if y.strip()]; ni, to, la, pa, fo = q[-5:]
        add('analista', q[1], P.analyst(q[1], q[2], ti), J(dict(niche=ni, tone=to, language=la, palette=pa, format=fo)))
    else: add('art', q[1], P.art(q[1], studio.CH[q[2]]), J(dict(look=q[3], mood=q[4], hook=q[5])))
# ---- esempi vecchi: revisione
AUD = collections.Counter(); D = P.ROOT / 'training/data'; keepdir = 0; seen = {r['topic'] for r in R}
for fn in ('seed-claude-train', 'seed-claude-valid', 'seed-train', 'seed-valid'):
    for l in open(D / (fn + '.jsonl'), encoding='utf-8'):
        m = {y['role']: y['content'] for y in json.loads(l)['messages']}; s, u, a = m['system'], m['user'], json.loads(m['assistant'])
        if s.startswith('Sei uno sceneggiatore') or s.startswith("Sei l'autore"): AUD['scartati: copioni, scalette e capitoli scritti a memoria, senza fatti nella domanda'] += 1; continue
        if s.startswith('Sei un critico'): AUD['scartati: critiche con il vecchio blocco dei fatti'] += 1; continue
        if s.startswith('Sei il regista'):
            ls = [G.accents(re.sub(r'^\d+\. ', '', y)) for y in u.split('\n\n')[0].split('\n')[1:]]; sh = []; ok = True
            for k, (z, y) in enumerate(zip(a['shots'], ls)):
                t = G.accents(z['title']); b = G.accents(z['subtitle'])
                if t != 'Iscriviti' and not S.all_from(t, y): t = S.key_phrase(y) if k else t; ok = ok and (k > 0 or S.overlap(t, ' '.join(ls)))
                if b and not S.all_from(b, y): b = ''
                w = dict(style=z['style'])
                if w['style'] in ('reveal', 'turntable'): w['hero'] = z['hero']
                sh.append(dict(w, title=t, subtitle=b))
            if any(sh[k]['style'] == sh[k-1]['style'] for k in range(1, len(sh))): AUD['scartati: regia con due stili uguali di fila'] += 1; continue
            if keepdir >= 16 or not ok: AUD['scartati: regia in eccesso o con titoli fuori dalla frase'] += 1; continue
            keepdir += 1; AUD['corretti: regia (accenti, titoli presi dalla frase, forma solo dove serve)'] += 1
            add('regia', ls[0], P.director(ls), J(dict(shots=sh))); continue
        kind = 'chat' if s.startswith("Sei l'assistente") else 'brand' if s.startswith('Sei un esperto') else 'idee'
        fix = lambda o: G.accents(o) if isinstance(o, str) else [fix(y) for y in o] if isinstance(o, list) else {k: fix(v) for k, v in o.items()} if isinstance(o, dict) else o
        a = fix(a); o = {k: a[k] for k in (('reply', 'action') if kind == 'chat' else ('description', 'keywords') if kind == 'brand' else ('topics',))}
        if kind == 'chat': o['reply'] = o['reply'].replace('Sono pronta', 'Tutto pronto'); u = u.replace("piu'", 'più')
        if kind == 'chat' and o['action']: o['action'] = {k: o['action'][k] for k in ('name', 'channel', 'topic', 'field', 'value') if k in o['action']}
        AUD[f'tenuti con accenti corretti: {kind}'] += 1; add(kind, u, (s, u), J(o))
# ---- controlli
test = json.load(open('temi_prova.json')); TT = [x['topic'] for x in test['short'] + test['lunghi']]; TV = {v for x in test['short'] + test['lunghi'] for v in x['voci']}
for r in R:
    if r['task'] in ('copione', 'capitolo', 'scaletta', 'mancano'):
        for t in TT: assert not S.similar(r['topic'], t), ('tema di prova!', r['topic'], t)
used = {v for i in scripts for v in T[i]['voci']}; assert not used & TV, used & TV
blob = ' '.join(r['messages'][2]['content'] for r in R)
key = set(); U = []
for r in R:
    k = (r['messages'][1]['content'], r['messages'][2]['content'][:80])
    if k in key: continue
    key.add(k); U.append(r)
print('doppioni tolti:', len(R) - len(U)); R = U
bad = [w for w in re.findall(r"\b\w+(?:ta|che|piu|e|cosi|gia|puo)'(?=[\s.,;:!?\"])", blob) if w not in ("po'",)]; print('apostrofi al posto di accenti nelle risposte:', collections.Counter(bad).most_common(8))
devt = {T[i]['topic'] for i in (13, 26, 53, 63, 77, 96, 104, 119)} | {T[118]['topic'], T[36]['topic'], T[48]['topic']}  # temi per scegliere il punto migliore
def isdev(r): return r['topic'] in devt or (r['task'] in ('chat', 'idee', 'art', 'brand') and h(r['topic'] + 'dev', 12) == 0)
Path('dati').mkdir(exist_ok=True)
for name, cond in (('train', False), ('dev', True)):
    rows = [r for r in R if isdev(r) == cond]
    with open(f'dati/{name}.jsonl', 'w', encoding='utf-8') as fo:
        for r in rows: fo.write(J(r) + '\n')
    print(name, len(rows), dict(collections.Counter(r['task'] for r in rows)))
json.dump(AUD, open('dati/revisione_esempi_vecchi.json', 'w'), ensure_ascii=False, indent=1); print(dict(AUD)); print('\n'.join(WARN))
