# Com'è fatto uno Short che spiega bene

> **Rivisto il 25/12/2026 dopo la critica.** Cambiati: valore degli studi su voce e immagine, soglie di copertura (una sola definizione), tre regole diventate avvisi, copione delle dita, limiti della prova sui copioni. Il formato valido è quello di `PROGETTO.md` sezione 3: atto -> frasi -> immagini.

Studio del 25/12/2026. Nessun codice dell'app toccato.

**Come leggere le etichette**
- **MISURATO**: l'ho contato io, qui, sui file indicati.
- **LETTO** in questo rapporto vuol dire sempre **LETTO-estratto**: visto nel riassunto di una ricerca, da riaprire prima di fidarsi dei decimali. Motivo: in questa sessione la rete ha rifiutato le tre pagine che ho provato ad aprire (YouTube Help, UCSD, Overseeros), quindi ho letto **estratti restituiti dalla ricerca, non le pagine intere**. Dove la fonte è un blog che vende strumenti lo dico.
- **IPOTESI**: deduzione mia, con il modo per verificarla.

**Limite principale.** Non ho visto nessuno dei due Short d'esempio in movimento. E le immagini distinte sono meno di quanto dice la nota di progetto: i quattro file per video contengono doppioni. Confronto MISURATO con md5: per `ngoDupqjt0o` ci sono **2** fotogrammi diversi, per `XaGpH88mIV4` **3**. Ritmo, durata, voce, musica e chiusura di quei due video restano ignoti.

## 1. In breve: che cosa cambia per l'app

1. **L'unità di montaggio non è la frase, è la parola.** Oggi una frase = una scena. Su 16 copioni d'addestramento dell'app una scena durerebbe 4,4 s (mediana), e il 35% oltre 4,5 s (MISURATO con `controlla_short.py`, tempi stimati). I canali 3D del genere cambierebbero immagine ogni 2,5-3,5 s (LETTO-estratto, F1: **una sola guida di un venditore, non riaperta**). Servono in media 1,5-2 immagini per frase, ognuna agganciata a una parola detta.
2. **Ogni immagine deve avere un verbo.** Non "un polpastrello", ma "le pieghe si formano". È la differenza tra illustrare e spiegare.
3. **La chiusura "iscriviti al canale" va tolta** e sostituita da una frase che risolve la domanda e torna alla prima inquadratura. Oggi il prompt la richiede in modo esplicito.
4. **Il fotogramma zero conta più della prima frase**: soggetto già grande, già in movimento, niente dissolvenza e niente cartello.
5. **La struttura va scelta in base all'argomento, tra almeno 8**, con divieto di ripeterla nei video vicini.
6. Le regole sotto sono già scritte come programma di prova: `/tmp/claude-0/s/504466622366/scratchpad/progetto/controlla_short.py`. I tre copioni in fondo le passano, ma **prova poco**: li ha scritti chi ha scritto le regole e i valori di copertura sono dichiarati, non misurati. La prova vera è passare le regole su 20-30 Short veri scelti da altri: se bocciano quelli buoni, sono sbagliate le regole.

## 2. I due esempi, misurati sui fotogrammi

Immagini 1080x1920. Luminosità 0-1 sui valori sRGB, senza linearizzare. "Schermo pieno" = pixel sopra 0,06.

| Cosa | Scienza (labbra) | Scienza (atomi) | Architettura (3 fotogrammi) | Stato |
|---|---|---|---|---|
| Schermo pieno | 43% | 87% | 98-99% | MISURATO |
| Luminosità: neri (5%), centro, chiari (95%) | 0,02 / 0,02 / 0,49 | 0,02 / 0,42 / 0,74 | 0,09-0,13 / 0,35-0,61 / 0,60-0,73 | MISURATO |
| Centro del testo detto, dall'alto | 18% | 19% | 64% | MISURATO |
| Fine del testo detto | y 376 | y 397 | y 1247-1249 | MISURATO |
| Parole visibili insieme | 3 | 2 | 4, 5, 4 | MISURATO |
| Linea di misura | 244 px = 3,13 mm | 265 px = 1,79 nm | nessuna | MISURATO |

