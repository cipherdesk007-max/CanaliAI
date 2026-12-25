"""Legge i copioni scritti a mano (scritti/*.txt) e li controlla con le STESSE regole dell'app: ScriptParser.accept, gancio, fatti citati."""
import json, re, sys
from pathlib import Path
import grounding as G, prompts as P, studio
import script_ref as S
def load(pattern='short*.txt'):
    out = []
    for f in sorted(Path('scritti').glob(pattern)):
        for b in re.split(r'^=== ', f.read_text(), flags=re.M)[1:]:
            r = b.strip().split('\n'); e = dict(id=r[0].strip(), lines=[])
            for l in r[1:]:
                if re.match(r'[TDG]: ', l): e[l[0]] = l[3:].strip()
                elif l.strip(): e['lines'].append(l.strip())
            out.append(e)
    return out
def answer(e, lines=None):
    return json.dumps(dict(youtubeTitle=e['T'], description=e['D'], tags=[x.strip() for x in e['G'].split(',')], lines=lines or e['lines']), ensure_ascii=False)
def check(raw, facts, topic, channel, long=False, extra=''):
    txt, cites = G.split_citations(raw); a = S.accept(S.script(txt, maximum=10 if long else 8), topic, long=long)
    if not a: return ['rifiutato'], None
    d, prob = a; au = G.audit(d['lines'], cites, facts, topic, channel['title'] + ' ' + extra)
    for l, ids, pr in au:
        prob += [f'{x} <- {l}' for x in pr]
        if not ids and not l.endswith('?') and not G.is_invite(l) and l is not d['lines'][0]: prob.append('senza fonte <- ' + l)
        for k in ids[:1]:   # il fatto citato deve reggere la frase
            sp = G.support(l, facts[k-1].text + ' ' + facts[k-1].title + ' ' + topic)
            if sp < 0.2: prob.append(f'fatto [{k}] forse sbagliato ({sp:.2f}) <- {l}')
        if re.search(r"\b\w+(e|a|o|u|i)'(\s|[.,;:!?]|$)", l) and not re.search(r"\b(po|di|fa|mo)'", l): prob.append('accento <- ' + l)
    return prob, d
def chapters():
    out = {}
    for b in re.split(r'^=== ', Path('scritti/capitoli.txt').read_text(), flags=re.M)[1:]:
        r = b.strip().split('\n'); i, k = map(int, r[0].split('.')); out[i, k] = [l for l in r[1:] if l.strip()]
    return out
if __name__ == '__main__':
    T = studio.temi(); n = bad = 0
    for e in load():
        x = T[int(e['id'])]; f = studio.facts(x); n += 1
        p, d = check(answer(e), f, x['topic'], x['ch'])
        if p: bad += 1; print(f"#{e['id']} {x['topic']}\n   " + '\n   '.join(p))
    print(n, 'copioni,', bad, 'con avvisi')
    import lunghi as L
    for (i, k), ls in chapters().items():
        x = T[i]; t, ch, _ = L.LUNGHI[i]; f = L.fatti(i, k)
        p, d = check(json.dumps(dict(lines=ls), ensure_ascii=False), f, x['topic'] + ' ' + t + ' ' + ch[k], x['ch'], True, ' '.join(ch))
        p = [q for q in p if 'titolo' not in q]
        if d and len(d['lines']) != len(ls): p.append(f"righe {len(ls)} -> {len(d['lines'])}")
        if k and len(ls[0].split()) > 22: p.append('prima lunga')
        if p: print(f'#{i}.{k}\n   ' + '\n   '.join(p))
