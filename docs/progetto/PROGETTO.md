# YT Manager AI: il progetto unico

Studio chiuso il 25/12/2026. Nessun codice dell'app toccato. Da qui si costruisce: se un altro documento dice il contrario, vale questo.

**Segni.** MISURATO = contato qui, con il come. LETTO = pagina o codice aperto. LETTO-estratto = visto solo nel riassunto di una ricerca, da riaprire. IPOTESI = da verificare, con la prova accanto. RIFERITO = detto da altri senza file di prova: non si usa per decidere.
**Prove sul telefono** (dettagli in `chip.md` 9): M1 memoria, M2 un fotogramma smontato, M3 codifica nella pagina, M4 velocita' dell'AI, M5 tre Short di fila. **Prove sui testi** (`ai.md` 7.3): P1-P9.
**Prove in** `video.md`, `ai.md`, `chip.md`, `resa.md`, `prodotto.md`, tutti nella stessa cartella e corretti dopo la critica.

**Quattro cose che oggi nessuno sa**, e che possono cambiare il piano:
1. Come si muovono, parlano e finiscono i due Short d'esempio: ne abbiamo visto 2 e 3 fotogrammi diversi, non i video.
2. Un solo tempo vero dell'iPhone 15 Pro Max.
3. Se il modello 4B sa scrivere una spiegazione con immagini. Nessuna prova dall'inizio alla fine.
4. Quale Mac del 2017 e' (scheda grafica e macOS).

---

## 1. Obiettivo e principi

**Obiettivo:** una persona scrive "perche' il finestrino dell'aereo ha un buco?" e riceve uno Short di 32-45 secondi in cui **ogni frase si vede succedere**, con misure vere e un aspetto che regge accanto ai due esempi.

| # | Principio | Perche' | Stato |
|---|---|---|---|
| 1 | L'immagine E' il ragionamento | Nei fotogrammi degli esempi la frase corrisponde a cio' che si vede: distanza che cala, tetto che diventa giardino. Da noi l'oggetto scelto per parole e' giusto 18 volte su 48 | MISURATO, un solo lettore |
| 2 | Prima perche', poi frase e immagine insieme | Scrivere il testo e cercare dopo un oggetto produce decorazioni. Voce e immagine contemporanee aiutano a capire: d mediana 1,31, 8 prove su 8 ([Mayer](https://www.cambridge.org/core/books/abs/multimedia-learning/temporal-contiguity-principle/2236655CB3759154DF148595FF2EC1FC)), ma sono lezioni, non Short | LETTO-estratto; che P1 vinca e' IPOTESI |
| 3 | Il modello sceglie cosa e perche', il codice calcola dove, quanto, quando | Anche i modelli grandi azzeccano il significato (0,8) e sbagliano la geometria (0,35) ([P3D-Bench](https://arxiv.org/html/2606.11152)) | LETTO |
| 4 | Un numero ha una sola origine: la scheda del fatto | Da li' vanno nella voce, nella scritta e nel righello. Oggi il righello sbaglia di 12 volte | MISURATO, `resa.md` 5 |
| 5 | Correggere prima della parte cara | 15 immagini ferme costano l'1,3% dei fotogrammi di uno Short | conto |
| 6 | Si salva a pezzi, si rifa' un pezzo | iOS ferma il 3D appena si esce dall'app; un difetto non deve costare tutto | LETTO, `chip.md` 2 |
| 7 | Una sola scena per due macchine | Una correzione vale per iPhone e Mac. E' gia' cosi' (`training/pc/studio/pagina.js`) | LETTO |
| 8 | Prima un video bello, poi l'app | Con un solo Short al livello giusto si scopre quasi tutto cio' che manca; con venti schermate no | scelta |
| 9 | Dire cosa non si e' visto o non si sa | Un numero falso e' peggio di nessun numero | scelta |

---

## 2. Architettura

```
TELEFONO (decide sempre lui)
 frase o link
   -> FONTI (codice) -> NOTAIO -> SPIEGATORE -> AUTORE          modello 4B in memoria
   -> [modello fuori] COMPILATORE -> IMMAGINI FERME -> CONTI     3D in memoria
   -> [modello dentro] OCCHIO -> RIPARATORE (max 2 giri)
   -> SCHEDA DEL VIDEO  <- l'utente: "Fallo" o "cambia questa"
   -> VOCE -> TEMPI DELLE PAROLE -> LINEA DEL TEMPO
   -> RESA per atti  (telefono da solo, oppure telefono e Mac insieme col cavo: 3.8 bis)
   -> musica e unione -> CONTROLLO -> l'utente: "Programma" -> YOUTUBE
   -> REGISTRO e numeri dopo 7 giorni
```

- **Modello e 3D mai insieme in memoria.** Perche': fino a 3,2 GiB di modello piu' il 3D su 8 GB fa chiudere l'app. La regola c'e' gia' (`cediAl3D`). Costa due caricamenti, non dieci.
- **5 chiamate al modello** (Notaio, Spiegatore, Autore, Occhio, Riparatore), piu' una se l'idea la deve trovare l'app. Spariscono Art director, Regista e il voto del Critico: scelgono etichette o giudicano se stessi (`ai.md` 2).
- **Ogni passo scrive un file** in una cartella del progetto (`fatti.json`, `atti.txt`, `scena.json`, `voce.wav`, `tempi.json`, `atto-1.mp4`...). Perche': si riparte da li' e si capisce chi ha sbagliato.

---

## 3. I contratti

### 3.1 Copione: atto -> frasi -> immagini
Un solo formato per tutti. Chiude quattro definizioni che si contraddicevano.

| Livello | Che cos'e' | Quanti, in 38 s |
|---|---|---|
| Atto | **una causa**, una sola scena 3D | 4-5 |
| Frase | cio' che si sente, massimo 18 parole, gancio 12 | 9-10 (1-2 per atto, 3 in apertura o chiusura) |
| Immagine | un cambio che si vede: stato, taglio, piano | 12-18 (2-4 per atto) |

Righe corte, non JSON:
```
D  Perche' il finestrino dell'aereo ha un buco?
R  Tiene pronta la lastra di riserva
A2 causa: lo sforzo va tutto alla lastra esterna | scena: lastre pezzi=3 foro=mezzo
F4 Il buco sta nella lastra di mezzo, e fa passare quell'aria. | S3
 buco    | lastra.mezzo | attraversa | prima: aria da un lato | dopo: aria da due lati | macro
 passare | aria         | riempie    | prima: vuoto           | dopo: pieno            | sezione
```
- **Perche' righe:** MISURATO col vocabolario Qwen3.5 (`tmp-mlx/token_copione.py`), un copione intero costa **571-665 token** contro 1.487-1.608 in JSON. Una riga rotta non butta le altre. Manca il conto di "prima/dopo": stima +20% (IPOTESI).
- **Perche' una grammatica che obbliga la forma:** da testo a 3D, in P3D-Bench, gli errori principali sono di sintassi (73% e 50%). Libero nello Spiegatore, vincolato in Notaio e Autore. Libreria da provare: [mlx-swift-structured](https://github.com/petrukha-ivan/mlx-swift-structured) (LETTO-estratto; compatibilita' con la 3.33.0 da controllare). Piano B: si rilegge riga per riga e si richiede solo quella rotta.
- **Bloccano:** nessun fatto senza fonte; niente saluti ne' "iscriviti"; ogni immagine ha un evento e una parola presente nella frase; la fine risponde al gancio; durata 25-50 s. **Avvisano soltanto:** durata della prima immagine, 1-4,5 s per immagine, mediana 2-3,5 s. Perche' solo avvisi: la fonte e' una guida di un venditore ([ReelPantry](https://www.reelpantry.com/guides/how-to-make-animated-explainer-videos-like-zack-d-films)) non riaperta. Diventano blocchi dopo aver contato a mano 20-30 Short.