### Che cosa se ne ricava
- **Il trucco della misura.** Le due linee sono lunghe quasi uguale sullo schermo (244 e 265 px), ma il numero scende di **1,75 milioni di volte**. Lo spettatore ha un riferimento fermo e vede crollare solo l'unità. È il modo più economico di far capire la scala: stesso disegno, stesso posto, numero diverso. (Lunghezze MISURATE; l'intenzione è IPOTESI.)
- **La misura torna.** Nelle labbra 12,8 µm per pixel danno un'inquadratura larga 13,9 mm: plausibile per labbra viste così da vicino. Regola: `mm mostrati = pixel della linea x scala della camera`, mai un numero scritto a mano. Sugli atomi non posso dire se le sfere sono in scala: la prospettiva cambia la dimensione.
- **Testo fuori dal soggetto.** Nel video di scienza sta sul nero o sulla parte scura in alto; grassetto solo sulla parola chiave ("atomi"). In quello di architettura sta sempre alla stessa altezza e cambia colore solo la parola del momento.
- **L'altezza del testo coincide con la zona sicura.** Gli annunci verticali di Google lascerebbero liberi 288 px in alto e 672 in basso (LETTO-estratto, F2): cioè testo tra y 288 e 1248. I due esempi stanno a 322-397 e 1214-1249: dentro da tutte e due le parti, al pixel o quasi (MISURATO).
- **Fondo**: o vuoto totale, quando conta la forma (scienza), o mondo intero, quando conta il posto (architettura). Mai una via di mezzo: nessun "fondale da studio" generico.
- **Colore con un compito.** Nella città quasi tutto è grigio-beige; il palazzo spiegato e l'auto sono arancio e giallo. Il colore dice dove guardare. Nella scena degli atomi quattro colori, per capire che gli elementi sono diversi.
- **Piani diversi.** I tre fotogrammi di architettura sono tre punti di vista: edificio intero dall'alto, un modulo, un'auto da vicino. Quindi il video va dal tutto alla parte (l'ordine nel tempo è IPOTESI).
- **La frase è l'immagine.** "Stesso livello di casa tua" sopra l'auto parcheggiata in alto; "il suo tetto diventa il..." sopra il tetto-terrazza; "gli atomi" sopra gli atomi. Tre su tre corrispondono (MISURATO guardando i fotogrammi).
- **Fatto vero dietro.** L'edificio somiglia molto a Mountain Dwellings di Copenaghen (somiglianza: IPOTESI): 80 appartamenti a gradoni sopra un parcheggio da 480 posti, con i giardini sui tetti (LETTO-estratto, F3). La domanda del titolo ha una risposta concreta e visibile: ecco perché funziona.

### Dove sono le nostre prove rispetto agli esempi
- **Scienza** (`esempi/scienza/b.png`, 16 quadri): schermo pieno mediana 34%, da 9% a 58% (MISURATO). Molecole, blocco con frecce e magnete sono ancora piccoli e al centro di un vuoto. Il magnete copre il testo con le linee di campo. L'etichetta "0,096 nm" cade sul bordo di una sfera bianca e si legge male.
- **Città** (`esempi/citta/s.png`): composizione già vicina, ma **manca il nero**. Il 5% più scuro è a 0,35-0,37 contro 0,09-0,13 dell'esempio (MISURATO). La foschia arriva fino al primo piano e sbiadisce il soggetto. Va tenuta solo sul fondo, con ombre vere davanti. Inoltre il palazzo spiegato non stacca di colore quanto nell'esempio.

## 3. Il genere, pezzo per pezzo

### 3.1 I primi due secondi
**Perché contano.** Nello Short non c'è un clic: lo spettatore scorre senza sapere che cosa arriva (LETTO-estratto, Todd Sherman di YouTube, F4). La copertina non ha preparato niente. YouTube misura proprio quanti restano rispetto a quanti scorrono via (LETTO-estratto, F4), e dal 31/3/2025 una visualizzazione conta appena il video parte, quindi il numero di visualizzazioni non dice più se è stato guardato: vanno lette le visualizzazioni "engaged" e la quota rimasta (LETTO-estratto da guide terze, F5).

**Che cosa mettere.**
- La prima inquadratura dura 1,7-2,45 s nei quattro canali esaminati (LETTO-estratto, F1, guida di un venditore, 8 video per canale).
- Un quadro si riconosce molto in fretta, ma si *ricorda* male sotto i 100 ms e oltre il 90% a 1 s (LETTO-estratto, Potter 1976 citata in F6). Per questo nessuna immagine sotto 1 s, e una sola idea nel primo quadro.
- Il movimento attira lo sguardo, in particolare ciò che si avvicina. La superiorità dell'avvicinarsi sull'allontanarsi è però contestata (LETTO-estratto, F7). Basta quindi: qualcosa si muove già al fotogramma zero.
- **Domanda o affermazione?** Non c'è un vincitore. In un conteggio su 1.178 Short da milioni di visualizzazioni solo il 10,8% apriva con una domanda, quasi come nei video lunghi, e gli autori dicono che non prova alcuna causa (LETTO-estratto, F8). Quindi variare.
- **Quanto deve essere strana?** La curiosità è massima quando si crede di sapere *quasi* la risposta, minima se non si sa nulla o si sa già (LETTO-estratto, Kang 2009 in F9). Si parte da una cosa che lo spettatore ha toccato, baciato, visto. Mai da un termine tecnico.
- **La promessa va mantenuta.** L'immagine del titolo deve comparire entro 2 s e la risposta deve essere nel video. Il controllo sul titolo l'app lo ha già (`hookProblems`).

### 3.2 La sequenza delle idee
Forma ricorrente in un'analisi di Zack D. Films: premessa in una frase, un "ma", passi che crescono con numeri, fatto finale (LETTO-estratto, F10, solo 4 trascrizioni). In termini pratici:
`promessa -> quello che credi -> "ma" -> causa 1 -> causa 2 -> conseguenza che ti riguarda -> ritorno`.

- Ogni frase deve dipendere dalla precedente con "quindi", "ma" o "perché". Se tra due frasi ci sta solo "e poi", è un elenco, non una spiegazione. (IPOTESI di mestiere. Verifica: far scambiare due frasi a un lettore; se non se ne accorge, manca il nesso.)
- Una sola idea nuova per frase, una parola tecnica al massimo per frase e mostrata mentre la si dice.
- I dettagli curiosi ma inutili peggiorano l'apprendimento: 58 studi, oltre 7.500 studenti (LETTO-estratto, F11). Una curiosità che non serve alla causa si taglia, anche se è bella.
- Il dubbio si dice in una frase ("uno studio dice sì, un altro no") e diventa la svolta. È più onesto e più interessante.

### 3.3 Parole e durata
| Dato | Valore | Stato |
|---|---|---|
| Zack D. Films | 2,6-3 parole/s, circa 168 al minuto; 66-100 parole | LETTO F1, F10 (inglese, 4 testi) |
| Altri due canali 3D | oltre 200 parole al minuto | LETTO F1 |
| Durata mediana, stesso canale | 34-35 s; intervallo 21-59 s (48 Short) | LETTO F10 |
| Low Poly Shorts, Kurzgesagt | mediana 44 e 71 s | LETTO F1 |
| Voce Ginevra dell'app | 2,48 parole/s con le pause, 3,02 mentre parla, 6,2 sillabe/s | MISURATO, 72 parole in 29,0 s |
| Voce Supertonic dell'app | 2,37 con le pause, 2,98 mentre parla | MISURATO, 72 parole in 30,4 s |
| Voce Chatterbox | 2,28 con le pause, 2,59 mentre parla | MISURATO, 35 parole in 15,4 s |

Le nostre voci sono già nel ritmo giusto **mentre parlano**; la media scende per le pause (5-6 s su 30, MISURATO). In un video di spiegazione la pausa serve, perché è il momento in cui si guarda. Quindi: non accelerare la voce, ma **riempire la pausa con l'azione**.

Più veloce è meglio? Su 6,9 milioni di visioni di lezioni online chi parla più in fretta tiene di più, ma gli autori avvertono che la velocità è soprattutto un segno di entusiasmo (LETTO-estratto, F12). Sono lezioni, non Short. Da non usare per spingere oltre 3 parole/s.

**Scelta**: 80-110 parole, 32-45 s; ammessi 25-50 s. YouTube non pubblica una durata ideale. Il "50-60 secondi rende di più" attribuito a Paddy Galloway non risulta nel suo testo originale secondo la ricerca (F13).

### 3.4 Quanto spesso cambia l'immagine
- Canali del genere: ogni 2,5-3,5 s, 13-22 cambi al minuto (LETTO-estratto, F1). Dato opposto: una prova di Fliki preferisce 5-7 s (LETTO-estratto, F14, campione piccolo, venditore).
- Troppi stimoli insieme a contenuto forte peggiorano il ricordo: 126 studenti (LETTO-estratto, Lang 1999, F15). Ma i cambi **dentro la stessa scena** aumentano l'attenzione senza sovraccarico, e dopo un taglio *collegato* si ricorda meglio che dopo uno scollegato (LETTO-estratto, F15).
- **Conclusione**: si cambia spesso inquadratura o stato *dello stesso soggetto*, raramente soggetto. Un cambio può essere: nuovo piano, taglio in sezione, pezzo che si separa, nuova unità di misura. Mediana 2-3,5 s; minimo 1 s; massimo 4,5 s, e oltre i 3 s l'azione deve continuare.
- I miei tre copioni stanno a 23-25 cambi al minuto (stima). È appena sopra il massimo letto: sono "cambi di stato", non tagli netti, ma va provato con uno spettatore vero.

### 3.5 Come la voce comanda l'immagine
Le prove vengono dalla didattica, non dagli Short. Sono buone per "insieme è meglio che dopo", non per regole al decimo di secondo:

| Principio | Effetto | Conseguenza | Fonte |
|---|---|---|---|
| Voce e immagine **insieme**, non una dopo l'altra | d mediana **1,31, 8 prove su 8** ([Cambridge](https://www.cambridge.org/core/books/abs/multimedia-learning/temporal-contiguity-principle/2236655CB3759154DF148595FF2EC1FC), confermato in [Mayer, copia UNH](https://www.unh.edu/teaching-learning-resource-hub/sites/default/files/media/2023-06/itow-research-based-principles-for-designing-multimedia-instruction-mayer.pdf)). L'1,22 su 9 scritto prima non l'ho ritrovato: tolto | voce e immagine della stessa idea **nello stesso momento**. La fonte non dice niente sull'aggancio alla singola parola, e l'effetto cala quando i pezzi sono già brevi | F16 |
| Dividere in passi brevi | d 0,79, 10 su 10; più forte per chi non sa l'argomento e a ritmo veloce | una causa per scena | F16 |
| Segnalare dove guardare | d 0,41, 24 su 28 | un solo pezzo acceso, il resto si spegne | F16 |
| Testo completo uguale alla voce | effetto vicino a zero o negativo; bene invece poche parole vicino al disegno | gruppi brevi, etichette accanto al pezzo | F17 |

Avvertenza: una revisione del 2025 sullo stesso corpo di studi trova un effetto complessivo più piccolo, g = 0,37 (LETTO-estratto, F18). La direzione regge, la grandezza va presa con prudenza.

**Meccanica.**
- L'app possiede già il tempo di ogni parola (`wordTimes`). Oggi serve solo a illuminare i sottotitoli: deve anche far partire azioni e tagli.
- Il movimento comincia 0,1-0,2 s *prima* della parola e arriva sulla parola (**IPOTESI, come tutto l'aggancio alla singola parola**: gli studi confrontano "insieme" e "dopo", non decimi di secondo. Verifica: tre versioni a 0, 0,15 e 0,4 s mostrate senza dire quale).
- **Scoperto facendo i copioni**: se la parola chiave è l'ultima della frase, la sua immagine dura meno di 1 s. È capitato in tutti e tre alla prima stesura (0,7 e 0,9 s, MISURATO). Due rimedi: spostare la parola prima, o far continuare l'immagine nella frase dopo.
- **Prova del muto e prova del cieco**: guardando senza audio si deve capire che cosa succede; ascoltando senza video, perché.

### 3.6 Scala e soggetto
- **Una sola definizione di copertura, valida in tutto il progetto**: pixel del soggetto nella mappa a colori piatti, diviso 1080x1920, nel fotogramma in cui parte l'evento. I numeri letti finora non erano confrontabili: le labbra dell'esempio danno 43,6% sul fotogramma intero e 61,5% togliendo i 250 px in alto; "schermo pieno" della tabella sopra conta i pixel non neri, che col fondo nero quasi coincide col soggetto, in città no.
- Soglie provvisorie: primo quadro e macro o sezione 40%; piano medio 25%; panorama 15% per il protagonista (il resto è il luogo). Da tarare su 100 fotogrammi votati.
- Tagliare il soggetto ai bordi è permesso, anzi utile: nel quadro delle labbra e in quello degli atomi il soggetto esce dallo schermo.
- Ogni salto di scala vuole un ponte: la stessa linea di misura, oppure un oggetto noto nel quadro.
- Mai due scale nello stesso quadro senza dirlo. Se una deformazione è esagerata per farla vedere, scriverlo in piccolo ("esagerato").

### 3.7 Camera
- Un solo movimento per immagine, con uno scopo: *avvicinarsi* = guarda qui; *girare di lato* = c'è dell'altro dietro; *seguire* = questa cosa viaggia; *salire o allontanarsi* = ecco l'insieme.
- La camera non sostituisce l'azione: un oggetto fermo con camera che gira è ancora un oggetto fermo. Oggi `turntable` fa proprio questo.
- Tra due immagini il punto importante resta nella stessa zona dello schermo, così l'occhio non lo cerca. Gli studi sui film dicono che pesa soprattutto la discontinuità dell'*azione*, poco quella di spazio e tempo (LETTO-estratto, F19). Soglia proposta: spostamento sotto il 25% della larghezza (IPOTESI).

### 3.8 Luce, fondo, materiali
- Scienza: fondo quasi nero (0,02), luce grande e morbida di lato, un riflesso piccolo. Niente controluce colorato forte: era il difetto delle labbra "di plastica".
- Luoghi: un sole basso, ombre lunghe, foschia **solo lontano**, colori spenti tranne il soggetto.
- Neri veri: il 5% più scuro sotto 0,15 nei luoghi e sotto 0,05 nella scienza. Fuoco sempre sul soggetto spiegato.

### 3.9 Testo
- Sottotitoli di 2-5 parole, una riga, posizione fissa per tutto il video, tra y 288 e 1248. L'app oggi li mette con il fondo a 27,5% dal basso, cioè y 1392 (MISURATO nel codice, `index.html`): dentro la stima "380 px" per gli Short normali, fuori dalla zona degli annunci. Alzarli a y 1248 mette d'accordo tutte le fonti.
- Etichette: 1-2 parole, al massimo 3 insieme, attaccate al pezzo, mai sovrapposte tra loro, al soggetto chiaro o ai sottotitoli.
- Niente cartello titolo all'inizio: copre il soggetto proprio quando serve.

### 3.10 Musica ed effetti
- L'app consegna a -14,0 LUFS con musica 19 dB sotto la voce (MISURATO in `audio-demo/report.jsonl`, 9 brani). È giusto: YouTube abbassa ciò che supera circa -14, valore osservato e non pubblicato da YouTube (LETTO-estratto, F20). Le guide indicano musica 12-16 dB sotto la voce: noi siamo più prudenti, bene per spiegare.
- Il suono deve appartenere all'azione: scatto quando le lastre si separano, colpo sordo del palo. L'effetto "whoosh" generico a ogni taglio è rumore. Un attimo di silenzio prima della svolta vale più di un colpo. (IPOTESI: nessuno studio trovato. Verifica: stesso video in due versioni.)

### 3.11 Chiusura
- L'ultima frase risponde alla prima riusando una sua parola; l'ultima immagine torna al soggetto dell'inizio, cambiato. L'ultimo e il primo fotogramma devono attaccarsi: niente nero, niente logo.
- Il giro completo può generare riguardate, ma YouTube non ha detto di premiarlo; una chiusura circolare non salva un inizio debole (LETTO-estratto, F21).
- Niente invito a iscriversi o "cosa ne pensi?". Motivo: aggiunge 2-3 s in cui non succede niente, proprio dove il video dovrebbe ripartire. Se il canale lo vuole, va nella descrizione. (Che faccia perdere visione è IPOTESI. Verifica: 10 video con e 10 senza, stessa curva di visione degli ultimi 3 s.)

### 3.12 Che cosa trattiene e che cosa fa scorrere via
| Trattiene | Fa scorrere via |
|---|---|
| cosa familiare mostrata come non l'hai mai vista | saluto, logo, "in questo video" |
| domanda aperta, risposta a pezzi | risposta completa alla seconda frase, poi riempitivi |
| trasformazione visibile a ogni frase | oggetto che gira su se stesso |
| numero con un paragone visivo | numero scritto grande da solo |
| "ma" a metà video | elenco di curiosità scollegate |
| fine che cambia il senso dell'inizio | invito, riepilogo |

Stato: IPOTESI ragionata, coerente con le fonti sopra. Non ho trovato studi scientifici che colleghino questi elementi alla curva di visione degli Short. Le soglie che girano ("70% deve restare") vengono da autori privati: Galloway ha visto che sotto il 60% raramente andava bene e che 70-90% era la fascia buona (LETTO-estratto, F13). La prova vera saranno i dati del canale dell'utente.

### 3.13 Il rischio della fabbrica
YouTube esclude dai guadagni i contenuti fatti in serie con uno stesso stampo e poco valore educativo; non vieta l'AI in sé (LETTO-estratto da guide concordi, F22). Le strutture diverse non bastano: devono cambiare argomento, oggetti 3D e ragionamento.

## 4. Regole che un programma può controllare

**E** = il video non si fa, si riscrive. **A** = avviso. Provate nel prototipo quelle con "sì".

| N. | Regola | Tipo | |
|---|---|---|---|
| R1 | Gancio al massimo 12 parole | E | sì |
| R2 | Il gancio non comincia con saluti o "in questo video", "sapevi che" | E | sì |
| R3 | Primo soggetto almeno 40% dello schermo (15% se è un panorama) | E | sì dichiarato |
| R4 | Qualcosa si muove già al fotogramma zero | E | sì dichiarato |
| R5 | Prima immagine tra 1,2 e 3 s | **A** | sì |
| R6 | Durata 25-50 s (ideale 32-45) | E | sì |
| R7 | 65-130 parole (ideale 80-110) | E | sì |
| R8 | Media 2,2-3,0 parole/s, pause comprese | E | sì |
| R9 | Frase al massimo 18 parole | E | sì |
| R10 | Ogni numero o fatto dichiarato ha una fonte | E | sì |
| R11 | Nessun invito generico | E | sì |
| R12 | Ogni immagine è legata a una parola che c'è nella frase | E | sì |
| R13 | Ogni immagine dura 1,0-4,5 s | **A** | sì |
| R14 | Ogni immagine ha un'azione diversa da "fermo" | E | sì |
| R15 | Soggetto almeno 25% in ogni immagine | E | sì dichiarato |
| R16 | Al massimo 3 etichette | E | sì |
| R17 | Durata mediana delle immagini 2,0-3,5 s | **A** | sì |
| R18 | Mai tre piani uguali di fila | A | sì |
| R19 | L'ultimo soggetto è quello iniziale | E | sì |
| R20 | L'ultima frase riprende una parola del gancio | A | sì |
| R21 | Almeno una svolta ("ma", "però", domanda) nel mezzo | A | sì |
| R22 | Misura: numero = pixel x scala della camera, errore sotto 5% | E | sul fotogramma |
| R23 | Rettangoli di testo mai sovrapposti; testo tra y 288 e 1248 | E | sul fotogramma |
| R24 | Movimento vero: differenza tra due fotogrammi a 0,3 s dentro il soggetto, *tolto il moto di camera* | E | sul fotogramma |
| R25 | 5% più scuro sotto 0,15 (luoghi) o 0,05 (scienza) | A | sul fotogramma |
| R26 | Primo e ultimo fotogramma simili | A | sul fotogramma |
| R27 | Struttura diversa dagli ultimi 5 video, soggetto diverso dagli ultimi 20 | E | archivio |

R5, R13 e R17 sono solo avvisi: poggiano su una fonte debole. Diventano errori quando si saranno contati a mano 20-30 Short interi.

"Dichiarato" vuol dire che il prototipo si fida del valore scritto nel copione. Nell'app R3 e R15 vanno calcolati contando i pixel del soggetto in un disegno piatto a bassa risoluzione.

**Che cosa il programma non può controllare**: se la spiegazione è vera, se il nesso di causa regge, se l'oggetto si riconosce. Il primo punto va a Fonti e Grounding; gli altri due a un modello che guarda le immagini e a una persona.

**Prova che le regole distinguono qualcosa.** Ho passato al controllo i 16 copioni di `training/seed_examples.json`, con una immagine per frase come fa oggi l'app: 16 su 16 respinti, per invito finale (16), ritmo delle immagini (16), prima immagine troppo lunga (16), testo corto (14). Parte del risultato dipende da come li ho tradotti (R19 non è significativa lì), ma l'invito e il testo corto sono dentro i copioni. **Conseguenza pratica: quei copioni insegnano al modello la forma sbagliata e vanno riscritti prima di un nuovo addestramento.**

## 5. Scaletta modello

Per 38 s: 4-5 atti, 9-10 frasi, 12-18 immagini, circa 95 parole. Un atto = una causa, 1-2 frasi (3 al massimo in apertura o chiusura), 2-4 immagini. Le immagini di un atto usano **la stessa scena 3D** con inquadrature e stati diversi: cambiare immagine non vuol dire costruire un'altra scena. Costo di scrittura MISURATO in righe corte col vocabolario Qwen3.5: 571-614 token per i tre copioni qui sotto, contro 1.415-1.599 in JSON.

| Tempo | Compito | Parole | Immagini | Regola d'oro |
|---|---|---|---|---|
| 0-2,5 | Promessa: cosa nota + cosa impossibile | 7-10 | 1-2 | si capisce senza audio |
| 2,5-7 | Quello che credi, o la prima apertura del soggetto | 8-14 | 2 | si entra dentro la cosa |
| 7-12 | "Ma": il fatto che rompe l'idea | 10-14 | 2-3 | confronto fianco a fianco |
| 12-20 | Causa 1, causa 2 | 18-24 | 3-4 | un pezzo acceso alla volta |
| 20-29 | Conseguenza, numero con paragone | 18-24 | 3-4 | il numero si vede, non si legge |
| 29-33 | Limite, eccezione, o "e se si rompe?" | 8-12 | 1-2 | onestà che riaccende |
| 33-38 | Ritorno: stessa cosa, ora la capisci | 9-13 | 2 | si attacca all'inizio |

**Formato del copione**: per ogni frase `voce`, `fonte`, e una lista di immagini con `su` (parola che comanda), `soggetto`, `azione` (un verbo), `piano`, `copre`, `etichette`. Esempio completo: `/tmp/claude-0/s/504466622366/scratchpad/progetto/copioni.json`.

**Ordine di lavoro consigliato al modello piccolo** (IPOTESI, da provare sul 2B e sul 9B): 1) fatti con fonte; 2) catena causale in 3 anelli "A quindi B quindi C"; 3) per ogni anello, *che cosa si vedrebbe cambiare*; 4) solo adesso le frasi; 5) controllo con le regole; 6) riscrittura della sola frase respinta. Scrivere prima il testo e poi cercare immagini porta alle scene decorative di oggi.

