# YT Manager AI per Mac

Un programma facoltativo: aiuta l'iPhone, collegato col cavo USB. Fa quattro cose.

- Disegna i video insieme all'iPhone, o da solo se gli dai la coda.
- Scrive i testi, se nell'app accendi "Testi più curati col Mac".
- Rilegge la scheda di ogni Short mentre l'iPhone prepara le figure: segnala solo gli errori grossi e propone una correzione, che scegli tu. Legge frasi e
  descrizioni delle figure, non le immagini. Se deve disegnare, o non finisce in due minuti e mezzo, lascia stare e l'iPhone va avanti da solo.
- Saprebbe insegnare all'AI il tuo stile, ma per ora questa parte è spenta (leggi "L'addestramento").

Senza Mac l'app funziona lo stesso, tranne i video lunghi: quelli si disegnano solo col Mac collegato.

## La versione 4 riparte da zero

Al primo avvio, una volta sola, toglie dalla cartella CanaliAI-PC lavori, video, esempi, modelli imparati e modelli vecchi. Restano il collegamento con
l'iPhone, le impostazioni, le regole scritte da te e i modelli già giusti. Se un file da tenere non si legge non cancella niente, e lo dice.
Non tocca niente fuori dalla sua cartella: il modello per l'addestramento (circa 4,5 GB, in `.cache/huggingface`) resta, perché quella cartella la usano anche altri programmi.

Poi scarica da solo la voce e il modello per i testi dal nostro progetto GitHub. Se GitHub non risponde li prende da Hugging Face: è lo stesso file,
controllato byte per byte. Se il collegamento cade riprende da dove era.

## Prima di cominciare

- Un Mac con macOS 13.3 o più nuovo (con macOS 12 o più vecchio non si installa), acceso e attaccato alla corrente, internet, e il cavo dell'iPhone.
- Almeno 14 GB liberi sul disco: sotto questa misura non si installa.
- Altro spazio per quello che scarica dopo, una volta sola: voce 0,4 GB, modello per i testi 2,7 GB (quello più grande, facoltativo, 5,7 GB),
  più Chrome per i disegni. Per addestrare servono altri 4,5 GB circa, che scarica solo se comincia davvero.

## La prima volta

1. Fai doppio clic sullo zip: compare la cartella "YT Manager AI per Mac".
2. Apri la cartella e fai doppio clic su CanaliAI-PC.command.
3. Il Mac dirà che non può aprirlo, perché non viene dall'App Store. È normale:
   - fai clic col tasto destro (o Ctrl e clic) sul file, scegli Apri, poi di nuovo Apri;
   - se Apri non c'è: menu Apple, Impostazioni di Sistema, Privacy e sicurezza, in fondo "Apri comunque".
4. Si apre una finestra nera con delle scritte. Lasciala lavorare: scarica e installa tutto da sola. Quando dice "Pronto" la puoi chiudere.
   Se il Mac chiede se il Terminale può usare la cartella Download o la Scrivania, tocca OK.
5. Si apre YT Manager AI. La trovi anche sulla Scrivania e in Applicazioni col nome "CanaliAI PC".
6. Collega l'iPhone col cavo, sbloccalo e tocca Autorizza.
7. La voce e il modello per i testi si scaricano da soli. Se manca Google Chrome, nella scheda Video tocca "Prepara il Mac".

Se si ferma con "PROBLEMA", riapri lo stesso file: riparte da dove era. Sulla Scrivania trovi CanaliAI-risultato.txt con scritto cosa è successo.

## Tutti i giorni

Apri YT Manager AI sul Mac (sulla Scrivania si chiama "CanaliAI PC"), collega il cavo e apri l'app sull'iPhone. Il resto va da solo.

- Sul Mac, se chiudi la finestra si ferma tutto entro pochi secondi, anche Chrome dei disegni e gli scarichi. Quando la riapri continua da dove era.
  Non parte più da solo quando accendi il Mac.
