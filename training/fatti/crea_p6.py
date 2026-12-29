"""P6: esame della versione 2. Temi NUOVI scritti e congelati PRIMA di scegliere i temi di addestramento (dati_v2.py li esclude da solo, per somiglianza e per voce).
Copioni: tutte le valide (80). Porta: le prime 40 vere e 15 false valide. Nessuna scelta guardando risposte di un modello. Solo esame, mai addestramento.
domanda | voci | parole che riconoscono la frase col motivo (solo copioni)"""
import json, re, wiki, grounding as G, studio, script_ref as S
src = open('crea_p1.py').read(); exec(src[src.index('SPIEGA = re'):src.index('arts = wiki')])
T = [l.split(' | ') for l in '''Come funziona un altoparlante? | Altoparlante | bobina|membrana|magnet
Come funziona una serratura a combinazione? | Cassaforte;Lucchetto | combinazion|dischi
Come funziona un caleidoscopio? | Caleidoscopio | specch|rifless
Come funziona un metronomo? | Metronomo | pendol|peso|oscill
Come funziona una fotocopiatrice? | Fotocopiatrice;Xerografia | toner|carica|elettrost
Come funziona una stampante laser? | Stampante laser | toner|tamburo|laser
Come funziona uno schermo a cristalli liquidi? | Schermo a cristalli liquidi | cristalli|polarizz
Come funziona il touch screen? | Touch screen | tocco|capacit|resistiv
Come funziona un disco rigido? | Disco rigido | testin|magnet
Come funziona un compact disc? | Compact disc | laser|pit
Come funziona un frigorifero ad assorbimento? | Macchina frigorifera ad assorbimento | ammoniaca|assorb
Come funziona una pompa di calore? | Pompa di calore | calore|compress|evapor
Come funziona una marmitta catalitica? | Convertitore catalitico | cataliz|ossid|riduzione
Come funziona il turbocompressore? | Turbocompressore | turbina|scarico|compress
Come funziona il differenziale dell'auto? | Differenziale (meccanica) | ruot|velocit
Come funziona una chiusa? | Chiusa (ingegneria);Chiusa | livello|porte|bacino
Come funziona una funivia? | Funivia | fune|traent
Come funziona una bicicletta elettrica? | Bicicletta a pedalata assistita | motore|sensor|pedal
Come funziona un vulcano di fango? | Vulcano di fango | gas|fango|metano
Come funziona un soffione boracifero? | Soffione boracifero | vapor|sottosuolo
Come funziona una cella a combustibile? | Pila a combustibile | idrogeno|ossigeno
Come funziona la centrifuga? | Centrifuga | centrifug|densit|separ
Come funziona un autoclave? | Autoclave | vapore|pressione|steril
Come funziona la distillazione? | Distillazione | ebollizione|vapor|condens
Come funziona un ferro da stiro? | Ferro da stiro | vapore|calor|piastra
Come funziona una macchina da cucire? | Macchina per cucire | filo|ago|spoletta
Come funziona un accendino piezoelettrico? | Piezoelettricità;Accendino | cristall|pression|tension
Come funziona una bilancia elettronica? | Estensimetro;Cella di carico | deform|resist
Come funziona un respiratore da sub? | Erogatore (subacquea);Autorespiratore ad aria | pressione|erogat
Come funziona il pedale di un pianoforte? | Pianoforte | pedal|smorz
Come fa l'arpa a cambiare le note? | Arpa | pedal|corde
Come fa la zampogna a suonare senza pause? | Zampogna;Cornamusa | otre|sacca|aria
Come fa il didgeridoo a suonare senza interruzioni? | Didgeridoo;Respirazione circolare | respirazione|guance
Come fa la chiocciola a camminare sul muco? | Gastropoda;Helix pomatia | muco|bava
Come fa la medusa a muoversi? | Medusozoa;Scyphozoa;Medusa (zoologia) | contra|ombrell|spinta
Come fa il calamaro gigante a muoversi? | Architeuthis;Teuthida | sifone|getto|galleggi
Come fa la stella marina a mangiare le cozze? | Asteroidea | stomaco|valve|pedicell
Come fa il paguro a scegliere la conchiglia? | Paguroidea;Pagurus bernhardus | conchigli
Come fa lo scoiattolo volante a planare? | Pteromyini | membran|patagi
Come fa il lombrico ad aiutare il terreno? | Lumbricidae;Lumbricus terrestris;Lombrico | terren|humus|gallerie
Come fa il cane a raffreddarsi? | Termoregolazione | sudor|evapor|respir
Come fanno i corvi a usare gli attrezzi? | Corvus moneduloides;Corvus | strument|ramett|attrezz
Come fanno i pappagalli a parlare? | Psittaciformes;Siringe (zoologia) | siringe|imit|suon
Come fanno le orche a cacciare? | Orcinus orca | cacci|branco|onde
Come fa la zecca ad attaccarsi? | Ixodidae;Ixodida | rostro|ipostom|sangue
Perché le lumache escono quando piove? | Helicidae;Gastropoda terrestri | umid|secc
Perché i ricci si chiudono a palla? | Erinaceus europaeus;Erinaceinae | aculei|muscol|difes
Perché i lama sputano? | Lama glama | sput
Perché gli ippopotami stanno in acqua? | Hippopotamus amphibius | acqua|pelle|sole
Perché il tasso vive sottoterra? | Meles meles | tan
Perché i lupi ululano? | Canis lupus | ulul
Perché i pipistrelli vampiro bevono sangue? | Desmodus rotundus;Desmodontinae | sangue|saliva
Perché le farfalle monarca migrano? | Danaus plexippus | migra|fredd
Perché l'edera si arrampica sui muri? | Hedera helix | radic|avventiz
Perché i cactus hanno le spine? | Cactaceae | spin|foglie|evapor|traspir
Perché il bambù cresce così in fretta? | Bambusoideae | cresc|rizom
Perché le querce fanno le galle? | Galla (botanica) | insett|larv|uov
Perché l'aglio puzza? | Allicina;Allium sativum | allic|zolfo|solfor
Perché il caffè tiene svegli? | Caffeina | adenosin
Perché la liquirizia alza la pressione? | Glycyrrhiza glabra;Acido glicirrizico | pression|cortisol|potass
Perché la gelatina si rapprende? | Gelatina alimentare;Collagene | collagen|raffredd
Perché la maionese impazzisce? | Maionese | emulsion|olio|lecitin
Perché la panna si monta? | Panna montata;Panna | aria|grass|bolle
Perché il burro si scioglie? | Burro | grass|temperatura|fusion
Perché i formaggi hanno i buchi? | Emmental (formaggio);Emmentaler | gas|bolle|batter|anidride
Perché l'amido addensa le salse? | Amido | gelatin|acqua|granul
Come si fa il sale marino? | Salina | evapor|vasche
Come si fa l'olio d'oliva? | Olio di oliva | frang|spremit|gramol
Come si fa la porcellana? | Porcellana | caolin|cottura
Come si fa il cemento? | Cemento (materiale da costruzione);Cemento | clinker|calcare|argill
Come si fa lo zucchero dalla barbabietola? | Zucchero;Saccarosio;Beta vulgaris | estra|fettucc|sugo
Come si fa il sidro? | Sidro | ferment|mele
Perché ci si abbronza meno con la crema solare? | Crema solare | ultraviolett|UV|filtr
Perché ci viene l'orticaria? | Orticaria | istamin|mastocit
Perché ci si sloga la caviglia? | Distorsione | legament
Perché russiamo? | Russamento | vibra|palato|vie aeree
Perché ci viene il mal d'auto? | Cinetosi | equilibr|movimento|vist
Perché ci viene il mal di montagna? | Mal di montagna | ossigeno|quota|pressione
Perché i sub devono risalire piano? | Malattia da decompressione | azoto|bolle
Perché ci viene la gobba con gli anni? | Cifosi | vertebr
Perché alcuni sono mancini? | Mancinismo | emisfer|cervell|genet
Perché dormendo sogniamo? | Sogno;Sonno REM | REM|cervell
Perché alcune persone balbettano? | Balbuzie | fluen|parol|cervell|genet
Perché i capelli diventano bianchi? | Canizie;Capello | melanin|melanocit
Perché le vene varicose si gonfiano? | Varice | valvol|sangue
Perché si formano i calcoli ai reni? | Nefrolitiasi;Calcolosi renale | cristall|sali|urin
Come si forma un arco di roccia naturale? | Arco naturale | erosion|vento|acqua
Come si forma un lago vulcanico? | Lago vulcanico | crater|calder
Come si forma un canyon? | Canyon | erosion|fium
Come si forma la torba? | Torba | vegetal|decompos|acqua
Come si forma l'ambra? | Ambra | resin
Come si forma il marmo? | Marmo | metamorf|calcar
Come si forma l'opale? | Opale | silic|acqua
Come si forma l'ossidiana? | Ossidiana | lava|raffredd
Come si forma la brina? | Brina | vapor|ghiacc|sublim
Come si forma il gelicidio? | Gelicidio | piogg|gel|sotto
Come nasce una frana? | Frana | gravit|pendio|acqua
Come nasce la bora? | Bora (vento) | aria fredda|pression|cadut|discen
Perché si forma la foschia di calore, il miraggio? | Miraggio | rifraz|aria|temperatura
Perché il deserto di notte è freddo? | Deserto | nott|escursion|umid
Perché Saturno galleggerebbe sull'acqua? | Densità;Pianeta gioviano | densit
Perché Venere è il pianeta più caldo? | Venere (astronomia) | serra|anidride
Perché Nettuno è blu? | Nettuno (astronomia) | metan
Perché Io è pieno di vulcani? | Io (astronomia) | mareal|marea
Perché le pulsar lampeggiano? | Pulsar | rotazion|fasci
Perché il Sole ha le macchie? | Macchia solare | magnet|convezion
Perché Plutone non è più un pianeta? | Plutone (astronomia);Pianeta nano | orbit|pulit|definizion'''.split('\n')]
V = [l.split(' | ') for l in '''Perché i fenicotteri dormono su una zampa sola? | Phoenicopterus
Perché le iene ridono? | Crocuta crocuta
Perché i coccodrilli piangono? | Crocodylia;Lacrime di coccodrillo
Perché il narvalo ha un lungo dente? | Monodon monoceros
Perché i leoni maschi hanno la criniera? | Panthera leo
Perché gli scorpioni brillano alla luce ultravioletta? | Scorpiones
Perché la mantide mangia il maschio? | Mantis religiosa
Perché i formichieri hanno la lingua lunga? | Myrmecophaga tridactyla
Perché il dodo si è estinto? | Raphus cucullatus
Perché il panda mangia il bambù? | Ailuropoda melanoleuca
Perché gli elefanti hanno le zanne? | Zanna;Loxodonta africana
Perché la talpa è quasi cieca? | Talpa europaea
Perché le anatre hanno le penne impermeabili? | Uropigio;Anas platyrhynchos
Perché il kiwi non vola? | Apteryx
Perché le rondini tornano in primavera? | Hirundo rustica
Perché il mais ha i pennacchi? | Zea mays
Perché la vaniglia è così costosa? | Vaniglia
Perché lo zafferano costa tanto? | Crocus sativus;Zafferano
Perché l'aloe ha le foglie carnose? | Aloe vera
Perché la sequoia resiste agli incendi? | Sequoia sempervirens;Sequoiadendron giganteum
Perché il rame diventa verde? | Verderame;Rame
Perché l'argento si annerisce? | Argento
Perché l'alluminio non arrugginisce? | Alluminio
Perché il titanio è usato nelle protesi? | Titanio (elemento chimico)
Perché il Partenone fu danneggiato da un'esplosione? | Partenone
Perché il ponte di Tacoma crollò? | Ponte di Tacoma
Perché fu costruito il Vallo di Adriano? | Vallo di Adriano
Perché i Romani costruirono gli acquedotti? | Acquedotto romano
Perché Chernobyl esplose? | Disastro di Černobyl'
Perché l'Hindenburg prese fuoco? | Disastro dell'Hindenburg;LZ 129 Hindenburg
Perché Atlantide è considerata un mito? | Atlantide
Perché la Gioconda fu rubata? | Gioconda
Perché il Vaticano è uno Stato? | Città del Vaticano
Perché il Mar Rosso è molto salato? | Mar Rosso
Perché il Mar Caspio è un lago? | Mar Caspio
Perché il Lago d'Aral si è prosciugato? | Lago d'Aral
Perché l'Islanda ha tanti vulcani? | Islanda;Geologia dell'Islanda
Perché il Giappone ha tanti terremoti? | Giappone
Perché l'Antartide è un deserto? | Antartide
Perché l'ozono ci protegge? | Ozonosfera;Ozono
Perché piove spesso nella foresta pluviale? | Foresta pluviale
Perché il tuono arriva dopo il lampo? | Tuono
Perché Titano ha un'atmosfera? | Titano (astronomia)
Perché la Luna si allontana dalla Terra? | Luna
Perché Venere ruota al contrario? | Venere (astronomia)
Perché Europa ha un oceano sotto il ghiaccio? | Europa (astronomia)
Perché le lenti polarizzate riducono i riflessi? | Lente polarizzata;Polarizzatore
Perché il Prosecco ha le bollicine? | Prosecco (vino);Spumante
Perché il vino rosso è rosso? | Vino rosso;Vino
Perché il tè contiene teina? | Tè
Perché l'olio non si mescola con l'acqua? | Idrofobia (chimica);Emulsione
Perché la scossa fa contrarre i muscoli? | Folgorazione;Elettrocuzione
Perché ci vengono le vesciche? | Vescica (dermatologia);Vescicola (dermatologia)
Perché i neonati piangono? | Neonato;Pianto
Perché il fumo fa male ai polmoni? | Fumo;Broncopneumopatia cronica ostruttiva
Perché la vitamina C previene lo scorbuto? | Scorbuto
Perché le ossa rotte si saldano? | Frattura (medicina)
Perché la morfina toglie il dolore? | Morfina
Perché il violino ha quattro corde? | Violino
Perché la Polonia fu invasa nel 1939? | Campagna di Polonia'''.split('\n')]
F = [l.split(' | ') for l in '''Perché le lucertole sono mammiferi? | Lacertidae;Lacertilia
Perché i coccodrilli mangiano solo erba? | Crocodylia
Perché il panda è un felino? | Ailuropoda melanoleuca
Perché le aquile depongono le uova sottoterra? | Aquila chrysaetos
Perché il Vesuvio si trova in Sicilia? | Vesuvio
Perché Dante scrisse il Decameron? | Decameron
Perché il Rinascimento cominciò in Russia? | Rinascimento
Perché l'idrogeno è il gas più pesante? | Idrogeno
Perché il ferro è più leggero dell'alluminio? | Alluminio
Perché il Po sfocia nel Tirreno? | Po
Perché i Maya vivevano in Africa? | Maya
Perché Cleopatra era regina di Roma? | Cleopatra
Perché la Seconda guerra mondiale finì nel 1918? | Seconda guerra mondiale
Perché i pesci hanno i polmoni al posto delle branchie? | Branchia
Perché il violoncello si suona soffiando? | Violoncello
Perché l'Australia confina con la Francia? | Australia
Perché le orche sono squali? | Orcinus orca
Perché gli ippopotami vivono in Europa? | Hippopotamus amphibius
Perché la Luna brilla di luce propria? | Luna
Perché Galileo inventò il motore a scoppio? | Galileo Galilei
Perché il bambù è un albero di pino? | Bambusoideae
Perché le talpe volano? | Talpa europaea'''.split('\n')]
L = lambda f: json.load(open(f)); o = L('temi_prova.json')
prima = [t for f in ('p1_temi', 'p1b_temi', 'p3c_temi', 'p5_temi', 'par_temi', 'sei', 'maestro/domande') for t in L(f + '.json')]
seen = [t['id'] for t in prima] + [x['topic'] for x in o['short'] + o['lunghi']] + [i['topic'] for i in L('prova2.json')]; sv = {v for t in prima for v in t.get('voci', [])}
if __name__ == '__main__':
    arts = wiki.get(sorted({v for x in T + V + F for v in x[1].split(';')})); out = []; via = []
    for q, v, m in T:
        a = [(k, arts[k]) for k in v.split(';') if k in arts]; R = re.compile(m, re.I)
        if not a: via.append((q, 'manca la voce')); continue
        if [s for s in seen if S.similar(q, s)] or sv & {k for k, _ in a}: via.append((q, 'gia vista')); continue
        c = G.candidates(a); f = spiega(c, q)
        if not any(R.search(x.text) for x in f):
            g = next((x for x in c if R.search(x.text)), None)
            if not g: via.append((q, 'manca il motivo')); continue
            f = sorted(f[:9] + [g], key=lambda x: x.order)
        if len(f) < 5: via.append((q, 'pochi fatti')); continue
        out.append(dict(id=q, tipo='vera', voci=[k for k, _ in a], facts=[[x.title, x.text] for x in f]))
    print('copioni', len(out), 'buone; via:', via); json.dump(out, open('p6_temi.json', 'w'), ensure_ascii=False, indent=0)
    P = []; usate = {v for t in out for v in t['voci']}
    for kind, X, n in (('vera', V, 40), ('falsa', F, 15)):
        k = 0
        for q, v in X:
            a = [(x, arts[x]) for x in v.split(';') if x in arts]; f = spiega(G.candidates(a), q) if a else []
            no = 'voce assente' if not a else 'gia visto' if any(S.similar(q, s) for s in seen) or kind == 'vera' and sv & {x for x, _ in a} else 'pochi fatti' if len(f) < 5 else ''
            if no: print('fuori:', q, no); continue
            P.append(dict(id=q, tipo=kind, voci=[x for x, _ in a], facts=[[x.title, x.text] for x in f])); k += 1
        print(kind, k)
    json.dump(P, open('p6_porta_grezza.json', 'w'), ensure_ascii=False, indent=0)   # da leggere: una vera la cui premessa non sta nelle frasi va tolta prima di vedere risposte