## 6. Dieci strutture

| N. | Struttura | Passi | Quando | Esempio | Come si muove l'immagine |
|---|---|---|---|---|---|
| 1 | **Caduta di scala** | cosa grande, 10 volte più vicino, ancora, fondo, risalita | una cosa che "a occhio" inganna | "Non hai mai toccato niente" | stessa linea di misura, unità che crolla |
| 2 | **Falsa credenza ribaltata** | cosa credi, prova contraria, causa vera, conseguenza | esiste un errore diffuso *documentato* | dita rugose in acqua | versione sbagliata che si rompe, poi quella giusta |
| 3 | **E se non ci fosse** | togli un pezzo, primo guasto, secondo, disastro, rimetti | parti necessarie che nessuno nota | "Una casa senza trave" | cancellazione e crollo |
| 4 | **Smontaggio a strati** | oggetto, si apre, un compito per strato, si richiude | oggetti e apparecchi | buco nel finestrino | esploso, un pezzo acceso |
| 5 | **Dal visibile al nascosto** | luogo noto, si scende sotto, chi regge davvero, si risale | luoghi, costruzioni, corpo | Rialto sui pali | camera continua in verticale |
| 6 | **Un viaggio** | segui *una* cosa dall'ingresso all'uscita | processi: cibo, posta, acqua, segnale | "Dove va l'acqua del lavandino" | camera che insegue, tappe |
| 7 | **Problema e tre tentativi** | problema, soluzione ovvia fallisce, seconda fallisce, quella vera | invenzioni, ingegneria | "Come si costruisce un pilone in mezzo al mare" | ogni tentativo fallisce sotto gli occhi |
| 8 | **Due a confronto** | stessa prova, due cose, una vince, il perché | materiali, animali, forme | "Arco o trave?" | schermo diviso, stessa inquadratura |
| 9 | **Tempo compresso** | un secondo, un giorno, un anno, un milione | erosione, crescita, orbite | "La montagna che si sposta" | camera ferma, il mondo cambia |
| 10 | **Indagine** | traccia strana, due sospetti, prova che ne elimina uno, colpevole | fenomeni con ipotesi rivali | "Chi ha bucato questa foglia?" | dettaglio, ricostruzione, ritorno alla traccia |