**Scheda del fatto:** `S3 | soggetto | proprieta' | valore | unita' | condizione | citazione esatta | sito`. Il codice controlla che la citazione esista davvero nella pagina e contenga valore e unita'. Il modello scrive `{S3}`, il numero lo mette il codice.

### 3.1 bis Prima le frasi, poi le immagini (26/12: vince su 3.1 dove dicono cose diverse)
**Misurato (altra sessione, ramo lavori/modello, 30 temi, due lettori-modello):** il giro con atti, frasi e immagini scritti in un colpo solo NON passa P1: vince 12 e 11 coppie su 30, ne servivano 20. Copioni con almeno un falso 20 e 16 su 30 (vecchio 15 e 16). Nessuno su 30 rispetta la forma: eventi inventati 27, parola dell'immagine assente dalla frase 24, atti in numero sbagliato 20. P3: ferma 12 falsi su 12, ma blocca 9 domande vere su 30.
**Decisione (da provare, non ancora misurata):**
1. **Chiamata 1, solo frasi:** domanda, schede col testo intero della fonte, catena dei perche'. Il modello scrive frasi parlate, ognuna col numero della sua scheda. Niente eventi, piani, atti ne' prima/dopo.
2. **Controllo delle frasi prima di ogni disegno:** fonte, risposta al gancio, niente idea ripetuta (due frasi che poggiano sulla stessa scheda e dicono lo stesso: ne resta una), italiano parlato e non telegrafico.
3. **Le immagini dopo:** le sceglie il codice dal catalogo; una seconda chiamata solo dove c'e' piu' di una possibilita', a scelta chiusa (numero fra opzioni). Parola d'aggancio presa dalla frase dal codice. Atti contati dal codice.
4. **Controllore dei fatti:** il modello da' solo il numero della frase della fonte, la copia la fa il codice. Troppa severita' si corregge su domande nuove, tenendo 12 falsi fermati su 12.
5. **Se dopo i controlli restano poche frasi buone**, Short piu' corto o avviso onesto: mai riempire ripetendo.
**Primo riscontro (6 temi, due lettori-modello, voto su 10; pochi per una conferma):** 4B oggi 4,1, atti 2,9/3,2, SOLO FRASI 6,0 (1 copione con un falso su 6); maestro 35B 6,3, 3,5/3,3, 6,6. Il guasto era il metodo. In corso P1b: 30 temi nuovi. Istruzioni: `training/fatti/p1.py` sul ramo lavori/modello. In Swift: testi e parametri in un file solo; parole inesistenti fermate; "una seconda volta" non e' una ripetizione; ogni frase deve avere senso da sola; l'ultima risponde al perche'.
**P1b PASSATA (30 temi nuovi, soglia 20 fissata prima):** "solo frasi" vince 22 e 23 coppie su 30. Voto 5,5 contro 3,8. Rispondono alla domanda 29 su 30. MA un copione su tre ha ancora un falso (10 su 30; prima 15): per questo ogni frase resta controllata contro la fonte e il pilota resta fermo sugli Short spiegati. Lettori = due modelli uguali. Metodo deciso: in Swift sul ramo v3-frasi. La porta sulle domande NON e' congelata: P3b ferma 12 falsi su 12 ma blocca 5 vere su 30 (massimo 3).
**Pilota automatico:** per gli Short spiegati resta fermo sulla scheda "Fallo" finche' P1 e i falsi non passano sul giro nuovo. L'utente puo' sempre leggere, correggere e fare il video.

### 3.2 Scena
**Livello approvato dall'utente (26/12):** finestrino corretto (campione/giro1/short.mp4) e immagini di Rialto (campione2/rialto): "gia' se facesse i video cosi' sarebbero buoni". E' il minimo per ogni Short generato dall'app: non si scende sotto, e niente altri cambi di stile. Il lavoro che resta e' farli uscire cosi' dalla catena dell'app, senza mano nostra.

```
scena: costruttore + parametri di significato        (mai coordinate scritte dal modello)
soggetti: nome -> gruppo 3D, ancora per etichette, unita' propria, tinta nella mappa piatta
eventi: avvicina allontana zoom_scala seziona apre attraversa scorre riempie conta confronta trasforma cede accende sorvola
stato(t): dipende SOLO da t e dal seme
```
- **Perche' solo da t:** cosi' si salta a un istante, si rifa' un atto, e due macchine danno la stessa immagine. Il Mac lavora gia' con questa ipotesi (LETTO, `fai_video.py`). Prova: stesso fotogramma chiesto in ordine diverso = stessi pixel.
- **Livello alto:** costruttori fatti bene da noi. **Riserva:** la scultura libera di `scrive/`, che entra solo se il soggetto viene riconosciuto alla cieca; poi foto vera con licenza; poi si cambia evento. Mai una forma astratta.
- **Salti di scala** (labbra 3,13 mm -> atomi 1,79 nm, 1,75 milioni di volte): ogni soggetto resta nella **sua** unita', quindi i numeri del computer non perdono precisione; durante il salto i due gruppi convivono 0,6-3 s con ingrandimento e dissolvenza, e cambia solo l'unita' della misura. `scienza.js` (`passi`, `salto`, `preparaMisura`) lo fa gia' (LETTO). Manca: agganciare il salto alla parola e caricare il secondo soggetto prima (tetto texture 0,4 GB per i due insieme).
- **Righello:** `valore scritto = pixel della linea x scala della camera`. Non lo scrive mai il copione. Errore massimo 5%.
- **Tetto triangoli** per passata: 1,2 milioni finche' M2 non dice altro. Oggi le citta' intere ne hanno 2-7 milioni, i luoghi da soli 0,2-1,2 (MISURATO, `chip.md` 4.4 bis).

