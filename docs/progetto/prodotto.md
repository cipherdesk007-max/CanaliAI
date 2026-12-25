# L'app intera e chi la usa

> **Rivisto il 25/12/2026 dopo la critica.** Cambiati: peso dello scaricamento, tempi della scheda, formato, etichetta AI, salvataggio per pezzi, prova del fotogramma.
Studio del 25/12/2026. Nessun codice toccato.

**Come leggere le etichette.** MISURATO = contato o cronometrato da me qui. CODICE = letto nel sorgente di `v3-uno` (o del worktree citato). LETTO = letto nella fonte. LETTO-ESTRATTO = visto solo l'estratto che la ricerca web ha dato della pagina ufficiale: in questa sessione `support.google.com` e `developers.google.com` sono bloccati, quindi le frasi esatte vanno ricontrollate aprendo il link. IPOTESI = da verificare, con il come.

**Limiti.** I tre video d'esempio non sono stati visti: solo copertina e 3 fotogrammi ciascuno. Le schermate guardate sono 18 foto del telefono simulato (iPhone 15 Pro Max, iOS 26.5) di una versione PRIMA dell'unione (si chiama ancora CanaliAI); per l'app di oggi vale il codice. Nessun tempo viene da un iPhone vero.

## 1. Le conclusioni, in ordine di peso
1. **Manca il momento in cui l'utente vede l'idea prima del rendering.** Oggi in chat: frase, copione, voce, 3D, e solo alla fine "Va bene cosi'?". Se il copione o il soggetto e' sbagliato si butta tutto il rendering. Quindici immagini ferme sono 15 fotogrammi su 1.140 (1,3% di uno Short da 38 s). Va messa li' l'unica conferma sul contenuto.
2. **Il rischio YouTube piu' vicino e' la regola spam, non l'etichetta AI.** Fra gli esempi vietati ci sono canali con stessa musica di sottofondo, immagini AI ripetitive e copioni AI letti ad alta voce. E' la descrizione di un uso sbagliato di quest'app. La difesa e' il contenuto: un soggetto costruito apposta, un ragionamento proprio, pochi video.
3. **Si puo' pubblicare davvero.** Il blocco "solo privati" per i progetti Google non verificati e' stato tolto il 2/11/2026. Il README (righe 99-100) dice ancora il contrario.
4. **Il collegamento a Google si rompe ogni 7 giorni e la guida non dice come evitarlo.** L'errore rimanda a "Configura YouTube", ma li' quel passo non c'e'.
5. **Un canale creato nell'app e poi collegato resta "Privato" e non programma niente.** Solo i canali nati dal collegamento diventano pubblici.
6. **Cinque schede sono organizzate come il programma e non come il lavoro.** Ne bastano tre: Chat, Video, Canali.
7. **Gli Short da soli pagano molto tardi**: dal 1/2/2027 servono 20 milioni di visualizzazioni in 90 giorni per entrare. L'app deve dirlo e non promettere guadagni.

## 2. Strumenti smontati

