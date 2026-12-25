"""Copia in Python (riferimento per i test) di CanaliAI/Agents/LookPicker.swift. Dati: CanaliAI/Resources/Rules/looks.json.
   python3 lookpicker_ref.py --check fixtures/lookpicker_cases.json"""
import json, os, re, sys
from script_ref import fold
HERE = os.path.dirname(os.path.abspath(__file__))
R = json.load(open(os.path.join(HERE, '../../CanaliAI/Resources/Rules/looks.json')))
W, LOOKS = R['weights'], R['looks']
ALIAS = {}
for k, v in {'neon': 'cyberpunk futuristico futuristic cyber', 'cinematic': 'cinema film dark mistero cinematografico filmico', 'documentary': 'documentario documentaristico news clean realistico realistic',
             'pastel': 'minimal pastello soft clay minimalista', 'synthwave': 'retro 80s vaporwave anni80', 'nature': 'natura organic naturale',
             'blueprint': 'tecnico schema tech progetto', 'luxury': 'lusso oro gold premium elegante'}.items():
    for a in v.split(): ALIAS[a] = k
def parse(s):
    k = ''.join(c for c in fold(s or '') if c.isalnum())
    return k if k in LOOKS else ALIAS.get(k)
def hits(stems, text):
    t = [w for w in re.split(r'[^a-z0-9]+', fold(text)) if w]; phrase = ' ' + ' '.join(t) + ' '
    n = 0
    for s in stems:
        exact = s.endswith('$'); b = s[:-1] if exact else s
        if ' ' in b: ok = (' ' + b) in phrase
        else: ok = any(w == b if exact else w.startswith(b) for w in t)
        n += ok
    return n
def score(stems, sources): return sum(w * min(W['maxHitsPerSource'], hits(stems, t)) for t, w in sources)
def pick(topic, title='', first='', niche='', brief='', channel_look=None, locked=False, allowed=None, hint=None, recent=(), seed=0, default_mood=None):
    """recent: look degli ultimi video del canale, dal piu' nuovo."""
    src = [(topic, W['topic']), (title + ' ' + first, W['script']), (niche + ' ' + brief, W['channel'])]
    why = []
    if channel_look and locked: look = channel_look; why.append('look fisso del canale')
    else:
        order = R['order']; r = seed % len(order); order = order[r:] + order[:r]
        raw = {l: float(score(LOOKS[l]['stems'], src)) for l in order}
        base = dict(raw)
        if channel_look: base[channel_look] += W['channelLook']; why.append('preferito del canale: ' + channel_look)
        top = max(base.values())
        if top < W['minimum']:
            why.append('argomento neutro')
            for l in R['neutral']: base[l] = max(base[l], W['minimum'])
        else:
            leader = [l for l in order if base[l] == top][0]
            why.append('parole chiave: ' + leader)
            for l in LOOKS[leader]['family']: base[l] = max(base[l], top * W['siblings'])
        h = parse(hint)
        if h and (raw[h] > 0 or h == channel_look or top < W['minimum']): base[h] += W['hint']; why.append('suggerito: ' + h)
        for i, l in enumerate(list(recent)[:len(W['recent'])]):
            if l in base: base[l] -= W['recent'][i]
        # il neon solo se l'argomento lo chiede davvero, e mai due volte in quattro video
        if channel_look != 'neon' and (raw['neon'] == 0 or 'neon' in list(recent)[:3]): base['neon'] = -1e9
        block = set()
        text = topic + ' ' + title + ' ' + first
        if hits(R['sensitive'], text):
            block |= set(R['sensitiveForbidden']); why.append('tema delicato')
            base['documentary' if hits(R['newsHealth'], text) else 'cinematic'] += 8
        elif hits(R['kids'], text + ' ' + niche + ' ' + brief):
            block |= set(R['kidsForbidden']); base['pastel'] += 4; why.append('per bambini')
        if allowed: block |= set(LOOKS) - set(allowed)
        ok = [l for l in order if l not in block] or order
        look = max(ok, key=lambda l: (base[l], l == channel_look, l == h))
    ms = {m: score(s, src) for m, s in R['moods'].items()}
    d = default_mood or LOOKS[look]['mood']; ms[d] += 2
    mood = max(ms, key=lambda m: (ms[m], m == d))
    if hits(R['sensitive'], topic + ' ' + title + ' ' + first) and mood in ('energetic', 'warm'): mood = 'calm'
    return look, mood, why
def variant(look, seed, recent=()):
    """recent: [(look, variante)] dal piu' nuovo: mai la stessa combinazione dell'ultima volta."""
    n = LOOKS[look]['variants']; v = abs(seed) % n
    last = next((x for l, x in recent if l == look), None)
    return (v + 1) % n if last == v and n > 1 else v
if __name__ == '__main__':
    from collections import Counter
    f = sys.argv[sys.argv.index('--check') + 1] if '--check' in sys.argv else os.path.join(HERE, 'fixtures/lookpicker_cases.json')
    bad = 0
    for c in json.load(open(f)):
        a = {k: v for k, v in c.items() if k not in ('expect', 'expect_not', 'mood')}
        # l'esito delle regole chiare non deve dipendere dal seme
        for s in range(8):
            l, m, w = pick(**{'seed': s, **a})
            if ('expect' in c and l not in c['expect']) or l in c.get('expect_not', []) or ('mood' in c and m != c['mood']):
                bad += 1; print('KO', c, l, m, w); break
    # varieta': dieci video di fila sullo stesso canale
    sets = {'AI': ('programmazione e intelligenza artificiale', ['Programmazione e AI', 'Come funziona ChatGPT', 'Il codice che ha cambiato il mondo', 'Reti neurali spiegate', 'Perche\' l\'AI inventa le cose', 'Chi programma i computer quantistici', 'Il primo virus informatico', 'AI sul telefono', 'Algoritmi dei social', 'Robot in casa']),
            'animali': ('animali incredibili', ['Il polpo ha tre cuori', 'La balena blu', 'Perche\' i lupi ululano', 'Lo squalo piu\' antico', 'Le api ballano', 'Elefanti e memoria', 'Il delfino dorme a meta\'', 'Serpenti volanti', 'Il gatto cade in piedi', 'Il leone dorme venti ore']),
            'vuoto': ('', ['Argomento uno', 'Qualcosa', 'Cose strane', 'Altro', 'Boh', 'Prova', 'Test', 'Niente', 'Dieci', 'Fine'])}
    for name, (niche, topics) in sets.items():
        for seed0 in range(20):
            rec, var, seq = [], [], []
            for i, t in enumerate(topics):
                sd = (seed0 * 7919 + i * 104729) % 9999 + 1
                l, m, w = pick(t, niche=niche, recent=rec, seed=sd); v = variant(l, sd, var)
                assert (l, v) not in var[:1], (name, seq)
                rec.insert(0, l); var.insert(0, (l, v)); seq.append(f'{l}{v}')
            run = max(len(list(g)) for _, g in __import__('itertools').groupby(rec))
            if len(set(rec)) < 3 or run > 2 or rec.count('neon') > 3: bad += 1; print('KO varieta', name, seq)
        print(name, seq)
    print('errori:', bad); sys.exit(1 if bad else 0)