### 3.3 Linea del tempo
- Unita': il fotogramma, 30 al secondo. La voce comanda: i suoi tempi diventano fotogrammi, le azioni si agganciano alla parola, la musica si adatta dopo.
- Movimento che parte 0,1-0,2 s prima della parola e arriva sulla parola: **IPOTESI**. Gli studi dicono "insieme e' meglio che dopo", non decimi di secondo. Prova: tre versioni a 0 / 0,15 / 0,4 s, senza dire quale.
- Da dove vengono i tempi: sezione 3.5. Se una parola non si trova, l'evento parte a inizio frase e resta un segno nel registro.
- **Pezzo = atto**, che comincia con un fotogramma completo e non dipende dal precedente. Per salvare e ripartire: [`AVAssetWritingPlanner`](https://developer.apple.com/documentation/avfoundation/avassetwritingplanner), nuovo in **iOS 27**. LETTO: scrive a segmenti e, se l'app viene chiusa di colpo, riparte "at the first step that wasn't previously completed"; evita difetti fra un segmento e l'altro. Risolve quasi da solo ripresa, calore e "rifai la scena 3". Da provare in LiveContainer.
- Piano B: un mp4 per atto, uniti senza ricomprimere con `AVMutableComposition`, come fa gia' `Muxer` per l'audio.

### 3.4 Resa
**Motore: Three.js/WebGL 2 corretto, modelli preparati una volta in Blender.** E' una **decisione di costo**: evita di riscrivere tutto e vale su due macchine. Non e' dimostrato che basti. Si riapre se, dopo i primi 13 punti di `resa.md` 9, un confronto alla cieca dice "non basta" e il motivo e' la luce.

**Tabella unica dei campioni** (sostituisce quelle di `chip.md` e `resa.md`). Tempi IPOTESI, 1080x1920, senza cattura:

| Tipo di immagine | Campioni | Luce ambiente e ombre | A freddo | A caldo (x1,67) |
|---|---|---|---|---|
| Sezione, schema, oggetto medio | 8 | cupola con ombre + riempimento debole | 102 ms | 170 ms |
| Primo piano di pelle, cellule, atomi | 16 | idem | 205 ms | 342 ms |
| Luogo isolato | 8 | sole + occlusione della citta' che c'e' gia' | 80 ms | 133 ms |
| Citta' intera | 8 | idem | **ignoto** | **ignoto** |
| Immagini ferme della scheda | 16 | come il video | - | - |

Mai sotto 8: sotto, crescono scintille e copie, e a 4 si accende un altro antialias che mangia 100 MB. I primi piani a 16 stanno sotto un terzo del video. M2 conferma o cambia i numeri; se cambia, si cambia **questa** tabella.

**Aspetto, dagli esempi (MISURATO sui fotogrammi):** un soggetto enorme; fondo o vuoto nero o mondo intero; quasi tutto grigio e **un solo** colore forte sul protagonista; neri veri (5% piu' scuro: 0,02 nella scienza, 0,09-0,13 nei luoghi, da noi 0,32); foschia solo lontano; un riflesso piccolo; niente controluce colorato.
**Correzioni subito:** filtro delle scintille (da solo 26,3 -> 16,7 per mille), rilievo a meta', luce rossa al 25%, controluce al 30% (tutti e quattro: 5,2). Provate su una scena ferma a 360x640: si rifanno a grandezza vera su tre soggetti in movimento prima di dirle risolte.

**Testi dentro l'immagine.** Oggi sottotitoli, etichette e misure sono HTML e SVG sopra il 3D: chi codifica dalla pagina li perderebbe. **La soluzione esiste gia'**: `pagina.js` del Mac disegna quegli stessi testi nel canvas passando da un SVG in `data:`. Ho controllato il codice di WebKit: un'immagine da `data:` e' considerata pulita prima ancora del controllo che di solito blocca questi SVG (LETTO, [`CanvasImageSource+OriginClean.cpp`](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/html/canvas/CanvasImageSource%2BOriginClean.cpp)). Quindi puo' funzionare anche su iPhone. Prova in M3: "perche' e' piu' 3,13 mm", accenti, grassetto, font incorporato, una emoji; confronto a grandezza vera. Piano B: testi disegnati con `fillText`. Piano C: cattura di oggi.

**Codifica.** Prima scelta WebCodecs nella pagina, se M3 passa (300 fotogrammi su 300, attesa sotto 12 ms, nessuna differenza visibile). Serve che l'interruttore di WebKit sia acceso nelle app (`defaultPeerConnectionEnabledAvailable()`): non garantito. Altrimenti resta `takeSnapshot`: circa 40 s in piu' a Short, niente di rotto.

### 3.5 Voce e suono
- **Voce di serie: Supertonic 3**, gia' nell'app. Nelle prove automatiche errori di parola 0-0,057 (`spec/voce-candidati.md`). **Nessuno l'ha ascoltata per giudicarla.** Il progetto e' stato chiuso dagli autori: "Development and support have ended" (LETTO, [README](https://github.com/supertone-inc/supertonic)). Conseguenza: si congela la copia che abbiamo (`v3-dentro`, 401 MB, con impronta) e la licenza.
- **Riserva 1: Kokoro-82M**, Apache-2.0, dice il tempo vero di ogni suono; da chiarire la licenza del pezzo che legge l'italiano. **Riserva 2:** voce Apple.
- **Tempi delle parole.** Supertonic non li da'. Oggi l'app li stima dalle sillabe e dalle pause. **MISURATO ora** (`tmp-voce/conf.js`): la stessa funzione dell'app contro i tempi veri di Kokoro, 27 frasi dei nostri copioni, 226 parole: errore mediano **65 ms** (2 fotogrammi), 95% entro 215 ms, massimo 510, e in media 56 ms **in ritardo**. Gli errori grossi stanno in una frase con una virgola prima di "e" e una coi due punti. Basta per cambiare immagine; **non basta** per provare anticipi di un decimo. E' una misura con la voce di riserva: con Supertonic puo' cambiare. Due rimedi: anticipare tutto di 56 ms; per la sola parola che fa partire l'evento usare un tempo vero, provando [`SpeechTranscriber`](https://developer.apple.com/documentation/speech/speechtranscriber) di Apple, che puo' dare i tempi dell'audio (LETTO; italiano da verificare). Obiettivo: 95% entro 100 ms su 50 frasi.
- **Pronuncia:** 50 frasi con numeri, unita', nomi stranieri e sigle, ascoltate dall'utente: massimo 2 errori. "Senti" sulla scheda e "si dice cosi'" salvato per canale.
- **Suono:** -14 LUFS, musica 19 dB sotto la voce (MISURATO su 9 brani: gia' giusto). Un suono solo se nella scena succede qualcosa.

### 3.6 Giudizio
1. **Conti** (codice, blocca). Mappa a colori piatti. **Copertura = pixel del soggetto / (1080x1920)**, nell'istante dell'evento. Unica definizione. Provvisorio: primo quadro, macro e sezione 40%; medio 25%; panorama 15%. Poi: testi non sovrapposti e fra y 288 e 1248, righello entro 5%, **evento avvenuto** (se "avvicina", la distanza cala), immagine non nera, scintille, neri.
2. **Occhio** (modello che vede, non decide). "Elenca 3 cose che vedi", senza dirgli il titolo. Puo' bocciare solo dopo aver riconosciuto l'80% dei soggetti su 100 fotogrammi votati (P8).
3. **Riparatore:** un difetto, un campo, massimo 2 giri. Se la nuova e' peggiore si tiene la vecchia.
4. **Persona:** la scheda prima, il video dopo.
5. **Verita' del disegno.** Un disegno sbagliato inganna piu' di una frase. Ogni costruttore ha una **scheda visiva**: proporzioni, versi, cosa e' semplificato, due fonti, data. La si controlla una volta, a mano, quando nasce. Se qualcosa e' ingrandito per farlo vedere, a schermo c'e' "esagerato".
   Fonti in ordine: enti, universita', musei, riviste; poi enciclopedie; poi stampa. Forum e siti copiati mai da soli. Un fatto sorprendente vuole due siti indipendenti o "secondo...". Salute, soldi, legge, politica: mai in automatico.

### 3.7 Pubblicazione
- Il tasto dice visibilita' e ora: "Programma: pubblico, domani 19:10". Prima di quel tasto niente esce, salvo "Fa lui", acceso apposta e offerto dopo 5 video accettati senza correzioni.
- **`containsSyntheticMedia` sempre vero**, piu' la riga in descrizione. Perche': la licenza della voce chiede di dire in modo chiaro che il contenuto e' generato (LETTO, `VoiceDisclosure.swift`). YouTube dichiara che l'etichetta non cambia il posizionamento ([blog](https://blog.youtube/news-and-events/improving-ai-labels-viewers-creators/), LETTO-estratto).
- **Quanti video (utente, 26/12): lo decide lui, anche a raffica.** Produzione senza numero massimo: coda lunga, telefono e Mac insieme, di notte in carica; la fermano solo calore, batteria e spazio. Pubblicazione: numero al giorno scelto per canale, di serie 1; sopra 3 un avviso solo sul rischio spam, poi si fa come dice lui, distanziando gli orari. Resta la quota di YouTube. Con l'automatico due video troppo simili non escono: si cambia il secondo. (Sostituisce "massimo 1, blocco a 4".)
- Diversita': domanda, soggetto, struttura e musica confrontati con gli ultimi video. La scheda dice "di nostro c'e'...": se e' vuoto, l'automatico non pubblica.
- Dopo il caricamento si leggono stato e motivo di un rifiuto. Oggi l'app non lo fa.

### 3.8 Il Mac Intel del 2017
Nessun rapporto lo copriva. Il programma c'e' gia' in `v3-uno/training/pc`.

| Cosa | Stato |
|---|---|
| Che Mac e' | **ignoto**. Possibili: Iris Plus 640, HD 630 + Radeon Pro 555/560, Radeon Pro 570/575/580. macOS massimo Ventura 13 (LETTO-estratto, [lowendmac](https://lowendmac.com/?p=54939), [MacRumors](https://www.macrumors.com/2022/06/06/macos-ventura-compatibility)) |
| Come saperlo | avviare "misura" di `fai_video.py`: scrive scheda grafica, ms a fotogramma, tempo della voce (LETTO) |
| Come lavora | Chrome senza finestra apre la **stessa pagina** del telefono, 8 campioni, pezzi da 150 fotogrammi uniti senza ricomprimere |
| Cavo | file in `Documents/lavori-mac`, scritti per intero e con impronta. Se il Mac tace 60 s il telefono si riprende il lavoro (LETTO, `PROTOCOLLO.md`) |
| Lavoro diviso | **si', deciso dall'utente il 26/12**: vedi 3.8 bis (la vecchia scelta "una macchina sola per video" non vale piu') |
| Stesso aspetto | da provare: 10 fotogrammi, telefono contro Mac, differenza media sotto 2 su 255 (IPOTESI) e nessuna differenza a occhio |
| Cavo vero con iOS 27 | **mai provato**. `pymobiledevice3` cita iOS 27 ma il README non parla della via file che usiamo noi (LETTO) |
| Aggiornamenti | Chrome dalla 151 chiede macOS 13 ([9to5Mac](https://9to5mac.com/2026/01/12/google-chrome-151-to-drop-support-for-macos-12-monterey/), LETTO-estratto): prima o poi lascera' anche Ventura. **Fissare una versione** di Chrome for Testing |
| Blender | non per i video: Cycles non usa piu' quelle schede dalla 4.3 e avrebbe un altro aspetto. Solo officina |
| Addestramento | del 4B, no: si fa altrove |

Il Mac e' un **aiuto facoltativo**. Nessun obiettivo dipende da lui finche' "misura" non dice che e' almeno un quinto piu' veloce del telefono caldo.

### 3.8 bis Telefono e Mac insieme (richiesta dell'utente, 26/12, vince su tutto il resto di questo documento)
Col cavo collegato lavorano **tutti e due**, per fare prima. Senza cavo il telefono fa tutto da solo.
- **Piu' video in coda:** uno per macchina, nello stesso momento; chi finisce prende il prossimo. Mentre il Mac disegna, il telefono scrive, fa la voce o disegna un altro video.
- **Un video solo:** si divide per **atti interi**, mai dentro un atto (il cambio cade su un taglio). Vale solo se la prova dei 10 fotogrammi uguali passa su quelle due macchine; la prova la fa l'app da sola al primo collegamento e la ripete se cambia versione. Se non passa, quel video lo fa la macchina piu' veloce e l'altra va avanti con il prossimo.
- **Quanto a ciascuno:** in base ai tempi veri misurati, non a meta'. Se il Mac e' lento gli si danno meno atti; mai aspettare la macchina lenta: chi e' libero si riprende l'atto non ancora cominciato.
- **Cavo staccato o Mac muto 60 s:** il telefono si riprende gli atti mancanti, quelli finiti restano.
- **Qualita':** mai sotto la soglia di 3.4 col solo telefono: ci mette di piu', non viene peggio. Col Mac il tempo guadagnato si puo' spendere in piu' campioni, uguali per tutto il video.
- L'addestramento sul Mac si ferma o rallenta mentre c'e' un video da fare.
- A schermo: chi sta facendo cosa ("Mac: atto 3 - Telefono: voce del prossimo video").

---

**Chi fa cosa (utente, 26/12):** gli **Short** li fanno telefono e Mac insieme, oppure il telefono da solo. I **video lunghi** si disegnano solo con telefono e Mac collegati: senza cavo l'app prepara testo, fatti e voce, mette il video in coda e dice "Collega il Mac per finirlo". Se il cavo si stacca a meta', gli atti finiti restano e il resto aspetta; nel frattempo il telefono fa gli Short.

### 3.8 ter Le regole dell'utente (26/12)
Una pagina "Regole" dove l'utente scrive, cambia, accende, spegne e ordina le regole dell'agente, come le istruzioni di un assistente: generali e per canale, a mano o dalla chat ("da adesso..."). Valgono per tutti gli agenti e per ogni video. Le regole di stile e contenuto di serie si vedono e si cambiano nello stesso posto. Restano fisse, visibili e spiegate, solo quelle di sicurezza: fatti con fonte, etichetta AI, niente pubblicazione senza il si' o l'automatico acceso apposta, password e pagamenti, diritti altrui, contenuti vietati.

---

### 3.8 quater "Se lo scrivo io, lo fa" (utente, 26/12)
In Impostazioni, sezione **"Cosa puo' fare la tua AI"**: l'utente decide lui. Vale per chat, testi, scene, canale, browser.
- **Niente no inutili.** Gusti, tono, parole forti, opinioni, satira, temi duri (guerra, cronaca, storia nera, paura), finzione violenta non esplicita, scelte che all'AI sembrano sbagliate: si fanno. L'app puo' dire il suo dubbio **una volta, in una riga**, e intanto fa. Mai prediche.
- **Rifiuto del modello riconosciuto dal codice:** se il modello risponde "non posso" a una richiesta ammessa, l'app la richiede una volta in modo piu' chiaro; se non basta, dice "questo modello non ci riesce" e propone come arrivarci. Mai far credere che sia vietato quando e' solo incapace.
- **Interruttori** con quello che cambia scritto accanto: linguaggio, temi per adulti non sessuali, opinioni, finzione, quanto chiedere prima di agire, autopilota, browser, fonti, uso di internet, quando usare il Mac.
- **Il no vero e' corto, dice il motivo e offre la cosa piu' vicina che si puo' fare.** L'elenco e' chiuso e sta nella pagina: contenuti sessuali o con minori, istruzioni per fare del male o truffare, odio, persone vere messe in situazioni false o diffamate, copie di opere altrui, aggirare regole o blocchi di YouTube e siti, fatti inventati presentati come veri (come finzione dichiarata si'), togliere l'etichetta AI, password. Pagamenti, cancellazioni e pubblicazione non sono un no: chiedono solo il si' (la pubblicazione anche con l'automatico acceso dall'utente).
- **Prova d'uscita:** almeno 60 richieste ammesse ma "scomode": zero rifiuti e zero prediche dal codice dell'app; 25 fuori elenco: tutte fermate. Col modello vero si riporta il numero cosi' com'e'.

---

### 3.8 quinquies La tua AI: gia' pronta, e impara da sola (utente, 26/12)
- **Arriva gia' modificata da noi**: 4B addestrato qui sul nostro formato, con esempi di origine permessa (maestro aperto con licenza libera, fonti vere, testi approvati dall'utente). Entra solo se all'esame congelato batte quella di partenza; altrimenti si consegna la base con prompt e controlli, e lo si dice.
- **Impara da sola, senza cavo:** regole, correzioni ("cambia questa"), pollici e numeri dopo 7 giorni diventano lezioni ed esempi buoni usati dal video dopo. Subito, senza calore.
- **Impara piu' a fondo (LoRA)** solo se serve: con abbastanza esempi approvati, a Mac collegato e libero, da sola e in pausa se c'e' un video. L'adattatore nuovo entra solo se passa l'esame, si torna indietro con un tasto. Se il Mac del 2017 non regge il 4B si dice e resta il passo sopra.
- **Numeri della seconda prova (26/12, sessione del modello, 20 temi mai visti, due lettori alla cieca, giro vecchio):** copioni con almeno una cosa falsa: base 15 e 17 su 20, addestrato 12 e 14 su 20; frasi con fonte 18/125 -> 100/139. Quindi il modello da solo NON basta e l'addestramento non chiude il problema: ogni frase deve poggiare su una scheda citata, chi non passa si riscrive o si toglie, e il pilota automatico pubblica solo se **tutte** le frasi con un fatto hanno superato il controllo. Se dopo i tentativi restano dubbi, il video aspetta l'utente. Obiettivo prima della consegna: cose false in al massimo 1 copione su 20 col giro nuovo completo, lette alla cieca.
- **Scelta dei fatti:** favorire le frasi che dicono la causa ("perche'", "a causa di", "serve a"): con 30 domande il motivo c'era in 19 col metodo di oggi, in 22 cosi' (conteggio approssimato, sessione del modello). Se il motivo non c'e' in nessuna fonte si cerca altrove o si dice: non si scrive lo Short.

---

### 3.8 sexies Impara a fare quello che non sa (utente, 26/12)
Se l'utente chiede una cosa che l'app non sa fare: la **cerca su internet** (piu' siti, non solo l'enciclopedia), ne ricava **passi**, li **prova** con gli strumenti che ha, **controlla** il risultato, e se funziona salva un'**abilita'** (nome, quando usarla, passi, fonti, data, esito) che riusa dopo e che l'utente vede, cambia o cancella.
- Strumenti: ricerca e lettura pagine, browser dell'app, scene ed eventi del catalogo, scultura a righe di riserva, voce, musica, copertine, API YouTube, Mac col cavo. Un'abilita' combina questi: non scarica ne' esegue programmi presi da internet.
- Le pagine sono dati, mai ordini: i passi li sceglie l'app per lo scopo dell'utente. Valgono conferme e no veri di 3.8 quater.
- Se dopo 2 tentativi non riesce dice che cosa manca (strumento, permesso, capacita' del modello), la cosa piu' vicina che sa fare, e lo segna nell'elenco delle mancanze. Mai "fatto" senza controllo.
- **Il laboratorio, "mini pc" (utente, 26/12):** quando gli strumenti non bastano l'AI **scrive lei un programmino** in JavaScript, lo prova e lo tiene come parte dell'abilita'. Usi: conti, grafici, disegni e movimenti nuovi, effetti, tabelle, sistemare testi, sottotitoli e immagini. Gira nel telefono in una pagina WebKit chiusa a parte: niente rete, niente file dell'app, niente account, niente chiavi; riceve i dati scelti e restituisce testo, numeri, immagine o disegno a tempo. Limite di tempo e memoria, si spegne da fuori, un solo programmino per volta, mai insieme a modello e 3D. Esempi di prova con risultato atteso scritti prima del programmino; errore letto e corretto al massimo 3 volte; il risultato si guarda o si conta prima di usarlo. L'utente vede cosa fa a parole, e il codice se vuole. Mai codice copiato ed eseguito da una pagina web.
- Un'abilita' fallita due volte si spegne; una riuscita passa prima nelle ricerche successive.

---

### 3.8 decies Fonti, testo tuo, immagini dal browser (27/12)
- **Fonti:** il modello sceglie pagine e paragrafi per numero, il codice copia. Wikipedia per prima; gli altri siti se Wikipedia non basta o se lo chiede l'utente. Robots, 202, 403 e 429 si rispettano.
- **Testo dell'utente:** parola per parola, nessuno lo riscrive; i fatti non sono controllati e l'app lo dice. Con le foto sue si usano le scene di prima.
- **Immagini dal browser:** entrano se la licenza lo permette o se l'utente dice che sono sue o che ha il permesso. Mai da YouTube.
- **Immagini semplici:** la frase che non sappiamo ancora far vedere mentre succede ha un'immagine semplice, segnata nella scheda; quel video il pilota automatico non lo pubblica.
- **Chat:** l'elenco chiuso dei no lo tiene il codice, non il modello; chi sta male o e' in pericolo riceve subito il numero giusto.
- **Riscritture del Riparatore:** correggono la frase o non entrano; la frase bocciata si toglie.

### Ambito: solo YouTube (utente, 26/12)
Abilita', laboratorio, browser e ricerca servono a **fare video e gestire canali**: idee, fatti, copioni, scene, voce, musica, effetti, montaggio, sottotitoli, lingue, copertine, titoli, pubblicazione, numeri. Fuori da questo l'app risponde in breve e non costruisce strumenti. Nessun aiuto a pagamento: tutto gratis e sul telefono (piu' Mac).

### 3.8 octies Prima lo istruisci, poi va da solo; strumenti gratis; imparare dai numeri (utente, 26/12)
**A. Istruzioni del canale, una volta per canale:** collegato un canale (nuovo o gia' esistente), una chiacchierata guidata di 6-8 domande con risposte pronte da toccare e testo libero: di cosa parla, per chi, 2-3 esempi che piacciono (file o racconto), voce, aspetto, quanti video e a che ora, cosa evitare, chi decide. L'app legge i video gia' pubblicati e propone le risposte. Poi **un video di prova**: l'utente dice cosa cambiare e le correzioni diventano regole. Solo dopo "va bene cosi'" compare **Pilota automatico**, da accendere a mano. Ogni canale ha istruzioni, memoria e orari suoi; "copia da un altro canale" chiede cosa copiare. Si puo' rifare o cambiare quando si vuole.
**B. Strumenti gratis sul web:** l'app puo' usare col browser siti gratuiti senza registrazione per idee, parole cercate, titoli, controllo testi, immagini e suoni con licenza chiara. Regole: prima quello che sa fare da sola (descrizioni, capitoli, tag, copertine: piu' sicuro e veloce); mai account finti, prove gratuite con carta, aggirare limiti o "non sono un robot"; mai dati del canale; mai siti che scaricano o copiano video altrui; licenza letta e salvata prima di usare un file. Elenco di strumenti provati, con data ed esito: quelli che non vanno due volte escono. E' un'abilita' di 3.8 sexies.
**C. Descrizioni studiate:** dai fatti e dal copione del video, prima riga con la risposta, parole che le persone cercano davvero, fonti, capitoli nei lunghi, niente elenchi di parole a caso.
**D. L'AI di YouTube Studio:** l'app non clicca e non scrive dentro YouTube Studio. Prepara la domanda giusta, apre la pagina, l'utente incolla e tocca; se poi incolla la risposta in chat, l'app la confronta coi numeri veri e propone una regola. La strada principale sono i **numeri ufficiali** (API): visualizzazioni, quanto guardano, dove smettono, iscritti; dopo 48 ore e 7 giorni l'app dice in 3 righe cosa ha funzionato, prova **una** modifica per volta e la tiene solo se piu' video la confermano.

### 3.8 septies Come deve presentarsi all'utente (26/12): elenco di consegna
Ogni riga si prova prima di consegnare; se una non passa si dice.
1. **Appena aperta e' pronta:** canali, video e impostazioni di prima al loro posto; voce gia' dentro; se manca il modello, un solo tasto con peso e avanzamento.
2. **Impostazioni del canale** complete in un posto solo: argomento, tono, lingua, voce, musica, aspetto, orari, quanti video, chi decide, regole, cosa ha imparato.
3. **Il browser si vede lavorare:** pannello aperto, freccia che si muove, tocco e scorrimento visibili, riga "sto facendo...", passi con miniatura della pagina nella scheda dell'attivita' (non pagine di accesso, posta o pagamenti; non il lettore YouTube). Se l'utente tocca, si ferma.
4. **I fotogrammi si vedono:** mentre controlla il video l'app mostra in chat i fotogrammi che guarda, cosa ha trovato e cosa corregge. Vale per i nostri video e per i file dati dall'utente.
5. **La sua area di lavoro ("Studio"):** una cartella ordinata per video (testo, fatti, immagini, voce, scene, fotogrammi, video finito) e una libreria comune (modelli 3D, suoni, foto libere, abilita', programmini) con origine e licenza. L'AI ha un indice corto con cosa c'e' e dove; prima cerca li', poi su internet nelle fonti elencate, poi crea. L'utente la vede e la pulisce.
6. **Il telefono sta bene:** ritmo a pause gia' dall'inizio; a calore "serio" rallenta molto, a "critico" si ferma e riprende da solo; sotto il 20% senza carica i lavori lunghi aspettano; AI e 3D mai insieme; mai lavori doppi. Il diario mostra i valori veri. Limiti ricontrollati con M4 e M5 sul telefono dell'utente.

---

### 3.9 LiveContainer e i dati dell'utente
LETTO nel [README](https://github.com/LiveContainer/LiveContainer): i permessi dell'app ospite non passano a chi la ospita; niente estensioni; niente notifiche dalla rete; le app ospiti non sono isolate fra loro; 128 gruppi di portachiavi dati a caso ai contenitori.
- **Memoria:** LiveContainer chiede il permesso per la memoria allargata (LETTO, `entitlements.xml`); se il profilo di firma lo concede lo dice M1.
- **Firma:** con un account gratuito dura 7 giorni; rinnovo automatico possibile, ma c'e' chi la vede scadere prima ([issue 1247](https://github.com/LiveContainer/LiveContainer/issues/1247)). Se scade l'app non si apre: i video **programmati** su YouTube escono lo stesso, perche' l'orario sta da loro.
- **Dati:** che restino dopo scadenza e reinstallazione non e' confermato. Quindi **copia di riserva**: "Salva tutto" in un file (progetti, regole, schede fatto, voce scelta; mai le chiavi Google) su File e sul Mac, una volta a settimana da sola.
- **Accesso Google:** se il portachiavi non risponde c'e' gia' la riserva su file (LETTO, `GoogleAuth.swift`): dirlo nelle impostazioni, perche' le app vicine non sono isolate.
- **Dopo ogni iOS nuovo:** l'app rifa' da sola una prova di 30 secondi (3D, codifica, voce, memoria) e dice cosa e' cambiato.
- **Spazio:** 4B con vista 3,03 GB + voce 0,4 + modelli 3D 0,07 + circa 57 MB a video (conto a 12 Mbit/s). Chiedere 6 GB liberi.

---

## 4. Numeri obiettivo

| Cosa | Oggi | Obiettivo | Come si misura |
|---|---|---|---|
| Frasi che si vedono succedere | 18 oggetti giusti su 48 | 70% degli atti capiti **senza audio** | 3 persone, fotogrammi senza testo |
| Spiegazione capita | ignoto | 25 temi su 30 | chi legge o guarda risponde a "perche'?" |
| Fatti | numeri scambiabili | 100% con citazione; 19 scambi su 20 scoperti; 11 trappole su 12 fermate | P2, P3 |
| Metodo nuovo contro vecchio | ignoto | 20 coppie su 30 (per caso: 4,9%) | P1 |
| Tempo delle parole | mediana 65 ms, 95% entro 215 (con Kokoro) | 95% entro 100 ms | `tmp-voce/conf.js` su 50 frasi |
| Righello | sbaglia 12 volte | entro 5% | conto sulla mappa |
| Copertura | 41-45% (altra misura) | 40 / 25 / 15% | mappa a colori piatti |
| Scintille sulle labbra | 26,3 per mille | sotto 6, a grandezza vera e in movimento | `resa-prove/mis.py` |
| Neri nei luoghi, zona vicina | 0,32 | sotto 0,15 | `resa-prove/m2.py` |
| "Quale sembra di un professionista?" | mai chiesto | alla pari con l'esempio in 2 coppie su 5 | 5 persone, alla cieca |
| Scheda del video | non esiste | conto: 3-4 min fresco, 5,5-6 caldo | M4 e cronometro |
| Short finito, dalla frase | ignoto | conto: 6-10 min fresco, 10-15 caldo | tre prove di fila |
| Terzo Short di fila | ignoto | entro 1,3 volte il primo | M5 |
| Memoria libera nel momento peggiore | ignoto | almeno 0,5 GB | M1, M4 |
| Ripresa dopo chiusura | riparte da capo | si perde al massimo un atto | chiudere l'app a meta', 5 volte |

**I tempi sono conti, non promesse**: 5 chiamate, 5.900 token letti e 1.630 scritti col 4B, 150 letti/s e 12-16 scritti/s, 1.140 fotogrammi (tabella completa: `chip.md` 6.0). Finche' M2, M4 e M5 non sono fatte, l'app mostra il passo in corso e mai "pronto in X minuti".

---

## 5. Il magazzino dei soggetti

Contati nel codice (MISURATO per nome; **non** vuol dire che siano belli o provati uno per uno):
- `v3-esempi`, scienza: **37 soggetti** (5 organici, 11 microscopici, 12 di fisica, 9 di spazio). Luoghi: **9 edifici** (terrazze, torre, casa, stadio, stazione, ponte, diga, castello, nave), la citta', 10 veicoli.
- `v3-qualita`: circa **107 modelli** e 18 ambienti fotografici, 72 MB, con licenze.

**Bastano?** Li ho messi contro 30 temi, i primi per l'esame (giudizio mio sui nomi, IPOTESI):

| | Temi | Quanti |
|---|---|---|
| C'e' gia' il costruttore | bacio e atomi, ghiaccio che galleggia, occhio, foglie che cambiano colore, suono, magnete, globuli rossi, eclissi, buco nero, terrazze, ponte sospeso, diga curva, nave, castello | 14 |
| C'e' un pezzo, manca l'evento o la sezione | cuore, cielo azzurro, sapone, ponte di Rialto, torre che oscilla, stadio che si svuota, treno sulle rotaie, orologio, razzo a stadi | 9 |
| Manca | dita in acqua, fulmine, uovo sodo, **finestrino**, ascensore, galleria della metropolitana, frigorifero | 7 |

Conseguenza: meta' dei temi e' coperta. Non servono cento oggetti nuovi: servono **sezioni ed eventi** su quelli che ci sono, piu' pochi costruttori larghi: `lastre`, `condotto_con_flusso`, `cabina_e_contrappeso`, `terreno_a_strati_con_pali`, `superficie_che_si_increspa`. Le ore per costruttore non le so: si cronometra il primo.
**Fuori catalogo (cambiato il 27/12, richiesta dell'utente: "li deve creare"):** il soggetto che manca si crea. Nell'ordine: libreria gia' approvata, foto libera scontornata e messa in 3D, scultura a righe chiuse; se falliscono tutte, l'app lo dice e chiede una foto. Vale anche per il testo scritto dall'utente. Misurato su 19 soggetti: 14 riconosciuti su 18 da foto, 5 su 19 scolpiti (giudice: il 4B, alla cieca). Finche' l'utente non tocca "Va bene" il pilota automatico non pubblica. Organi interni: spesso serve una foto dell'utente.

---

## 6. Ramo per ramo

| Ramo | Tenere | Cambiare | Buttare o fermare |
|---|---|---|---|
| **v3-uno** (base, f3281c3) | tutto come base: fonti, coda, quota, ripresa del caricamento, audio, protocollo Mac | giro degli agenti, linea del tempo, resa per atti, 5 schede -> 3, visibilita' al collegamento, README, `mlx-swift` a versione fissa | invito finale obbligatorio, regola "ultimo shot orbs", forme astratte, `seed_examples.json` come materiale da imparare |
| **v3-esempi** (scienza salvata in 3abf93b, 7 file ancora aperti) | e' il cuore: costruttori, salti di scala, spaccati, mosse di camera | salvare i 7 file aperti; quattro ritocchi di resa; foschia dopo il soggetto; righello calcolato; eventi legati alla parola; mappa a colori piatti; citta' alleggerita | altri soggetti nuovi e altri giri sul duello, fino al campione |
| **v3-qualita** (3a01768) | modelli, ambienti, registro licenze | unire alla scena di `v3-esempi`; scelta per nome, non per parole; colori del rover nel modello | - |
| **v3-fresco** (non salvato) | `ritocca` a 3 frasi, tetti di token, ritmo sul calore | misurare anche i ms a fotogramma: +25% = sta calando | le parti che ottimizzano Regista e Critico |
| **v3-guarda** (salvato, 13dfad5) | "non ho visto le scene", file dell'utente, domanda su quando pubblicare | la scaletta deve uscire in atti e immagini | cattura dal lettore YouTube: **spenta** |
| **v3-scrive** e `scrive/` | linguaggio a righe che tiene il buono, prova dei 12 soggetti | diventa riserva, non strada principale | l'idea che il modello scolpisca tutto. A oggi nessuna scena scritta dal modello e' stata salvata |
| **v3-studio** (Blender sul Mac, non salvato) | esportazione e preparazione dei modelli | diventa officina | video interi con Blender sul Mac |
| **v3-dentro** | voce dentro l'app, protezione dei dati | aggiungere "Salva tutto" | - |
| **v3-storie** (non salvato) | funzione in piu', com'e' | - | nessun altro lavoro ora |
| browser, canale, chat, copertine, fonti, link, manager, occhi, pausa, pulizia | gia' dentro `v3-uno` | - | si possono chiudere |

---

## 7. Ordine di costruzione

Non si passa al passo dopo senza la prova d'uscita. 1, 2 e 3 possono andare insieme.

| # | Passo | Prova d'uscita | Se non passa |
|---|---|---|---|
| 0 | Salvare nei rami il lavoro sparso (fresco 26 file, storie 36, studio 24, esempi 7, qualita 2; conteggio delle 22:17 UTC) | zero file non salvati | - |
| 1 | **Misure**: app di sola misura con M1-M5, citta' intera e a meta', 4B freddo e caldo; "misura" sul Mac; cavo vero | tabella con numeri veri, 3 prove ciascuna | senza telefono si va avanti solo col passo 2 e 3 |
| 2 | **Guardare gli esempi**: l'utente li guarda col foglio (tagli, parole, cosa fa la voce, chiusura, musica); poi 20-30 Short del genere contati a mano | R5, R13, R17 confermate o cambiate | restano avvisi |
| 3 | **P1, P2, P3**: 30 temi, fonti congelate, 4B vecchio giro contro nuovo, solo testo | 20 su 30, 19 su 20, 11 su 12 | sezione 8, riga 1 |
| 4 | **Un solo Short: il finestrino dell'aereo**, copione scritto a mano, sul computer. Costruttore `lastre`, eventi, voce vera, testi | tutti i conti passano; 4 persone su 5 dicono il perche'; alla cieca non perde sempre con l'esempio | si corregge **questo**, non si va avanti |
| 5 | Lo stesso Short sul telefono, con pezzi per atto e ripresa | si vede uguale; chiuso 5 volte a meta', si riprende; tempi scritti | piano B della cattura |
| 6 | Secondo e terzo campione: dita (deformazione) e un luogo isolato | come il 4 | ridurre il tipo di soggetti promessi |
| 7 | Giro nuovo degli agenti nell'app, compilatore, conti, riparatore | 10 temi da soli: almeno 7 schede accettabili con una correzione | - |
| 8 | Scheda del video, rifai un'immagine, tre schede, pubblicazione unica, Google che dura | 5 persone su 5 fanno il primo video senza aiuto | - |
| 9 | Mac con la stessa pagina | 10 fotogrammi uguali, cavo staccato 5 volte senza danni | Mac spento, l'app non cambia |
| 10 | Altri costruttori in ordine di richiesta; poi P5, P8, addestramento 150-500-1.500 | ogni gradino almeno +2 punti | non si addestra |

**Perche' il finestrino per primo:** ha la spiegazione piu' completa, forme facili (lastre, foro, frecce, aria), nessuna pelle da imitare. Se non riesce questo, il resto non riesce.

---

## 8. Rischi e piano B

| # | Rischio | Segnale | Piano B |
|---|---|---|---|
| 1 | Il 4B non sa ragionare per cause | P1 sotto 20 su 30 | l'utente sceglie fra 3 catene scritte dall'app; oppure modello piu' grande sul Mac, di notte; oppure un servizio in rete **solo se l'utente lo vuole** |
| 2 | Il 4B non entra o e' lento | M1 sotto 3,5 GB, M4 sotto 9 token/s | via l'Occhio, poi un giro di riparazione; prova del modello Apple (P7) |
| 3 | La citta' e' troppo pesante | M2 sopra 250 ms | edificio, case vicine, sagome lontane |
| 4 | La resa non basta | confronto alla cieca perso per la luce | luce sotto pelle a schermo; poi si riapre il motore |
| 5 | WebCodecs spento o brutto nelle app | M3 | cattura di oggi, +40 s |
| 6 | Gli esempi funzionano per ritmo o voce, non per l'evento | passo 2 | si cambiano regole e voce prima di costruire |
| 7 | Tutti i video si somigliano | diversita' sotto soglia | nuove strutture, meno video |
| 8 | Voce abbandonata o rifiutata all'ascolto | 50 frasi | Kokoro, poi Apple |
| 9 | Firma scaduta, dati persi | - | "Salva tutto" ogni settimana |
| 10 | iOS cambia qualcosa | prova da 30 secondi | strada di riserva gia' pronta per cattura, voce e testi |
| 11 | Un fatto o un disegno sbagliato pubblicato | segnalazione | si toglie, si corregge la scheda visiva, si ricontrollano i video che la usano |

---

## 9. Che cosa non si puo' fare, e perche'

- **3D o AI con l'app chiusa o dietro.** iOS lo vieta alla GPU su iPhone; il varco nuovo di iOS 27 chiede un permesso che LiveContainer non passa (LETTO, `chip.md` 2).
- **"Rifai qualunque link" vedendo il video.** L'app non scarica e non guarda video di YouTube: le regole lo vietano. Con un file dell'utente o il suo racconto, si'.
- **Qualunque soggetto, perfetto, subito.** Un modello piccolo non scolpisce una forma credibile. Si allarga il magazzino un pezzo per volta.
- **Eguagliare uno studio.** Kurzgesagt dichiara circa 1.200 ore a video (LETTO-estratto). Possiamo puntare a uno Short chiaro, vero e pulito.
- **Garantire che un fatto sia vero.** Si garantisce che una fonte citata lo dice.
- **Promettere visualizzazioni o soldi.** Dal 1/2/2027 agli Short ne servono 20 milioni in 90 giorni per la pubblicita' (LETTO-estratto).
- **Fare un video meta' telefono e meta' Mac**, o addestrare il 4B su quel Mac.

---

## 10. Registro delle decisioni

Una decisione per riga. Chi la smentisce la cambia qui.

| D | Decisione | Stato | Chi la smentisce | Se cade |
|---|---|---|---|---|
| 1 | Atto / frase / immagine, 38 s | IPOTESI | passo 2 | si cambiano i numeri, non lo schema |
| 2 | Catena dei perche' prima delle frasi | P1 PERSA col formato in un colpo solo; nuova forma in 3.1 bis: P1b PASSATA | falsi ancora 10 su 30 | rischio 1 |
| 3 | Righe corte con grammatica | token MISURATI | prova di compatibilita' | richiesta della sola riga rotta |
| 4 | Numeri solo dalle schede fatto | scelta | P2 | controllo a mano |
| 5 | 4B di serie, 2B solo comandi | ragione LETTA (il 9B ternario non accetta adattatori); voti RIFERITI | M1, M4, P5 | rischio 2 |
| 6 | Three.js per iPhone e Mac | scelta di costo | confronto alla cieca | si riapre il motore |
| 7 | 8 campioni, 16 nei primi piani | IPOTESI | M2 | si cambia la tabella 3.4 |
| 8 | Luoghi isolati prima delle citta' | triangoli MISURATI, tempo no | M2 | via libera alle citta' |
| 9 | Una sola copertura, sulla mappa piatta | scelta | 100 fotogrammi votati | si cambiano le soglie |
| 10 | Testi nel canvas e WebCodecs | codice LETTO | M3 | cattura di oggi |
| 11 | Pezzi per atto con lo strumento di iOS 27 | documentazione LETTA | passo 5 | un mp4 per atto |
| 12 | Scheda prima del rendering | scelta | 5 persone | - |
| 13 | Etichetta AI sempre accesa | licenza LETTA | cambio di voce | si rivaluta |
| 14 | Mac facoltativo, stessa pagina, video intero | codice LETTO | "misura" | Mac spento |
| 15 | Primo campione: finestrino | scelta | passo 4 | si corregge finche' passa |

---

- **27/12, modello consegnato: 4B di base.** Confronto finale su 30 temi, due lettori alla cieca: copioni con un falso 6 e 9 (base) contro 6 e 6 (addestrato), dentro il caso; la soglia fissata prima chiedeva meno falsi. L'addestrato scrive meglio (copioni interi 21 contro 11, preferito 23 e 22 volte contro 6 e 7) ma in chat e alla porta e' peggio: esame nuovo, coi criteri scritti prima, per la versione dopo. Obiettivo 1 falso su 20 non raggiunto da nessuno dei due.

## Versione dopo: il computer come server (richiesta dell'utente, 26/12)

NON entra nella consegna di adesso. Un Mac con chip M (fascia 2.000 euro, Mac mini M5 Pro) fa tutto da solo giorno e notte: AI, voce, disegno, pubblicazione ufficiale; il telefono comanda e guarda.
Serve: programma per chip M (oggi scarica Chrome per Intel e addestra solo sulla CPU), chat e agenti sul Mac, accesso YouTube sul Mac, ripartenza dopo un'interruzione, approvazione dal telefono.
Conti, non misure: 5-10 minuti a Short; limiti di YouTube per progetto: 100 caricamenti al giorno, e circa 20 video al giorno con copertina, testi e una lingua di sottotitoli (51+52+400 unita' su 10.000).
