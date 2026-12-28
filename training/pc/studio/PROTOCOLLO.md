# Lavori tra iPhone e Mac (versione 1)

Con il cavo collegato il Mac può fare i video e scrivere i testi. Senza cavo, o se il Mac sbaglia, l'iPhone fa tutto da solo.
Tutto passa da file nella cartella Documents dell'app (AFC, solo USB): nessuna porta, nessuna rete.

| Metà | Codice |
|---|---|
| App | `CanaliAI/Store/MacProtocollo.swift` (formato e decisioni), `CanaliAI/Store/MacStudio.swift` (uso nell'app) |
| Mac | `studio/protocollo.py` (controlli), `studio/studio.py` (coda e cavo) |
| Atti divisi, app | `CanaliAI/Store/Direttore.swift` (decide), `LavoriInsieme.swift` (file), `Insieme.swift` (uso), `Render/AttiRenderer.swift` (disegno) |
| Atti divisi, Mac | `studio/atti.py` (cavo ed elenco), `studio/fai_atti.py` (disegno) |

## File in `Documents/lavori-mac/`

| File | Chi scrive | Cosa contiene |
|---|---|---|
| `mac.json` | Mac, ogni 4-9 s | `{v, mac, video:{pronto, secondi_per_secondo, secondi_fissi, cavo_secondi_per_secondo, motivo}, testo:{pronto, modello, caratteri_al_secondo, motivo}, occupato, in_coda, revisore:{pronto, modello, secondi, motivo}}`; `in_coda` (facoltativo) = video ancora da finire; `revisore` (facoltativo) = sa rileggere una scheda |
| `scena/<sha256>/` | app | `index.html` e `scene.bundle.js` dell'app installata; il nome è lo sha256 dei due file uno dopo l'altro |
| `<ID>/lavoro.json` | app | `{v, id, tipo, creato, video \| testo \| revisione}` |
| `<ID>/presa.json` | Mac | "lo faccio io" |
| `<ID>/stato.json` | Mac | `{v, id, fase, progresso, mancano_s, dettaglio}`; fasi: `in_coda copione voce audio immagini unione consegna errore` |
| `<ID>/anteprima.jpg` | Mac | ultimo fotogramma, piccolo |
| `<ID>/consegna/` | Mac | `esito.json` più `video.mp4` e `miniatura.jpg`, con byte e sha256 di ogni file |
| `<ID>/ritirato.json` | app | "ci penso io" |

Fuori da questa cartella, in `Documents/`: `canaliai-app-vita.json` (app, facoltativo) `{v, avvio, stato: davanti|dietro|chiusa, battito}`, ogni 5 s
finché l'app gira. `avvio` cambia a ogni apertura.

`<ID>` è un UUID maiuscolo. Ogni altro nome viene ignorato, e i percorsi si costruiscono solo con ID, impronte e nomi fissi.

- **`video`**: progetto, regole del canale (mai account o email), `spec` della scena, `audio` (battute già divise in pezzi da leggere,
  ritmo, musica, seme), `scena` (impronta).
- **`testo`**: istruzioni e domanda già scritte dall'app. La risposta torna com'è, e la controlla l'app con ScriptParser come sempre.

- **`revisione`** (la seconda AI): `{domanda, secondi, frasi:[{id, testo, figure:[{id, mostra}]}]}`; le figure sono descritte a parole. L'esito è
  `{problemi:[{dove, tipo, problema, correzione?}], modello, secondi}`, al massimo 2 problemi, tipi `contraddizione figura senza_senso fuori_tema`.
  L'app la manda solo se `mac.json` ha `revisore.pronto`: un programma vecchio non la riceve mai, e un'app vecchia ignora il campo. Non sta mai in
  fila: se c'è un atto, un video o un testo da fare, se ne arriva uno mentre legge, o se passano `secondi` dall'arrivo, il Mac risponde `errore` e
  l'app va avanti da sola. Le frasi non le cambia nessuno da solo; una figura inventata segnalata si rifà come quelle bocciate dal regista.

## Telefono e Mac insieme: `Documents/lavori-mac/atti/`
È la strada normale quando `mac.json` ha `atti: {pronto, ms_fotogramma, versione, motivo}`. Senza (programma vecchio) vale la strada dei video interi qui sotto.
`atti.giro: true` = sa disegnare anche `scena.json`; se manca, gli Short del giro nuovo li fa il telefono. Il Mac rifiuta (e l'atto torna al telefono) se un'impronta non torna,
se la pagina non accetta la scena o se gli atti escono tagliati in un punto diverso. Ogni atto che arriva si usa solo dopo che il telefono ne ha ridisegnato
il fotogramma di mezzo e lo ha trovato uguale (`ProvaUguali.giudicaAtto`): se è diverso si butta e quel video lo finisce il telefono.
Se il video è tutto del Mac (prova dei 10 fotogrammi non passata) non deve attaccarsi a niente: si butta solo se è proprio un'altra immagine.

| File | Chi scrive | Cosa contiene |
|---|---|---|
| `scena/<impronta>/` | app | tutta la pagina 3D, con `elenco.json` `[{nome, byte, sha256}]`; l'impronta è lo sha256 di `nome\nbyte\nsha256\n` di ogni voce |
| `<ID>/lavoro.json` | app | `{v, id, titolo, formato, scena, campioni, quadri, spec, rms, basso, atti:[{n, da, a, passo}]}`; lo `spec` passa intero |
| `<ID>/scena.json`, `tempi.json` | app | solo Short del giro nuovo: gli stessi byte che disegna il telefono. Dentro `creati` un testo può arrivare a 3.200.000 caratteri, solo base64 (foto e oggetti 3D); nelle foto vere dei video lunghi (`spec.shots[].reale`) a 6.700.000, solo base64; altrove 20.000. In `lavoro.json` c'è `giro: {scena, tempi}` (sha256) al posto di `spec`, e ogni atto ha il suo `id` (`A1`…) |
| `<ID>/correzioni.json` | chi comincia il video | il controllo immagini, uguale per tutti e due; se sono due diversi vale quello del telefono |
| `compiti.json` | app | `{v, rev, lista:[{id, n}], telefono, coda:[{titolo, frase, fatti, atti, attivo}]}`; `rev` cresce sempre |
| `stato.json` | Mac, a ogni novità e ogni 4 s | `{v, letta, corso:{id, n, progresso, manca, fase}, pronti, guasti:[{id, n, rev, perche}]}` |
| `<ID>/fatti/<nnn>/` | Mac | `atto.mp4` (senza suono) e `esito.json` `{v, id, n, quadri, byte, sha256, secondi}`; compare tutta insieme |

1. **Il Mac fa solo quello che c'è nell'ultimo elenco letto.** Scrive `letta` dopo aver fermato ciò che non gli tocca più: solo allora l'app dà
   quell'atto al telefono. Così nessun atto si fa due volte.
2. **Mac muto 60 s**: il telefono si riprende gli atti non finiti (uno Short), quelli finiti restano. Un video lungo aspetta il Mac.
3. **Quanto a ciascuno**: dai tempi veri degli atti fatti. Chi è libero prende il prossimo, o si riprende uno non ancora cominciato.
4. **Prova dei 10 fotogrammi**: al primo collegamento, e quando cambia `versione`, scena o iOS. Se non passa, ogni video lo disegna una macchina sola.
5. **Atto rovinato sul cavo**: il Mac lo rimanda una volta, poi lo rifà; dopo due errori lo fa il telefono.
   **iPhone pieno**: il Mac riprova una volta al minuto; alla terza butta l'atto e lo mette nei `guasti`, così lo rifà il telefono.
6. **Voce, musica e unione** le fa sempre il telefono.
7. **Addestramento**: fermo finché `coda` ha un video `attivo` (o per 15 minuti senza novità dall'app).

## Regole dei video interi
1. **Tutto o niente.** Cartelle e file compaiono con un cambio di nome, mai a metà.
2. **Decide l'app.** Un lavoro finisce in un modo solo: l'app importa `consegna/` oppure scrive `ritirato.json` e fa da sola.
   Se c'è già `consegna/` non si può ritirare; se è ritirato, una consegna arrivata dopo non vale.
3. **Quando l'app fa da sola**: niente segni di vita dal Mac per 60 s, lavoro non preso entro 90 s, avanzamento fermo per 12 minuti
   (4 per i testi), fase `errore`, oppure consegna rovinata (byte, sha256, numero di scene).
4. **Un orologio solo.** L'età dei file si legge dalla loro data sull'iPhone, quindi l'ora del Mac non conta.
5. **Il Mac non rifà niente.** Se il cavo si stacca (fino a 10 minuti) continua e consegna al ritorno, a meno che l'app abbia ritirato il lavoro.
   Dopo un crash riparte dall'ultimo pezzo da 5 secondi. Lo stesso progetto chiesto due volte vale una volta sola.
6. **L'app che si chiude** ricorda il lavoro affidato: al riavvio lo importa, lo aspetta o lo rifà.
7. **Versioni diverse**: il Mac risponde `errore`, l'app ignora un `mac.json` di un'altra versione. In tutti e due i casi lavora l'iPhone.

## App lasciata, app chiusa, cavo staccato (`studio/vita.py`)
| Cosa succede | Il Mac |
|---|---|
| `stato: dietro` (Home, schermo bloccato) | continua e consegna |
| `stato: chiusa`, oppure il processo dell'app manca dall'elenco del telefono per due controlli (uno ogni 6 s), oppure `davanti` senza battito da 60 s | smette subito; il lavoro torna in fila e non conta come tentativo andato male |
| il processo sparisce a telefono bloccato | continua: l'ha tolto iOS per la memoria, non la persona |
| cavo staccato meno di 10 minuti | continua |
| cavo staccato di più | smette, riprende quando torna |
| app riaperta | riprende i lavori ancora in `lavori-mac/`; quelli ritirati dall'app no |

iOS non avvisa un'app già sospesa quando la togli dalle app aperte: per questo il Mac guarda anche i processi. Senza il file (app vecchia) contano elenco e cavo.

## Più video in coda
Con «Coda sul Mac» l'app scrive più lavori insieme (al massimo 8). Il Mac li prende tutti subito e li fa in ordine di `creato`. Per quelli in fila
`stato.json` resta `in_coda` e `mancano_s` è il tempo fino alla fine di **quel** video, quelli davanti compresi. L'app può essere sospesa o il telefono
bloccato: il Mac continua e consegna; l'app importa quando torna davanti. Un'app sospesa non conta quel tempo come Mac fermo, chi è in fila non è
fermo, e se il cavo manca aspetta 10 minuti (di app aperta) prima di rifare da sola i video in coda. Un lavoro interrotto a metà 3 volte
(programma o Mac spenti di colpo) torna all'iPhone.

## Chi lavora (solo col programma del Mac senza `atti`)
L'iPhone è il lavoratore principale e sa fare tutto da solo. Un video lo fa sempre un apparecchio solo, per intero. Il Mac entra:
- **in parallelo**, quando l'autopilota ha altri video da fare: il Mac ne fa uno mentre l'iPhone fa gli altri, se finisce prima di
  quando l'iPhone da solo sarebbe arrivato in fondo. Un video non finito torna all'iPhone;
- **al posto dell'iPhone**, se il suo tempo totale (disegno, voce, unione e copia sul cavo) è almeno un quinto più basso;
- se l'iPhone è **caldo o quasi scarico**, o se tocchi **«Fallo sul Mac»**.

Finché non ci sono le misure di tutti e due, lavora l'iPhone (tranne con «Fallo sul Mac»; con l'iPhone affaticato basta la misura del Mac).
- Mac: millesimi a fotogramma su più aspetti, voce e copia sul cavo, poi i tempi veri degli ultimi 5 video.
- iPhone: i tempi veri dei suoi video e dei suoi testi.

I **testi** si decidono a parte, con la stessa regola. «Testi più curati col Mac» li manda al modello più grande: è una scelta di qualità, non
di velocità, ed è spenta. La **voce** viaggia col video: da sola cambierebbe la voce del canale senza far risparmiare tempo.
