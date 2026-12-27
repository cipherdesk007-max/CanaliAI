# YT Manager AI per Mac

Un programma facoltativo: aiuta l'iPhone, collegato col cavo USB. Fa tre cose.

- Disegna i video insieme all'iPhone, o da solo se gli dai la coda.
- Scrive i testi, se nell'app accendi "Testi più curati col Mac".
- Insegna all'AI il tuo stile, ma solo dai tuoi esempi e solo in certi casi (leggi "L'addestramento").

Senza Mac l'app funziona lo stesso, tranne i video lunghi: quelli si disegnano solo col Mac collegato.

## Prima di cominciare

- Un Mac con macOS 13.3 o più nuovo (serve per i testi), acceso e attaccato alla corrente, internet, e il cavo dell'iPhone.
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
5. Si apre YT Manager AI. La trovi anche sulla Scrivania e in Applicazioni col nome "CanaliAI PC".
6. Collega l'iPhone col cavo, sbloccalo e tocca Autorizza.
7. Nella scheda Video tocca "Prepara il Mac": scarica la voce, il modello per i testi e Chrome.

Se si ferma con "PROBLEMA", riapri lo stesso file: riparte da dove era. Sulla Scrivania trovi CanaliAI-risultato.txt con scritto cosa è successo.

## Tutti i giorni

Collega il cavo e apri l'app sull'iPhone. Il resto va da solo, anche con la finestra del Mac chiusa.
Se il Mac si spegne a metà di un lavoro, dopo riprende.

## L'addestramento

Il programma non contiene esempi e non parte da niente di già imparato. Impara solo da:
- i tuoi video andati meglio, dopo 3 giorni dalla creazione e con le visualizzazioni lette;
- le risposte della chat a cui hai messo il pollice in su.

Comincia quando ci sono almeno 30 esempi: con meno il modello li imparerebbe a memoria. La finestra dice quanti ne mancano.
Alcuni esempi restano da parte per controllare se il modello è migliorato davvero. Se viene peggio, lo butta e lo dice.

Attenzione: questo Mac sa addestrare solo il modello 2B. Se l'iPhone scrive col 4B (quello di serie) o col 9B, quello che impara non servirebbe:
allora non addestra e lo scrive nella finestra e nell'app. Se vuoi che impari dai tuoi video, sull'iPhone scegli 2B in
Impostazioni > Chip e prestazioni. Il 2B è più piccolo: può scrivere peggio del 4B. Se non sei sicuro, lascia tutto com'è.

Quanto ci mette dipende dal Mac: la finestra lo dice mentre lavora.

## Se avevi già la versione di prima

Apri il nuovo CanaliAI-PC.command: aggiorna quella vecchia. Toglie il modello di partenza e gli esempi che non erano tuoi, e lo scrive nella finestra.
Non tocca i tuoi esempi, i file che hai aggiunto, le regole e i registri. I tuoi esempi tornano "da imparare".

## Per toglierlo

Apri Togli-CanaliAI-PC.command. I tuoi esempi, le regole e gli addestramenti restano nella cartella CanaliAI-PC, dentro la tua cartella Inizio,
a meno che tu scriva TUTTO.

## Cosa non è stato provato

Le prove sono fatte su un computer Linux, con un iPhone finto e un Mac finto. Su un Mac vero non abbiamo provato:
- l'installazione, il messaggio di sicurezza di macOS e l'apertura della finestra;
- il cavo con un iPhone vero;
- la scheda grafica e la velocità dei video;
- un addestramento intero: quanto dura, quanta memoria usa, e se i testi migliorano.
Se qualcosa non va, nella scheda "Esame e risultati" tocca "Copia il risultato" e mandalo.