**Scelta automatica.** Domande in fila: c'è un errore comune provato? 2. C'è un dentro da aprire? 4. È un luogo? 5. Qualcosa si sposta? 6. Cambia nel tempo? 9. Dipende dalla grandezza? 1. Si confronta? 8. È nato da un problema? 7. Se togli un pezzo crolla? 3. Nessuna: 10. Tra quelle possibili si prende la meno usata di recente.

**Altre leve per non ripetersi**: tipo di apertura (domanda, affermazione, numero, scena già in corso), posizione della svolta, fondo vuoto o mondo, persona ("tu", "loro", la cosa stessa). 10 strutture x 4 aperture x 2 mondi = 80 combinazioni, prima di contare gli argomenti.

## 7. Tre copioni d'esempio

Tempi **stimati**: 2,75 parole/s mentre parla più pause, che dà 2,42-2,49 parole/s in tutto, in linea con la voce misurata (2,37-2,48). Nell'app li sostituisce il tempo vero delle parole. Esito delle regole scritto sotto ogni titolo. Nessuno è stato renderizzato.

### Perché le dita si raggrinziscono in acqua?
Struttura 2, falsa credenza ribaltata. 101 parole, 40.7 s stimati, 2.48 parole/s, 18 immagini, mediana 2.1 s, 25 cambi/min. Errori: nessuno. Avvisi: nessuno.

