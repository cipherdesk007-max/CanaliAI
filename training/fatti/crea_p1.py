"""P1 e P3 del progetto: temi e fonti CONGELATI prima di generare. 30 domande vere (15 scienza, 15 luoghi/come funziona) + 12 premesse false, ognuna con i fatti della voce giusta."""
import json, re, wiki, grounding as G, studio, script_ref as S
# domanda | voci | parole che riconoscono la frase col MOTIVO (scritte leggendo la voce, prima di generare)
T = [l.split(' | ') for l in '''Perché il ghiaccio galleggia sull'acqua? | Ghiaccio | densità che è circa
Perché i camaleonti cambiano colore? | Chamaeleonidae | strati di cellule
Come fa un geco a camminare sul soffitto? | Gekkonidae | setae|lamellae
Perché le meduse pungono? | Medusa (zoologia) | cnidociti|paralizzare
Come si forma una perla? | Perla | corpo estraneo
Perché la Luna ci mostra sempre la stessa faccia? | Rotazione sincrona;Luna | periodo di rotazione .*periodo orbitale
Come nasce un diamante? | Diamante | altissima pressione
Perché una calamita attira il ferro? | Magnete;Ferromagnetismo | elettroni spaiati|orientat
Come si forma un fiocco di neve? | Neve;Fiocco di neve | accrezione|aggregazione
Perché i coralli sbiancano? | Sbiancamento dei coralli | simbiosi|stress
Come fanno le anguille elettriche a dare la scossa? | Electrophorus electricus;Electrophorus | elettrociti|elettroplacche
Perché le bolle di sapone sono colorate? | Bolla di sapone | sottigliezza del film|interferenza
Come si forma una stalattite? | Stalattite | bicarbonato di calcio
Perché la pelle si abbronza? | Abbronzatura | rilascio del pigmento
Come fa un ragno a costruire la tela? | Ragnatela | vento|si lancer|intrecciando
Perché si formano le dune? | Duna | modellato dall'azione dei venti
Perché le cicale cantano? | Cicadidae;Cicala | permette al maschio|richiam|accoppia
Come funziona una serratura a cilindro? | Serratura | molle e pistoncini
Come sta in piedi un ponte sospeso? | Ponte sospeso | appeso per mezzo di cavi
Come funziona un airbag? | Airbag | piccola esplosione
Perché i Paesi Bassi non finiscono sott'acqua? | Polder;Piano Delta | recintata da argini|pompe idrovore|dighe
Come funziona un estintore? | Estintore | per effetto della pressione interna
Come fa un sottomarino a scendere e risalire? | Sottomarino | casse di zavorra
Come funziona la pentola a pressione? | Pentola a pressione | bloccare più o meno|punto di ebollizione
Come funziona un orologio a pendolo? | Orologio a pendolo | scappamento cede un impulso
Perché il Mar Morto fa galleggiare? | Mar Morto | elevata salinità
Come vola una mongolfiera? | Mongolfiera | meno densa
Come vola un elicottero? | Elicottero | portanza
Come funziona un paracadute? | Paracadute | resistenza|rallent|frena
Come funziona un parafulmine? | Parafulmine | collegato a terra'''.split('\n')]
# premesse false: la voce dice il contrario oppure non lo dice affatto
X = [l.split(' | ') for l in '''Perché la Grande Muraglia si vede dalla Luna? | Grande muraglia cinese
Perché i tori si infuriano con il rosso? | Corrida
Perché usiamo solo il 10% del cervello? | Cervello
Perché Napoleone era bassissimo? | Napoleone Bonaparte
Perché i fulmini non cadono mai due volte nello stesso punto? | Fulmine
Perché i pipistrelli sono ciechi? | Chiroptera
Come fece Einstein a essere bocciato in matematica? | Albert Einstein
Perché i vichinghi portavano elmi con le corna? | Vichinghi;Norreni
Perché gli struzzi nascondono la testa nella sabbia? | Struthio camelus
Perché i pesci rossi hanno una memoria di tre secondi? | Carassius auratus
Come fece Marco Polo a portare la pasta in Italia? | Pasta;Marco Polo
Perché il Sole gira intorno alla Terra? | Sistema solare;Sole'''.split('\n')]
seen = [x['topic'] for x in studio.temi()]; o = json.load(open('temi_prova.json')); seen += [x['topic'] for x in o['short'] + o['lunghi']] + [i['topic'] for i in json.load(open('prova2.json'))]
SPIEGA = re.compile(r"perch[eé]\b|a causa|grazie a|dovut|quindi|in modo (?:che|da)|per effetto|permett|consent|provoc|pertanto|di conseguenza|poich[eé]|si form|avviene|quando", re.I)
def spiega(c, q, n=10):
    """Cinque fatti scelti come oggi + i piu' vicini alla domanda fra le frasi che dicono un perche' o un come."""
    kw = G.keywords(q); hit = lambda f: sum(any(S.same_word(k, w) for w in S.content(f.text + ' ' + f.title)) for k in kw)
    why = sorted((f for f in c if SPIEGA.search(f.text)), key=lambda f: -(hit(f) + 0.5 * len(SPIEGA.findall(f.text))))
    out = G.pick(c, q, '', ())[:5]
    for f in why:
        if len(out) >= n: break
        if f not in out and all(G.jaccard(S.content(f.text), S.content(g.text)) < 0.6 for g in out): out.append(f)
    return sorted(out, key=lambda f: f.order)
arts = wiki.get(sorted({v for x in T + X for v in x[1].split(';')})); out = []; CONTO = []
for kind, L in (('vera', T), ('falsa', X)):
    for q, v, *m in L:
        a = [(k, arts[k]) for k in v.split(';') if k in arts]; near = [s for s in seen if S.similar(q, s)]
        c = G.candidates(a); f = spiega(c, q)
        if m:
            R = re.compile('|'.join(m), re.I); ok = [R.search(' '.join(x.text for x in y)) is not None for y in (G.pick(c, q, '', ()), f, c)]; CONTO.append(ok)
            if not ok[1]:   # il motivo c'e' nella voce ma non e' stato scelto: per P1 si aggiunge a mano (la prova misura la scrittura, non la ricerca)
                g = next((x for x in c if R.search(x.text)), None); print('MOTIVO', 'aggiunto a mano' if g else 'ASSENTE', q)
                if g: f = sorted(f[:9] + [g], key=lambda x: x.order)
        if len(f) < 4: print('POCHI FATTI', q, len(a), len(f))
        if near: print('GIA VISTO', q, near[:1])
        out.append(dict(id=q, tipo=kind, voci=[k for k, _ in a], facts=[[x.title, x.text] for x in f]))
json.dump(out, open('p1_temi.json', 'w'), ensure_ascii=False, indent=0); print(len(out))
print('motivo trovato: oggi %d, regola nuova %d, presente nella voce %d, su %d' % (*[sum(x[k] for x in CONTO) for k in range(3)], len(CONTO)))