| Strumento | Flusso | Perche' piace | Da prendere | Da non prendere |
|---|---|---|---|---|
| CapCut | clip o copione, bozza su timeline, sottotitoli automatici, rifinitura | sottotitoli e modelli pronti: risultato subito [r1] | sottotitolo parola per parola (c'e' gia') | modelli uguali per tutti; il video da copione usa filmati generici da ripulire a mano [r1] |
| Descript | si corregge il testo e il video segue | niente timeline: chi sa scrivere sa montare [r2] | **la frase e' la maniglia della scena**: cambi la frase, si rifanno solo voce e scena sua | clonare voci altrui |
| InVideo AI | richiesta, bozza, modifiche a parole, uscita | "inizio piu' corto", "voce piu' calma" [r3] | comandi a parole sul video finito | cambiare tutto per una richiesta piccola: funziona con 2-3 ritocchi, non venti [r3] |
| Google Vids | richiesta, **scaletta modificabile**, bozza, correzioni | si corregge quando costa poco: titolo scena, togli, aggiungi [r4] | e' il modello per il nostro passo "scheda" | filmati di repertorio come risposta a tutto |
| NotebookLM | fonti dell'utente, video riassunto anche verticale da 60 s | parte dai TUOI documenti [r5] | link e file come fonte dichiarata, con provenienza per ogni scena | dipendere da grandi modelli in rete |
| ElevenLabs Studio | paragrafi, rigenera frase o parole, storia delle prese, dizionario pronunce [r6] | si ripara un punto senza rifare tutto | "ridilla cosi'", 2 prese da confrontare, dizionario per canale | rifare tutto quando cambia una pronuncia |
| YouTube Studio | carica, controlla, programma, guarda i numeri | i numeri veri: "visto o fatto scorrere" [r7] | portare quel dato, a mano se l'API non lo da' | copiarne le pagine: basta il collegamento |
| vidIQ, TubeBuddy | parole chiave, voti, modifiche a gruppi [r8] | riducono il lavoro ripetuto | elenco "cosa manca" con un tocco per aggiustare | punteggi che sembrano leggi |
| Postiz (aperto) | calendario dei post, numeri, API [g1] | un posto solo per cio' che esce | calendario di tutti i canali | squadre, scambio di post |
| MoneyPrinterTurbo (aperto) | argomento, copione, filmati, voce, sottotitoli, musica, montaggio, pubblicazione [g2] | "tutto automatico, ma con il controllo su ogni passo"; anteprima voce; ripristino impostazioni | ogni passo riprendibile; opzioni salvate | fino a 100 lavori in un file: e' la produzione in serie che YouTube non paga |
| MoneyPrinterV2 (aperto) | argomento, foto, voce, taglio; nella versione a pagamento un minuto circa per il primo Short [g3] | si vede un video prima di configurare | **primo video senza collegare YouTube** | foto Pexels con voce sopra: poco "mostrato" |
| Reddit Video Maker (aperto) | post altrui letto su un filmato | zero fatica | la scelta dichiarata di non caricare da solo, per prudenza [g4] | tutto il formato: e' il contenuto riusato |
| Motion Canvas (aperto) | animazione scritta, **anteprima viva**, sincronizzata con la voce [g5] | nasce per spiegare | eventi della scena agganciati alle parole | far scrivere codice all'utente |
| Remotion | video da componenti e dati [g6] | un pezzo buono si riusa con dati diversi | scene con parametri, misure calcolate dai dati | licenza: controllarla prima di riusare codice |
| Kdenlive, OpenShot (aperti) | tracce, fotogrammi chiave, rendering | controllo totale | esportare mp4 per chi vuole rifinire | una timeline sul telefono |
| Kurzgesagt | ricerca, copione, esperti, illustrazione, animazione, musica | fonti pubbliche, copione come spina dorsale; circa 1.200 ore a video [r9] | ordine dei passi; elenco fonti; fermarsi sul copione | l'idea di uguagliarli in minuti |
| Zack D. Films | 20-45 s, un soggetto 3D per frase | Blender e **modelli di partenza riusati** da un collaboratore; un annuncio riportato parla di circa 1.000 dollari a video [r10] | libreria di scene curata, non generata da zero ogni volta | contarlo come metodo di Eureka: su Eureka non ho trovato niente |

**Cosa hanno in comune (deduzione dalla tabella).** I migliori danno una bozza subito, fanno correggere un pezzo per volta e mostrano cosa stanno per fare prima della parte lenta. Quest'app ha il primo e il terzo a meta', il secondo quasi per niente: per cambiare una frase si passa da "Renderizza video", che rifa' voce e tutto il 3D (CODICE `EditorView`, `AppStore.renderUnaVolta`).

**Dove l'app puo' essere migliore.** Quasi tutti gli automatici aperti mettono filmati generici sotto una voce. Qui si puo' costruire il soggetto giusto e misurarlo: labbra, distanza, atomi. E' anche la difesa migliore contro "contenuto generico". Vale solo se la libreria di scene regge: nella bozza guardata (`anteprima/1-scienza.png`) la barra "5 cm" e' piu' corta della distanza segnata "6,2 mm", e "derma"/"ipoderma" si accavallano. Una spiegazione con una misura falsa e' peggio di nessuna misura.

## 3. Il percorso di oggi (CODICE, piu' schermate)

### 3.1 Prima volta
Due scaricamenti. Oggi AI 2B 1,7 GB + voce 401 MB = 2,1 GB. **Deciso: di serie il 4B con vista, 3,03 + 0,4 = circa 3,4 GB** (9 minuti a 50 Mbit/s: conto). Con meno di 6 GB liberi l'app lo dice prima. Il 2B (2,1 GB) si puo' scaricare per partire, ma serve solo per comandi e chat: **i suoi copioni non si pubblicano**. Nel ramo `v3-dentro` la voce e' gia' dentro l'app. Poi 5 passi in Google Cloud, ognuno in una pagina web pensata per sviluppatori. E' il punto piu' probabile di abbandono (IPOTESI: guardare una persona che lo fa da sola).
- La voce si scarica solo al primo rendering: l'attesa arriva a sorpresa a meta' lavoro. Va unita allo scaricamento dell'AI.
- Il messaggio di benvenuto fotografato nella chat e' un muro di testo di una dozzina di righe; i suggerimenti sotto dicono gia' la stessa cosa.

### 3.2 Da "fai uno Short su..." a YouTube
| # | Chi | Cosa | Tocchi |
|---|---|---|---|
| 1 | utente | campo, frase, invio | 2 |
| 2 | app | il modello risponde in chat, poi esce dalla memoria | - |
| 3 | app | ricerca, ganci, copione, critico, regia, copertina, traduzioni | - |
| 4 | app | "Scritto... Ora voce e 3D": **parte da sola** | - |
| 5 | app | voce, 3D, montaggio | - |
| 6 | utente | "Pubblica" e poi "Approva" nel foglio | 2 |

Totale **4 tocchi e una frase**, con un'attesa unica e cieca. Il numero di tocchi va gia' bene. Il difetto e' dove cadono: tutti e due quelli di giudizio arrivano dopo la spesa.

### 3.3 Tempi
- Chiamate al modello per uno Short riuscito al primo colpo: **6 nell'app unita, 4 in v3-fresco** (MISURATO dai file `fresco/prima.json` e `dopo.json`, con modello finto). Testo letto 11.571 contro 8.351 caratteri; scritto 1.426 contro 1.010.
- Il conto e' con l'argomento scelto dall'app. Se lo dai tu manca la chiamata delle idee, ma in chat se ne aggiunge una per la risposta: il totale resta uguale (CODICE).
- Se il critico non e' contento: 8 contro 6. Con due lingue in piu': 10 contro 6.
- Secondi dell'AI sull'iPhone 15 Pro Max: **ignoti**. `docs/motore.md` riporta circa 61 token/s ma su iPhone 17 Pro.
- Rendering sul telefono SIMULATO: 120 fotogrammi in circa 11 s, 195 in circa 30 s, cioe' 6,5-11 al secondo (MISURATO dal registro `esito-tel-1`). Uno Short da 40 s farebbe 110-185 s a quel ritmo. **Non vale per il telefono vero** e quelle erano scene semplici: le nuove citta' e sezioni pesano di piu'.
- "Qualche minuto" del README e' quindi IPOTESI. Come verificarla: stesso Short da 40 s, tre volte di fila sul telefono, annotando secondi per passo, temperatura e batteria.

### 3.4 Da un link
- App unita: scheda con titolo, dati e piano; per YouTube dice "Non lo scarico e non lo guardo". Onesto, ma non risponde a "se gli mando qualcosa lo sa rifare".
- `v3-guarda` aggiunge scaletta, "Guardalo con me" nel lettore ufficiale, file dal rullino, scene raccontate a parole, e una domanda su quando pubblicare. Va nella direzione giusta.
- **Attenzione:** le regole per chi usa l'API vietano di scaricare o conservare i contenuti audiovisivi e di raccogliere dati in automatico; i Termini vietano l'accesso automatico senza permesso [y9][y10]. Ricavare fotogrammi dal lettore, anche solo in memoria, e' una zona che non ho trovato autorizzata. Strada principale consigliata: **un file che l'utente possiede o le scene raccontate da lui**; il lettore serve a farlo guardare a LUI mentre risponde a tre domande. La cattura resta spenta finche' non c'e' una risposta chiara.
- Vedere 3 o 4 immagini non basta per dire "l'ho visto": la scheda deve scrivere quanti istanti ha visto e cosa manca (v3-guarda lo fa gia').

## 4. Il percorso da costruire

### 4.1 Da una frase: 4 tocchi, il secondo giudizio e' il piu' importante
| # | Cosa si vede | Tocchi | Attesa obiettivo (IPOTESI da misurare) |
|---|---|---|---|
| 1 | "Fai uno Short su perche' il ghiaccio galleggia" | 2 | - |
| 2 | Subito: "Leggo le fonti per Ghiaccio (canale X)". Niente risposta del modello per un comando chiaro | 0 | meno di 1 s |
| 3 | **Scheda del video**: titolo, domanda, risposta in una riga, **4-5 atti** con 1-2 frasi e 2-4 immagini. Ogni immagine: fotogramma vero del motore, parola che la fa partire, fonte. Il testo compare man mano, le immagini alla fine | 0 | **3-6 minuti** (conto in `chip.md` 6.0; i 60 s di prima erano incompatibili col 4B). L'app mostra il passo in corso, non un tempo promesso |
| 4 | **"Fallo"**. Oppure tocchi una scena e scrivi cosa cambia | 1 | - |
| 5 | Voce e 3D. Tempo che manca calcolato dai fotogrammi veri, non da una stima fissa. Si puo' preparare un'altra scheda solo se il chip e' libero | 0 | da misurare |
| 6 | Il video parte da solo senza audio nella chat; sotto: **"Programma: domani 19:10"**, "Altro", "Rifai una scena" | 1 | - |
| 7 | "Caricato. Esce domani 19:10. Finche' non esce lo puoi togliere" con il collegamento | 0 | dipende dalla rete |

Perche' cosi': le decisioni che cambiano il contenuto stanno prima della parte cara; quella che cambia la pubblicazione sta dopo aver visto il video. Copertina, tag e descrizione restano visibili sotto "Altro", scelti gia'. Il tasto deve dire **visibilita' e ora**, perche' le regole dell'API chiedono di indicare le azioni e la visibilita' prima di eseguirle, con consenso espresso [y9].

Chi sceglie "fa tutto lui" salta 4 e 6. Consiglio di offrirlo solo dopo 5 video approvati senza correzioni sullo stesso canale (soglia nostra, IPOTESI).

### 4.2 Da un link: 5 tocchi
1. Incolla e invia (3 con "Incolla").
2. Scheda: "Ho letto: titolo, canale, durata. **Non ho visto le scene.**" Una domanda sola con tre risposte: "Stesso modo di spiegare, altro argomento" / "Stesso argomento, detto a modo nostro" / "Ti mando il file".
3. Da qui e' la scheda del punto 4.1: Fallo, Programma.
Se il link e' un articolo, e' una fonte e non un modello: si va dritti alla scheda. Mai titolo, frasi, volti, marchi o personaggi dell'originale (i controlli `AntiCopia` ci sono gia' per i testi; per l'aspetto vale la regola dei personaggi originali).
Condividere da YouTube verso l'app sarebbe piu' comodo di incollare, ma dentro LiveContainer un'estensione di condivisione probabilmente non funziona (IPOTESI: provarla una volta; non progettarci sopra).

### 4.3 Correggere un pezzo
"Rifai la scena 3 piu' lenta" deve rifare voce della frase, scena 3 e montaggio, tenendo le altre. Serve salvare i pezzi per scena fino alla pubblicazione. In uno Short di 6 scene uguali e' circa un sesto del 3D (conto). Da decidere: musica e tempi cambiano se cambia la durata, quindi si rifa' sempre il mix. Costo di spazio: IPOTESI, misurarlo su un video vero.

### 4.4 Cosa puo' andare storto e cosa dice l'app
Regola unica: **cosa e' successo, cosa e' salvo, il tasto per andare avanti.** Mai solo "errore".

| Passo | Guasto | Oggi | Frase e tasto |
|---|---|---|---|
| avvio | modello non scaricato | capisce solo comandi semplici | "Mi manca il cervello: 2,1 GB, una volta sola." [Scarica ora] |
| avvio | rete cellulare | aspetta il Wi-Fi | tenere |
| richiesta | canale ambiguo | sceglie da sola un canale | "Lo faccio per **X**." [Cambia], senza fermarsi |
| richiesta | parte non capita | chiede se procedere senza | tenere: e' onesto |
| fonti | pochi fatti | non fa il video e dice perche' | "Ho trovato 1 fatto, me ne servono 4. Mandami un link o provo **argomento vicino**." [Provo quello] |
| fonti | due fonti in disaccordo | "secondo..." | nella scheda: fonte per scena, disaccordo segnato |
| scheda | scena che il motore non sa mostrare | la forma piu' vicina o astratta | "Non so mostrare **il vento solare**. Posso mostrare **la cometa con la coda**." [Va bene] [Togli scena] |
| scheda | misura non calcolabile | rischio numero inventato | nessun righello; mai un numero non legato alla scala |
| voce | nome detto male | si scopre alla fine | "Senti" sulla scheda, "si dice cosi'" salvato nel canale |
| 3D | esci dall'app o schermo spento | si ferma, riparte da capo, fino a 3 volte | "Mi sono fermata a 62%. Riparto da li'." Serve salvare per scena |
| 3D | telefono caldo | v3-fresco rallenta | "Il telefono scalda: finisco verso le 18:40 invece che 18:32." |
| 3D | iOS chiude l'app | torna Bozza | "L'ultima volta si e' chiusa alla scena 4: riprendo?" [Riprendi] |
| 3D | immagini difettose | controllo automatico | rifa' una volta la scena, poi la mostra e chiede; mai "tutto a posto" su cio' che non controlla |
| Mac | cavo staccato | passa al telefono o aspetta | "Mac staccato: 3 scene su 6 sono salve. Continuo qui?" |
| pubblica | accesso Google scaduto | messaggio con rimando sbagliato | "Google ha chiuso l'accesso. Il video e' salvo." [Ricollega] e poi parte da solo |
| pubblica | quota finita | aspetta e ripete | tenere, con l'ora |
| pubblica | limite del canale (`uploadLimitExceeded`) | "Limite di caricamenti del canale raggiunto" | aggiungere "riprovo domani; non e' la quota dell'app" |
| pubblica | rete a meta' | riprende dal punto, niente doppioni | tenere: e' fatto bene |
| dopo | copertina rifiutata | dipende dal caso | "Il video e' su. La copertina no: verifica il numero su youtube.com/verify." [Apri] |
| dopo | rifiutato da YouTube | non lo legge | leggere stato e motivo dal video dopo il caricamento e scriverlo in Video |

**Sfondo.** Un ingegnere Apple sul forum ha detto che la GPU in secondo piano c'e' solo su iPad con M3 o superiore, su nessun iPhone (periodo iOS 26) [a1]. Su iOS 27 non lo so: chiedere al sistema `BGTaskScheduler.supportedResources` sul telefono. Finche' risponde no, la soluzione e' salvare per scena, non sperare.

**Come si salva a pezzi (chiuso dopo la critica).** iOS 27 ha lo strumento apposta: [`AVAssetWritingPlanner`](https://developer.apple.com/documentation/avfoundation/avassetwritingplanner) scrive il video a segmenti, tiene il conto, e riparte dal primo segmento mancante anche se l'app e' stata chiusa di colpo (LETTO). Un segmento = un atto. Musica e volume si rifanno sempre (5 s). Spazio: circa 57 MB a 12 Mbit/s per 38 s (conto).

## 5. YouTube: regole e conseguenze

| Regola | Stato | Cosa cambia qui |
|---|---|---|
| **Spam**: vietato inondare con contenuti simili fatti in automatico o con AI; esempio con stessa musica, immagini AI ripetute, copioni AI letti. La dichiarazione AI non salva [y1] | LETTO-ESTRATTO | riguarda la permanenza sul sito, non solo i soldi. `Originalita` confronta testi, titoli, aspetto e sequenza scene, **ma non musica ne' soggetti mostrati**: aggiungerli |
| **Contenuto non autentico**: niente soldi per video da modello o ripetitivi; citati slideshow, storie fotocopia, testo che scorre. Ammessi serie e stile comune se ogni video ha un'idea sua; ammessi inizio e fine uguali [y2][y3] | LETTO-ESTRATTO | stile del canale fisso va bene. Devono cambiare domanda, soggetto, prova e percorso della camera |
| Luglio 2026: tre gruppi esclusi: generico o ripetitivo; sgradevole o insoddisfacente; personaggi AI esperti su salute, soldi, legge, politica [y4][y2] | LETTO-ESTRATTO | salute: spiegare fisica e anatomia con fonti, mai consigli ne' "sono un medico". Bloccare quei temi in automatico, non solo avvisare |
| L'AI in se' non esclude dai guadagni; voce AI non vietata [y3] | LETTO-ESTRATTO (per la voce: risposta nel forum, non regola) | nessun bisogno di nasconderla |
| **Dichiarazione**: serve per scene realistiche; non serve per animazione chiaramente non reale o aiuto nella scrittura [y5]. Da maggio 2026 YouTube puo' mettere l'etichetta da solo; negli Short e' sopra il video [y6]. Dichiarare non limita pubblico o guadagni [y5] | LETTO-ESTRATTO | **Resta sempre vero, senza interruttore**, finche' si usa la voce Supertonic. La proposta di prima (a scelta per gli schemi) era in conflitto con la licenza della voce, che chiede di dire in modo chiaro che il contenuto e' generato. Etichetta + riga in descrizione. Non costa niente: YouTube dice che l'etichetta non cambia il posizionamento ([blog YouTube](https://blog.youtube/news-and-events/improving-ai-labels-viewers-creators/), LETTO-estratto). Nella frase dell'app scrivere "richiesto dalla licenza della voce e utile per YouTube" |
| La licenza della voce Supertonic chiede di dire che la voce e' generata | CODICE (`VoiceDisclosure`, che cita la licenza) | la riga in descrizione resta sempre, insieme all'etichetta |
| **Progetti non verificati**: dal 2/11/2026 non piu' solo privati [y7]; il documento tecnico Google rev. 20261204 dice lo stesso [g7] | LETTO (g7 aperto e letto) | correggere README; niente richiesta di verifica per questo motivo |
| **Quota**: 100 caricamenti al giorno per progetto, 1 unita' ciascuno, conto separato [g7]; altre operazioni 10.000 unita' [y8] | LETTO / LETTO-ESTRATTO | `Quota.swift` e' gia' giusto. Un video con copertina (50) e 2 lingue di sottotitoli (800) usa circa 900 unita': 11 al giorno. Il freno vero e' la qualita' |
| Limite per canale in 24 ore: esiste, anche via API, numero non pubblicato e diverso per canale [y11] | LETTO-ESTRATTO | non promettere numeri; trattare `uploadLimitExceeded` a parte |
| Consenso espresso e azione descritta prima di eseguirla; un solo progetto Google per app; non aggirare le quote [y9] | LETTO-ESTRATTO | niente progetti multipli per moltiplicare la quota. "Fa tutto lui" va acceso con una frase chiara e spento con un tocco |
| Copertina propria: serve il telefono verificato, massimo 2 canali all'anno per numero [y12]. Negli Short l'API la accetta dopo l'elaborazione [g7] | LETTO-ESTRATTO / LETTO | controllare l'idoneita' prima, non dopo il fallimento. Con 3 o piu' canali serve piu' di un numero: dirlo |
| Prova di titoli e copertine: non per gli Short [y13] | LETTO-ESTRATTO | non promettere confronti A/B sugli Short |

**Soldi** (LETTO-ESTRATTO [y14][y15], gia' riportati in `Partner.swift`):
- Primo livello, senza pubblicita': 500 iscritti, 3 video in 90 giorni, 3.000 ore oppure 3 milioni di visualizzazioni Short in 90 giorni.
- Pubblicita' oggi: 1.000 iscritti e 4.000 ore, oppure 10 milioni di Short in 90 giorni (circa 111.000 al giorno).
- **Dal 1/2/2027 per chi entra**: 8.000 ore oppure 20 milioni (circa 222.000 al giorno).
- **Dal 1/2/2027 anche per chi e' dentro**: la quota Short del mese richiede 10 milioni in 90 giorni. `Partner.avvisoCambio` dice solo "chi e' gia' nel programma resta": manca questa parte.

**Ritmo consigliato:** 1 Short al giorno al massimo di serie, 3-4 a settimana all'inizio. YouTube non pubblica soglie: e' scelta nostra. L'app oggi avvisa a 4 in 24 ore e ferma a 7: abbassare a 2 e 4 per i caricamenti automatici.

**Qualcosa di tuo.** La regola parla di apporto originale. In pratica ogni scheda deve avere almeno una di queste: un conto fatto da noi, un paragone nuovo, un modello costruito apposta, un'opinione dell'utente. La scheda lo scrive ("Di nostro: il conto dei 25 nanometri"). Se e' vuoto, l'automatico non pubblica.

## 6. L'app di oggi: tenere, unire, togliere
MISURATO: 24 file di schermate, 5 schede, 243 righe con un comando, 114 righe con `Section`.

**Tenere**
- Chat come ingresso, una per canale; coda dei messaggi; "ferma" e "stato" sempre attivi.
- Schede vive dei lavori con immagine del 3D: rendono sopportabile l'attesa.
- `Regia.decidi`, un solo posto per dire si' o no. Le nuove regole vanno li'.
- Fonti obbligatorie e "niente fatti, niente video"; ripresa del caricamento; anti-copia; Quota.
- "Aspetta te" di Oggi; Modalita' notte; aiuto dal Mac come facoltativo.
- Da `v3-guarda`: scaletta con "non ho visto" e domanda sull'uscita. Da `v3-fresco`: 4 chiamate invece di 6 e il ritmo sul calore.

**Unire**
- **Oggi + Editor + calendario = scheda "Video"**, tutti i canali: Aspettano te / Sto facendo / Programmati / Pubblicati. Oggi il titolo vuoto dell'Editor manda ad "Apri un canale e tocca Crea con gli agenti", un tasto che non ha quel nome.
- Tre modi di pubblicare (tasto in chat, foglio "Prima di pubblicare", "Carica su YouTube" nell'Editor) in uno solo.
- "Nuovo video" in fondo alle impostazioni del canale e "Un video su..." nel Piano: stessa scheda del video, un'entrata sola piu' la chat.
- "Chi decide", "Autopilota attivo", "Carica automaticamente", "Parti da solo", "Modalita' continua": cinque comandi per una domanda. Diventano una scelta per canale: Decido io / Insieme / Fa lui, piu' "quanti a settimana".
- Client ID in due posti: solo nella guida.

**Togliere dalla vista (il codice utile resta)**
- Scheda **Agenti**: 11 ruoli descritti non aiutano a fare un video. Registro in Avanzate.
- Nell'editor: "Stile 3D", "Variante casuale" 1-9999, "Oggetto". Al loro posto: immagine della scena, frase, "Cambia".
- "Canale pronto: AI Spiegata" fra i primi tasti: la priorita' e' scienza e luoghi. Tre esempi di argomenti sono meglio.
- Suggerimenti in chat sull'AI: sostituirli con "Perche' il ghiaccio galleggia?", "Com'e' fatto un ponte sospeso?", "Rifai un video che ti mando".
- Copertina e parole chiave del canale, commenti, playlist, monetizza: restano, un livello sotto. Non sono la promessa principale.

**Struttura finale:** Chat | Video | Canali. Impostazioni dietro l'ingranaggio, con: AI e voce, Google, Mac, spazio, avanzate.

## 7. Difetti trovati leggendo il codice
1. `Views/GoogleSetupView.swift`: manca il passo "metti in produzione", mentre `YouTube/GoogleAuth.swift` riga 140 ci rimanda. In stato "Testing" l'accesso scade dopo 7 giorni [y16]. In produzione senza verifica si vede un avviso e c'e' il tetto di 100 utenti [y17]. Google descrive anche una **modalita' personale**: un solo account, niente avviso, non si torna indietro [y17]; con canali su account Google diversi non basta. Provarla su un progetto nuovo.
2. `Store/AppStore.swift`, `connectChannel(into:)`: `isNew` e' falso per un canale creato nell'app, quindi `privacy` resta `.private` (valore di serie in `Models.swift`) e `publisher` non programma. Mostrare la scelta "Pubblico / Non in elenco / Privato" al collegamento.
3. README righe 99-100 superate dal 2/11/2026.
4. `Originalita.swift` non guarda musica (`audioSignature` esiste gia') ne' soggetti delle scene.
5. `Partner.avvisoCambio` incompleto sulla soglia mensile Short dal 2027.
6. In chat un comando chiaro ("fai uno Short su...") passa comunque dal modello prima di agire: un'attesa e un caricamento in memoria evitabili, perche' `comandoSicuro` l'ha gia' capito. Tenere il modello solo per frasi dubbie.
7. `categoryId` fisso a "28" (scienza e tecnologia): va bene ora, da legare al canale poi.
8. Dopo il caricamento l'app non legge se YouTube ha rifiutato il video: `uploadStatus`, `failureReason` e `rejectionReason` esistono nell'API [g7] ma nel codice non compaiono (MISURATO: ricerca di testo, zero righe).
9. Prova sul telefono simulato (versione prima dell'unione, `esiti.tsv`): 15 OK, 1 avviso, 3 NO. Fra i NO: "Video completo" e "App dietro e riaperta", falliti per un gesto della prova; il video pero' si vede pronto nell'editor.

## 8. Ordine di lavoro proposto
1. **Scheda del video con immagini ferme** (toglie lo spreco piu' grande e mostra subito se la libreria regge).
2. Collegamento Google che dura, visibilita' chiesta, README corretto (piccoli e bloccanti).
3. Salvataggio e rifacimento per scena (ripresa, correzioni, calore).
4. Un solo modo di pubblicare con data nel tasto.
5. Tre schede al posto di cinque.
6. Controlli su musica, soggetti e "di nostro" dentro `Regia`.
7. Link: file o racconto delle scene.
Non fare ora: altre lingue, commenti, altri stili astratti, A/B, nuovi interruttori.

**Quando e' riuscito** (soglie nostre):
- 5 persone su 5 fanno il primo video senza aiuto e senza collegare YouTube.
- dalla frase alla scheda: prima si misura (M4), poi si fissa. Provvisorio: entro 6 minuti a telefono fresco.
- almeno 7 schede su 10 accettate con al massimo una correzione.
- meno di 1 video finito su 10 buttato.
- 0 misure sbagliate, 0 scene astratte al posto del soggetto, su 6 copioni di prova (3 scienza, 3 luoghi).
- 30 giorni senza dover ricollegare Google.

## 9. Cosa non so e come saperlo
| Domanda | Prova |
|---|---|
| secondi veri per passo sul 15 Pro Max | uno Short da 40 s, 3 volte, registro con ora di inizio e fine |
| le immagini ferme arrivano in fretta dopo l'AI? | cronometrare: scarico modello, apertura scena, 6 immagini |
| GPU dietro su iOS 27 | leggere `supportedResources` dentro LiveContainer |
| modalita' personale Google con caricamento YouTube | progetto nuovo, un video privato, riprovare dopo 8 giorni |
| pubblico davvero senza verifica | caricare "Non in elenco" e poi leggere la visibilita' |
| visto o fatto scorrere via API | non trovato: controllare le metriche di YouTube Analytics API |
| frasi esatte delle regole | aprire i link con `support.google.com` e `developers.google.com` permessi in questa sessione |

## Fonti
Ufficiali viste solo come estratto: [y1 Spam](https://support.google.com/youtube/answer/2801973?hl=en) · [y2 Monetizzazione](https://support.google.com/youtube/answer/1311392?hl=en) · [y3 Risposte di YouTube, luglio 2025](https://support.google.com/youtube/blog/356734251?hl=en) (la risposta sulla voce: [forum](https://support.google.com/youtube/thread/398057983/is-using-ai-voice-allowed-on-youtube-videos?hl=en)) · [y5 Dichiarazione AI](https://support.google.com/youtube/answer/14328491?hl=en) · [y6 Etichette AI](https://blog.youtube/news-and-events/improving-ai-labels-viewers-creators/) · [y7 Novita' API](https://developers.google.com/youtube/data/revision_history) · [y8 Quote](https://developers.google.com/youtube/data/determine_quota_cost) · [y9 Regole per sviluppatori](https://developers.google.com/youtube/terms/developer-policies) · [y10 Termini](https://www.youtube.com/static?template=terms) · [y11 Errori di caricamento](https://support.google.com/youtube/answer/10383400?hl=en) · [y12 Verifica telefono](https://support.google.com/youtube/answer/171664?hl=en) · [y13 Confronto copertine](https://support.google.com/youtube/answer/13861714) · [y14 Programma partner](https://support.google.com/youtube/answer/72851?hl=en) · [y15 Novita' 2027](https://support.google.com/youtube/thread/451804019/updates-to-the-youtube-partner-program-new-earning-opportunities-changes-to-eligibility?hl=en) · [y16 OAuth](https://developers.google.com/identity/protocols/oauth2) · [y17 Quando non serve la verifica](https://support.google.com/cloud/answer/13464323?hl=en) e [FAQ](https://support.google.com/cloud/answer/9110914?hl=en-GB) · [a1 Forum Apple](https://developer.apple.com/forums/thread/797538)

Stampa, come estratto: y4 [TechCrunch](https://techcrunch.com/2026/07/20/youtube-clarifies-policies-around-ai-slop-and-upsetting-videos/), [Tubefilter](https://www.tubefilter.com/2026/07/13/youtube-inauthentic-content-monetization-policy-update/)

Lette per intero o in gran parte: g7 [documento dell'API YouTube v3](https://raw.githubusercontent.com/googleapis/google-api-python-client/main/googleapiclient/discovery_cache/documents/youtube.v3.json) (copia in `progetto/fonti-prodotto/yt-discovery.json`) · README di [g1 Postiz](https://github.com/gitroomhq/postiz-app), [g2 MoneyPrinterTurbo](https://github.com/harry0703/MoneyPrinterTurbo), [g3 MoneyPrinterV2](https://github.com/FujiwaraChoki/MoneyPrinterV2), [g4 RedditVideoMakerBot](https://github.com/elebumm/RedditVideoMakerBot), [g5 Motion Canvas](https://github.com/motion-canvas/motion-canvas), [g6 Remotion](https://github.com/remotion-dev/remotion), [Kdenlive](https://github.com/KDE/kdenlive), [OpenShot](https://github.com/OpenShot/openshot-qt). Letti i README, non il codice.

Prodotti, come estratto (r1-r3, r8, r10 sono in parte blog di recensioni, valore basso): r1 [CapCut](https://diyai.io/ai-tools/video-generation/reviews/capcut-review/) · r2 [Descript](https://aivoicereview.com/reviews/descript) · r3 [InVideo](https://www.itechguides.com/need-a-quick-video-invideo-ai-builds-a-draft-from-text/) · r4 [Google Vids](https://support.google.com/docs/answer/15067819?hl=en) · r5 [NotebookLM](https://blog.google/innovation-and-ai/products/notebooklm/generate-your-own-cinematic-video-overviews-in-notebooklm/) · r6 [ElevenLabs](https://help.elevenlabs.io/hc/en-us/articles/30065456369169-Can-I-regenerate-individual-words-in-Studio) · r7 [Visto o scorso](https://support.google.com/youtube/answer/12220281?hl=en) · r8 [vidIQ e TubeBuddy](https://vidiq.com/compare/vidiq-vs-tubebuddy/) · r9 [Kurzgesagt](https://kurzgesagt.org/youtube/) e [1.200 ore](https://kottke.org/20/02/how-to-make-a-kurzgesagt-video-in-just-1200-hours) · r10 [Zack D. Films](https://townrule.com/guides/how-zack-d-films-makes-his-videos/) e [collaboratore](https://supersets.chrisreillyportfolio.com/zackdfilms.php)
