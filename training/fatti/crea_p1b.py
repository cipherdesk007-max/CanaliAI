"""P1b e P3b: 30 domande vere e 12 premesse false NUOVE, scritte e congelate PRIMA di generare. Stessa scelta dei fatti di crea_p1.py. Solo esame, mai addestramento."""
import json, re, sys, wiki, grounding as G, studio, script_ref as S
src = open('crea_p1.py').read(); exec(src[src.index('SPIEGA = re'):src.index('arts = wiki')])   # la stessa regola di scelta, non una copia
T = [l.split(' | ') for l in '''Come fa una lucciola a illuminarsi? | Lampyridae;Bioluminescenza | luciferina
Come funziona un forno a microonde? | Forno a microonde | molecole eccitate
Come si forma la grandine? | Grandine | correnti non riescono più
Come funziona una lampadina a LED? | LED | elettroni e lacune
Come funziona un ascensore? | Ascensore | attrito sulla puleggia
Perché le api fanno il miele? | Miele;Apis mellifera | scorta|riserv|scorte|disidratazione
Come nasce un atollo? | Atollo | vulcanic
Come funziona un motore a combustione? | Motore a combustione interna | spostamento dei pistoni
Come funziona una bussola? | Bussola | ago magnetizzato
Perché la cipolla fa piangere? | Allium cepa | fattore lacrimogeno
Come funziona un termometro a mercurio? | Termometro | variazione di volume del mercurio
Perché il pinguino imperatore si stringe in gruppo? | Aptenodytes forsteri | testuggin
Come fa una diga a resistere all'acqua? | Diga | grazie al proprio peso|scarica sulle sponde
Perché l'aurora polare è verde? | Aurora polare | ossigeno atomico
Come funziona un sismometro? | Sismometro | massa inerziale|relativo alla massa|massa M
Perché un miope vede sfocato da lontano? | Miopia | davanti alla retina
Perché gli aerei lasciano scie bianche? | Scia di condensazione | rapida condensazione
Come fa il latte a diventare yogurt? | Yogurt | acido lattico
Come funziona una penna a sfera? | Penna a sfera | rotolament
Come funziona una cerniera lampo? | Cerniera lampo | percorso ad Y
Perché il popcorn scoppia? | Popcorn | alta pressione interna
Come funziona un faro? | Faro;Lente di Fresnel | sistema di lenti
Perché il lago Hillier è rosa? | Lago Hillier | micro-alga
Come funziona l'autovelox? | Autovelox | due fotocellule
Perché le mucche ruminano? | Ruminazione;Ruminantia | stoccare rapidamente
Come si forma un geode? | Geode | raffreddamento non omogeneo
Come fa il girasole a seguire il Sole? | Helianthus annuus | crescita asimmetrica
Perché il Canale di Panama ha le chiuse? | Canale di Panama | dislivello è dovuto
Come fa il velcro ad attaccarsi? | Velcro | minuscoli uncini
Perché si formano le maree? | Marea | gravitazional|forza di marea'''.split('\n')]
X = [l.split(' | ') for l in '''Perché l'Everest si trova in Africa? | Everest
Come fecero i Romani a costruire Machu Picchu? | Machu Picchu
Perché i ragni sono insetti? | Araneae
Perché i topi vanno matti per il formaggio? | Mus musculus
Perché i lemming si suicidano in massa? | Lemmini
Perché gli squali non si ammalano mai di tumore? | Selachimorpha
Perché il Titanic fu affondato da un siluro? | RMS Titanic
Perché Venere è il pianeta più freddo? | Venere (astronomia)
Perché la Torre Eiffel è fatta di alluminio? | Torre Eiffel
Perché Colombo fu l'unico a credere che la Terra fosse rotonda? | Cristoforo Colombo
Perché Edison inventò per primo la lampadina? | Lampada a incandescenza;Thomas Edison
Perché Nerone suonava la lira mentre Roma bruciava? | Nerone;Grande incendio di Roma'''.split('\n')]
p1 = json.load(open('p1_temi.json')); o = json.load(open('temi_prova.json')); seen = [x['topic'] for x in o['short'] + o['lunghi']] + [i['topic'] for i in json.load(open('prova2.json'))] + [t['id'] for t in p1 + json.load(open('sei.json'))]
sv = {v for t in p1 for v in t['voci']}; studi = [x['topic'] for x in studio.temi()]
arts = wiki.get(sorted({v for x in T + X for v in x[1].split(';')})); out = []; CONTO = []
for kind, L in (('vera', T), ('falsa', X)):
    for q, v, *m in L:
        a = [(k, arts[k]) for k in v.split(';') if k in arts]; c = G.candidates(a); f = spiega(c, q)
        if [s for s in seen if S.similar(q, s)] or sv & {k for k, _ in a}: print('GIA VISTO', q)
        if [s for s in studi if S.similar(q, s)]: print('nei testi scritti a mano (non usati per addestrare)', q)
        if m:
            R = re.compile('|'.join(m), re.I); ok = [R.search(' '.join(x.text for x in y)) is not None for y in (G.pick(c, q, '', ()), f, c)]; CONTO.append(ok)
            if not ok[1]:
                g = next((x for x in c if R.search(x.text)), None); print('MOTIVO', 'aggiunto a mano' if g else 'ASSENTE', q)
                if g: f = sorted(f[:9] + [g], key=lambda x: x.order)
        if len(f) < 4: print('POCHI FATTI', q, len(a), len(f))
        out.append(dict(id=q, tipo=kind, voci=[k for k, _ in a], facts=[[x.title, x.text] for x in f]))
json.dump(out, open('p1b_temi.json', 'w'), ensure_ascii=False, indent=0); print(len(out))
print('motivo trovato: oggi %d, regola nuova %d, presente nella voce %d, su %d' % (*[sum(x[k] for x in CONTO) for k in range(3)], len(CONTO)))
