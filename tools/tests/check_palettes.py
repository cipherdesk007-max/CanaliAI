"""I colori dei look in Models.swift e il numero di varianti in looks.json devono coincidere con looks.js."""
import json, os, re, sys
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../CanaliAI/')
js = open(R + 'Resources/Scene/lib/looks.js').read(); sw = open(R + 'Models/Models.swift').read()
rules = json.load(open(R + 'Resources/Rules/looks.json'))['looks']; bad = 0
for l in rules:
    b = js[js.index(f'\n  {l}: {{'):]; b = b[b.index('variants: ['):b.index('\n    ],')]
    a = re.findall(r"bg: '(#\w+)'.*?\ba: '(#\w+)'.*?\bb: '(#\w+)'", b)
    s = re.findall(r'bg: "(#\w+)", a: "(#\w+)", b: "(#\w+)"', re.search(r'case \.' + l + r': \[Palette(.*)', sw).group(1))
    if [x[0] for x in a] != [x[0] for x in s]: print('nota: sfondo diverso (serve solo alla miniatura)', l)
    if [x[1:] for x in a] != [x[1:] for x in s] or len(a) != rules[l]['variants']: bad += 1; print('KO colori', l, a, s)
print('colori dei look:', 'KO' if bad else 'uguali in Swift, looks.js e looks.json'); sys.exit(1 if bad else 0)
