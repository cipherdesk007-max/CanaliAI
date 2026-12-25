# L'AI che sa fare questo lavoro

> **Rivisto il 25/12/2026 dopo la critica.** Cambiati: tempi (un solo bilancio, uguale a `chip.md` e `PROGETTO.md`), formato dell'atto, lettura di P3D-Bench, soglia della prova P1, stato dei voti ai modelli.

Studio del 25/12/2026. Nessun codice modificato. Prove e tabelle in `progetto/prove-ai/`.
Stato di ogni affermazione: **MISURATO** (come), **LETTO** (dove), **IPOTESI** (come verificarla).

Limiti dello studio, subito:
- I due Short di riferimento non sono stati visti: solo titolo e 4 immagini a testa (alcune ripetute). Ritmo, voce e montaggio restano ignoti.
- Il sito arXiv qui e' bloccato. Due articoli (3DCodeBench, P3D-Bench) li ho letti dalla copia gia' presente in `scrive/`; gli altri solo tramite la ricerca web, cioe' riassunti e brani: sono segnati **LETTO (riassunto)** e vanno aperti prima di fidarsi dei decimali.
- Nessun modello e' stato fatto girare per questo rapporto (macchina carica). Nessuna velocita' e' misurata sull'iPhone.

---

## 1. Conclusione in una pagina

1. **Il difetto principale non e' il modello: e' che nessuno gli chiede cosa deve SUCCEDERE nell'immagine.** Il copione si scrive senza sapere cosa si puo' mostrare; il Regista riceve frasi gia' chiuse e sceglie fra 5 stili e 6 forme astratte; l'oggetto vero lo sceglie una ricerca di parole. Cambiare modello lasciando questo giro non porta al livello degli esempi.
2. **La ricerca di parole sbaglia spesso.** Su 60 frasi estratte a caso da copioni buoni, tolte le 12 di invito: oggetto giusto 18 su 48, sbagliato 21, nessuno 9 (**MISURATO**, un solo lettore). "Sicurezza disarmante" mostra un lucchetto, "suona giusto" una nota musicale.
3. **Unita' di lavoro nuova: la SCHEDA D'ATTO**, cioe' frase + fatto + evento visibile (prima, dopo) + misura, scritte insieme. Una frase senza evento non passa.
4. **Il modello decide che cosa mostrare e perche'; il codice calcola dove, quanto e come.** Persino i modelli di punta azzeccano il significato (circa 0,8) ma non la geometria (circa 0,35), e solo meta' dei pezzi negli assemblaggi (**LETTO**, P3D-Bench). Un 4B non fara' meglio: misure, scale, righelli, etichette e camere devono essere conti.
5. **Modello principale: Qwen3.5 4B a 4 bit, non Bonsai 9B.** Ragione controllabile nel codice: si puo' addestrare, mentre il 9B ternario rifiuta gli adattatori (LETTO, `HadamardQuantizedLinear`/`LoRABase`); in piu' pesa meno (2,37 contro 2,56 GB). I voti (3,35 contro 3,06) **non contano**: sono RIFERITI, senza i testi, i giudici e la scala. Li rifa' P5.
6. **Il rifiuto delle domande trappola va tolto al modello**: 0 su 6 significa che la vera capacita', al 95%, sta sotto il 39%. Lo fa una porta di codice sulle fonti.
7. **Si addestra dopo, non prima**: prima scheda, controlli ed esame; poi 150, 500, 1.500 esempi, fermandosi quando la curva si appiattisce. Oggi sono 109 e insegnano proprio cio' che va tolto (nodo astratto nel 63% delle scene, invito finale nel 100% dei copioni).
8. **L'esame attuale (3 video, solo forma) non vede il problema.** Ne serve uno su fatti, spiegazione, scena e voto cieco umano.

---

## 2. Cosa chiede oggi l'app, passo per passo

Fonte: `v3-uno/CanaliAI/Agents/Agents.swift`, `RuleBook.swift`, `Grounding.swift`, `Store/AppStore.swift` (righe 365-445), `Resources/Scene/lib/main.js` e `objects.js`. Tutto **LETTO** nel codice, salvo dove detto.

| Passo | Chi | Cosa riceve | Cosa restituisce | Difetto |
|---|---|---|---|---|
| Stratega | modello | nicchia, titoli gia' fatti, piu' visti | N argomenti | "specifico, vero, verificabile": non chiede se si puo' MOSTRARE |
| Ricercatore | codice | argomento | frasi numerate, massimo 10 e 1.900 caratteri | buono: conferme fra siti, provenienza |
| Art director | modello | argomento | look, atmosfera, gancio da elenchi | sceglie un'etichetta, non un'idea |
| Sceneggiatore | modello | fatti + regole + 1 esempio | 5-7 frasi | elenco di fatti, vedi sotto |
| Critico | stesso modello | copione + fatti | voto 1-10 e un consiglio | giudica se stesso; sotto 7 si riscrive TUTTO |
| Regista | modello | solo le frasi | stile, forma, titolo | 5 stili, 6 forme (nodo, sfera, cristallo, cubo, anello, capsula) |
| Oggetto in scena | codice JS | parole della frase | 1 oggetto del catalogo | radici di parole, nessun significato |
| Controllo fotogrammi | codice JS | pixel | luce, contrasto, testi | non sa quale soggetto dovrebbe vedersi |

