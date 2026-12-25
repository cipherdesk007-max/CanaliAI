"""I prompt dell'app, letti DIRETTAMENTE dai file Swift (Agents.swift, RuleBook.swift, ChatBrain.swift, Models.swift).
Cosi' gli esempi di addestramento e le prove usano parola per parola quello che il telefono manda al modello:
se un prompt cambia in Swift cambia anche qui, e se compare un'espressione \\(...) sconosciuta si ferma con un errore."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = {n: (ROOT / p).read_text(encoding='utf-8') for n, p in dict(
    agents='CanaliAI/Agents/Agents.swift', rules='CanaliAI/Agents/RuleBook.swift', chat='CanaliAI/Agents/ChatBrain.swift',
    models='CanaliAI/Models/Models.swift').items()}


def _unescape(s):
    return s.replace('\\n', '\n').replace('\\"', '"').replace('\\t', '\t').replace('\\\\', '\\')


def _render(tpl, env):
    """Sostituisce \\(espressione): env[espressione] = testo."""
    out, i = [], 0
    while True:
        j = tpl.find('\\(', i)
        if j < 0:
            out.append(_unescape(tpl[i:])); return ''.join(out)
        out.append(_unescape(tpl[i:j]))
        k, depth, quoted = j + 2, 1, False
        while depth:
            c = tpl[k]
            if c == '\\' and quoted and tpl[k + 1] != '(': k += 2; continue
            if c == '(': depth += 1
            elif c == ')': depth -= 1
            elif c == '"' and depth == 1: quoted = not quoted
            k += 1
        expr = tpl[j + 2:k - 1]
        if expr not in env: raise KeyError(f'espressione Swift non gestita: {expr}')
        out.append(str(env[expr])); i = k


def _block(src, after, name='"""'):
    """Il primo testo \"\"\"...\"\"\" dopo `after`, senza il rientro (come fa Swift)."""
    a = src.index(after); a = src.index('"""', a) + 4; b = src.index('"""', a)
    body = src[a:b]; indent = body[body.rindex('\n') + 1:]
    return '\n'.join(l[len(indent):] if l.startswith(indent) else l for l in body[:body.rindex('\n')].split('\n'))


def _func(name, src='agents'):
    s = SRC[src]; a = s.index(f'func {name}('); m = re.search(r'\n    (?:private |static |// \w+\. |func )', s[a + 5:])
    return s[a:a + 5 + m.start()] if m else s[a:]


JSON_ONLY = re.search(r'jsonOnly = "(.*)"', SRC['agents']).group(1)
WRITER = _block(SRC['rules'], 'static let writerRules')
DIRECTOR = _block(SRC['rules'], 'static let directorRules')
HOOKS = dict(re.findall(r'case \.(\w+): "([^"]+)"', SRC['models'][SRC['models'].index('enum HookType'):][:1200]))


def _system(body, tag='let system = '):
    line = body[body.index(tag) + len(tag):].split('\n')[0]
    out = ''
    for part in re.findall(r'"(?:[^"\\]|\\.)*"|Self\.jsonOnly|RuleBook\.\w+', line):
        out += {'Self.jsonOnly': JSON_ONLY, 'RuleBook.writerRules': WRITER, 'RuleBook.directorRules': DIRECTOR}.get(part) or _unescape(part[1:-1])
    return out


def hook_rules(hook, long=False):
    if not hook: return ''
    b = _func('hookRules', 'rules')
    lits = re.findall(r'"((?:[^"\\]|\\.)*)"', b)
    lits = [x for x in lits if x]
    # ordine fisso nel file: inizio, 16 parole, 12 parole, regola, tipo, ritmo lungo, ritmo short
    start, w16, w12, promise, kind, rl, rs = lits
    k = _render(kind, {'hook.rawValue': hook, 'hook.example': HOOKS[hook]})
    return _unescape(start) + (w16 if long else w12) + promise + k + _unescape(rl if long else rs)


def _channel(c):
    brief = c.get('brief')
    return {'channel.title': c['title'], 'channel.niche': c['niche'], 'channel.tone': c['tone'], 'channel.language': c.get('language', 'it-IT'),
            'channel.brief.map { "\\nCosa vuole il proprietario del canale: \\($0)" } ?? ""': f'\nCosa vuole il proprietario del canale: {brief}' if brief else '',
            'channel.brief.map { "\\nCosa vuole il proprietario: \\($0)" } ?? ""': f'\nCosa vuole il proprietario: {brief}' if brief else '',
            'channel.brief.map { "Cosa vuole il proprietario: \\($0)\\n" } ?? ""': f'Cosa vuole il proprietario: {brief}\n' if brief else ''}


