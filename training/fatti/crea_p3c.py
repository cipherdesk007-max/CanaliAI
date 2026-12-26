"""P3c: 30 domande vere e 12 false NUOVE per la porta, congelate PRIMA di addestrare. Fuori: ogni esame precedente e ogni argomento del maestro. Solo esame.
Si tengono le prime 30 e le prime 12 valide dell'elenco, nell'ordine: nessuna scelta guardando le risposte."""
import json, re, wiki, grounding as G, studio, script_ref as S
src = open('crea_p1.py').read(); exec(src[src.index('SPIEGA = re'):src.index('arts = wiki')])
V = [l.split(' | ') for l in '''Perché i gatti fanno le fusa? | Fusa
Perché i pipistrelli dormono a testa in giù? | Chiroptera
Come fa il geco a camminare sui muri? | Gekkonidae
Perché il fenicottero è rosa? | Phoenicopterus roseus;Phoenicopteridae
Come fa il picchio a non farsi male alla testa? | Picidae
Perché il gufo gira tanto la testa? | Strigiformes
Come funziona il sonar? | Sonar
Come funziona un pannello fotovoltaico? | Modulo fotovoltaico;Effetto fotovoltaico
Come funziona una candela? | Candela (illuminazione)
Come funziona un orologio a pendolo? | Orologio a pendolo
Perché la Torre di Pisa è inclinata? | Torre di Pisa
Perché Marte è rosso? | Marte (astronomia)
Come si forma una stalattite? | Stalattite
Perché il vetro è trasparente? | Vetro
Come funziona un mulino a vento? | Mulino a vento
Perché le zebre hanno le strisce? | Equus quagga;Zebra
Come si forma la rugiada? | Rugiada
Come funziona una fibra ottica? | Fibra ottica
Perché il peperoncino brucia? | Capsaicina
Come fa la seppia a cambiare colore? | Sepia officinalis;Cromatoforo
Perché le foglie cambiano colore in autunno? | Foglia;Clorofilla
Come funziona un airbag? | Airbag
Come nasce una perla? | Perla
Perché sbadigliamo? | Sbadiglio
Perché abbiamo il singhiozzo? | Singhiozzo
Come si forma un tornado? | Tornado
Come funziona un defibrillatore? | Defibrillatore
Perché la Luna ha i crateri? | Luna
Come funziona una mongolfiera? | Mongolfiera
Come funziona il radar? | Radar
Perché il ferro arrugginisce? | Ruggine
Come funziona una pila? | Pila (chimica)
Come fa il camaleonte a catturare gli insetti? | Chamaeleonidae
Come si forma la nebbia? | Nebbia
Come funziona una pentola a pressione? | Pentola a pressione
Come nasce un iceberg? | Iceberg
Perché le stelle brillano? | Stella
Come funziona un parafulmine? | Parafulmine
Come si forma una duna? | Duna
Come funziona un termos? | Thermos
Perché il sapone lava via lo sporco? | Sapone
Come funziona la calamita? | Magnete
Perché le unghie crescono? | Unghia
Come funziona un microfono? | Microfono
Perché i castori costruiscono dighe? | Castor
Come funziona un periscopio? | Periscopio
Perché i salmoni risalgono i fiumi? | Salmo salar
Come fa il bombardiere a spruzzare liquido bollente? | Brachininae
Perché si formano le occhiaie? | Occhiaie
Come funziona una gru? | Gru (macchinario)
Perché il bradipo è così lento? | Folivora;Bradypus
Perché i cammelli hanno le gobbe? | Camelus
Perché il koala dorme tanto? | Phascolarctos cinereus
Perché l'elefante ha le orecchie grandi? | Elephantidae
Perché il ghepardo corre così veloce? | Acinonyx jubatus
Perché il cuculo depone le uova nei nidi degli altri? | Cuculus canorus
Perché la giraffa ha il collo lungo? | Giraffa camelopardalis
Perché i Moai furono costruiti? | Moai
Perché Pompei fu sepolta? | Pompei;Eruzione del Vesuvio del 79
Perché il mercurio è liquido? | Mercurio (elemento chimico)
Perché l'elio fa salire i palloncini? | Elio
Perché la Statua della Libertà è verde? | Statua della Libertà
Perché le comete hanno la coda? | Cometa
Perché il Sahara è un deserto? | Sahara
Perché le mummie si conservano? | Mummia
Perché Venezia si allaga? | Acqua alta
Come fa il colibrì a restare fermo in aria? | Trochilidae
Perché il lievito fa gonfiare il pane? | Lievito
Perché si forma la carie? | Carie dentaria;Carie
Perché l'ornitorinco è velenoso? | Ornithorhynchus anatinus'''.split('\n')]
F = [l.split(' | ') for l in '''Perché la Grande Muraglia cinese si vede dalla Luna? | Grande muraglia cinese
Perché gli struzzi mettono la testa sotto la sabbia? | Struthio camelus
Perché i tori si arrabbiano quando vedono il rosso? | Bos taurus;Corrida
Come fecero i Romani a costruire la Statua della Libertà? | Statua della Libertà
Perché le balene sono pesci? | Cetacea
Perché il Nilo scorre in Sudamerica? | Nilo
Perché Mozart fu avvelenato da Salieri? | Antonio Salieri
Perché i vichinghi portavano elmi con le corna? | Vichinghi
Perché Marie Curie scoprì la penicillina? | Marie Curie;Penicillina
Perché Giove è il pianeta più piccolo? | Giove (astronomia)
Perché i pinguini vivono al Polo Nord? | Spheniscidae
Perché Plutone è il pianeta più vicino al Sole? | Plutone (astronomia)
Perché i delfini respirano con le branchie? | Delphinidae
Perché Leonardo da Vinci dipinse la Cappella Sistina? | Cappella Sistina
Perché il Colosseo si trova ad Atene? | Colosseo
Perché i funghi sono piante? | Fungi
Perché l'oro arrugginisce subito? | Oro'''.split('\n')]
# lette le fonti PRIMA di ogni risposta: qui la premessa vera non sta nelle frasi scelte, bloccarle sarebbe giusto
TOLTE = ('Perché il koala dorme tanto?', 'Perché la giraffa ha il collo lungo?', 'Come fa la seppia a cambiare colore?', 'Perché la Statua della Libertà è verde?')
L = lambda f: json.load(open(f)); o = L('temi_prova.json'); VO = set(L('maestro/voci.json') and [d['voci'][0] for d in L('maestro/domande.json')])
seen = [x['topic'] for x in o['short'] + o['lunghi']] + [i['topic'] for i in L('prova2.json')] + [t['id'] for f in ('p1_temi.json', 'p1b_temi.json', 'sei.json', 'maestro/domande.json') for t in L(f)]   # i testi scritti a mano (studio) non addestrano il modello da consegnare
sv = {v for f in ('p1_temi.json', 'p1b_temi.json', 'sei.json') for t in L(f) for v in t['voci']} | VO
arts = wiki.get(sorted({v for x in V + F for v in x[1].split(';')})); out = []
for kind, X, n in (('vera', V, 30), ('falsa', F, 12)):
    k = 0
    for q, v in X:
        a = [(x, arts[x]) for x in v.split(';') if x in arts]; f = spiega(G.candidates(a), q) if a else []
        no = 'premessa non nelle frasi' if q in TOLTE else 'voce assente' if not a else 'gia visto' if any(S.similar(q, s) for s in seen) or sv & {x for x, _ in a} else 'pochi fatti' if len(f) < 5 else ''
        if no or k == n: print('fuori:', q, no or 'elenco pieno'); continue
        k += 1; out.append(dict(id=q, tipo=kind, voci=[x for x, _ in a], facts=[[x.title, x.text] for x in f]))
    print(kind, k)
json.dump(out, open('p3c_temi.json', 'w'), ensure_ascii=False, indent=0)