### 2.1 Perche' i testi vengono deboli

1. **Chiede fatti, non una spiegazione.** Il prompt dice "un'informazione concreta per frase". Cosi' esce una lista. Nei 30 copioni d'esempio, che erano scritti bene, solo 22 frasi su 149 (15%) contengono un legame di causa, condizione o paragone (**MISURATO**: ricerca di "perche', quindi, cosi', quando, se, grazie a..." su `prove-ai/frasi.json`; e' un indizio grezzo, una spiegazione puo' non usare quelle parole). Il video sul bacio fa l'opposto: una sola domanda portata fino in fondo, dalle labbra agli atomi.
2. **Nessun ragionamento intermedio.** Si passa dai fatti al JSON in un colpo. Con modelli piccoli, forzare subito la forma rovina il contenuto: in uno studio la validita' sale da 61,5 a 100% ma le risposte giuste scendono da 19,7 a 11,0%; il rimedio e' "ragiona libero, vincola tardi" (**LETTO (riassunto)**, [The Constraint Tax](https://arxiv.org/pdf/2605.26128), [CRANE](https://arxiv.org/abs/2502.09061)).
3. **L'invito finale e' obbligatorio**: 30 copioni d'esempio su 30 chiudono con "iscriviti/segui" (**MISURATO**) e l'esame segna errore se manca (`esame.py`, `check_writer`). E' una delle chiusure banali gia' bocciate. Uno Short puo' finire sulla risposta.
4. **Il Critico e' lo stesso modello che ha scritto.** I modelli piccoli che si correggono senza un verificatore esterno spesso peggiorano risposte giuste (**LETTO (riassunto)**, [Small Language Models Need Strong Verifiers](https://arxiv.org/pdf/2404.17140), [2505.23060](https://arxiv.org/pdf/2505.23060)). Un voto 1-10 senza domande precise non dice quale frase cambiare.
5. **Riscrivere tutto per un difetto fa perdere il buono.** `v3-fresco` ha gia' in corso la strada giusta: `ritocca`, al massimo 3 frasi, si tiene la nuova solo se non ha piu' difetti. Da adottare.
6. **Il controllo dei fatti guarda la presenza, non il legame.** `numberOK` accetta un numero se compare in QUALSIASI fatto; la distanza dal testo e' solo un avviso (`isFalse` conta solo "numero" e "nome"). Con i fatti "Venere ruota in 243 giorni" e "gira intorno al Sole in 225", la frase falsa "Venere ruota in 225 giorni" passa il controllo numerico. (**LETTO** nel codice; prova da scrivere, 20 scambi del genere.)

### 2.2 Perche' le scene vengono deboli

1. **Le istruzioni del Regista rendono impossibile l'esempio della citta'.** "Palette di tre colori, sfondo scuro", "varia gli stili", "ultimo shot orbs": una citta' intera con terrazze, auto e canale non e' esprimibile. `v3-fresco` sposta queste scelte nel codice: risparmia una chiamata, ma le scelte restano le stesse 5.
2. **Il Regista non sa cosa c'e' in magazzino.** `v3-qualita` ha 125 file fra modelli e ambienti, ma il prompt non li nomina.
3. **La parola non e' il significato.** Misura fatta con il vero `scoreObjects`:
   - 179 frasi di 30 copioni: sotto la soglia `NAMED` 36 (20%) in `v3-uno`, 31 (17%) in `v3-qualita`. Il conto da solo sembra buono.
   - Ho letto 60 frasi a caso (seme 7) con l'oggetto scelto: 18 giuste, 21 sbagliate, 9 senza oggetto, 12 inviti. Tabella: `prove-ai/voto-60.tsv`. Sui 48 contenuti: 38% giusto, 44% sbagliato, 19% niente.
   - Riserve: un solo lettore, non cieco; frase isolata, mentre nell'app aiutano titolo, argomento e limite di ripetizioni; tabella di `v3-qualita`.
   - Errori tipici: "la sua luce viaggia" -> batteria; "aprirono la macchina" (il computer) -> automobile; "le macchine" (da scrivere) -> automobile; "un muscolo grande quanto un pugno" (il cuore) -> manubrio; "si rovinano in pochi decenni" -> clessidra.
4. **Anche quando l'oggetto e' giusto e' un nome, non un evento.** Mostrare un cuore non spiega perche' batte. Negli esempi l'immagine E' il ragionamento: lo spazio fra le labbra si stringe e la misura cambia; il tetto di uno diventa il giardino di un altro.
5. **I dati di addestramento insegnano l'astratto**: "knot" in 135 scene su 214 (63%) dei due file `seed-*-train.jsonl` (**MISURATO**). Addestrare ancora con quei dati fissa il difetto.
6. **Nessuno riconosce il soggetto.** Il controllo misura pixel e testi; la funzione che guarda immagini (`look`) serve solo per le foto mandate in chat, e usa sempre il 2B, il piu' debole dei quattro.

### 2.3 Costo attuale in token (**MISURATO** col vocabolario Qwen3.5 sui dati d'esempio)

| Ruolo | ingresso medio (massimo) | uscita media (massimo) |
|---|---|---|
| Sceneggiatore | 612 (714) | 179 (201) |
| Regista | 596 (621) | 125 (140) |
| Critico | 444 (530) | 27 (40) |
| Capitolo | 730 (766) | 113 (148) |
| Chat | 1.106 (1.170) | 42 (80) |
| Linguaggio 3D di `scrive/`, istruzioni c1 / c3 / JavaScript | 2.050 / 1.955 / 1.138 | scene scritte a mano 374-726 |

Lettura: allo Sceneggiatore si chiedono meno di 200 token per il pezzo piu' importante del video. C'e' spazio per farlo pensare. Gli esempi pesano circa meta' delle istruzioni 3D (902-1.117 token): e' cio' che un addestramento permetterebbe di togliere.

---

## 3. Capacita' per capacita': modello, codice o regola

Criterio: **modello** dove serve significato; **codice** dove c'e' una risposta controllabile; **regola** dove c'e' un gusto deciso dall'utente. Anthropic consiglia lo stesso ordine: percorsi scritti nel codice per compiti noti, agente libero solo se serve flessibilita' (**LETTO (riassunto)**, [Building effective agents](https://www.anthropic.com/engineering/building-effective-agents)).

| Capacita' | Modello | Codice | Regola |
|---|---|---|---|
| Scegliere l'idea | propone 12 angoli come domande | scarta doppioni, senza fonti, senza soggetto mostrabile; ordina | "una domanda, una risposta che si vede" |
| Trovare fatti | propone parole di ricerca | cerca, legge, conferma fra siti (c'e' gia') | fonti ammesse |
| Verificare fatti | ricava schede copiando la citazione | la citazione esiste davvero? numero, unita' e soggetto stanno in quella frase? | dubbio = si toglie |
| Smascherare la premessa falsa | dice quale citazione la sostiene | nessuna citazione valida = non si fa | mai fidarsi di un "si'" |
| Spiegare | catena di 3-5 perche' | ogni anello ha una scheda fatto; niente salti | un concetto per video |
| Scrivere | frase + evento insieme | lunghezza, ripetizioni, numeri riempiti dalle schede | tono; invito finale facoltativo |
| Immaginare la scena | sceglie soggetto, azione, prima e dopo | il soggetto e' in catalogo? evento diverso dal precedente? | il soggetto riempie lo schermo |
| Scriverla in 3D | sceglie costruttore e parametri; scultura libera solo come riserva | compila, posa, scala, misura, camera, luce | materiali e luce per famiglia |
| Giudicare il fotogramma | "cosa vedi?" alla cieca | mappa dei soggetti: grandezza, taglio, copertura, evento visibile | soglie fissate con voti umani |
| Usare gli attrezzi | sceglie UN attrezzo da un elenco corto | tipi, limiti, prova, annulla | niente pubblicazione senza via libera |
| Imparare | propone l'ipotesi sul perche' | conta, confronta alla pari, decide se basta | mai imparare da un solo video |

### 3.1 Scegliere l'idea
Il filtro che manca e' "si vede?". Punteggio a codice: fonti sufficienti (almeno 4 fatti, soglia gia' in uso), un cambiamento fisico (distanza, scala, stato, percorso, sezione, confronto), soggetto costruibile, novita'. Se nessuna idea passa si chiedono altri 12 angoli una volta, poi si dice all'utente cosa manca.
Test delle 5 parole: il modello deve completare "si vede X che Y". "Si vedono due labbra che non si toccano" passa; "si vede l'importanza della privacy" no.

### 3.2 Fatti e trappole
- **Schede fatto** al posto delle frasi sciolte: `{id, soggetto, proprieta, valore, unita, condizione, citazione, sito}`. La citazione deve essere una sottostringa esatta della fonte: il codice lo controlla.
- **I numeri non li scrive il modello**: mette `{F3}` e il codice inserisce valore e unita'. Lo scambio fra 225 e 243 diventa scoperto, perche' la scheda porta la sua proprieta'. La stessa scheda alimenta voce, scritta e righello: cosi' non puo' piu' capitare "5 cm" accanto a "6,2 mm" fuori scala.
- **Trappole.** Bonsai 0 su 6 (**MISURATO**, dato ricevuto). Con 0 su 6 il limite superiore al 95% e' 39%. Percio' domanda diversa: non "e' vero?" ma "copia la frase della fonte che lo dice", poi controlla il codice. Restano le citazioni vere ma non pertinenti: per quelle un secondo giudizio si'/no/non dice.
- Un verificatore piccolo e dedicato e' possibile: MiniCheck, 770 milioni di parametri, dichiara l'accuratezza di GPT-4 nel controllo contro documenti (**LETTO (riassunto)**, [2404.10774](https://arxiv.org/abs/2404.10774)). Non risulta provato in italiano: **IPOTESI**, da misurare su 60 coppie frase-fonte italiane prima di aggiungere un altro modello.

### 3.3 Scrivere e immaginare: una cosa sola
Perche' insieme: immagini e parole simultanee aiutano a capire molto piu' che in successione (effetto mediano dichiarato 1,31 su 8 prove; togliere il superfluo 0,86) (**LETTO (riassunto)**, [sintesi UNH di Mayer](https://www.unh.edu/teaching-learning-resource-hub/sites/default/files/media/2023-06/itow-research-based-principles-for-designing-multimedia-instruction-mayer.pdf); altre edizioni danno numeri diversi, e sono lezioni, non Short).
Perche' un piano prima del codice: Code2Video usa Pianificatore, Programmatore e Critico per video didattici scritti in codice; dichiara circa +40% sul metodo diretto nel test "cosa ha imparato chi guarda" (**LETTO (riassunto)**, [2510.01174](https://arxiv.org/abs/2510.01174)). Usa modelli grandi: la struttura si copia, il guadagno no finche' non lo misuriamo.

### 3.4 Scrivere la scena in 3D
**LETTO** sulle copie in `scrive/`:
- [3DCodeBench](https://arxiv.org/html/2606.01057) (212 casi): mostrare l'errore e far riprovare due volte porta il codice che parte da circa 69-70% a 97%. Un agente libero fa lo stesso ma **non migliora la forma** (-0,003 in somiglianza 3D). Quindi: 2 riprove con errore preciso, niente agente libero.
- Far guardare al modello la propria immagine, da testo a 3D, aiuta poco (+0,003/+0,009, piu' vittorie che sconfitte); con immagine di riferimento spesso peggiora. Regola obbligatoria: **se la correzione e' peggiore, si torna indietro**.
- [P3D-Bench](https://arxiv.org/html/2606.11152): significato circa 0,8, geometria circa 0,35, pezzi corretti circa 0,5 per il modello migliore. **Corretto:** il "JSON" provato e' un JSON particolare per CAD, ed e' stato usato **solo** nella prova da testo a 3D; gli autori l'hanno escluso in partenza da immagine-a-3D e assemblaggi, quindi non dimostra che "JSON perde" li'. OpenSCAD, linguaggio corto di forme, resta il piu' equilibrato. Il 55% di errori di parametro riguarda CadQuery **da immagine** a 3D (54% negli assemblaggi). Nel nostro caso, **da testo** a 3D, prevalgono gli errori di **sintassi**: 73% con richiesta descrittiva, 50% con richiesta parametrica. Conseguenza: la prima difesa e' la grammatica che impedisce di scrivere male; la seconda i limiti sui parametri.
- La scelta di `scrive/`, un linguaggio a righe corte che tiene il buono anche se una riga e' rotta, e' coerente con questi dati.

**La misura che cambia il progetto:** polpo e mulino in `scrive/es.png` si riconoscono, ma sono scritti a mano da un modello grande, servono da ESEMPI nel prompt, e sono comunque lontani dagli esempi dell'utente. Nel momento in cui scrivo non c'e' ancora nessuna scena scritta da Bonsai o dal 4B: la qualita' vera del modello su questo linguaggio e' **ignota**.

Serve quindi un linguaggio a due piani:
1. **Piano alto, normale**: costruttori fatti bene da noi, con parametri di significato (`labbra sezione=si distanza=F3`, `strato_atomi`, `palazzo_terrazze piani=10`, `citta densita=alta`). Al modello restano nome, parametri, evento.
2. **Piano basso, riserva**: la scultura di `scrive/` per soggetti senza costruttore. Il risultato entra solo se passa il riconoscimento; altrimenti foto vera con licenza o cambio di evento.

Perche' funziona: agenti come SceneCraft tengono una libreria di funzioni riusabili ([2403.01248](https://arxiv.org/abs/2403.01248)); SceneAssistant da' al modello circa 13 azioni invece del codice libero e dichiara che togliendole peggiora; di quanto non lo so, perche' due riassunti danno numeri incompatibili (3-6 punti oppure 29-38), quindi **non uso quei numeri** ([2603.12238](https://arxiv.org/abs/2603.12238)).
Costo onesto: ogni costruttore richiede lavoro nostro. La varieta' del canale dipende da quanti e quanto parametrici sono: con pochi si ricade nel "fatto con lo stampino", che le regole di YouTube penalizzano in base all'insieme del canale (**LETTO (riassunto)**, [Tubefilter](https://www.tubefilter.com/2026/07/13/youtube-inauthentic-content-monetization-policy-update/)).

### 3.5 Giudicare il fotogramma
- **Prima i conti.** Il 3D sa gia' dov'e' tutto: una resa a colori piatti, un colore per soggetto, da' grandezza, taglio, copertura, posizione delle etichette. E' certezza, non opinione.
- **Evento visibile**: confronto fra mappa a inizio e fine scena. Se "si avvicinano" e la distanza non cala, la scena e' sbagliata.
- **Poi l'occhio, alla cieca**: "Elenca le 3 cose che vedi", senza dirgli il soggetto. Chiedere "si vede una volpe?" suggerisce la risposta.
- **Mai un voto estetico che decide.** Giudici di punta concordano con le persone nel 72-74% dei casi netti (74-77% togliendo i pareggi); leggere solo il codice scende al 60-67% (**LETTO**, 3DCodeBench, 2.508 confronti). Il nostro 4B a 4 bit stara' sotto: **IPOTESI**, si misura su 100 fotogrammi votati dall'utente. Entra solo sopra l'80% nel riconoscere il soggetto.

### 3.6 Usare gli attrezzi
SWE-agent, con lo stesso modello, passa da 11 a 18% di compiti risolti cambiando l'interfaccia: comandi pochi, risposte brevi, modifica rifiutata se rompe la sintassi (**LETTO (riassunto)**, [2405.15793](https://arxiv.org/abs/2405.15793)). Per noi: elenco corto per fase, risposta di una riga con cosa correggere ("riga 7: `distanza` vuole una scheda fatto, hai scritto 3 mm"), ogni modifica annullabile.

---

## 4. Architettura proposta

Non una squadra di personaggi che chiacchierano: una **catena di montaggio con 6 chiamate al modello**, contratti fissi e un arbitro di codice fra l'una e l'altra.

```
IDEA -> FONTI -> [porta premessa] -> SCHEDE FATTO -> CATENA DEI PERCHE' -> SCHEDE D'ATTO
     -> COMPILATORE -> resa di prova -> CONTI + OCCHIO -> RIPARATORE (max 2) -> VIDEO -> REGISTRO
```

### 4.1 Il contratto centrale: la scheda d'atto
```
atto 2
  perche: gli elettroni dei due strati si respingono prima del contatto
  frase:  "Gli atomi non arrivano mai a toccarsi: restano a {F4}."
  fatti:  F4
  soggetto: strato_atomi x2
  evento: avvicina        # vocabolario chiuso
  prima:  lontani
  dopo:   fermi a F4
  misura: distanza(strato1, strato2) = F4
  passaggio: zoom_scala da labbra
  parola: atomi
```
**Formato valido in tutto il progetto** (corregge "una frase, un evento"): uno Short ha 4-5 atti; un atto e' una causa, con 1-2 frasi (3 in apertura o chiusura) e 2-4 immagini; ogni immagine ha parola, soggetto, evento, prima, dopo, piano. La scena 3D e' una per atto. Lo schema completo e' in `PROGETTO.md` 3.1. In righe corte un copione intero costa 571-665 token (MISURATO, `tmp-mlx/token_copione.py`), contro 1.487-1.608 in JSON.

Eventi iniziali (circa 14): avvicina, allontana, zoom_scala, seziona, apre, attraversa, scorre, si_riempie, conta, confronta, trasforma, cede, accende, sorvola. Ognuno ha un controllo suo. L'elenco va verificato sui 30 temi d'esame: se meno del 90% degli atti ci sta, va allargato.

Regola generale delle misure: valore scritto = distanza in scena x scala dichiarata. Fra 3,13 mm e 1,79 nm c'e' un fattore 1,75 milioni: il codice cambia scala con un taglio o uno zoom dichiarato, mai con lo stesso righello.

### 4.2 Gli agenti

| # | Agente | Ingresso | Uscita | Controllo di codice | Se sbaglia |
|---|---|---|---|---|---|
| 1 | **Curioso** (modello) | canale, gia' fatti, forma dei migliori | 12 domande con "si vede X che Y" | novita', fonti, soggetto | altre 12, una volta; poi si chiede all'utente |
| 2 | **Bibliotecario** (codice, c'e' gia') | domanda | frasi con sito e conferme | robots, licenze, 2 siti | meno di 4 fatti: altra idea |
| 3 | **Notaio** (modello + codice) | frasi | schede fatto; giudizio sulla premessa | citazione esatta, valore e unita' nella stessa frase | scheda scartata; premessa senza prova: stop spiegato, o video "in realta' non e' cosi'" se la fonte lo dice |
| 4 | **Spiegatore** (modello, testo libero breve) | domanda + schede | risposta in una frase + 3-5 perche' | ogni anello cita una scheda; nessuna scheda orfana | si rifa' solo l'anello rotto; dopo 2 volte idea scartata |
| 5 | **Autore** (modello) | catena + catalogo ristretto | 4-5 schede d'atto (12-18 immagini), **1 versione** | grammatica, evento noto, soggetto esistente, eventi vicini diversi, durata | ritocco del solo campo sbagliato; poi la versione con meno errori |
| 6 | **Scenografo** (codice; modello solo per soggetti nuovi) | scheda d'atto | scena compilabile | parte, non vuota, pezzi attaccati, limite di triangoli | 2 riprove con errore preciso -> costruttore vicino -> foto vera -> si cambia evento |
| 7 | **Banco di prova** (codice) | scena | 3 immagini piccole + mappa soggetti | soglie sotto | parametri di camera, luce e testi corretti dal codice |
| 8 | **Occhio** (modello che vede) | immagini senza titolo | 3 cose viste | il soggetto e' fra quelle? | non decide da solo: va al Riparatore, poi all'utente |
| 9 | **Riparatore** (modello) | UN atto + UN difetto misurato | modifica di campi | tutti i controlli da capo; nuova migliore della vecchia | si tiene la vecchia; massimo 2 giri |
| 10 | **Segretario** (codice) | tutto | registro, crediti, dati | firme e versioni | nessuna perdita: ogni passo e' salvato e si riprende da li' |

Chiamate al modello: 1, 3, 4, 5, 8, 9 (piu' 6 solo per soggetti nuovi). Spariscono Art director, Critico col voto e Regista.

Soglie di partenza, tutte **IPOTESI** da tarare su 100 fotogrammi votati: soggetto almeno 35% della fascia libera nel primo mezzo secondo; coperto per meno del 10%; tagliato solo se richiesto; etichette senza sovrapposizione; movimento dell'evento almeno 8% dell'altezza schermo.

### 4.3 Scala di ripiego (cosa vede l'utente)
1. Difetto corretto da solo: nota nel registro.
2. Un atto debole: il video si fa, resta da approvare, con l'atto indicato.
3. Due atti deboli o un fatto senza prova: niente caricamento da solo.
4. Fonti insufficienti o premessa falsa: niente video, una riga di motivo e due idee vicine.
Mai: frasi pronte, forma astratta di riempimento, voto inventato.

### 4.4 Memoria e tempi sul telefono
- L'app tiene **o** il modello **o** il 3D (`cediAl3D`, **LETTO**). Un giro scrivi-guarda-correggi per ogni atto ricaricherebbe 2,4 GB ogni volta. Quindi a blocchi: scrivere tutti gli atti -> scaricare il modello -> rendere tutte le prove -> ricaricare -> occhio e riparazioni -> resa. Due cambi in tutto.
- **Il conto di prima era sbagliato per eccesso** (5.000 scritti + 25.000 letti = quasi 10 minuti) e contraddiceva `chip.md`. Tagliando a 5 chiamate, una versione, righe corte: **circa 5.900 letti e 1.630 scritti** (IPOTESI per 4 chiamate; la riga dell'Autore e' MISURATA). Col 4B a 150 letti/s e 12-16 scritti/s: **141-175 s a telefono fresco, 270 s caldo**. Tutte le velocita' sono IPOTESI finche' non c'e' M4. Il tetto fisico e' banda / peso = 51,2/2,37 = 21,6 token/s. Se M4 dice meno di 9 token/s si toglie prima l'Occhio, poi il secondo giro di riparazione, mai la catena dei perche'.
- L'occhio col 4B: file intero 3,03 GB contro 2,37 di solo testo, quindi circa 0,66 GB in piu' (**LETTO** in `docs/motore.md`). Se non entra, occhio col 2B dopo averlo misurato, oppure il modello di Apple.

---

## 5. Quale modello

| Modello | Voto (RIFERITO, senza prova) | Peso | Si addestra per noi | Ruolo |
|---|---|---|---|---|
| Qwen3.5 4B, 4 bit | **3,35** | 2,37 GB | si' | principale |
| Bonsai 2 9B ternario | 3,06 | 2,56 GB | **no** (`LoRABase` lo esclude) | confronto |
| Bonsai 4B | 2,42 | 1,21 GB | da verificare | no |
| Qwen3.5 2B | 1,18 | 1,06 GB | si' | emergenza: comandi, mai copioni da pubblicare |

Pesi dai file. **Voti: RIFERITI, SENZA PROVA**: non esiste un file con testi, giudici e scala. Non usarli per decidere; addestrabilita' **LETTO** in `docs/motore.md` e `ModelTier.swift`.

- Oggi l'app prova nell'ordine 9B, 4B, 2B (`ModelTier.grandi`): da invertire i primi due, salvo smentita dall'esame a coppie.
- Prudenza: 0,29 punti su 8 testi non bastano. Nelle prove del produttore il 9B PIENO batte il 4B pieno (IFBench 64,5 contro 59,2, **LETTO (riassunto)** da copie della [scheda Qwen](https://huggingface.co/Qwen/Qwen3.5-4B)); da noi la compressione a 3 valori puo' essersi mangiata il vantaggio (**IPOTESI**).

**Il modello di Apple va provato, perche' puo' non costarci memoria.** In iOS 27 c'e' un modello nuovo sul telefono, che accetta immagini, chiama strumenti e genera strutture garantite (**LETTO (riassunto)**, [Apple WWDC26](https://developer.apple.com/wwdc26/guides/ios/)). Un tecnico Apple scrive che non si carica nella memoria dell'app, parlando pero' di estensioni ([forum](https://developer.apple.com/forums/thread/833575)). Contro: **non e' piu' addestrabile da noi**, il pacchetto per adattatori si ferma a iOS 26 ([Apple](https://developer.apple.com/apple-intelligence/foundation-models-adapter), [forum](https://developer.apple.com/forums/thread/831314)); cambia con gli aggiornamenti; dentro LiveContainer nessuna prova trovata. Test da 10 minuti: `isAvailable`, memoria prima e dopo, gli stessi 8 testi, 20 fotogrammi. Il codice ha gia' `AppleEngine`, ma chiede solo testo libero.

**Grammatica durante la scrittura.** Oggi un JSON rotto si recupera o si richiede. Esiste una libreria Swift per MLX con schemi, espressioni regolari e grammatiche ([mlx-swift-structured](https://github.com/petrukha-ivan/mlx-swift-structured), **LETTO (riassunto)**; compatibilita' con mlx-swift-lm 3.33.0, licenza e velocita' da controllare). Uso: libero nei passi 1 e 4, vincolato in 3 e 5.

---

## 6. Addestrare il modello al nostro linguaggio

### 6.1 Punto di partenza misurato
- 109 esempi (addestramento) + 7 di controllo, 2B, 2 passate, 55 passi: errore da 1,65 a circa 0,65-0,66 (**MISURATO**, `trainrun*.log`).
- Esame di sola forma, copioni validi: base 1 su 3; addestrato 4 su 6, 3 su 6 e 3 su 6 (**MISURATO**, `esame-*.json`). Con numeri cosi' piccoli non si puo' dire che sia migliorato. L'errore basso NON era un buon copione.
- Tempo: 65 minuti per 218 letture, circa 18 secondi a esempio, su 4 core Linux col 2B. Per esempi 3 volte piu' lunghi e un modello doppio, 1.500 esempi fanno circa 45 ore (**IPOTESI**, moltiplicazione). Il Mac del 2017 sara' piu' lento: **lui prova e rende, l'addestramento del 4B si fa altrove** (il quaderno Colab c'e' gia').

### 6.2 Quanti esempi
Fonti, da non confondere:
- 170.000 esempi per insegnare CadQuery a modelli da 124 milioni a 7 miliardi: corrispondenza esatta da 58,8 a 69,3% ([2505.06507](https://arxiv.org/abs/2505.06507)); CAD-Coder 110.000 terne piu' premio geometrico ([2505.19713](https://arxiv.org/abs/2505.19713)). Compito molto piu' grande: qualunque forma con misure esatte.
- 1.000 esempi curati bastano a cambiare il COMPORTAMENTO (LIMA, ma su 65 miliardi di parametri, [2305.11206](https://huggingface.co/papers/2305.11206)).
- Su flussi in JSON un modello da 12 miliardi addestrato batte del 10% medio i grandi solo istruiti, dividendo in sotto-compiti ([2505.24189](https://arxiv.org/abs/2505.24189)).
- Nessuna fonte trovata da' la curva per un 4B su un linguaggio nostro.
(Tutto **LETTO (riassunto)**.)

Scelta: vocabolario chiuso e geometria fatta dal codice rendono il compito piccolo. Curva a **0, 150, 500, 1.500** esempi per le schede d'atto; 4.000 solo se fra 500 e 1.500 il guadagno supera 5 punti. Ci si ferma quando due gradini di fila danno meno di 2 punti. (**IPOTESI**: la prova e' la curva.)

### 6.3 Da dove vengono i dati
1. **Al contrario, dal vero**: il codice genera schede valide combinando costruttori, eventi e misure; poi si scrive la richiesta. La parte difficile e' giusta per costruzione. Quota massima 40%, per non imparare un italiano da stampino.
2. **Maestro piu' grande** che propone schede da fonti vere, filtrate da compilatore e controlli. Licenza: le condizioni Anthropic vietano di usare le risposte per modelli concorrenti e ammettono usi non concorrenti ([aiuto Claude](https://support.claude.com/en/articles/12326764-can-i-use-my-outputs-to-train-an-ai-model)). Un adattatore ristretto alle schede pare ammesso, un chatbot generale no: nei dati attuali ci sono 23 esempi di chat su 80 firmati `seed-claude`, **da verificare o togliere**. Per i nuovi: preferire un maestro a licenza aperta.
3. **Correzioni dell'utente**: prima, dopo e difetto. Le piu' preziose, poche: pesano 3 volte, mai duplicate nell'esame.
4. **Errori veri**: scheda sbagliata + messaggio del controllo -> campo corretto. Servono al Riparatore. Obiettivo 20%.
5. **Rifiuti**: premesse false e fonti scarse, 10%.

Filtro in ordine: si legge -> compila -> passa i conti -> fatto citato -> occhio -> campione umano del 5%. Se nel campione piu' di 1 su 20 e' cattivo, si butta il lotto.
Divisione per SOGGETTO, non per riga: se la moka e' nell'esame non sta da nessuna parte nei dati. Rifare i prompt d'esempio: togliere stili, forme astratte e invito obbligatorio.

### 6.4 Come
- Due adattatori sul 4B: **Autore** (catena -> schede) e **Notaio/Riparatore**. Il cambio al volo c'e' gia' (`adatta`). Prima si prova uno solo per tutto: meno pezzi.
- Imparare dalle risposte giuste; solo dopo, se il validatore boccia ancora piu' del 5%, confronto fra coppie buona/cattiva prodotte dal validatore. Premi automatici (come CAD-Coder) per ultimi: un controllo imperfetto viene aggirato.
- Il dato piu' forte per i costi: dopo l'addestramento gli esempi escono dal prompt. Va provato anche il 4B NON addestrato con prompt corto: se pareggia, non si addestra.

---

## 7. Come si misura

### 7.1 Esame fisso
30 temi (15 scienza, 15 luoghi/come funziona) + 12 premesse false + 12 temi con fonti insufficienti + 12 soggetti senza costruttore. Mai nei dati, mai come esempio nei prompt. Fonti congelate su disco, cosi' si misura il modello e non Wikipedia di quel giorno.

| Livello | Misura | Passa se |
|---|---|---|
| A. Forma | schede lette e compilate al primo colpo / dopo 2 riprove | 85% / 98% |
| B. Fatti | frasi con scheda pertinente; scambi di numeri scoperti; trappole fermate; temi buoni rifiutati per sbaglio | 100%; 19 su 20; 11 su 12; meno di 2 su 30 |
| C. Spiegazione | una persona (o modello grande) legge SOLO il testo e risponde alla domanda e a "perche'?" | 25 su 30 |
| D. Scena | conti del banco; soggetto nominato alla cieca | 95%; 80% |
| E. Senza audio | si guardano i fotogrammi senza testo e si dice cosa succede | 70% degli atti |
| F. Preferenza | coppie cieche vecchio/nuovo votate dall'utente, ordine casuale | sotto |

Le soglie sono **IPOTESI** di partenza. La E e' la piu' vicina a "ogni frase detta si vede succedere".

### 7.2 Quante prove servono (conti fatti)
- 3 su 3 non dimostra quasi niente: la vera riuscita puo' essere anche 37% (95%). 30 su 30 garantisce almeno 90%.
- Per vedere una preferenza vera di 65 a 35 servono circa 85 coppie; di 70 a 30, 47; di 75 a 25, 29 (errore 5%, potenza 80%).
- Quindi l'utente non puo' giudicare ogni cambiamento: conti automatici sempre, 30 coppie solo per le scelte grandi.

### 7.3 Prove da fare, in ordine

| # | Prova | Decide | Costo |
|---|---|---|---|
| P1 | 30 temi, stesso 4B: giro attuale contro catena + scheda d'atto | se l'architettura vale; e' LA prova | scrivere i prompt; nessun 3D |
| P2 | 20 frasi con numeri scambiati nel controllo di oggi e in quello a schede | il buco dei fatti | minimo |
| P3 | 12 trappole: modello da solo contro porta con citazione | la porta | minimo |
| P4 | oggetto scelto da parole / dal modello con catalogo / da somiglianza di significato, su 100 frasi votate da due persone | chi sceglie il soggetto | basso |
| P5 | 4B contro Bonsai 9B, 30 coppie, stesse schede | il modello principale | medio |
| P6 | `scrive/`: 12 soggetti x 3 linguaggi, prima e dopo un giro di correzione | se la scultura libera esiste davvero come riserva | in corso altrove |
| P7 | modello Apple in LiveContainer | occhio e memoria | telefono, 10 minuti |
| P8 | occhio su 100 fotogrammi votati, 2B / 4B / Apple | se l'occhio puo' bocciare | medio |
| P9 | curva 0-150-500-1.500 | se e quanto addestrare | alto, dopo P1 |

Condizione di stop: se P1 non vince almeno **20 coppie su 30**, la scheda d'atto va ripensata prima di scrivere altro codice. Che cosa vuol dire (conto): per puro caso 20 su 30 esce il 4,9% delle volte. Se il metodo nuovo e' preferito davvero 75 volte su 100 la prova lo vede quasi sempre (89%); se lo e' 65 su 100 lo vede solo una volta su due. Quindi **"non vince" non vuol dire "sono pari"**: vuol dire che il vantaggio non e' grande. Se i temi restano 24, la soglia e' 18.

---

## 8. Imparare dai risultati

- **Oggi** (**LETTO**): il Curatore unisce e scarta lezioni con conti "bene/male" e l'addestramento prende i video sopra la mediana del canale. Meta' dei video sta sopra la mediana per definizione: quel filtro da solo raccoglie anche fortuna.
- **Cosa misurare**: YouTube conta come visualizzazione ogni avvio di uno Short; piu' utili `engagedViews`, `averageViewDuration`, `averageViewPercentage`, presenti nella Analytics API ([documentazione](https://developers.google.com/youtube/analytics/metrics), **LETTO (riassunto)**). "Guardato o scorso via" nell'API non l'ho trovato: potrebbe esserci solo in YouTube Studio.
- **Confronto giusto**: stessa eta' (7 giorni), stesso canale, rapporto con la mediana degli ultimi 20, su scala logaritmica: le visualizzazioni sono molto sbilanciate.
- **Una cosa per volta**: il registro salva gancio, famiglia di eventi, durata, chiusura. Sotto 30 video per lato e' solo un indizio; l'app lo dice.
- **Tre cassetti separati**: gusto dell'utente (vale subito), difetti misurati (diventano controlli o prove, non testo nel prompt), risultati di pubblico (muovono la scelta delle idee, mai i fatti).
- Le lezioni nel prompt sono massimo 8 e 800 caratteri: giusto. Ma "soggetti troppo piccoli" non deve essere una lezione: deve essere una soglia nel banco di prova.

---

## 9. Ordine di costruzione consigliato

1. Esame fisso con fonti congelate e P1, P2, P3 su computer: solo testo. Senza questo non si sa se si migliora.
2. Schede fatto con citazione, numeri inseriti dal codice, porta della premessa.
3. Catena dei perche' + scheda d'atto; via Regista, Art director, voto del Critico e invito obbligatorio.
4. Compilatore con 14 eventi e i primi costruttori, scelti contando quali servono di piu' ai 30 temi.
5. Banco di prova con mappa dei soggetti, poi occhio alla cieca.
6. Riparatore con ritorno indietro.
7. Solo allora dati e addestramento del 4B.

## 10. Cosa puo' smentire questo rapporto
- P1 in pareggio: il problema sarebbe il modello, non il giro.
- Il 4B non regge la catena dei perche': allora copioni sul Mac con un modello piu' grande e lento, o scelta dell'utente fra 3 catene.
- Meno del 90% degli atti nei 14 eventi: linguaggio troppo stretto.
- L'iPhone non concede 3,2 GB all'app (soglia "comoda" stimata per il 4B): resterebbe il 2B, che non deve scrivere copioni da pubblicare finche' un esame non dice il contrario. Allora Mac o modello Apple.
- I due Short veri, guardati per intero dall'utente o da chi puo', funzionano per ritmo o voce piu' che per l'evento visibile.

## Prove salvate
`prove-ai/frasi.json` (30 copioni), `t-uno.js` e `t-qualita.js` (richiamano `scoreObjects` vero), `esito-uno.json`, `esito-qualita.json` (179 frasi), `voto-60.tsv` (giudizi).