def lessons_block(ls):
    return '' if not ls else '\nLEZIONI IMPARATE SU QUESTO CANALE (rispettale sempre):\n' + '\n'.join('- ' + x for x in ls[-10:])


def plain_system(c):
    s = SRC['agents']; a = s.index('private static func plainSystem'); body = s[a:s.index('}', a)]
    return ''.join(_render(x, _channel(c)) for x in re.findall(r'"((?:[^"\\]|\\.)*)"', body))


def screenwriter(topic, c, research='', hook=None, lessons=(), feedback=None, best=None, views=0):
    b = _func('screenwriter')
    p = _render(_block(b, 'var prompt = '), {**_channel(c), 'topic': topic})
    if best: p += _render(re.search(r'prompt \+= "(\\n\\nIl video(?:[^"\\]|\\.)*)"', b).group(1), {'memory.bestViews': views, 'best': best})
    p += hook_rules(hook) + research + lessons_block(list(lessons))
    if feedback: p += f'\n\nConsigli del Critico da applicare: {feedback}'
    return _system(b), p


def screenwriter_plain(topic, c, research=''):
    return plain_system(c), _render(_block(_func('screenwriter'), 'let plain = '), {**_channel(c), 'topic': topic}) + research


def critic(title, lines, topic, c, research='', hook=None, problems=(), lessons=()):
    b = _func('critic')
    note = (f'Il gancio doveva essere di tipo {hook}, massimo 12 parole, e mantenere il titolo.\n' if hook else '') + (f"Difetti gia' trovati: {'; '.join(problems)}.\n" if problems else '')
    env = {**_channel(c), 'topic': topic, 'script.youtubeTitle': title, 'hookNote': note, 'memory.research': research, 'memory.lessonsBlock': lessons_block(list(lessons)),
           'script.lines.enumerated().map { "\\($0.offset + 1). \\($0.element)" }.joined(separator: "\\n")': '\n'.join(f'{i+1}. {l}' for i, l in enumerate(lines))}
    return _system(b), _render(_block(b, 'let prompt = '), env)


def director(lines, best=None):
    b = _func('direct')
    env = {'numbered': '\n'.join(f'{i+1}. {l}' for i, l in enumerate(lines)), 'script.lines.count': len(lines),
           'best.map { "\\nRegia del video piu\' visto del canale (prendila come riferimento di stile): \\($0)" } ?? ""': f"\nRegia del video piu' visto del canale (prendila come riferimento di stile): {best}" if best else ''}
    return _system(b), _render(_block(b, 'let prompt = '), env)


def outliner(topic, c, research='', lessons=()):
    b = _func('outliner')
    return _system(b), _render(_block(b, 'let prompt = '), {**_channel(c), 'topic': topic}) + research + lessons_block(list(lessons))


def chapter(topic, title, chapters, i, c, previous=None, research='', hook=None, lessons=()):
    b = _func('chapterWriter'); n = len(chapters)
    first = ('prima frase: un gancio forte su tutto il video (una domanda o un fatto sorprendente), max 14 parole' if i == 0
             else 'prima frase: collega in modo naturale al capitolo prima e presenta questo')
    last = ('ultima frase: riassumi il video in una frase e invita a iscriversi al canale' if i == n - 1
            else f"ultima frase: crea curiosita' per il capitolo dopo ({chapters[i + 1]})")
    for s in (first, last.split('(')[0]):
        assert s in b, f'frase cambiata in Swift: {s}'
    env = {**_channel(c), 'topic': topic, 'outline.youtubeTitle': title, 'index + 1': i + 1, 'chapter': chapters[i], 'first': first, 'last': last,
           'outline.chapters.enumerated().map { "\\($0.offset + 1). \\($0.element)" }.joined(separator: " | ")': ' | '.join(f'{k+1}. {x}' for k, x in enumerate(chapters)),
           'previous.map { "Il capitolo prima finiva con: \\"\\($0)\\"\\n" } ?? ""': f'Il capitolo prima finiva con: "{previous}"\n' if previous else ''}
    return _system(b), _render(_block(b, 'let prompt = '), env) + (hook_rules(hook, True) if i == 0 else '') + research + lessons_block(list(lessons))