- Sull'iPhone, se vai alla schermata Home o blocchi lo schermo, il Mac va avanti. Se togli l'app dalle app aperte, il Mac smette entro una
  ventina di secondi e riprende quando la riapri. Lo stesso se a schermo sbloccato la chiude iOS per fare posto ad altre app: dal Mac non si distingue.
- Se il cavo si stacca per meno di 10 minuti non cambia niente. Dopo 10 minuti il Mac smette, e riprende quando lo ricolleghi.
- Con l'app aperta davanti, il cavo collegato e la corrente attaccata il Mac non va in stop da solo: aspetta gli atti dell'iPhone. Lo schermo può
  spegnersi. Se chiudi il coperchio il Mac si ferma, e riprende quando lo riapri.
- Se il Mac non disegna, "Chi fa cosa" dice perché: per esempio la memoria piena (chiudi qualche app). Se è pieno l'iPhone, dopo tre prove l'atto
  torna al telefono: libera un po' di spazio.
- Se la prova di velocità non riesce, il Mac la rifà da solo dopo 5 minuti, poi dopo mezz'ora, poi una volta al giorno. Oppure chiudi le altre app e
  tocca "Misura di nuovo".

## L'addestramento

Per ora è spento: questo Mac non addestra, né da solo né se glielo chiedi. L'iPhone usa il modello di serie. Gli esempi arrivati dopo la ripartenza
da zero restano salvati, ma per ora non si usano. Quello che segue vale solo se un giorno si riaccende.

Il programma non contiene esempi e non parte da niente di già imparato. Impara solo da:
- i video a cui hai messo il pollice in su: vale per quel testo preciso, se poi cambia non vale più. Le visualizzazioni non contano;
- le risposte della chat a cui hai messo il pollice in su.

Comincia quando ci sono almeno 30 esempi: con meno il modello li imparerebbe a memoria. La finestra dice quanti ne mancano.
Alcuni esempi restano da parte per controllare se il modello è migliorato davvero. Se viene peggio, lo butta e lo dice.

Attenzione: questo Mac sa addestrare solo il modello 2B. Se l'iPhone scrive col 4B (quello di serie) o col 9B, quello che impara non servirebbe:
allora non addestra e lo scrive nella finestra e nell'app. Se vuoi che impari dai tuoi video, sull'iPhone scegli 2B in
Impostazioni > Chip e prestazioni. Il 2B è più piccolo: può scrivere peggio del 4B. Se non sei sicuro, lascia tutto com'è.

Quanto ci mette dipende dal Mac: la finestra lo dice mentre lavora.

## Se avevi già la versione di prima

Apri il nuovo CanaliAI-PC.command: aggiorna quella vecchia e riparte da zero, una volta sola (leggi "La versione 4 riparte da zero").
Quindi toglie anche gli esempi e i modelli imparati di prima, compresi i tuoi. Le regole scritte da te restano.

## Per toglierlo

Apri Togli-CanaliAI-PC.command. I tuoi esempi, le regole, i modelli e il Python del programma (la parte più pesante, diversi GB) restano nella
cartella CanaliAI-PC, dentro la tua cartella Inizio, a meno che tu scriva TUTTO.

## Cosa non è stato provato

Le prove sono fatte su un computer Linux, con un iPhone finto e un Mac finto. Su un Mac vero non abbiamo provato:
- l'installazione, il messaggio di sicurezza di macOS e l'apertura della finestra;
- il cavo con un iPhone vero;
- la scheda grafica e la velocità dei video;
- la chiusura con la finestra vera (pulsante rosso, Cmd+Q, spegnimento) e l'app tolta dalle app aperte su un iPhone vero;
- un addestramento intero: quanto dura, quanta memoria usa, e se i testi migliorano.
Se qualcosa non va, nella scheda "Risultati" tocca "Copia il risultato" e mandalo.
