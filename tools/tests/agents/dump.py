"""Scrive ingressi e uscite del riferimento Python: agents/main.swift deve dare gli stessi risultati."""
import json, os, random, sys, io, contextlib
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import script_ref as S, lookpicker_ref as K
with contextlib.redirect_stdout(io.StringIO()): import test_script as T
rnd = random.Random(7); texts = list(T.cases.values()) + list(T.bad.values())
for i in range(0, len(T.good), 7): texts.append(T.good[:i])
for _ in range(400):
    g = list(rnd.choice(list(T.cases.values())))
    for _ in range(rnd.randint(1, 6)): g[rnd.randrange(len(g))] = rnd.choice(['"', ',', '{', ']', '}', '[', '', '\n', ':', '”', ' '])
    texts.append(''.join(g))
topic = "Perche' il mare e' salato"
out = dict(scripts=[], copies=[], titles=[], phrases=[], hooks=[], looks=[], offtopic=[])
real = json.load(open(os.path.join(K.HERE, 'fixtures/risposte_vere.json')))
for t in texts + [r['out'] for r in real]:
    r = S.script(t); a = S.accept(r, topic)
    out['scripts'].append(dict(text=t, lines=r['lines'] if r else [], ok=a is not None, title=a[0]['title'] if a else '', tags=a[0]['tags'] if a else [],
                               final=a[0]['lines'] if a else [], problems=a[1] if a else [], description=a[0]['description'] if a else '', chapters=S.chapters(t)['chapters'], topics=S.topics(t)))
for to, d in [(t, d) for t, d in T.COPIE] + [("Come funziona ChatGPT", dict(youtubeTitle='', lines=S.EXAMPLE[8:14])), ("Perche' Marte e' rosso", dict(youtubeTitle='Marte', lines=['Marte e\' rosso.', S.EXAMPLE[7]])), (topic, dict(youtubeTitle=topic, lines=T.L))]:
    out['copies'].append(dict(lines=d['lines'], title=d['youtubeTitle'], topic=to, out=S.copies_example(d['lines'], d['youtubeTitle'], to)))
for raw, line, _ in T.T: out['titles'].append(dict(raw=raw, line=line, out=S.screen_title(raw, line)))
for l in T.L + S.EXAMPLE + S.TEMPLATE: out['phrases'].append(dict(line=l, out=S.key_phrase(l)))
for l in [a for a, _ in T.G] + T.HOOKS_WHOLE + [a for a, _ in T.INVITES] + S.EXAMPLE + ["Il mare e' salato da miliardi di anni, e il motivo e' nascosto nelle rocce che la pioggia scioglie", "Ecco perché galleggia. Iscriviti al canale e attiva la campanella per non perderti nulla", "Ti è piaciuto il video? Iscriviti al canale e attiva subito la campanella delle notifiche"]:
    out['hooks'].append(dict(line=l, fillers=S.strip_fillers(l), hook=S.shorten_hook(S.strip_fillers(l)), invite=S.shorten_cta(l)))
for ls, ti, to in [(T.CATS, 'Il gatto dorme molto', topic), (T.CATS, topic, topic), (T.L, 'Il mare', topic), (['The sea is full of salt.', 'It comes from the rocks.'], 'Why the sea is salty', topic), (T.CATS, 'Il gatto', '5G')]:
    out['offtopic'].append(dict(lines=ls, title=ti, topic=to, out=S.off_topic(ls, ti, to)))
for c in json.load(open(os.path.join(K.HERE, 'fixtures/lookpicker_cases.json'))):
    a = {k: v for k, v in c.items() if k not in ('expect', 'expect_not', 'mood')}
    for s in (0, 3, 8, 4321):
        l, m, _ = K.pick(**{**a, 'seed': s}); out['looks'].append(dict(input=a, seed=s, look=l, mood=m, variant=K.variant(l, s)))
json.dump(out, open(sys.argv[1], 'w'), ensure_ascii=False)
print({k: len(v) for k, v in out.items()})