def strategist(c, history=(), count=1, perf=(), trending=(), long=False):
    b = _func('ideas'); sysm = _system(b)
    if long: sysm = sysm.replace('di video brevi', '')
    note = ''
    if len(perf) >= 3:
        o = sorted(perf, key=lambda x: -x[1])
        note = ('I video che sono andati MEGLIO su questo canale: ' + '; '.join(f'{t} ({v} visualizzazioni)' for t, v in o[:5]) + '. Proponi argomenti con lo stesso tipo di fascino.\n'
                'Quelli andati PEGGIO (evita quel genere): ' + '; '.join(f'{t} ({v})' for t, v in o[-3:]) + '.')
    tr = ("\nSu YouTube nell'ultimo mese, in questa nicchia, vanno forte questi video (prendi ispirazione dal tipo di curiosita', NON copiarli): " + '; '.join(trending[:8])) if trending else ''
    env = {**_channel(c), 'count': count, 'Self.performanceNote(performance)': note, 'memory.trendingBlock': tr, 'history.suffix(60).joined(separator: "; ")': '; '.join(history[-60:])}
    return sysm, _render(_block(b, 'let longPrompt = ' if long else 'let prompt = '), env)


def brand(c, best=(), trending=()):
    b = _func('brand')
    return _system(b), _render(_block(b, 'let prompt = '), {**_channel(c), 'bestTitles.prefix(5).joined(separator: "; ")': '; '.join(best[:5]), 'trending.prefix(5).joined(separator: "; ")': '; '.join(trending[:5])})


def analyst(title, description, titles):
    b = _func('analyst')
    return _system(b), _render(_block(b, 'let prompt = '), {'title': title, 'description.prefix(800)': description[:800], 'recentTitles.prefix(20).joined(separator: " | ")': ' | '.join(titles[:20])})


def art(topic, c):
    b = _func('artDirector'); m = SRC['models']
    def cases(n):
        t = m[m.index(f'enum {n}'):]; return ', '.join(x.strip() for x in re.search(r'case ((?:\w+,\s*)*\w+)', t).group(1).split(','))
    return _system(b), _render(_block(b, 'let prompt = '), {**_channel(c), 'topic': topic, **{f'{n}.allCases.map(\\.rawValue).joined(separator: ", ")': cases(n) for n in ('VideoLook', 'VideoMood', 'HookType')}})


ACTIONS = re.findall(r'\("(\w+)", "((?:[^"\\]|\\.)*)"\)', SRC['chat'][SRC['chat'].index('static let actions'):SRC['chat'].index('static func system')])
def chat(state, message, history=()):
    past = '\n'.join(('Utente: ' if u else 'Assistente: ') + t[:300] for u, t in list(history)[-6:])
    env = {'state': state, 'actions.map { "- \\($0.0): \\($0.1)" }.joined(separator: "\\n")': '\n'.join(f'- {a}: {_unescape(d)}' for a, d in ACTIONS)}
    return _render(_block(SRC['chat'], 'static func system'), env), (f'Conversazione finora:\n{past}\n\n' if past else '') + f'Utente: {message}'


if __name__ == '__main__':  # confronto con gli esempi vecchi: dove l'app non e' cambiata devono coincidere parola per parola
    import json, collections
    tot = collections.Counter()
    for f in sorted((ROOT / 'training/data').glob('seed-*.jsonl')):
        for l in open(f, encoding='utf-8'):
            m = {x['role']: x['content'] for x in json.loads(l)['messages']}; u = m['user']; s = m['system']
            if s.startswith("Sei il regista"):
                ls = [re.sub(r'^\d+\. ', '', x) for x in u.split('\n\n')[0].split('\n')[1:]]; g = director(ls); k = 'regia'
            elif s.startswith('Sei uno sceneggiatore'):
                t = u.split('\n')[0][11:]; q = re.match(r'Canale: (.*) · nicchia: (.*) · tono: (.*) · lingua: (.*)', u.split('\n')[1]).groups(); g = screenwriter(t, dict(zip(('title', 'niche', 'tone', 'language'), q))); k = 'copione'
            elif s.startswith("Sei l'assistente"):
                g = (chat(s.split("STATO DELL'APP:\n")[1], u.split('Utente: ')[-1])[0], u); k = 'chat'
            else: continue
            tot[k, 'sistema', g[0] == s] += 1; tot[k, 'domanda', g[1] == u] += 1
    print(dict(tot))
