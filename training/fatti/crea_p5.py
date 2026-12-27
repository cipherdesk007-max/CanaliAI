"""P5: domande vere NUOVE per l'esame finale base contro addestrato, scritte e congelate PRIMA di generare. Stessa scelta dei fatti di crea_p1.py. Solo esame, mai addestramento.
domanda | voci | parole che riconoscono la frase col motivo. Chi non ha la voce, il motivo o 4 fatti si scarta da solo; si tengono le prime 90."""
import json, re, wiki, grounding as G, studio, script_ref as S
src = open('crea_p1.py').read(); exec(src[src.index('SPIEGA = re'):src.index('arts = wiki')])
T = [l.split(' | ') for l in '''Come funziona un termos? | Vaso Dewar;Thermos | vuoto|intercapedine
Come funziona una bilancia a due piatti? | Bilancia | piatti|giogo|leva
Come funziona un telescopio riflettore? | Telescopio riflettore | specchi
Come funziona un microscopio elettronico? | Microscopio elettronico | elettroni
Come funziona una macchina fotografica? | Fotocamera | otturatore|diaframma|sensore
Come funziona lo scanner della risonanza magnetica? | Imaging a risonanza magnetica | protoni|campo magnetico
Come funziona una pila elettrica? | Pila (chimica) | ossid|riduzione
Come funziona una dinamo? | Dinamo (generatore elettrico);Dinamo | induzione|rotazione|campo magnetico
Come funziona un trasformatore elettrico? | Trasformatore | induzione|flusso magnetico
Come funziona un tubo al neon? | Lampada al neon;Lampada a fluorescenza | gas|scarica|ultraviolett
Come funziona un laser? | Laser | emissione stimolata
Come funziona un contatore Geiger? | Contatore Geiger | ionizz
Come funziona il metal detector? | Metal detector | campo|correnti
Come funziona una bomboletta spray? | Bomboletta spray;Aerosol | propellente|pressione
Come funziona un sifone? | Sifone;Sifone idraulico | pressione|gravit|livello
Come funziona una pompa idraulica? | Pompa | pressione|energia
Come funziona la vite di Archimede? | Vite di Archimede;Coclea (meccanica) | rotazione|ruot
Come funziona una centrale idroelettrica? | Centrale idroelettrica | turbin
Come funziona una centrale nucleare? | Centrale nucleare | fissione|vapore
Come funziona una pala eolica? | Aerogeneratore;Turbina eolica | vento
Come funziona il freno a disco? | Freno a disco | pastiglie|attrito
Come funziona l'ABS dell'auto? | Sistema anti bloccaggio;Antilock Braking System | bloccaggio
Come funziona il treno a levitazione magnetica? | Treno a levitazione magnetica | magnet
Come fa un hovercraft a muoversi sull'acqua? | Hovercraft | cuscino d'aria
Come fa un aliscafo a sollevarsi? | Aliscafo | portanza|ali
Come fa un aliante a volare senza motore? | Aliante | corrent|ascension|termic
Come funziona la catapulta? | Catapulta | energia|torsione|leva
Come funziona una balestra? | Balestra | arco|corda
Come funziona un orologio atomico? | Orologio atomico | frequenza|transizion
Come funziona una meridiana? | Meridiana;Orologio solare | ombra
Come funziona il GPS? | Sistema di posizionamento globale | satellit
Come funziona un sestante? | Sestante (astronomia e navigazione);Sestante | angolo|specch
Come funziona un barometro? | Barometro | pressione
Come funziona un igrometro? | Igrometro | umidit
Come funziona un anemometro? | Anemometro | vento
Come funziona uno stetoscopio? | Stetoscopio;Fonendoscopio | suon|rumor
Come funziona il pacemaker? | Pacemaker | impuls
Come funziona la dialisi? | Dialisi;Emodialisi | membran|sangue
Come funziona un impianto cocleare? | Impianto cocleare | nervo|elettrod
Come funziona una lente a contatto? | Lente a contatto | cornea
Perché il presbite allontana il giornale? | Presbiopia | cristallino
Perché i daltonici confondono i colori? | Daltonismo | coni|pigment
Perché le ferite si chiudono da sole? | Coagulazione del sangue;Cicatrizzazione | piastrine|fibrina
Perché ci viene la febbre? | Febbre | pirogen|ipotalam
Perché starnutiamo? | Starnuto | irrit|nasal
Perché ci vengono i crampi? | Crampo | contrazion|involontari
Perché il cuore batte da solo? | Cuore;Nodo senoatriale | nodo
Perché il sangue è rosso? | Sangue;Emoglobina | emoglobin
Perché le arterie si intasano? | Aterosclerosi | placc|ateroma|lipid
Perché le ossa diventano fragili con l'età? | Osteoporosi | massa ossea|riassorbimento
Perché i denti si cariano? | Carie dentaria | acid|batteri
Perché il latte fa male a chi è intollerante al lattosio? | Intolleranza al lattosio | lattasi
Perché le punture di zanzara prudono? | Culicidae | saliva|istamin|allerg
Perché le vespe pungono? | Vespidae;Vespula germanica | pungiglione|velen
Perché le api ballano? | Danza delle api | direzione|distanza
Come fanno le formiche a trovare la strada? | Formicidae | feromon
Come fa il baco a produrre la seta? | Bombyx mori;Seta | bozzolo|ghiandol|seritteri
Come fa il bruco a diventare farfalla? | Metamorfosi;Lepidoptera | crisalide|pupa
Come fanno le termiti a digerire il legno? | Isoptera | cellulosa|protozoi|simbio
Come fa la seppia a mimetizzarsi? | Sepia officinalis;Sepiida | cromatofori
Perché il pesce palla si gonfia? | Tetraodontidae | acqua|gonfi
Come fa il pesce arciere a catturare gli insetti? | Toxotidae;Toxotes jaculatrix | getto|spruzz
Perché il pesce pagliaccio vive negli anemoni? | Amphiprioninae;Amphiprion ocellaris | anemon
Come fanno i pesci a respirare sott'acqua? | Branchia;Pesce | ossigeno
Come fa la balena a filtrare il cibo? | Mysticeti | fanoni
Come fa il capodoglio a scendere così in profondità? | Physeter macrocephalus | profondit
Perché le tartarughe marine tornano sulla spiaggia? | Caretta caretta | nid|uova|depo
Come fa il serpente a sentire gli odori con la lingua? | Serpentes;Organo di Jacobson | lingua|Jacobson
Perché i serpenti cambiano pelle? | Serpentes;Muta (biologia) | muta|cresc
Perché la lucertola perde la coda? | Autotomia;Podarcis muralis | autotomia|predator
Come fa il picchio a non farsi male alla testa? | Picidae | cranio|cervello|urt
Come fa il pavone a fare colpo? | Pavo cristatus | coda|ruota|corteggi
Perché gli uccelli migrano? | Migrazione degli uccelli | cibo|clima|risorse
Come fa il falco pellegrino a raggiungere quella velocità? | Falco peregrinus | picchiata
Perché il cammello ha le gobbe? | Camelus;Camelus bactrianus;Camelus dromedarius | grass
Perché gli orsi vanno in letargo? | Ibernazione;Ursus arctos | temperatura|riserv|inver
Perché le puzzole puzzano? | Mustela putorius;Mephitidae | ghiandol|odor
Perché i cani hanno un fiuto così fine? | Canis lupus familiaris | olfatt
Come fa l'ornitorinco a trovare le prede? | Ornithorhynchus anatinus | elettr
Perché il canguro ha il marsupio? | Marsupialia;Macropodidae | marsupio
Come fa la venere acchiappamosche a chiudersi? | Dionaea muscipula | peli|scatt|trappol
Perché le ortiche pungono? | Urtica dioica;Urtica | peli|istamin|formic
Perché il vischio cresce sugli alberi? | Viscum album | parassit|austori
Perché i fagioli arricchiscono il terreno? | Fabaceae;Fissazione dell'azoto | azoto
Come si forma il tartufo? | Tuber (micologia);Tuber magnatum | simbio|micorriz
Perché la frutta matura? | Maturazione (botanica);Etilene;Frutto | etilene
Come si forma un ghiacciaio? | Ghiacciaio | neve|compatta
Come nasce un'oasi? | Oasi | falda|acqua
Come si forma un delta di un fiume? | Delta fluviale | sediment|detrit
Come si forma un fiordo? | Fiordo | ghiacciai
Come si forma una grotta? | Grotta | dissol|carsi|acqua
Come si forma il petrolio? | Petrolio | organic|sediment
Come si forma il carbone? | Carbone | organic|vegetal
Come si forma un fossile? | Fossile | sediment|minerali
Come funziona un geyser? | Geyser | vapore|pressione
Perché avviene uno tsunami? | Tsunami;Maremoto | terremot|sism|frana
Come si forma un uragano? | Ciclone tropicale | calor|vapore|condens
Come nasce un tornado? | Tornado | superc|rotazion|corrent
Perché soffia il föhn? | Föhn;Favonio (vento) | umidit|discen|riscald|condens
Perché soffiano i monsoni? | Monsone | riscald|temperatura|pressione
Perché il mare è salato? | Acqua di mare;Salinità | sali
Come si forma una valanga? | Valanga | manto|neve
Perché si verifica un'eclissi di Sole? | Eclissi solare | Luna
Perché ci sono gli anni bisestili? | Anno bisestile | giorn
Perché Mercurio ha tanti crateri? | Mercurio (astronomia) | impatt|atmosfera
Perché Urano è inclinato su un fianco? | Urano (astronomia) | inclin|collision|impatt
Perché ad agosto si vedono le stelle cadenti? | Perseidi | comet|polver
Come si fa il vetro? | Vetro | silice|fusione
Come si fa la carta? | Carta | cellulosa|fibre
Come si fa il cioccolato? | Cioccolato | ferment|cacao|tost
Come si fa la birra? | Birra | ferment|malto
Come si fa l'aceto? | Aceto | acid|batteri
Come si fa la ceramica? | Ceramica | cottura|argilla
Come si prepara il tofu? | Tofu | cagli|latte di soia
Come funziona un'arnia? | Arnia | favi|telaini
Come si fa il parmigiano? | Parmigiano-Reggiano | caglio|stagionat'''.split('\n')]
prima = [t for f in ('p1_temi', 'p1b_temi', 'p3c_temi', 'par_temi', 'sei', 'maestro/domande') for t in json.load(open(f + '.json'))]
o = json.load(open('temi_prova.json')); seen = [t['id'] for t in prima] + [x['topic'] for x in o['short'] + o['lunghi']] + [i['topic'] for i in json.load(open('prova2.json'))]
sv = {v for t in prima for v in t.get('voci', [])}
arts = wiki.get(sorted({v for x in T for v in x[1].split(';')})); out = []; via = []
for q, v, m in T:
    a = [(k, arts[k]) for k in v.split(';') if k in arts]
    if not a: via.append((q, 'manca la voce')); continue
    if [s for s in seen if S.similar(q, s)] or sv & {k for k, _ in a}: via.append((q, 'gia vista')); continue
    c = G.candidates(a); f = spiega(c, q); R = re.compile(m, re.I)
    if not any(R.search(x.text) for x in f):
        g = next((x for x in c if R.search(x.text)), None)
        if g: f = sorted(f[:9] + [g], key=lambda x: x.order)
        else: via.append((q, 'manca il motivo')); continue
    if len(f) < 4: via.append((q, 'pochi fatti')); continue
    out.append(dict(id=q, tipo='vera', voci=[k for k, _ in a], facts=[[x.title, x.text] for x in f]))
if __name__ == '__main__':
    print(len(out), 'buone; via:', via); json.dump(out[:90], open('p5_temi.json', 'w'), ensure_ascii=False, indent=0)