| Tempo | Voce (parola che comanda in **grassetto**) | Cosa si vede e cosa succede | Piano, copertura | Fonte |
|---|---|---|---|---|
| 0.0-2.9 | **In** acqua, le tue dita non si gonfiano: si restringono. | polpastrello; l'acqua sale e lo copre | macro, 60% | [D1](https://onlinelibrary.wiley.com/doi/10.1002/mus.10323) |
| 2.9-4.0 | … **restringono** | polpastrello; le pieghe si formano sotto gli occhi | macro, 70% |  |
| 4.0-7.3 | **Sembra** pelle che si inzuppa, come una spugna. | pelle in sezione; gocce azzurre scendono verso l'interno, poi rimbalzano | sezione, 80% |  |
| 7.3-8.8 | **Ma** se il nervo del dito è tagliato, le pieghe non arrivano. | dito trasparente; il nervo giallo si accende dalla mano alla punta [nervo] | medio, 55% | [D6](https://www.scielo.br/j/anp/a/hdzv9mY7G9wPkyCvCHwcv9q/) |
| 8.8-10.3 | … **dito** | dito trasparente; il nervo si interrompe e si spegne | macro, 60% |  |
| 10.3-12.1 | … **pieghe** | due dita affiancate; uno si riempie di pieghe, l'altro resta liscio | medio, 60% |  |
| 12.1-14.1 | **Il** comando parte dai nervi: i vasi sanguigni si stringono. | dito trasparente; un impulso corre lungo il nervo | segue, 55% | [D1](https://onlinelibrary.wiley.com/doi/10.1002/mus.10323) |
| 14.1-16.1 | … **vasi** | polpastrello in sezione; i vasi rossi si assottigliano [vasi] | sezione, 85% |  |
| 16.1-18.3 | **La** polpa perde volume, la pelle sopra no, e si piega. | polpastrello in sezione; la polpa rosa cala [polpa] | sezione, 85% | [D2](https://pmc.ncbi.nlm.nih.gov/articles/PMC3639753/) |
| 18.3-20.5 | … **pelle** | polpastrello in sezione; la pelle ora troppo grande si increspa [pelle] | macro, 80% |  |
| 20.5-23.5 | **A** cosa serve? Forse a tenere meglio. | bicchiere bagnato; scivola tra due dita lisce | medio, 50% |  |
| 23.5-26.9 | **Uno** studio del 2013 diceva di sì: biglie bagnate, spostate più in fretta. | due mani con biglie bagnate; una biglia sfugge alla mano liscia | alto, 50% | [D5](https://pubmed.ncbi.nlm.nih.gov/24416318/) |
| 26.9-28.6 | … **spostate** | due mani con biglie bagnate; la mano rugosa svuota prima la ciotola | medio, 50% |  |
| 28.6-31.6 | **Uno** del 2014, però, non l'ha ritrovato. | due mani con biglie bagnate; mano liscia e mano rugosa finiscono insieme | alto, 50% | [D4](https://pmc.ncbi.nlm.nih.gov/articles/PMC3885627/) |
| 31.6-34.2 | **Nel** 2021 hanno misurato che basta meno forza sul bagnato. | due dita e cilindro bagnato; le dita rugose lo sollevano | medio, 50% | [D3](https://pmc.ncbi.nlm.nih.gov/articles/PMC8294484/) |
| 34.2-35.6 | … **forza** | due dita e cilindro bagnato; la freccia della forza si accorcia [forza] | segue, 60% |  |
| 35.6-39.4 | **Quindi** non è l'acqua che ti gonfia le dita: sei tu che stringi. | polpastrello; le pieghe si vedono da vicinissimo | macro, 70% | [D1](https://onlinelibrary.wiley.com/doi/10.1002/mus.10323) |
| 39.4-40.7 | … **tu** | polpastrello; l'acqua scende, la pelle torna liscia come all'inizio | macro, 60% |  |

### Perché il finestrino dell'aereo ha un buco?
Struttura 4, smontaggio a strati. 95 parole, 38.8 s stimati, 2.45 parole/s, 17 immagini, mediana 2.4 s, 25 cambi/min. Errori: nessuno. Avvisi: nessuno.

| Tempo | Voce (parola che comanda in **grassetto**) | Cosa si vede e cosa succede | Piano, copertura | Fonte |
|---|---|---|---|---|
| 0.0-1.3 | **Perché** l'aereo ha un buco nel finestrino? | finestrino; la camera corre verso il forellino, fuori scorrono le nuvole | medio, 65% |  |
| 1.3-3.2 | … **buco** | finestrino; il forellino riempie lo schermo | macro, 70% |  |
| 3.2-4.5 | **Perché** non è un vetro solo: sono tre lastre. | finestrino di profilo; la camera gira di lato | medio, 55% | [A1](https://gizmodo.com/why-is-there-a-hole-in-airplane-windows-1703660371) |
| 4.5-6.9 | … **vetro** | tre lastre; si separano una dopo l'altra [interna, di mezzo, esterna] | esploso, 60% |  |
| 6.9-10.2 | **Quella** che tocchi tu ferma solo i graffi. | lastra interna; un dito la tocca, un graffio resta lì | macro, 60% | [A1](https://gizmodo.com/why-is-there-a-hole-in-airplane-windows-1703660371) |
| 10.2-13.2 | **Le** altre due devono reggere la pressione. | due lastre strutturali; si accendono, la prima si fa trasparente | esploso, 60% | [A1](https://gizmodo.com/why-is-there-a-hole-in-airplane-windows-1703660371) |
| 13.2-16.8 | **Ad** alta quota l'aria della cabina spinge verso fuori. | aereo e poi parete in sezione; puntini d'aria premono contro la parete | sezione, 70% | [A1](https://gizmodo.com/why-is-there-a-hole-in-airplane-windows-1703660371) |
| 16.8-19.7 | **Il** buco sta nella lastra di mezzo, e fa passare quell'aria. | lastra di mezzo; la camera scende sul foro | macro, 60% | [A1](https://gizmodo.com/why-is-there-a-hole-in-airplane-windows-1703660371) |
| 19.7-21.2 | … **passare** | lastra di mezzo; i puntini attraversano il foro e riempiono lo spazio [aria] | sezione, 80% |  |
| 21.2-23.9 | **Pressione** uguale sui due lati: lo sforzo va tutto all'esterna. | tre lastre in sezione; frecce uguali si annullano ai lati di quella di mezzo | sezione, 70% | [A1](https://gizmodo.com/why-is-there-a-hole-in-airplane-windows-1703660371) |
| 23.9-25.3 | … **tutto** | lastra esterna; si colora e flette appena, visibilmente esagerata [sforzo] | macro, 70% |  |
| 25.3-26.8 | **E** se si rompe? C'è quella di mezzo, di riserva. | lastra esterna; una crepa la attraversa | macro, 80% | [A1](https://gizmodo.com/why-is-there-a-hole-in-airplane-windows-1703660371) |
| 26.8-29.3 | … **quella** | lastra di mezzo; si illumina e prende le frecce [riserva] | sezione, 70% |  |
| 29.3-31.8 | **In** più, da lì esce l'umidità, e il finestrino si appanna meno. | finestrino; la nebbia si ritira a partire dal foro | macro, 70% | [A2](https://www.mentalfloss.com/transportation/planes-airports/why-airplane-windows-have-tiny-holes) |
| 31.8-34.1 | … **finestrino** | finestrino; dietro torna nitida l'ala con le nuvole | medio, 65% |  |
| 34.1-36.4 | **Quel** buco nel finestrino non è un difetto: tiene pronta la riserva. | tre lastre; si richiudono in un colpo | esploso, 60% | [A1](https://gizmodo.com/why-is-there-a-hole-in-airplane-windows-1703660371) |
| 36.4-38.8 | … **difetto** | finestrino; la camera indietreggia fino alla prima inquadratura | medio, 65% |  |

### Su cosa poggia davvero il ponte di Rialto?
Struttura 5, dal visibile al nascosto. 87 parole, 35.9 s stimati, 2.42 parole/s, 15 immagini, mediana 2.2 s, 23 cambi/min. Errori: nessuno. Avvisi: nessuno.

| Tempo | Voce (parola che comanda in **grassetto**) | Cosa si vede e cosa succede | Piano, copertura | Fonte |
|---|---|---|---|---|
| 0.0-1.6 | **Questo** ponte di pietra poggia sul legno. | ponte di Rialto; volo radente sull'acqua verso l'arco | generale, 55% | [V1](https://www.sciencedirect.com/science/article/abs/pii/S1296207418303868) |
| 1.6-2.9 | … **poggia** | ponte di Rialto; la camera si tuffa e scopre la foresta di pali | segue, 80% |  |
| 2.9-5.1 | **Sotto** Venezia c'è acqua, e poi fango molle. | laguna in sezione; la camera scende attraverso l'acqua | sezione, 90% | [V3](https://visit.venice.it/plan-your-trip/how-was-venice-built) |
| 5.1-6.3 | … **fango** | laguna in sezione; un blocco di pietra affonda nel fango [fango] | sezione, 70% |  |
| 6.3-8.4 | **Così**, prima della pietra, piantarono migliaia di pali. | palo di legno; un maglio lo batte, affonda a ogni colpo | medio, 50% | [V2](https://visit.venice.it/things-to-do/rialto-bridge) |
| 8.4-9.6 | … **migliaia** | foresta di pali; i pali si moltiplicano fino all'orizzonte | alto, 80% |  |
| 9.6-12.9 | **Soprattutto** tronchi di ontano, e qualcuno di larice. | tronco tagliato; ruota e mostra gli anelli [ontano, larice] | macro, 70% | [V1](https://www.sciencedirect.com/science/article/abs/pii/S1296207418303868) |
| 12.9-16.2 | **Attraversano** il fango e puntano all'argilla più compatta. | palo di legno; la camera scende con lui fino allo strato chiaro [argilla] | segue, 50% | [V2](https://visit.venice.it/things-to-do/rialto-bridge) |
| 16.2-19.0 | **Ma** il legno bagnato non marcisce? | palo di legno; all'aria i funghi lo coprono e si sbriciola | macro, 60% |  |
| 19.0-23.4 | **Ai** funghi serve ossigeno, e lì sotto quasi non ce n'è. | palo di legno; bollicine d'ossigeno restano in alto, il fango chiude tutto [ossigeno] | sezione, 70% | [V4](https://www.factsmate.com/fact/venice-built-on-millions-of-wooden-piles) |
| 23.4-26.0 | **I** ricercatori hanno esaminato quei pali: in generale stanno bene. | palo di legno; un prelievo sottile esce dal legno | medio, 60% | [V1](https://www.sciencedirect.com/science/article/abs/pii/S1296207418303868) |
| 26.0-27.5 | … **generale** | fibre del legno; al microscopio le celle sono quasi tutte intere | macro, 90% |  |
| 27.5-31.2 | **Un** campione di ontano, però, era pieno di batteri. | fibre del legno; macchie scure mangiano le pareti delle celle [batteri] | macro, 90% | [V1](https://www.sciencedirect.com/science/article/abs/pii/S1296207418303868) |
| 31.2-33.9 | **Tu** fotografi la pietra del ponte: il lavoro lo fa il legno. | foresta di pali; la camera risale lungo i pali | segue, 70% | [V1](https://www.sciencedirect.com/science/article/abs/pii/S1296207418303868) |
| 33.9-35.9 | … **lavoro** | ponte di Rialto; riemerge sull'acqua, stessa inquadratura dell'inizio | generale, 55% |  |

### Note di verità sui copioni
- **Dita.** Assenza di pieghe col nervo tagliato e ruolo dei vasi: rassegna clinica D6 (LETTO-estratto). Il restringimento della polpa resta da confermare aprendo D1 e D2. L'utilità è discussa e il copione ora lo racconta giusto: 2013 vantaggio con oggetti bagnati (20 persone, descritto in D5), 2014 non ritrovato (40 persone, D4 e D5), 2021 meno forza di presa (D3), che è un'altra misura e non una rivincita. Il "12% più in fretta" del 2013 viene da un comunicato che non ho potuto riaprire: **non è nel copione**. "La pelle sopra no" è una semplificazione: lo strato esterno assorbe un po' d'acqua. La frase finale dice solo che il gonfiore non è la causa: non nega che la pelle si bagni.
- **Aereo.** Tre lastre, foro in quella di mezzo, sforzo su quella esterna, riserva: concordi più fonti divulgative che riportano tecnici del settore. Non ho letto il manuale o la norma. "Vetro" è parola comune: di solito è plastica trasparente. La posizione e la struttura possono variare tra modelli.
- **Rialto.** Ontano e larice, buono stato generale, un campione molto attaccato: studio scientifico (V1). Il numero dei pali è discorde (circa 12.000 il più ripetuto, altri 14.000): per questo si dice "migliaia". Ossigeno e funghi: fonte divulgativa (V4), da confermare. L'argilla compatta è riferita al ponte; molti pali di Venezia sono corti (1-3,5 m, V3) e non ci arrivano: non generalizzare.

### Quali scene sono difficili per il nostro 3D
Facili: lastre, frecce, fori, pali ripetuti, sezione del terreno. Medie: ponte di Rialto riconoscibile, nebbia che si ritira. Difficili: polpastrello credibile con pieghe che si formano (serve una deformazione della superficie, non un oggetto statico). **Consiglio: provare per primo l'aereo.** È quello con più spiegazione e meno rischio di aspetto finto.

## 8. Che cosa oggi va contro queste regole nel codice
MISURATO leggendo `v3-uno`:
- `Agents.swift`, `screenwriter`: "5-7 frasi, una per scena" e "ultima: chiusura con un invito a iscriversi". Contro R11, R13, R17, R19.
- `RuleBook.swift`: `directorRules` impone apertura "reveal" e chiusura con invito; vieta il testo solo nel 15% in basso, troppo poco. `writerRules` ripete l'invito. `shortenInvite` lo accorcia invece di toglierlo.
- `RuleBook.swift`: `minShot` = 2 s vale per la *scena-frase*: va bene, ma manca il livello "immagine" dentro la frase.
- `RuleBook.hookProblems`: ammette 45 parole, circa 18 s: troppo poche per una catena causa-effetto.
- `Models.swift`: `ShotStyle` e `HeroShape` descrivono decorazioni (nodo, sfere, città di cubi), non soggetti che fanno qualcosa.
- `main.js`: i tempi delle parole muovono i sottotitoli, non le azioni.
- `seed_examples.json`: vedi capitolo 4.

Altri worktree stanno già sostituendo i soggetti astratti (`v3-qualita`) e aggiungendo scene di scienza e città (`v3-esempi`): qui parlo dell'app unita.

## 9. Come chiudere i dubbi
1. **Guardare davvero i due esempi.** Basta che l'utente registri lo schermo e mandi i file: si misurano tagli, parole al secondo, volume, chiusura. È il dato mancante più importante.
2. **Prova su 5 persone**: Short senza audio per 5 s, poi "che cosa hai visto?". Se 4 su 5 non nominano il soggetto, si rifà la prima inquadratura.
3. **Prova di comprensione**: dopo il video, "spiegamelo in una frase". Vale più di un voto.
4. **Dati del canale**: dopo 10 video, confrontare quota rimasta e punto di caduta con struttura, prima immagine e durata. Pochi video non danno prove: solo indizi.

## 10. Fonti
Estratti di ricerca letti, non pagine intere. (S) = scientifica, (U) = fonte ufficiale o suoi portavoce, (B) = blog o venditore.
- F1 (B) [ReelPantry, 4 canali misurati](https://www.reelpantry.com/guides/how-to-make-animated-explainer-videos-like-zack-d-films)
- F2 (B, attribuiscono a Google) [Kreatli](https://kreatli.com/safe-zone-checker/youtube-safe-zone-checker), [altri margini a confronto](https://dev.to/amit_tripathi_6dfab6fde49/1080x1920-safe-zones-for-youtube-shorts-reels-and-tiktok-exact-pixels-pixel-loss-math-and-fof)
- F3 [Dezeen, Mountain Dwellings](https://www.dezeen.com/?p=9663), [ArchDaily](https://www.archdaily.com/15022/mountain-dwellings-big)
- F4 (U, riportato) [TechCrunch](https://techcrunch.com/2023/08/25/youtube-demystifies-the-shorts-algorithm-views-and-answers-other-creator-questions/), [Search Engine Journal](https://www.searchenginejournal.com/youtube-explains-how-shorts-algorithm-works/494953/), [guida YouTube agli Short](https://blog.youtube/creator-and-artist-stories/your-guide-to-getting-started-with-youtube-shorts/)
- F5 (B) [ViewGum, conteggio visualizzazioni](https://viewgum.com/guides/how-youtube-counts-shorts-views)
- F6 (S) [Potter 2014](https://pubmed.ncbi.nlm.nih.gov/24374558/), [dato del 1976 citato qui](https://dspace.mit.edu/bitstream/1721.1/116829/2/13423_2017_1295_ReferencePDF.pdf)
- F7 (S) [Franconeri e Simons 2003](https://visualcognition.psych.northwestern.edu/publications/FranconeriSimons_Motion.pdf), [critica](https://link.springer.com/article/10.3758/BF03206486)
- F8 (B) [Overseeros](https://www.overseeros.com/blog/youtube-shorts-hooks-study)
- F9 (S) [Analisi razionale della curiosità](https://arxiv.org/pdf/1705.04351)
- F10 (B) [TownRule su Zack D. Films](https://townrule.com/guides/how-zack-d-films-makes-his-videos/), [vidIQ](https://vidiq.com/youtube-stats/channel/@zackdfilms/videos/)
- F11 (S) [Dettagli seducenti, 58 studi](https://news.wsu.edu/press-release/2020/03/19/seductive-details-inhibit-learning)
- F12 (S) [Guo, Kim, Rubin 2014](https://www.doi.org/10.1145/2556325.2566239)
- F13 (B) [Galloway, testo originale](https://threadreaderapp.com/thread/1646898356419981315.html), [riassunto 70-90%](https://www.digitalinformationworld.com/2023/04/paddy-galloway-decoded-youtube-shorts.html)
- F14 (B) [Fliki](https://fliki.ai/masterclass/tutorials/how-to-get-more-views-on-youtube-shorts)
- F15 (S) [Lang e altri 1999](https://psycnet.apa.org/record/1999-15419-001), [effetti dei tagli](https://www.researchgate.net/publication/249025611_The_Effects_of_Edits_on_Arousal_Attention_and_Memory_for_Television_Messages_When_an_Edit_Is_an_Edit_Can_an_Edit_Be_Too_Much)
- F16 (S) [Mayer e Fiorella](https://www.cambridge.org/core/books/abs/cambridge-handbook-of-multimedia-learning/principles-for-reducing-extraneous-processing-in-multimedia-learning-coherence-signaling-redundancy-spatial-contiguity-and-temporal-contiguity-principles/CD5B7AE1279A9AB81F8EEBB53DBEC86E)
- F17 (S) [Ridondanza rivista](https://www.researchgate.net/publication/232540768_Revising_the_Redundancy_Principle_in_Multimedia_Learning)
- F18 (S) [Metanalisi 2025](https://www.sciencedirect.com/science/article/pii/S1747938X25000673)
- F19 (S) [Magliano e Zacks](https://pmc.ncbi.nlm.nih.gov/articles/PMC3208769)
- F20 (B) [LoudMeter](https://www.loudmeter.net/youtube-loudness), [livello della musica](https://www.getloopmaker.com/blog/lufs-for-youtube-audio-guide/)
- F21 (B) [ContentStudio](https://contentstudio.io/blog/youtube-shorts-analytics-guide), [FalconVid](https://falconvid.ai/blog/youtube-shorts-loop-ending)
- F22 (B) [Fliki sulla regola di luglio 2025](https://fliki.ai/blog/youtube-monetization-policy-2025)
- D1-D6, A1-A2, V1-V4: collegate nelle tabelle dei copioni.
