# YT Manager AI: la parte tecnica

Per chi sviluppa. La presentazione, i requisiti, l'installazione, YouTube e i crediti sono nel [README](../README.md); l'AI sul telefono è in [motore.md](motore.md);
il programma del Mac in [training/pc/SVILUPPO.md](../training/pc/SVILUPPO.md); i modelli in [YT-Manager---Ai-Model](https://github.com/cipherdesk007-max/YT-Manager---Ai-Model).

Prima si chiamava CanaliAI: progetto Xcode, cartelle, file, bundle ID e il programma `CanaliAI-PC` hanno ancora quel nome, così aggiornando non si perde niente.
I percorsi di questa pagina partono dalla cartella principale del progetto; quelli della prima tabella da `CanaliAI/`.

- [Il giro di un video](#il-giro-di-un-video)
- [Che cosa c'è dentro](#che-cosa-cè-dentro)
- [Chi decide, piano e profilo](#chi-decide-piano-e-profilo)
- [Mac collegato e browser](#mac-collegato-e-browser)
- [Compilare l'app](#compilare-lapp)
- [YouTube: note per chi compila](#youtube-note-per-chi-compila)
- [Limiti, in dettaglio](#limiti-in-dettaglio)
- [Struttura](#struttura)
- [Prove](#prove)
- [Prova sul telefono simulato](#prova-sul-telefono-simulato)
- [Da Off Grid AI e colibri](#da-off-grid-ai-e-colibri)

## Il giro di un video

```
Analista → Stratega → Ricercatore → Sceneggiatore ⇄ Critico → Regista → QA → Voce + musica → Rendering 3D → Editore → YouTube
                ↑                                                                                  │
                └──── memoria del canale + statistiche (visualizzazioni) ◄────────────────────────┘
```

Una volta collegato l'account l'Analista legge il canale (descrizione e ultimi titoli) e ne ricava nicchia, tono, lingua e stile.

## Che cosa c'è dentro

| Parte | Come funziona | File |
|---|---|---|
| **Agenti AI locali** | Ruoli con istruzioni fisse: ricercatore, stratega, sceneggiatore, SEO, revisore, autore di storie, copertinista, traduttore. Rispondono in JSON; una risposta scritta male viene recuperata (`Agents/ScriptParser.swift`) o richiesta in un formato più semplice. Se il testo non arriva, il video non si fa e l'app dice perché: mai frasi già pronte. L'aspetto di ogni video lo sceglie `Agents/LookPicker.swift` (regole in `Resources/Rules/looks.json`). | `Agents/Agents.swift` |
| **Motore AI** | Il modello gira dentro l'iPhone con MLX, senza server: da 2, 4 o 9 miliardi di parametri secondo la memoria libera davvero (*Chip e prestazioni*). I modelli per scrivere, disegnare e fare il 3D si scaricano con un tasto solo in cima alla chat (*Scarica tutto*: totale, pausa, *Piu' tardi*, e quanto spazio liberare se manca). Dentro l'app non c'è nessun addestramento già fatto: si parte dal modello base con le istruzioni. Il Mac saprebbe addestrare solo quello da 2 miliardi, coi soli esempi dell'utente, ma per ora è spento. Dove c'è, si può usare Apple Intelligence. Vedi `docs/motore.md`. | `Agents/MLXEngine.swift`, `Agents/ModelTier.swift`, `Store/ScaricaTutto.swift` |
| **Fonti** | Prima di scrivere legge Wikipedia e Wikidata, notizie (GDELT), siti ufficiali e i loro feed, wiki di settore e i link mandati in chat. I numeri e i nomi detti da due siti indipendenti sono confermati, gli altri si dicono con "secondo ..."; le voci restano voci. Il testo delle pagine e' solo un dato: gli ordini per l'AI fanno scartare la pagina. Rispetta robots.txt, pause e blocchi. Senza internet usa le copie su disco e i fatti in memoria. Prove: `tools/prove/fonti/prova.sh`. | `Agents/Fonti/`, `Agents/Grounding.swift` |
| **Regole** | Le regole di `cinematic-3d-video` (un eroe per scena, camera sempre in movimento, max 6 parole a schermo, scene ≥ 2 s, palette di 3 colori, area sicura degli Shorts) sono istruzioni per gli agenti **e** controlli automatici del QA. | `Agents/RuleBook.swift` |
| **3D** | Motore Three.js costruito sul template di `cinematic-3d-video` (MIT), con 4 stili: rivelazione titolo, prodotto girevole, volo nel tunnel, città. Si vede quello che la frase nomina; se il video non nomina niente si vede solo il luogo, mai una forma astratta (le sfere restano solo per aprire i video vecchi). Gli agenti scrivono solo uno *spec* JSON e la pagina lo trasforma in scene. Le scene pulsano col volume della voce. | `Resources/Scene/index.html` |
| **Rendering** | Come `render.mjs`, ma sull'iPhone: orologio virtuale, `window.seek(t)` fotogramma per fotogramma in una WKWebView, poi H.264 con AVAssetWriter. 1080×1920 o 1920×1080, 30 fps. | `Render/SceneRenderer.swift` |
| **Figure e 3D** | Le figure le crea l'AI: il modello di testo dice nome, vista e pezzi, Bonsai Image le disegna, il modello che guarda le immagini le controlla e, se non si riconoscono, le fa rifare. Poi TripoSplat le trasforma in un oggetto da girare: si guarda da tre lati e, se non viene o il telefono scalda, resta la figura in rilievo. Le licenze stanno in `Resources/Licenze-disegno`. | `Agents/Pittore/`, `Agents/Giro/FiguraGenerata.swift`, `Agents/Scultore3D/` |
| **Voci** | Voce naturale Supertonic 3, già dentro l'app (circa 400 MB: niente da scaricare): più prese per frase e si tiene la migliore. Riserva: voci di Apple o la tua **Voce personale**. Ogni frase decide la durata della sua scena. | `Voice/`, `Render/VoiceEngine.swift` |
| **YouTube multi-account** | OAuth con PKCE, un login per canale (anche brand account), token nel Portachiavi. Caricamento "resumable", pubblicazione programmata, flag "contenuto sintetico" attivo. | `YouTube/` |
| **Chat** | Una conversazione per canale piu' quella generale (menu in alto a sinistra), ognuna con la sua memoria: "fai uno Short" vale per quel canale. I lavori sono schede vive da toccare. Si puo' scrivere sempre: i messaggi vanno in coda (si tolgono o si riscrivono), Stop ferma la risposta; "stato", "ferma", "pubblica", "mostra" funzionano anche durante un rendering, senza modello. Un video va online solo con un ordine chiaro ("pubblicalo"); nel dubbio, e per i comandi rimasti in pausa, compare il pulsante Pubblica (`OrdineChiaro` in `Agents/ChatBrain.swift`). Prova su Linux: `tools/prove/chat/prova.sh`. | `Store/ChatStore.swift`, `Store/ChatCoda.swift`, `Store/Conversazioni.swift`, `Views/ChatView.swift` |
| **Prompt con le scene** | Un messaggio con canale, argomento, protagonista e, per ogni frase, "Voce" e "Si vede": si legge senza AI e comanda le immagini; quello che manca o viene diverso si dice. La guida si rifa' con `tools/prompt/genera.sh`. | `Agents/CopioneScene.swift`, `Agents/Giro/RegiaScritta.swift` |
| **Aiuto subito e no** | Prima di comandi, regole e coda: chi sta male o e' in pericolo riceve il numero giusto. Regole sulle frasi, e sotto una somma di pesi sulle parole (si rifa' con `tools/prove/impara/fiuto/fai.sh`). Un testo da leggere nel video si ferma solo se e' un addio. | `Agents/Permessi.swift`, `Agents/Fiuto.swift`, `Store/ImparaChat.swift` |
| **Memoria che migliora** | Per ogni canale: quello che dici tu, consigli del Critico, correzioni del QA, confronto tra video più e meno visti. Un curatore senza AI unisce i doppioni, toglie le lezioni contraddette o vecchie, tiene quelle confermate da visualizzazioni e 👍, e mette nei prompt solo quelle utili per argomento e ruolo. Si impara solo da testi controllati e mai da video bocciati. Si vede e si corregge in *Canali > canale > Memoria*. | `Agents/Curatore.swift`, `Store/MemoriaCanale.swift` |
| **Aggiornamento e pulizia** | Al primo avvio di questa versione l'app riparte da zero, una volta sola: via chat, cose imparate, tutti i video che stanno solo nell'app, bozze e modelli vecchi; restano canali con istruzioni e orari, regole, accessi, impostazioni e titoli dei video usciti (su YouTube non si tocca niente). Lo stesso fa il programma del Mac. Vedi `Store/Ripartenza.swift`. Dopo, quando scrivi "pulisci tutto, tieni solo Google e canali" (o tocchi il tasto in *Spazio e pulizia*), restano solo accessi Google, canali con le loro impostazioni e memoria, regole e lavori non finiti: via chat vecchie, tranne le domande che aspettano ancora una risposta, coi loro tasti (anche dalle copie di riserva, a pulizia riuscita), video gia' pubblicati, copie, cache e modelli non piu' usati, questi solo dopo aver provato quello giusto; per i video mai pubblicati chiede con un riquadro. Poi, al primo avvio di ogni versione, fa una copia di riserva di canali, piano, chat, conversazioni, modifiche da confermare, lavori su YouTube, regole e impostazioni e la rilegge; poi toglie da sola gli avanzi sicuri (rendering interrotti, scaricamenti a metà) e le copie scaricate di ciò che adesso è dentro l'app, dopo aver provato quella nuova. Canali collegati, video, copertine, voci tradotte, fatti e lavori del Mac non sono mai avanzi; se qualcosa non torna non cancella e te lo scrive in chat. Tutte le fonti insieme stanno in 20 MB: oltre, escono le piu' vecchie. Video, modelli e tutto quello che non riconosce si tolgono solo con la tua conferma, in *Impostazioni > Spazio e pulizia*. | `Store/Archivio.swift`, `Store/Migrazione.swift`, `Store/Aggiornamento.swift`, `Store/StorageCleaner.swift`, `Store/Pulizia.swift`, `Store/PulisciTutto.swift` |
| **Calore** | Un video tiene un ritmo regolare dall'inizio e rallenta se il telefono scalda, si carica o e' in risparmio energetico; il calore non cambia modello. Quanto scalda davvero lo misura il diario in *Chip e prestazioni*. | `Store/Ritmo.swift`, `Store/DiarioCalore.swift` |
| **Critico** | Dà un voto al copione (gancio, fatti, ritmo); sotto 7/10 si riscrivono solo le frasi deboli (`ritocca`), e solo se vengono meglio. L'ultima frase risponde al gancio: nessun invito a iscriversi. Ogni agente riprova da solo se il JSON non è valido. | `Agents/Agents.swift` |
| **Sottotitoli** | Parola per parola, a gruppi di 4, con animazione "pop" e la parola detta colorata: la tecnica dei migliori Shorts. | `Resources/Scene/index.html` |
| **Musica ed effetti** | Generati dall'app secondo stile e atmosfera, con i tagli sul battito; si abbassano quando parla la voce; nessun copyright. | `Render/MusicEngine.swift`, `Render/SFXEngine.swift`, `Render/AudioMaster.swift` |
| **Storie e duelli** | "Un robot contro un drago", "inventa una storia su…": 8 campioni 3D originali, 4 arene, mosse, rallentatore, barre e suoni sull'impatto. Con personaggi famosi ("Naruto contro Iron Man") il video ne parla per nome con i fatti delle fonti e un finale dichiarato come ipotesi, ma in scena restano i campioni originali. Persone vere: solo fatti. Foto e video tuoi entrano dopo la conferma dei diritti. Finzione e immagini tue non si caricano mai da sole. | `Agents/Storie.swift`, `Agents/Racconti.swift`, `Store/StorieStore.swift`, `Store/MediaScena.swift`, `lib/duel.js` |
| **Va online da solo?** | Decide un solo posto. Con *Carica automaticamente su YouTube* parte un video coi fatti controllati e diverso dagli altri; finzione, immagini tue, fatti non controllati, video bocciati, troppo simili o messi da te nella coda del Mac ti aspettano nella scheda Video col motivo. Se lo chiedi tu (con un ordine chiaro: domande, rinvii e idee del modello non bastano) servono il video finito e il canale collegato, e parte una volta sola; ma le storie e i canali decisi *Insieme* passano sempre dalla tua conferma. Prove: `tools/prove/canale/prova.sh`, `tools/prove/caricamenti/prova.sh`. | `Agents/Regia.swift`, `YouTube/Pubblicazione.swift` |
| **Rifare un esempio** | "Fanne uno così" con un file dal rullino: le scene si misurano sul telefono (tagli, colori, scritte) e il video nuovo segue la stessa sequenza con materiale nostro. Da un link YouTube si leggono solo titolo, descrizione e durata: l'app non scarica e non guarda il video, e lo dice; "Guardalo con me" lo apre per te, poi mandi il file o racconti le scene. | `Agents/Occhiata.swift`, `Agents/Scaletta.swift`, `Store/RifaiStore.swift` |
| **Quando pubblicare** | A video pronto c'è una domanda sola: l'ora consigliata col perché, adesso, un'altra ora ("domani alle 18") o lo tengo. Un no non diventa mai un sì, e finché non rispondi non lo carica nessuno. Dove serve il tuo ok resta l'anteprima completa. Dopo il caricamento dice quello che risponde YouTube. Prove: `tools/prove/guarda/prova.sh`, `tools/prove/link/prova.sh`. | `Agents/SceltaUscita.swift`, `Store/UscitaChat.swift` |
| **Copertine** | Tre proposte per ogni video: soggetto 3D della scena e 2-4 parole enormi, prese dal copione. Il voto si misura sui pixel a 160 px. Short: anche 1080x1920, messa a elaborazione finita. Si scelgono e riscrivono nella scheda Video (serve il canale verificato su youtube.com/verify). | `Resources/Scene/copertina.js`, `Render/CopertinaMaker.swift`, `Agents/TestoCopertina.swift` |
| **Altre lingue** | Per canale: titolo, descrizione, sottotitoli .srt e, se vuoi, audio doppiato. Ogni riga tradotta passa i controlli (numeri, nomi, lingua) o non va online. L'audio si carica a mano da YouTube Studio: l'API non lo permette. | `Agents/Traduttore.swift`, `Store/Sottotitoli.swift`, `Render/Doppiaggio.swift`, `YouTube/YouTubeExtra.swift` |
| **Foto e filmati veri** | Con la rete, l'app cerca il soggetto di ogni scena su Wikimedia Commons, archivio della NASA e (per ultimo) Openverse: solo pubblico dominio, CC0 e CC BY, mai SA, NC, ND o licenze poco chiare; niente marchi, scritte o persone riconoscibili. Il telefono guarda ogni foto, la taglia e la monta a strati con camera lenta e tagli a tempo. Autore, licenza e pagina finiscono nella descrizione; accanto a ogni file nel telefono resta scritta la provenienza (al massimo 250 MB). Agli archivi arrivano solo le parole del soggetto. Senza rete, o con l'interruttore spento in Agenti, il video resta in 3D. | `Agents/Immagini/`, `Models/ImmagineVera.swift`, `Render/OcchioVision.swift`, `lib/reale.js`, `lib/inquadra.js` |
| **Addestramento** | Per ora spento (`ADDESTRA` in `training/pc/motore.py`, `AddestramentoMac` nell'app). Da acceso: LoRA sul Mac, partendo da zero e solo dai video approvati e dai 👍 dell'utente. Vedi `training/pc/README.md`. Distillazione e Colab sono esperimenti a parte: `training/README.md`. | `training/` |
| **Video** | Titolo, descrizione, tag, data di uscita; scene modificabili (stile, oggetto, narrazione, testo), anteprima 3D dal vivo, rendering, condivisione, caricamento. | `Views/EditorView.swift` |

## Chi decide, piano e profilo

- **Chi decide**, canale per canale: *Decido io* (solo i video che chiedi), *Insieme* (propone, tu approvi, e prima di pubblicare ti mostra titolo, copertina e testo; e' la scelta per i canali nuovi), *Fa tutto lui*. I canali che c'erano gia' restano come prima finche' non scegli. La regola sta in un posto solo: `Regia.decidi`.
- **Piano**: in chat "dammi 3 idee", "ok la 1 e la 3", "questa no", "domani fai uno short su...", "sposta la 2 a venerdi'", "facciamo una serie su...", "ogni venerdi' curiosita' su...". Funziona anche senza modello. Se una frase non e' chiara chiede, non indovina. Le stesse cose si fanno in Canali > canale > Piano. "Aggiungi al piano" segna e basta; un ordine fa solo quel video, senza accendere l'autopilota. Un'idea e' "fatta" solo quando il video c'e': se si rompe resta in Oggi come "Video da rifare".
- **Un ok alla volta**: un "si'" risponde solo all'ultima domanda che vedi; gli altri video pronti aspettano in fila (`Agents/Domande.swift`). Se cambi titolo, testo o copertina dopo l'ok, lo richiede. Se la quota e' finita l'ok resta valido e il video riparte da solo quando l'app e' aperta.
- **Richieste alla lettera**: "di 30 secondi, tono ironico, di' "frase", evita la politica". Le applica e le ricontrolla l'app, non il modello; quelle che non sa fare le dice prima di cominciare.
- **Profilo YouTube**: "controlla il canale" dice cosa manca e prepara testi, copertina, playlist e testi dei video. Niente cambia finche' non confermi il prima/dopo. Foto profilo e nome si cambiano solo in YouTube Studio.
- **Commenti**: serve un permesso Google in piu' (Canali > canale > Commenti). Riassunto, bozze, e ogni risposta parte solo col tuo tocco.
- **Oggi**, in cima a Canali: cosa sta facendo, cosa aspetta te, cosa esce, quota usata.

L'icona si ridisegna con `python3 tools/icona.py`. Prove: `SWC=swiftc bash tools/prove/manager/run.sh` (regole, piano, comandi, testi, quota, API contro un YouTube finto) e `chat.sh` (la chat, l'autopilota e la gestione veri, con modello, video e YouTube finti).

## Mac collegato e browser

- **CanaliAI PC** (`training/pc/`, la finestra si chiama YT Manager AI): programma per il Mac, collegato solo col cavo USB. Aiuta l'iPhone a fare i video; saprebbe addestrare il modello 2B coi tuoi esempi, ma per ora l'addestramento è spento. Sull'iPhone tutto sta in *Impostazioni > Aiuto dal Mac*. I video con foto o filmati tuoi si fanno sempre sul telefono. Guida: `training/pc/README.md`; zip da consegnare: `bash tools/consegna_mac.sh`.
- **Modello dentro l'iPhone**: dati, addestramento, esami e versioni stanno nel progetto [YT-Manager---Ai-Model](https://github.com/cipherdesk007-max/YT-Manager---Ai-Model).
- **Browser interno**: in ogni canale ci sono "Apri YouTube Studio", le statistiche e il canale; nell'editor "Modifica in YouTube Studio". Usa Safari, quindi gli accessi a Google restano validi.
- **Browser dell'AI** (mappamondo nella chat): si apre con un tocco e navighi tu (indirizzo o ricerca, avanti, indietro, ricarica). Poi scrivi in chat
  cosa fare ("lavoraci", "trova il prezzo qui"): l'AI prosegue da quella pagina con la freccia sempre visibile. Mentre lavora puoi aggiungere
  istruzioni, scrivere "ferma", oppure toccare, scorrere o usare la barra: si ferma subito
  e riparte da sola dopo 6 secondi senza tocchi (si cambia con l'orologino, anche "mai"), con un conto alla rovescia che puoi fermare.
  Un invio partito in ritardo da un suo clic resta fermo (per 15 secondi) finche' non premi qualcosa tu. Password, controlli "sei una persona" e azioni delicate restano a te.
  File: `Agents/AgentBrowser.swift` (pagina), `Agents/BrowserPilot.swift` (passi), `Agents/BrowserCompiti.swift` (parole e imprevisti), `Agents/Iniezioni.swift` (toglie dalle pagine le scritte che danno ordini all'AI), `Agents/BrowserPausa.swift` (chi guida e quando riparte),
  `Resources/browser-agent.js` (freccia ed elementi). Prove: `tools/prove/browser/`, `tools/prove/pausa/`, `docs/progetti/browser-prove/`.

## Compilare l'app

Serve un Mac con Xcode 26.4 o più nuovo (oppure il Mac gratuito di GitHub Actions).

**Con un Mac:**

```bash
brew install xcodegen
```

```bash
./tools/voce_inclusa.sh && xcodegen generate && open CanaliAI.xcodeproj
```

`setup.sh` fa tutto questo da solo: installa XcodeGen, crea `Local.xcconfig` con il tuo Team e un bundle ID unico,
scarica i pacchetti Swift e apre Xcode. Funziona anche con un Apple ID gratuito (l'app scade dopo 7 giorni e va reinstallata con ▶).
Con l'account sviluppatore a pagamento rispondi "s": l'app avrà più memoria per i modelli più grandi.
Al primo avvio Xcode chiede di fidarsi della macro `MLXHuggingFace`: clicca *Trust & Enable*.

**Senza Mac (GitHub Actions):** metti la cartella in un repository GitHub. Il workflow `.github/workflows/build-ipa.yml`
compila un `CanaliAI-unsigned.ipa` (lo trovi in *Actions → Build IPA → Artifacts*). Poi installalo sull'iPhone con
Sideloadly o AltStore, che lo firmano con il tuo Apple ID. La voce è già dentro (la mette `tools/voce_inclusa.sh`).
Per avere dentro anche un modello AI: *Run workflow* e in `modello` scrivi `2B` (quello base) o il nome di un file di
`modello/incluso/` (formato in `tools/inclusi.py`). Esce `CanaliAI-con-modello.ipa`; se supera 2 miliardi di byte la build si ferma.

## YouTube: note per chi compila

I passi sono nel README. In più:

- Il bundle ID nel client OAuth di Google deve essere quello dell'app installata. Di serie è `com.canaliai.app`; `setup.sh` aggiunge un pezzo a caso perché sia unico, e i file di GitHub Actions usano `com.canaliai.app.ci`. L'app mostra il suo nella pagina guidata.
- Ore guardate, commenti e sottotitoli tradotti chiedono un permesso in più, solo quando li accendi. Se ricolleghi un canale restano quelli già dati.

## Limiti, in dettaglio

- **Quota API** (per progetto Google Cloud, da [Google](https://developers.google.com/youtube/data/determine_quota_cost)): 100 caricamenti al giorno contati a parte,
  più 10.000 unità al giorno per il resto: copertina 50, titoli tradotti circa 50, **sottotitoli 400 per ogni lingua**. Google cambia spesso questi
  numeri: quello giusto è nella tua console (*API → Quote*). Finita la quota l'app aspetta il giorno dopo.
- **Visibilità:** un video esce come hai scelto tu. Se un video resta **privato** e non dovrebbe, scrivilo nella chat dell'app.
- **Regole di YouTube:** i canali fatti in serie con contenuti ripetitivi vengono demonetizzati ("contenuti non autentici/ripetitivi").
  Per questo gli agenti evitano argomenti già fatti, variano stili e palette, e il QA aggiunge la dichiarazione di contenuto sintetico.
  Mantieni un tema reale per canale e rivedi i video prima di pubblicarli.
  Prima di ogni caricamento automatico l'app confronta copione, struttura, titolo, descrizione e ritmo con gli altri video del canale: se è
  troppo simile non lo carica (le soglie sono nostre, YouTube non le pubblica). Puoi sempre caricarlo tu dall'editor.
- **Monetizza** (nella pagina di ogni canale): iscritti, video pubblici e soglie del Programma partner, cosa manca e cosa sistemare. Le ore guardate
  si leggono solo con un accesso Google in più (YouTube Analytics API accesa nel tuo progetto). Sono stime: il conto che vale è in YouTube Studio.
  Raggiungere le soglie permette di fare domanda, non garantisce guadagni.
- **Background:** iOS non lascia usare la GPU alle app dietro: AI e video 3D si fermano, e riprendono quando torni. Cosa si può fare:
  *Finestrella* (accesa di partenza): se esci mentre lavora resta una finestrella con l'ultimo fotogramma, il passo e la percentuale; si apre da sola o col tasto *Riduci*, e si chiude un minuto dopo la fine.
  Finché è aperta, se iOS tiene viva l'app, vanno avanti ricerca, voce, montaggio, caricamento e lavoro sul Mac; per AI e 3D l'app fa una prova vera all'uscita: se iOS dice sì continuano, se no
  aspettano che torni e ripartono dallo stesso punto. Cosa succede sul tuo telefono lo dice *Impostazioni > Prova la finestrella*. Poi c'è la
  *Modalità notte* (schermo nero al minimo, app davanti, telefono in carica, un tocco per uscire); *Coda sul Mac* (col cavo collegato il Mac fa i
  video anche a telefono bloccato, l'app li prende quando la riapri); i caricamenti interrotti ripartono da dove erano. Dopo una chiusura
  l'app chiede se riprendere l'autopilota. Gli avvisi sono facoltativi: dentro LiveContainer può servire *Fix Local Notifications* nelle opzioni dell'app.
- **Tempi:** un video da 40 s sono 1.200 fotogrammi; su A17 Pro aspettati qualche minuto per video.

## Struttura

```
CanaliAI/
├── setup.sh / build-ipa.sh      preparazione su Mac e creazione dell'IPA
├── training/                    distillazione + LoRA per specializzare i modelli
├── project.yml                  progetto XcodeGen (dipendenze MLX incluse)
├── .github/workflows/build-ipa.yml
├── telefono.yml, tools/telefono/ prova automatica su iPhone simulato
└── CanaliAI/
    ├── App/CanaliAIApp.swift    schede Chat · Video · Canali (l'ingranaggio apre Impostazioni, con dentro Agenti)
    ├── Models/Models.swift
    ├── Agents/                  RuleBook, motori AI, squadra di agenti
    ├── Render/                  voce, rendering 3D, mux audio/video
    ├── YouTube/                 OAuth multi-account, upload
    ├── Store/AppStore.swift     stato + pipeline + autopilota
    ├── Views/
    └── Resources/Scene/         motore 3D (Three.js r170 + lib di cinematic-3d-video, MIT)
```

Per provare il motore 3D su un computer: `node render.mjs CanaliAI/Resources/Scene/index.html --stills 2,6,10 --sheet`
(con `render.mjs` di cinematic-3d-video), oppure apri la pagina con `?live` da un server locale.

## Prove

- `bash tools/prove/tutte.sh`: tutta la logica in Swift (chat e coda, browser, fonti, pulizia, storie, agenti, lingue, YouTube con un server finto). Su Linux: `SWC="percorso/swiftc ..."`. Le versioni di MLX in `project.yml` sono fisse: si cambiano a mano, dopo aver provato.
- `bash tools/tests/scene/run.sh`, `node tools/prove/copertine/immagini.js`, `node tools/prove/duelli/titoli.js`, `node tools/prove/browser/soldi.js`: scene, copertine, titoli dei duelli e conferme del browser in Chrome (variabili `PLAYWRIGHT` e `CHROME`).
- `bash tools/tests/audio/run.sh`, `python3 tools/tests/check_scene_contract.py`, `python3 tools/tests/check_palettes.py`, `python3 tools/tests/test_script.py`.
- Programma del Mac: `training/pc/tests/tutte_insieme.sh`, con `TELEFONO_FINTO` (da `training/pc/tests/telefono_swift/compila.sh`) confronta scena e audio col codice dell'app.

## Prova sul telefono simulato

`.github/workflows/telefono.yml` parte a mano (*Actions → Prova sul telefono*) o con un push su un ramo `telefono/...`. Accende un iPhone
15 Pro Max **simulato** (o il più simile), apre l'app nuova sopra i dati di una versione vecchia (tutto resta, gli avanzi spariscono), poi l'app pulita, gira tutte le schermate, usa browser e chat, fa un video vero di pochi secondi
(voce, musica, 3D, MP4), lo controlla, manda l'app dietro mentre lavora e la chiude a metà. Schermate, video, 6 fotogrammi, registro ed
eventuali crash sono nell'artefatto `prova-telefono`; il riassunto è nella pagina dell'esecuzione.

L'app di prova si genera da `telefono.yml` (stesso codice, più `tools/telefono/App` e la condizione `PROVA_TELEFONO`): l'IPA usa solo
`project.yml` e non contiene niente di tutto questo.

**Cosa il simulatore NON prova** (serve un iPhone vero):

- **Modello AI:** MLX non gira nel simulatore, quindi non è nemmeno compilato nell'app di prova. Il copione del video lo scrive la prova;
  Sceneggiatore, Critico, velocità, qualità dei testi, foto e adattatori non vengono toccati.
- **Voce naturale:** manca ONNX Runtime per il simulatore. Parla la voce di Apple o, se il simulatore non ce l'ha, un suono finto a sillabe
  (il riassunto lo dice): la qualità della voce non è provata.
- **Memoria di iOS:** il simulatore usa la RAM del Mac e non chiude l'app quando esagera.
- **Calore, batteria e velocità:** la grafica passa dal Mac di GitHub, i tempi non valgono per il telefono.
- **LiveContainer, Sideloadly e la firma.** Anche il file `.ipa` non viene installato: è la stessa app, compilata per il simulatore.
- **Cavo USB e Mac collegato.**
- **Accesso Google e pubblicazione su YouTube.**
- **Secondo piano e schermo bloccato:** la prova manda davvero l'app dietro, ma iOS su un telefono vero è più severo con la GPU.

## Da Off Grid AI e colibri

- **[Off Grid AI](https://github.com/off-grid-ai/OGAM)** (MIT, React Native + llama.cpp): da qui vengono la politica "un modello alla volta"
  (il modello MLX viene scaricato dalla memoria prima del rendering 3D).
  Il codice non è copiato: Off Grid è in React Native, YT Manager AI è Swift nativo.
- **[colibri](https://github.com/JustVugg/colibri)** gira su Mac/PC, non sull'iPhone: le idee riprese sono in `docs/motore.md`.
