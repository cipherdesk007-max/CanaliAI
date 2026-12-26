# Contratto della scena: chi scrive (Swift) e chi disegna (pagina)

Versione 1, 26/12/2026. Sta sotto `PROGETTO.md` (3.1-3.6). Parte da come funzionano oggi `spiega.js`, `lastre.js`, `campione-finestrino.js`, `main.js` e `SceneRenderer.swift`.

**File che fanno legge**, in `progetto/contratto/`. Se il testo e un file si contraddicono, vale il file.

| File | A che serve |
|---|---|
| `scena.schema.json`, `tempi.schema.json` | forma esatta, tipi e limiti (JSON Schema 2020-12) |
| `catalogo.esempio.json` | catalogo su cui lavorare finche' la pagina non genera quello vero: stessa forma, 4 costruttori |
| `esempio-finestrino.*.json`, `esempio-ghiaccio.*.json` | i due esempi completi |
| `prove-sbagliate.json` | 13 modi di sbagliare, con il codice d'errore atteso |
| `controlla.py` | controllo di riferimento. `python3 controlla.py --prove` = 2 esempi validi e 13 errori presi. Swift e pagina devono dare **gli stessi codici** |

**Provato:** forma e significato dei due esempi, i 13 errori; le regole dei tagli della sezione 2, applicate all'esempio finestrino, danno 14 piani come il campione, ognuno entro 0,03 s (circa un fotogramma). **Non provato:** nessuna pagina legge ancora `scena.json`; i due esempi non sono mai stati disegnati da qui.

## 0. Chi fa che cosa

| | Swift (`Agents`, `Render`, `Store`) | Pagina (`Resources/Scene`, `tools/build-scene.sh`) |
|---|---|---|
| Decide | domanda, fatti, frasi, quale parte, quale evento, prima e dopo, tipo di piano, tinta, luce, ritmo | coordinate, camera, durata esatta, curve, luci, colori, posto dei testi, numero del righello |
| Scrive | `scena.json`, `tempi.json`, `voce.wav` | `catalogo.json`, esiti, fotogrammi |
| Non tocca | coordinate, secondi degli eventi, pixel | frasi, fatti, valori |

Regole valide per tutti:
1. **Ogni immagine dipende solo da `scena`, `tempi` e `t`.** Niente orologio, `Math.random` o memoria del fotogramma prima. Il caso viene dal `seme`.
2. **Nomi, non coordinate.** Campi sconosciuti = errore, non si ignorano.
3. **Mai una forma di ripiego.** Se non si sa mostrare qualcosa, lo si dice.
4. `scena.json` non cambia durante la resa. Una riparazione produce un file nuovo e si ricarica tutto.
5. File UTF-8, testo in forma NFC, numeri con il punto, secondi, nomi in minuscolo senza accenti.

## 1. `scena.json`

```
scena -> fatti, soggetti, atti (3-6) -> frasi (1-3) -> immagini (0-4 per frase, 1-5 per atto)
```

Tutti i campi sono obbligatori, salvo dove c'e' "facoltativo". Una lista vuota si scrive `[]`.

| Campo | Tipo e limiti | Significato |
|---|---|---|
| `versione` | `1` | |
| `id` | `A-Z a-z 0-9 _ -`, 1-64 | nome del lavoro; torna in `tempi.scena` |
| `catalogo` | 16 cifre esadecimali | `impronta` del catalogo usato per scrivere |
| `formato`, `lingua` | `verticale`, `it` | unici valori della versione 1 |
| `seme` | intero 1-2147483646 | varia il caso, mai il significato |
| `domanda`, `risposta` | testo 8-90, 8-120 | la fine deve rispondere alla domanda |
| `struttura` | `smontaggio` `credenza_ribaltata` `catena_di_cause` `confronto` `salto_di_scala` `viaggio` | serve alla varieta' (sezione 7) |
| `aspetto.tinta`, `aspetto.luce` | nomi del catalogo | un solo colore forte; luce degli ambienti senza luogo |
| `aspetto.ritmo` | `calmo` `normale` `serrato` | moltiplica la durata degli eventi: 1,2 / 1 / 0,85 |
| `fatti` | 0-24 | sotto |
| `soggetti` | 1-4, nome -> `{costruttore, parametri}` | definiti una volta; piu' atti possono usare lo stesso |
| `atti[].id` | `A1`, `A2`... in ordine | un atto = una causa |
| `atti[].causa` | 4-160 | per persone e Riparatore; non si vede |
| `atti[].continua` | si/no | si = parte dallo stato lasciato dall'atto prima; no = da capo |
| `atti[].stato` | soggetto -> `{stato: valore}` | cambi applicati all'inizio dell'atto; nomi e limiti in `costruttori.*.stati` |
| `frasi[].id` | `F1`, `F2`... in ordine su tutto il video | |
| `frasi[].testo` | 2-160, max 18 parole (12 la prima) | cio' che si legge |
| `frasi[].detto` | 2-240 | cio' che legge la voce (numeri e sigle per esteso); di solito uguale a `testo` |
| `frasi[].fatti` | id, 0-4 | schede che reggono la frase |
| `frasi[].sottotitoli` | 0-8 righe da 1-40 | righe a schermo, `*forte*`. Unite devono dare `testo`. `[]` = le spezza la pagina |

**Immagine** (`frasi[].immagini[]`):

| Campo | Tipo e limiti | Significato |
|---|---|---|
| `id` | `I1`...`I99`, unico | mai riciclato dopo una riparazione |
| `parola`, `volta` | parola **di quella frase**, 1-9 | l'evento parte su quella parola; `volta` 2 = seconda volta che compare |
| `parte` | `soggetto.parte` | es. `finestrino.lastra.mezzo`: il primo pezzo e' un nome in `soggetti`, il resto una parte del catalogo |
| `evento`, `argomenti` | ammessi **per quella parte** | un argomento puo' essere `{"fatto":"S4"}`: vale il valore della scheda |
| `prima`, `dopo` | 2-80 | che cosa si vede cambiare. Per scheda, Occhio e Riparatore: la pagina non li interpreta |
| `taglio` | `frase` `parola` `no` | dove comincia un piano nuovo; `no` = continua quello di prima |
| `taglio_parola` | facoltativo, solo con `parola` | taglia su un'altra parola della frase |
| `durata` | facoltativo, 0,2-3,5 s | solo per correggere; di norma manca |
| `vista.piano`, `vista.ambiente` | ammessi dal costruttore | |
| `vista.lato` | facoltativo: `davanti` `tre_quarti` `fianco` `dietro` `alto` `basso` | predefinito `tre_quarti` |
| `vista.mossa` | facoltativo: `ferma` `entra` `esce` `gira` `scorre` | predefinito `entra` |
| `nascondi` | 0-6 parti | tolte dalla vista in questa immagine; mai la `parte` stessa |
| `insieme` | 0-3 `{parte, evento, argomenti, quando}` | conseguenze dello stesso evento. `quando`: `taglio` (inizio piano), `evento`, `dopo` (a un terzo dell'evento) |
| `etichette` | 0-2: `{ancora, testo}` (1-24, **senza cifre**) oppure `{ancora, fatto}` | con `fatto` la pagina scrive valore e unita' |
| `misura` | `null` oppure `{quale, fatto?}` | righello. Il numero lo calcola la pagina; con `fatto` lo confronta con la scheda |

Con `taglio: "no"` valgono la `vista` e `nascondi` dell'immagine che ha aperto il piano, tranne `piano` e `mossa`: possono cambiare, e la camera ci arriva con un movimento continuo.

**Fatti.** Un numero ha una sola origine.

| `origine` | Campi |
|---|---|
| `fonte` | `id soggetto proprieta valore unita decimali condizione citazione sito verifica` |
| `calcolo` | `id soggetto proprieta valore unita decimali conto da` |

- `verifica`: `letta` solo se il codice ha ritrovato la citazione esatta nella pagina. Altrimenti `da_riaprire`: la scheda si vede, **la pubblicazione no**.
- `conto`: `somma`, `prodotto`; `differenza` a-b; `rapporto` a/b; `complemento` 1-a; `aumento` a/b-1; `converti` (oggi solo Pa -> kg su cm², diviso 98066,5). Con unita' `%`, `complemento` e `aumento` si moltiplicano per 100. `da` cita solo schede gia' scritte sopra. Swift rifa' il conto: tolleranza 0,2%.
- Scrittura all'italiana (`numero()` di `scienza-misure.js`): `1.234,5`; spazio prima dell'unita', **niente spazio prima di %**.

### Dalle righe del modello a `scena.json`
Il modello scrive righe (`PROGETTO.md` 3.1), mai JSON. Il Compilatore traduce:
```
A2 causa: lo sforzo va tutto alla lastra esterna | scena: finestrino = lastre modello=finestrino_aereo foro=lastra.mezzo
F6 Il buco sta nella lastra di mezzo, e lascia passare l'aria. | S1
 passare | aria.dentro | attraversa attraverso=foro | prima: intercapedine vuota | dopo: si riempie | macro
```
- Riga atto: `nome = costruttore chiave=valore...`. Lo stesso nome negli atti dopo si richiama da solo: `scena: finestrino`.
- Riga immagine: `parola | parte | evento [chiave=valore...] | prima | dopo | piano [ambiente] [lato] [mossa]`. Senza nome davanti, la parte e' del soggetto dell'atto.
- Li mette il codice, non il modello: `id`, `volta` (1), `ambiente` (il primo del costruttore), `lato`, `mossa`, `taglio`, `continua`, `seme`, `sottotitoli`, `detto`.
- `taglio` lo decide cosi': prima immagine della frase = `frase`; stessa parte e stesso piano dell'immagine prima = `no`; altrimenti `parola`.

## 2. `tempi.json`

| Campo | Tipo | Significato |
|---|---|---|
| `versione` | `1` | |
| `scena` | uguale a `scena.id` | |
| `origine` | `stima` `voce` `misurati` | `stima` = dalle lettere, prima che esista la voce: serve alla scheda |
| `durata` | secondi, 25-50 | fine del video |
| `frasi[]` | `{id, inizio, fine, parole}` | una per ogni frase, stesso ordine |
| `frasi[].parole[]` | `["finestrino", 0.5, 1.06]` | testo, inizio, fine. Stessa forma che `spiega.js` legge oggi in `voce.json` |

**Dividere in parole, uguale dai due lati.** Si taglia `testo` agli spazi e subito **dopo** ogni apostrofo (`'` o `’`): `dell'aereo` -> `dell'`, `aereo`. La punteggiatura resta attaccata; un pezzo senza lettere ne' cifre si scarta. `parole[i][0]` e' il pezzo com'e' scritto.
**Confrontare parole.** NFC, minuscolo, si tiene solo `a-z 0-9 à-ö ø-ÿ`: `buco?` = `buco`, ma `e` e `è` restano diverse.
Se la voce divide in altro modo (il file di prova da' `dell` + `'aereo`), **riallinea Swift** contando le lettere. Se `detto` e' diverso da `testo`, i tempi si danno comunque ai pezzi di `testo`: a piu' parole dette corrisponde l'intervallo intero. La pagina non corregge.

### Dai tempi ai fotogrammi (lo fa la pagina)
30 al secondo; ogni istante si arrotonda a 1/30. Il fotogramma `i` mostra `t = i/30`.

| Che cosa | Regola |
|---|---|
| Inizio piano, `taglio: frase` | inizio della frase - 0,12 s; il primo e' 0 |
| Inizio piano, `taglio: parola` | parola dell'evento - 0,32 s, oppure `taglio_parola` - 0,12 s |
| Evento | parola - 0,14 s, mai prima del suo piano. La prima immagine del video parte a 0 |
| Durata evento | `durata` se c'e', altrimenti il valore centrale di `eventi.*.durata` x ritmo, fra minimo e massimo |
| Istante dell'immagine | fine dell'evento, mai oltre l'ultimo fotogramma del piano. Qui si scatta la figura e si fanno i conti |
| Evento che non ci sta | si accorcia fino al minimo; se non basta: avviso `evento_corto` |
| Piano sotto 0,8 s | si unisce al precedente: avviso `piano_corto` |
| Ultimo piano | dura fino a `durata` |

0,14 / 0,12 / 0,32 vengono dal campione e sono IPOTESI: stanno in un solo punto della pagina.

### Stato (perche' un atto si puo' rifare da solo)
Lo stato all'inizio di un piano si ricalcola sempre da zero: valori predefiniti del costruttore -> `atto.stato` -> tutti gli eventi precedenti portati alla fine, dall'ultimo atto con `continua: false`. Gli eventi con `persiste: false` valgono solo dentro il loro piano. `premette` dice quale stato serve all'evento (`chiude` vuole `aperto: 1`): la pagina lo imposta all'inizio di **quel piano**. Se contraddice un evento gia' visto nello stesso piano: avviso `premessa_non_vera`.
E' la differenza dal campione, dove la base di ogni piano e' scritta a mano.
Un atto comincia dall'inizio della sua prima frase - 0,12 s, anche se la prima immagine e' uno `zoom_scala` con `taglio: "no"`: fino al salto si vede ancora il soggetto prima, ricalcolato.

## 3. `catalogo.json`: una sola fonte

**Dove nasce.** Ogni costruttore e' un file della pagina che esporta insieme la scheda e il codice:
```js
export const lastre = { scheda: { ...voce del catalogo... }, crea(ctx, parametri, caso) { ... } };
```
Un solo elenco, `lib/costruttori.js`, li raccoglie. `tools/build-scene.sh` legge l'elenco con Node, scrive `CanaliAI/Resources/Scene/catalogo.json`, ci mette l'`impronta` (prime 16 cifre dello SHA-256 del contenuto senza `impronta`) e la stessa stringa dentro `scene.bundle.js`. I due file escono dallo stesso comando e si salvano nello stesso commit. Nessuno scrive il catalogo a mano.

**Chi lo legge.** Swift: per la grammatica dell'Autore (solo le voci `pronto`), per i controlli, per la frase "Non so mostrare X. Posso mostrare Y". In Swift **non** ci sono elenchi di costruttori, parti, eventi, tinte. Swift confronta l'impronta, non la ricalcola.

**Come si impedisce che si scolleghino:** (1) `build-scene.sh` fallisce se un evento dichiarato non ha codice o il codice ne ha uno non dichiarato; (2) `scena.catalogo` diverso dall'impronta della pagina = `catalogo_diverso`; (3) una prova della pagina disegna ogni coppia parte-evento delle voci `pronto` e controlla che si veda cambiare.

| Voce | Contenuto |
|---|---|
| `piani` | nome -> `copre`, copertura minima: `intero` 0,25, `medio` 0,25, `macro` 0,40, `sezione` 0,40, `esploso` 0,25, `panorama` 0,15. La **prima immagine del video vuole 0,40** comunque |
| `luci`, `tinte` | `stato`, `evoca` (parole che le richiamano), `hex` |
| `eventi` | `tipo` (`camera` o `stato`), `durata` `[min, normale, max]`, `prova` (che cosa deve risultare), `cambia_min`, `persiste`, `suono`, `premette` |
| `costruttori.*.stato` | `pronto` oppure `da_fare`. Swift propone solo i `pronto` |
| `.dice`, `.parole`, `.non_sa` | per scegliere il costruttore e per dire che cosa **non** sa mostrare |
| `.unita`, `.scala_vera` | unita' propria. Con `scala_vera: false` niente righello |
| `.tinta_su` | che cosa prende il colore forte |
| `.parametri` | nome -> tipo, limiti, predefinito |
| `.modelli` | varianti con misure vere gia' dentro: nomi delle parti ripetute, `ambienti`, parti assenti (`senza`) |
| `.parti` | nome -> `dice` ed `eventi` ammessi, ciascuno coi suoi argomenti |
| `.stati` | nomi e limiti per `atto.stato` |
| `.piani`, `.ambienti` | ammessi. L'ambiente elenca le luci possibili; se quella di `aspetto` non c'e', vale la prima |
| `.ancore`, `.misure` | punti per le etichette; misure con `unita` e `decimali` |
| `.esagera` | `evento.argomento` -> scritta obbligatoria ("piega esagerata"), che mette la pagina |
| `.scheda_visiva` | che cosa e' semplificato, `fonti`, data `controllata`. `null` = nessuno l'ha controllata: la scheda del video lo dice |

Tipi di parametro e argomento: `numero` (`min max predefinito unita`), `si_no`, `scelta` (`valori`), `parte` (`fra`, nomi dello stesso soggetto), `parte_altro_soggetto`. Senza `predefinito` e senza `facoltativo` e' obbligatorio. `lastra.*` = una parte per ogni nome dato dal modello.

**Eventi della versione 1.** I 14 del progetto, piu' `chiude svuota spinge carica scarica graffia incrina asciuga` (serviti al campione) e `immerge` (secondo esempio): `avvicina allontana sorvola zoom_scala | apre chiude seziona attraversa scorre riempie svuota conta confronta trasforma accende spinge carica scarica graffia incrina cede asciuga immerge`. Un evento nuovo si aggiunge solo nella pagina: Swift lo vede da solo.

**Dentro la pagina**, ogni costruttore restituisce:
```
crea(ctx, parametri, caso) -> { gruppo, stato0, eventi: {nome: (S, k, argomenti, parte) => void},
  posa(S, t), scatola(parti) -> Box3, ancora(nome, t) -> Vector3, misura(nome, t) -> [Vector3, Vector3] }
```
Ogni mesh porta `userData.soggetto` e `userData.tinta` = nome della parte. La camera si calcola da `scatola(parte)`, piano, lato e mossa: niente inquadrature scritte per un video. I soggetti di `scienza*.js` (`{g, dim, ancore, misure, anima}`) entrano con un adattatore, uno per volta, e restano `da_fare` finche' ogni evento ha la sua prova.

## 4. API della pagina

### Come si apre
Uguale a oggi: `WKWebView`, `scene://scene/index.html`, script iniettato a inizio documento.

| Iniettato | La pagina fa |
|---|---|
| `window.__scena` e `window.__tempi` (oggetti) | strada nuova, questo contratto |
| `window.__spec` | strada di oggi, senza cambiare nulla: i progetti vecchi si aprono ancora |

`window.__audio` e `window.__errors` restano come sono. Con la strada nuova il codice di `main.js` non deve partire: oggi parte appena caricato, quindi serve un ingresso che scelga prima.

**Nomi di oggi che restano validi:** `__ready`, `__duration`, `seek(t)`, `__setSamples(n)`, `__bench(n)`, `__pace`. `__ready` diventa `true` **a caricamento finito, anche se e' andato male**. Con errori che bloccano `seek` **non esiste**: Swift legge prima `esito()`. (Oggi `waitReady` dopo 15 s forza `__ready` se trova `seek`: quindi `seek` si definisce solo a scena pronta.)

### `window.__video`
Ogni funzione restituisce una **stringa JSON**, anche attraverso una `Promise`. Non lancia mai: gli errori stanno in `ok` e `errori`. Una chiamata per volta. Da Swift: `callAsyncJavaScript("return await window.__video.conti(ids)", arguments: ["ids": ids], in: nil, contentWorld: .page)`.

| Funzione | Restituisce |
|---|---|
| `esito()` | `{ok, versione, impronta, errori: [Errore]}` |
| `carica(scena, tempi)` | come `esito()`. Libera la memoria della scena prima. La prima volta la fa da sola la pagina |
| `linea()` | la linea del tempo gia' risolta (sotto) |
| `prepara({atto, campioni})` | `{ok, ms, triangoli, campioni}`. Compila materiali e texture di quell'atto; `atto: null` = tutti, uno per volta |
| `disegna(t, {testo, campioni})` | `{ok, t, ms, testi: [Testo]}`. `testo` predefinito `true`; `campioni` predefinito dalla tabella 3.4 del progetto. `seek(t)` = `disegna(t, {})` |
| `ferma(id, {lato, campioni})` | `{ok, id, t, larghezza, altezza, jpeg}`: figura della scheda all'istante dell'immagine. `lato` = larghezza 180-1080, predefinito 540; `campioni` 16; `jpeg` in base64 senza prefisso. **Una per chiamata**, per la memoria |
| `conti(ids)` | `{ok, immagini: [Conto], testi: [Difetto]}`. `ids: null` = tutte |
| `libera()` | `{ok}`. Lascia la memoria grafica prima di rimettere il modello |

```
linea: {ok, durata, fotogrammi, atti: [{id, da, a}], piani: [{n, atto, da, a, ambiente, piano}],
        immagini: [{id, atto, frase, piano, da, parola_a, fine, istante, suono}], avvisi: [Errore]}
```
Negli atti `da` e `a` sono fotogrammi, `a` escluso: e' il pezzo da scrivere. Gli atti coprono tutto senza buchi. Swift prende i suoni da `immagini[].da` e `suono`, non li ricalcola.

### Tela
- La pagina mette nel documento **un solo canvas visibile**, il primo: scena e testi insieme, grande quanto la pagina. `takeSnapshot`, WebCodecs e `pagina.js` del Mac prendono quello. Sottotitoli, etichette e righelli **non** sono HTML.
- La finestra dell'app e' **360x640 punti a scala 3**. Il campione usa una tela grande `innerWidth` e nell'app verrebbe a 360x640: va moltiplicata per `devicePixelRatio`. Sul Mac 1080x1920 a scala 1: stesso risultato.
- Tutti i rettangoli restituiti sono in pixel **1080x1920**, origine in alto a sinistra, qualunque sia la grandezza vera.

### Conti
```
Conto:   {id, t, copertura, minimo, copertura_ok, parte_visibile, cambia, prova, prova_ok, evento_ok,
          nera, scintille, neri, righello: null | {scritto, vero, errore, fatto_ok}, ok}
Testo:   {tipo: "sottotitolo"|"etichetta"|"righello", testo, x0, y0, x1, y1}
Difetto: {t, codice: "testi_sovrapposti"|"testo_fuori", testi: ["...", "..."]}
```

| Conto | Come | Passa se |
|---|---|---|
| **Copertura** | mappa a colori piatti 270x480 all'`istante`: pixel di **tutto il soggetto** che contiene la parte, diviso tutti i pixel. Cielo, fondo e altri soggetti non contano; parete e telaio si' | almeno il `copre` del piano; 0,40 per la prima immagine |
| **Parte visibile** | pixel della sola `parte` | almeno 0,003, altrimenti avviso `parte_piccola` |
| **Evento avvenuto** | due condizioni. `cambia`: quota di pixel della mappa diversi. Eventi di stato: con e senza evento, **stessa camera**. Eventi di camera: inizio immagine contro istante. `prova`: il verso giusto, letto dallo stato o dalla camera (`distanza_cala`, `livello_sale`, `numero_cresce`...) | `cambia >= cambia_min` **e** `prova_ok` |
| **Testi** | ogni 0,1 s e a ogni istante d'immagine | nessuna sovrapposizione; y fra 288 e 1248; margine 43 pixel ai lati |
| **Righello** | pixel della linea x scala della camera, contro la distanza vera nella scena | errore entro 5%; con `fatto`, entro 5% anche da quello |
| Non nera | luce media dell'immagine sopra 2 su 255 | blocca |
| Scintille, neri | come `campione/lavoro/conti.py`: sotto 6 per mille; 5% piu' scuro sotto 0,05 (0,15 nei luoghi) | avviso, finche' M2 non conferma |

Quando la mappa non vede un cambiamento di solo colore (`accende`, `carica`, `scarica`) il confronto si fa sull'immagine finita senza testi, a 270x480, soglia 12 su 255 per canale.

### Giro completo
```
scena.json + tempi "stima" -> apri pagina -> esito -> linea -> conti(null) -> ferma(I1), ferma(I2)...   scheda
"Fallo" -> voce -> tempi "misurati" -> carica -> conti(null) -> per ogni atto: prepara, disegna da..a, scrivi atto-N.mp4
```
I conti si rifanno coi tempi veri. Anteprima dal vivo: `?live`, come oggi. Il Mac riceve gli stessi due file.

## 5. Errori

`Errore = {livello: "blocca"|"avvisa", codice, dove, messaggio}`. `dove` = id (`I7`, `F3`, `S2`) o percorso; `messaggio` in italiano semplice, si puo' mostrare. Si raccolgono **tutti**, non solo il primo.

**Tre porte, stesso controllo.** (1) Swift mentre l'Autore e' ancora in memoria: qui si ripara a poco prezzo. (2) Swift dopo ogni modifica, prima di aprire la pagina. (3) La pagina in `carica`: se trova qualcosa che Swift non aveva visto e' un difetto nostro e finisce nel registro come tale.

| Caso | Codice | Chi se ne accorge | Che cosa succede |
|---|---|---|---|
| **Riga ignota** o rotta nel testo del modello | `riga_ignota` | Swift, leggendo | si tengono le altre righe, si richiede solo quella, max 2 volte. Poi: se l'atto ha ancora un'immagine si toglie la riga; altrimenti si ferma e si chiede all'utente |
| **Costruttore ignoto** o non pronto | `costruttore_ignoto`, `non_pronto` | Swift | "Non so mostrare X. Posso mostrare Y", con Y da `parole` e `dice`; X va nell'elenco delle richieste. `non_pronto` avvisa in prova, **blocca nell'app** |
| **Parte ignota** | `parte_ignota` | Swift; la pagina ricontrolla | si richiede il solo campo, con l'elenco delle parti di quel costruttore. Mai la parte "piu' simile" in silenzio |
| **Evento** inventato / non per quella parte | `evento_ignoto`, `evento_non_ammesso` | Swift; la pagina ricontrolla | si richiede il campo, con gli eventi ammessi per quella parte |
| Argomento, piano, ambiente, ancora, misura | `argomento_non_valido` `piano_non_ammesso` `ambiente_non_ammesso` `ancora_ignota` `misura_non_ammessa` | Swift; la pagina ricontrolla | numero fuori limite: si richiede, non si taglia. Piano o ambiente: il codice mette il primo ammesso e lo segna |
| **Parola non trovata** nella frase | `parola_non_trovata` | Swift, prima della voce | si richiede la parola, con le parole della frase. Se cambia la frase si ricontrollano tutte le sue immagini |
| Parola senza un tempo credibile | `parola_senza_tempo` (avviso) | Swift, riallineando la voce | l'evento parte a **inizio frase**: Swift da' alla parola l'inizio della frase e lo scrive nel registro |
| Tempi di un'altra scena o disordinati | `tempi_non_combaciano`, `tempi_disordinati` | la pagina in `carica` | non disegna; Swift rifa' `tempi.json` |
| Cifre a mano | `numero_a_mano` | Swift | etichetta: si passa a `fatto`. Frase con cifre: serve una scheda |
| Fatti | `fatto_ignoto`, `conto_sbagliato`, `fatto_non_letto` | Swift | i primi due bloccano. Il terzo avvisa sulla scheda e **blocca la pubblicazione** |
| Forma del file | `forma_non_valida`, `doppione`, `ordine_sbagliato` | tutti e due | non si disegna; e' un errore del Compilatore, non del modello |
| Catalogo diverso | `catalogo_diverso` | la pagina in `carica` | Swift ricontrolla la scena col catalogo nuovo; se passa cambia l'impronta, se no torna alla scheda |
| Conto non superato | `copertura_bassa` `evento_non_avvenuto` `testi_sovrapposti` `testo_fuori` `righello_sbagliato` `immagine_nera` | la pagina in `conti` | camera e testi: la pagina ha gia' provato da sola (avvicinarsi, spostare l'etichetta). Se resta: Riparatore, un difetto e un campo, max 2 giri, si tiene la versione migliore; poi la scheda lo mostra. Mai pubblicare in automatico |
| Scheda grafica persa, memoria | `grafica_persa` | la pagina; Swift se la pagina muore | si riapre la pagina e si riparte dall'**atto** non finito |

La pagina non ripara mai il significato: puo' cambiare solo camera, durata nei limiti e posto dei testi, e lo scrive in `linea().avvisi`.
Altri codici dello stesso controllo: `aspetto_ignoto`, `primo_senza_taglio`, `soggetto_nascosto`, `frase_lunga`, `sottotitoli_diversi`, `troppe_o_poche_immagini`, `durata` (bloccano); `ritmo_atto`, `evento_ripetuto` (avvisano).

## 6. Riparare
Una correzione cambia **un campo di una immagine** (oppure una frase con le sue immagini) e produce una `scena.json` nuova con lo stesso `id` immagine. Dopo si rifanno i conti di quell'atto e, se `continua` lo lega, dei seguenti. Se e' cambiata una frase: voce e tempi di quella frase, poi tutti i tempi dopo.

## 7. Varieta': i video non devono somigliarsi

Viene dal contenuto, non dal caso. Il `seme` cambia solo dettagli.

| Scelta | Da dove viene |
|---|---|
| Costruttore, parametri | dalla cosa di cui si parla (`parole`, `dice`) |
| `struttura` | dal tipo di risposta: pezzi con compiti diversi = `smontaggio`; tutti credono altro = `credenza_ribaltata`; causa invisibile a occhio = `salto_di_scala`; due casi = `confronto` |
| `tinta` | da **cio' che agisce** nella spiegazione, con `evoca`: pressione arancio, acqua ciano, sangue rosso. Non dal canale e non a rotazione |
| `luce` | dal posto vero: cielo, cucina, corpo, microscopio |
| Piani | dall'evento: contatto o foro = `macro`; qualcosa dentro = `sezione`; pezzi = `esploso`; posto = `panorama` |
| Lato e mossa | dal verso dell'evento: cio' che si muove di lato si guarda di `fianco`; cio' che sale o scende con camera `ferma` |
| Ritmo | da quante cause stanno in 38 s e da quanto sono lente nella realta' |

**Controllo di Swift** prima della scheda, contro gli ultimi 10 video del canale: impronta = struttura, tinta, luce, primo piano (`parte`+`evento`+`piano`), sequenza degli eventi. Avviso `troppo_simile` se tinta, luce e struttura sono tutte uguali a uno degli ultimi 3, oppure se la sequenza degli eventi coincide per oltre il 60%. Rimedio: un'altra struttura o un altro primo piano **veri per quel tema**; mai una tinta che non c'entra. 10, 3 e 60% sono IPOTESI.
**Niente predefiniti nascosti:** `aspetto` e `struttura` sono obbligatori e la pagina non li sostituisce.

## 8. Che cosa manca oggi, divisibile fra due persone

| Pagina | Swift |
|---|---|
| ingresso che sceglie la strada; `__video`; tela x `devicePixelRatio` | tipi `Codable` di scena, tempi, catalogo, esiti |
| `costruttori.js`, catalogo generato da `build-scene.sh` | lettore di righe, Compilatore, controllo identico a `controlla.py` |
| camera calcolata da `scatola` + piano + lato + mossa (nel campione e' a mano) | grammatica dell'Autore dal catalogo |
| stato ricalcolato fra i piani, `premette` | tempi: stima, riallineamento della voce |
| `lastre` e `aereo` con le parti di qui: `cella`, `griglia`, `aria.*`, foro spostabile | scheda: `ferma`, `conti`, richieste al Riparatore |
| tinta come valore: oggi l'arancio e' scritto **dentro** gli shader di `lastre.js` | scrittura per atti da `linea().atti` |
| mappa, conti, testi (gia' in `spiega.js` e `campione/lavoro`) | varieta' e registro |

**Prova di unione:** `esempio-finestrino` dato alla pagina passa tutti i conti e, accanto al campione, regge il confronto. Fino a quel giorno Swift lavora con una pagina finta che risponde secondo la sezione 4, la pagina coi file di `contratto/`.
Il secondo esempio aspetta `vasca` e `molecole`: i pezzi esistono (`liquido` e `stati`), ma `liquido` oggi ha un cubo di legno o metallo, `stati` non passa da liquido a solido e la sua griglia e' **cubica**, mentre quella del ghiaccio e' esagonale: va corretta prima di dirla vera.

## 9. Catalogo: esempio di voce
Estratto di `catalogo.esempio.json` (gli altri tre costruttori sono nel file).
```json
{
 "versione": 1,
 "impronta": "0f0bdffda572fba3",
 "piani": {"intero": {"copre": 0.25}, "medio": {"copre": 0.25}, "macro": {"copre": 0.4}, "sezione": {"copre": 0.4}, "esploso": {"copre": 0.25}, "panorama": {"copre": 0.15}},
 "tinte": {"arancio": {"stato": "pronto", "hex": "#ff5a12", "evoca": ["pressione", "spinta", "sforzo"]}},
 "luci": {"studio_nero": {"stato": "pronto", "evoca": ["meccanismo", "materiale", "forza"]}},
 "eventi": {
  "avvicina": {"tipo": "camera", "durata": [0.4, 0.7, 1.5], "prova": "distanza_cala", "cambia_min": 0.02, "persiste": true, "suono": null},
  "svuota": {"tipo": "stato", "durata": [0.6, 1.2, 2.5], "prova": "livello_scende", "cambia_min": 0.02, "persiste": true, "suono": "soffio"},
  "chiude": {"tipo": "stato", "durata": [0.6, 1.1, 2], "prova": "stato_cambia", "cambia_min": 0.02, "persiste": true, "suono": "stacco", "premette": {"aperto": 1}},
  "attraversa": {"tipo": "stato", "durata": [0.7, 1, 2.5], "prova": "stato_cambia", "cambia_min": 0.02, "persiste": false, "suono": "soffio", "premette": {"aria_intercapedine": 0}}
 },
 "costruttori": {
  "lastre": {
   "stato": "pronto",
   "dice": "lastre parallele una dietro l'altra: finestrini, vetri doppi, schermi, blindature",
   "parole": ["finestrino", "vetro", "schermo", "blindato", "strati"],
   "unita": "cm",
   "scala_vera": true,
   "tinta_su": "aria e lastra sotto sforzo",
   "parametri": {
    "modello": {"tipo": "scelta", "valori": ["finestrino_aereo", "vetro_blindato", "schermo_telefono"], "predefinito": "finestrino_aereo"},
    "foro": {"tipo": "parte", "fra": ["lastra.*"], "facoltativo": true}
   },
   "modelli": {
    "finestrino_aereo": {"lastre": ["graffi", "mezzo", "esterna"], "foro": "lastra.mezzo", "ambienti": ["vuoto", "luogo"], "senza": []},
    "vetro_blindato": {"lastre": ["a", "b", "c", "d", "e"], "foro": null, "ambienti": ["vuoto"], "senza": ["foro", "aria.*", "cella", "griglia", "appannamento"]},
    "schermo_telefono": {"lastre": ["vetro", "tocco", "schermo", "retro"], "foro": null, "ambienti": ["vuoto"], "senza": ["foro", "aria.*", "cella", "griglia", "appannamento"]}
   },
   "parti": {
    "insieme": {"dice": "tutto l'oggetto", "eventi": {"avvicina": {}, "allontana": {}, "sorvola": {}, "apre": {}, "chiude": {}, "seziona": {}}},
    "lastra.*": {
     "dice": "una lastra, col nome dato dal modello",
     "eventi": {
      "avvicina": {},
      "allontana": {},
      "sorvola": {},
      "accende": {},
      "confronta": {"con": {"tipo": "parte", "fra": ["lastra.*"]}},
      "carica": {"sforzo": {"tipo": "numero", "min": 0, "max": 1, "predefinito": 1, "unita": ""}, "piega": {"tipo": "si_no", "predefinito": false}},
      "scarica": {},
      "graffia": {"con_cosa": {"tipo": "scelta", "valori": ["chiave"], "predefinito": "chiave"}},
      "incrina": {},
      "cede": {}
     }
    },
    "foro": {"dice": "il foro nella lastra", "eventi": {"avvicina": {}, "allontana": {}, "sorvola": {}, "accende": {}}},
    "aria.dentro": {
     "dice": "aria dal lato di chi guarda (+z)",
     "eventi": {
      "riempie": {"livello": {"tipo": "numero", "min": 0, "max": 1, "predefinito": 1, "unita": ""}},
      "svuota": {"livello": {"tipo": "numero", "min": 0, "max": 1, "predefinito": 0.3, "unita": ""}},
      "spinge": {"su": {"tipo": "parte", "fra": ["lastra.*"]}},
      "attraversa": {"attraverso": {"tipo": "parte", "fra": ["foro"]}}
     }
    },
    "aria.fuori": {
     "dice": "aria dal lato opposto",
     "eventi": {
      "riempie": {"livello": {"tipo": "numero", "min": 0, "max": 1, "predefinito": 1, "unita": ""}},
      "svuota": {"livello": {"tipo": "numero", "min": 0, "max": 1, "predefinito": 0.3, "unita": ""}},
      "spinge": {"su": {"tipo": "parte", "fra": ["lastra.*"]}}
     }
    },
    "aria.intercapedine": {
     "dice": "aria fra la lastra forata e la successiva",
     "eventi": {
      "riempie": {"livello": {"tipo": "numero", "min": 0, "max": 1, "predefinito": 1, "unita": ""}},
      "spinge": {"su": {"tipo": "parte", "fra": ["lastra.*"]}, "contro": {"tipo": "parte", "fra": ["aria.dentro"], "facoltativo": true}}
     }
    },
    "cella": {"dice": "un centimetro quadrato di lastra", "eventi": {"accende": {}}},
    "griglia": {"dice": "tutti i centimetri quadrati", "eventi": {"conta": {}}},
    "appannamento": {"dice": "velo di goccioline", "eventi": {"riempie": {"livello": {"tipo": "numero", "min": 0, "max": 1, "predefinito": 1, "unita": ""}}, "asciuga": {}}}
   },
   "stati": {
    "aperto": {"tipo": "numero", "min": 0, "max": 1, "predefinito": 0, "unita": ""},
    "aria_dentro": {"tipo": "numero", "min": 0, "max": 1, "predefinito": 1, "unita": ""},
    "aria_fuori": {"tipo": "numero", "min": 0, "max": 1, "predefinito": 1, "unita": ""},
    "aria_intercapedine": {"tipo": "numero", "min": 0, "max": 1, "predefinito": 0, "unita": ""},
    "appannamento": {"tipo": "numero", "min": 0, "max": 1, "predefinito": 0, "unita": ""}
   },
   "piani": ["intero", "medio", "macro", "sezione", "esploso"],
   "ambienti": {"vuoto": ["studio_nero", "studio_freddo", "studio_caldo"], "luogo": ["luogo_tramonto"]},
   "ancore": ["insieme", "lastra.*", "foro", "aria.dentro", "aria.fuori", "aria.intercapedine", "cella"],
   "misure": {"cella": {"unita": "cm", "decimali": 0}, "foro": {"unita": "cm", "decimali": 1}, "insieme": {"unita": "cm", "decimali": 0}},
   "esagera": {"carica.piega": "piega esagerata"},
   "non_sa": ["mani e persone", "lastre curve", "vetro che cade a pezzi", "fuoco"],
   "scheda_visiva": {"semplificato": ["i granelli sono un segno della pressione, non molecole in scala", "la flessione e' ingrandita"], "fonti": [], "controllata": null}
  }
 }
}
```

## 10. I due esempi
I fatti da fonte sono `da_riaprire`: da questa macchina i siti non si aprono, quindi `citazione` e' vuota e **nessuno dei due e' pubblicabile cosi'**. I valori sono quelli noti dei manuali e dell'atmosfera standard gia' usati nel campione, non riletti ora.

### 10.1 Finestrino
Lo Short del campione, 11 frasi e 18 immagini, detto con le parole del contratto. Tempi misurati sulla sua voce.

`scena.json`
```json
{
 "versione": 1,
 "id": "finestrino-001",
 "catalogo": "0f0bdffda572fba3",
 "formato": "verticale",
 "lingua": "it",
 "seme": 41,
 "domanda": "Perché il finestrino dell'aereo ha un buco?",
 "risposta": "Tiene a riposo la lastra di riserva",
 "struttura": "smontaggio",
 "aspetto": {"tinta": "arancio", "luce": "studio_nero", "ritmo": "normale"},
 "fatti": [
  {
   "id": "S1",
   "origine": "fonte",
   "soggetto": "finestrino di aereo di linea",
   "proprieta": "numero di lastre",
   "valore": 3,
   "unita": "lastre",
   "decimali": 0,
   "condizione": "",
   "citazione": "",
   "sito": "https://gizmodo.com/why-is-there-a-hole-in-airplane-windows-1703660371",
   "verifica": "da_riaprire"
  },
  {
   "id": "S2",
   "origine": "fonte",
   "soggetto": "aria in cabina",
   "proprieta": "pressione",
   "valore": 75262.36,
   "unita": "Pa",
   "decimali": 0,
   "condizione": "quota di cabina 2.438 m, limite di legge, atmosfera standard",
   "citazione": "",
   "sito": "https://www.law.cornell.edu/cfr/text/14/25.841",
   "verifica": "da_riaprire"
  },
  {
   "id": "S3",
   "origine": "fonte",
   "soggetto": "aria fuori",
   "proprieta": "pressione",
   "valore": 22632.04,
   "unita": "Pa",
   "decimali": 0,
   "condizione": "quota 11.000 m, atmosfera standard",
   "citazione": "",
   "sito": "https://en.wikipedia.org/wiki/International_Standard_Atmosphere",
   "verifica": "da_riaprire"
  },
  {
   "id": "S4",
   "origine": "calcolo",
   "soggetto": "aria fuori",
   "proprieta": "quota di quella in cabina",
   "valore": 0.3007,
   "unita": "",
   "decimali": 2,
   "conto": "rapporto",
   "da": ["S3", "S2"]
  },
  {
   "id": "S5",
   "origine": "calcolo",
   "soggetto": "lastra esterna",
   "proprieta": "spinta su ogni m²",
   "valore": 52630.32,
   "unita": "Pa",
   "decimali": 0,
   "conto": "differenza",
   "da": ["S2", "S3"]
  },
  {
   "id": "S6",
   "origine": "calcolo",
   "soggetto": "lastra esterna",
   "proprieta": "spinta su ogni cm²",
   "valore": 0.5367,
   "unita": "kg",
   "decimali": 2,
   "conto": "converti",
   "da": ["S5"]
  }
 ],
 "soggetti": {"finestrino": {"costruttore": "lastre", "parametri": {"modello": "finestrino_aereo", "foro": "lastra.mezzo"}}, "aereo": {"costruttore": "aereo", "parametri": {}}},
 "atti": [
  {
   "id": "A1",
   "causa": "non è un vetro solo, sono tre lastre con compiti diversi",
   "continua": false,
   "stato": {},
   "frasi": [
    {
     "id": "F1",
     "testo": "Perché il finestrino dell'aereo ha un buco?",
     "detto": "Perché il finestrino dell'aereo ha un buco?",
     "fatti": [],
     "sottotitoli": ["Perché il finestrino", "dell'aereo ha un *buco*?"],
     "immagini": [
      {
       "id": "I1",
       "parola": "finestrino",
       "volta": 1,
       "parte": "finestrino.insieme",
       "evento": "avvicina",
       "argomenti": {},
       "prima": "finestrino intero, lontano",
       "dopo": "la lastra riempie lo schermo",
       "taglio": "frase",
       "vista": {"piano": "intero", "ambiente": "luogo", "lato": "tre_quarti", "mossa": "entra"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      },
      {
       "id": "I2",
       "parola": "buco",
       "volta": 1,
       "parte": "finestrino.foro",
       "evento": "avvicina",
       "argomenti": {},
       "prima": "un puntino",
       "dopo": "il foro è enorme",
       "taglio": "no",
       "vista": {"piano": "macro", "ambiente": "luogo", "lato": "tre_quarti", "mossa": "entra"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    },
    {
     "id": "F2",
     "testo": "Non è un vetro solo: sono tre lastre, una dietro l'altra.",
     "detto": "Non è un vetro solo: sono tre lastre, una dietro l'altra.",
     "fatti": ["S1"],
     "sottotitoli": ["Non è un vetro solo:", "sono *tre lastre*,", "una dietro l'altra."],
     "immagini": [
      {
       "id": "I3",
       "parola": "tre",
       "volta": 1,
       "parte": "finestrino.insieme",
       "evento": "apre",
       "argomenti": {},
       "prima": "un blocco solo",
       "dopo": "tre lastre staccate",
       "taglio": "frase",
       "vista": {"piano": "esploso", "ambiente": "vuoto", "lato": "fianco", "mossa": "gira"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    },
    {
     "id": "F3",
     "testo": "Quella che tocchi tu serve solo contro i graffi.",
     "detto": "Quella che tocchi tu serve solo contro i graffi.",
     "fatti": [],
     "sottotitoli": ["Quella che tocchi tu", "serve solo", "contro i *graffi*."],
     "immagini": [
      {
       "id": "I4",
       "parola": "solo",
       "volta": 1,
       "parte": "finestrino.lastra.graffi",
       "evento": "graffia",
       "argomenti": {"con_cosa": "chiave"},
       "prima": "nessun segno",
       "dopo": "un graffio lungo, solo lì",
       "taglio": "frase",
       "vista": {"piano": "macro", "ambiente": "luogo", "lato": "tre_quarti", "mossa": "entra"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    }
   ]
  },
  {
   "id": "A2",
   "causa": "in quota dentro c'è molta più aria che fuori, e spinge",
   "continua": true,
   "stato": {},
   "frasi": [
    {
     "id": "F4",
     "testo": "Ma lassù la cabina è piena d'aria, e fuori ce n'è molta meno.",
     "detto": "Ma lassù la cabina è piena d'aria, e fuori ce n'è molta meno.",
     "fatti": ["S4"],
     "sottotitoli": ["Ma lassù la cabina", "è piena d'*aria*,", "e fuori", "ce n'è *molta meno*."],
     "immagini": [
      {
       "id": "I5",
       "parola": "piena",
       "volta": 1,
       "parte": "aereo.finestrini",
       "evento": "accende",
       "argomenti": {},
       "prima": "finestrini spenti",
       "dopo": "dietro ogni finestrino c'è aria",
       "taglio": "frase",
       "vista": {"piano": "panorama", "ambiente": "luogo", "lato": "tre_quarti", "mossa": "scorre"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      },
      {
       "id": "I6",
       "parola": "fuori",
       "volta": 1,
       "parte": "finestrino.aria.fuori",
       "evento": "svuota",
       "argomenti": {"livello": {"fatto": "S4"}},
       "prima": "aria uguale dai due lati",
       "dopo": "fuori ne resta meno di un terzo",
       "taglio": "parola",
       "vista": {"piano": "sezione", "ambiente": "vuoto", "lato": "fianco", "mossa": "entra"},
       "nascondi": ["finestrino.lastra.graffi", "finestrino.lastra.mezzo"],
       "insieme": [],
       "etichette": [{"ancora": "finestrino.aria.dentro", "testo": "dentro"}, {"ancora": "finestrino.aria.fuori", "testo": "fuori"}],
       "misura": null
      }
     ]
    },
    {
     "id": "F5",
     "testo": "Quell'aria spinge: più di mezzo chilo su ogni centimetro quadrato.",
     "detto": "Quell'aria spinge: più di mezzo chilo su ogni centimetro quadrato.",
     "fatti": ["S6"],
     "sottotitoli": ["Quell'aria *spinge*:", "più di *mezzo chilo*", "su ogni", "centimetro quadrato."],
     "immagini": [
      {
       "id": "I7",
       "parola": "spinge",
       "volta": 1,
       "parte": "finestrino.aria.dentro",
       "evento": "spinge",
       "argomenti": {"su": "lastra.esterna"},
       "prima": "aria ferma",
       "dopo": "preme sulla lastra",
       "taglio": "no",
       "vista": {"piano": "sezione", "ambiente": "vuoto", "lato": "fianco", "mossa": "entra"},
       "nascondi": ["finestrino.lastra.graffi", "finestrino.lastra.mezzo"],
       "insieme": [],
       "etichette": [],
       "misura": null
      },
      {
       "id": "I8",
       "parola": "mezzo",
       "volta": 1,
       "parte": "finestrino.cella",
       "evento": "accende",
       "argomenti": {},
       "prima": "un quadratino vuoto",
       "dopo": "una freccia lo preme",
       "taglio": "parola",
       "taglio_parola": "più",
       "vista": {"piano": "macro", "ambiente": "vuoto", "lato": "tre_quarti", "mossa": "entra"},
       "nascondi": ["finestrino.lastra.graffi", "finestrino.lastra.mezzo"],
       "insieme": [],
       "etichette": [{"ancora": "finestrino.cella", "fatto": "S6"}],
       "misura": {"quale": "finestrino.cella"}
      },
      {
       "id": "I9",
       "parola": "ogni",
       "volta": 1,
       "parte": "finestrino.griglia",
       "evento": "conta",
       "argomenti": {},
       "prima": "uno solo",
       "dopo": "tutti quanti",
       "taglio": "no",
       "vista": {"piano": "intero", "ambiente": "vuoto", "lato": "tre_quarti", "mossa": "esce"},
       "nascondi": ["finestrino.lastra.graffi", "finestrino.lastra.mezzo"],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    }
   ]
  },
  {
   "id": "A3",
   "causa": "il foro porta la stessa pressione sui due lati della lastra di mezzo",
   "continua": true,
   "stato": {},
   "frasi": [
    {
     "id": "F6",
     "testo": "Il buco sta nella lastra di mezzo, e lascia passare l'aria.",
     "detto": "Il buco sta nella lastra di mezzo, e lascia passare l'aria.",
     "fatti": [],
     "sottotitoli": ["Il buco sta nella", "lastra *di mezzo*,", "e lascia", "*passare* l'aria."],
     "immagini": [
      {
       "id": "I10",
       "parola": "passare",
       "volta": 1,
       "parte": "finestrino.aria.dentro",
       "evento": "attraversa",
       "argomenti": {"attraverso": "foro"},
       "prima": "intercapedine vuota",
       "dopo": "si riempie dal foro",
       "taglio": "frase",
       "vista": {"piano": "macro", "ambiente": "vuoto", "lato": "fianco", "mossa": "entra"},
       "nascondi": ["finestrino.lastra.graffi"],
       "insieme": [{"parte": "finestrino.aria.intercapedine", "evento": "riempie", "argomenti": {"livello": 1}, "quando": "dopo"}],
       "etichette": [],
       "misura": null
      }
     ]
    },
    {
     "id": "F7",
     "testo": "Così la pressione è uguale sui due lati, e quella lastra riposa.",
     "detto": "Così la pressione è uguale sui due lati, e quella lastra riposa.",
     "fatti": [],
     "sottotitoli": ["Così la pressione", "è *uguale* sui due lati,", "e quella lastra *riposa*."],
     "immagini": [
      {
       "id": "I11",
       "parola": "uguale",
       "volta": 1,
       "parte": "finestrino.aria.intercapedine",
       "evento": "spinge",
       "argomenti": {"su": "lastra.mezzo", "contro": "aria.dentro"},
       "prima": "nessuna freccia",
       "dopo": "frecce uguali sui due lati",
       "taglio": "frase",
       "vista": {"piano": "sezione", "ambiente": "vuoto", "lato": "fianco", "mossa": "gira"},
       "nascondi": ["finestrino.lastra.graffi"],
       "insieme": [],
       "etichette": [],
       "misura": null
      },
      {
       "id": "I12",
       "parola": "riposa",
       "volta": 1,
       "parte": "finestrino.lastra.mezzo",
       "evento": "scarica",
       "argomenti": {},
       "prima": "accesa dallo sforzo",
       "dopo": "torna grigia: riposa",
       "taglio": "no",
       "vista": {"piano": "sezione", "ambiente": "vuoto", "lato": "fianco", "mossa": "gira"},
       "nascondi": ["finestrino.lastra.graffi"],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    }
   ]
  },
  {
   "id": "A4",
   "causa": "lo sforzo va tutto alla lastra esterna, quella di mezzo è la riserva",
   "continua": true,
   "stato": {},
   "frasi": [
    {
     "id": "F8",
     "testo": "Tutta la spinta arriva sull'ultima, quella esterna.",
     "detto": "Tutta la spinta arriva sull'ultima, quella esterna.",
     "fatti": [],
     "sottotitoli": ["Tutta la *spinta*", "arriva sull'ultima,", "quella *esterna*."],
     "immagini": [
      {
       "id": "I13",
       "parola": "spinta",
       "volta": 1,
       "parte": "finestrino.lastra.esterna",
       "evento": "carica",
       "argomenti": {"sforzo": 1, "piega": true},
       "prima": "dritta e grigia",
       "dopo": "accesa e piegata in fuori",
       "taglio": "frase",
       "vista": {"piano": "sezione", "ambiente": "vuoto", "lato": "fianco", "mossa": "esce"},
       "nascondi": ["finestrino.lastra.graffi"],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    },
    {
     "id": "F9",
     "testo": "E se si rompe? Quella di mezzo è lì, pronta a reggere.",
     "detto": "E se si rompe? Quella di mezzo è lì, pronta a reggere.",
     "fatti": [],
     "sottotitoli": ["E se si *rompe*?", "Quella di mezzo è lì,", "*pronta* a reggere."],
     "immagini": [
      {
       "id": "I14",
       "parola": "rompe",
       "volta": 1,
       "parte": "finestrino.lastra.esterna",
       "evento": "incrina",
       "argomenti": {},
       "prima": "lastra intera",
       "dopo": "crepa da parte a parte",
       "taglio": "frase",
       "vista": {"piano": "intero", "ambiente": "vuoto", "lato": "dietro", "mossa": "entra"},
       "nascondi": ["finestrino.lastra.graffi"],
       "insieme": [],
       "etichette": [],
       "misura": null
      },
      {
       "id": "I15",
       "parola": "mezzo",
       "volta": 1,
       "parte": "finestrino.lastra.mezzo",
       "evento": "carica",
       "argomenti": {"sforzo": 1, "piega": true},
       "prima": "l'esterna si apre",
       "dopo": "quella di mezzo prende la spinta",
       "taglio": "parola",
       "taglio_parola": "Quella",
       "vista": {"piano": "sezione", "ambiente": "vuoto", "lato": "fianco", "mossa": "entra"},
       "nascondi": ["finestrino.lastra.graffi"],
       "insieme": [{"parte": "finestrino.lastra.esterna", "evento": "cede", "argomenti": {}, "quando": "taglio"}],
       "etichette": [{"ancora": "finestrino.lastra.mezzo", "testo": "riserva"}],
       "misura": null
      }
     ]
    }
   ]
  },
  {
   "id": "A5",
   "causa": "quel foro tiene a riposo la riserva, e il vetro resta limpido",
   "continua": false,
   "stato": {"finestrino": {"appannamento": 1}},
   "frasi": [
    {
     "id": "F10",
     "testo": "Dal buco esce anche l'umidità, così il vetro si appanna meno.",
     "detto": "Dal buco esce anche l'umidità, così il vetro si appanna meno.",
     "fatti": [],
     "sottotitoli": ["Dal buco esce", "anche l'*umidità*,", "così il vetro", "si appanna meno."],
     "immagini": [
      {
       "id": "I16",
       "parola": "esce",
       "volta": 1,
       "parte": "finestrino.appannamento",
       "evento": "asciuga",
       "argomenti": {},
       "prima": "vetro appannato",
       "dopo": "si rivedono le nuvole",
       "taglio": "frase",
       "vista": {"piano": "medio", "ambiente": "luogo", "lato": "tre_quarti", "mossa": "esce"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    },
    {
     "id": "F11",
     "testo": "Ecco a cosa serve quel buco: tiene a riposo la lastra di riserva.",
     "detto": "Ecco a cosa serve quel buco: tiene a riposo la lastra di riserva.",
     "fatti": [],
     "sottotitoli": ["Ecco a cosa serve", "quel *buco*:", "tiene a riposo", "la lastra di *riserva*."],
     "immagini": [
      {
       "id": "I17",
       "parola": "serve",
       "volta": 1,
       "parte": "finestrino.insieme",
       "evento": "chiude",
       "argomenti": {},
       "prima": "lastre staccate",
       "dopo": "di nuovo un finestrino",
       "taglio": "frase",
       "vista": {"piano": "esploso", "ambiente": "vuoto", "lato": "tre_quarti", "mossa": "gira"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      },
      {
       "id": "I18",
       "parola": "riserva",
       "volta": 1,
       "parte": "finestrino.insieme",
       "evento": "allontana",
       "argomenti": {},
       "prima": "il foro enorme",
       "dopo": "la prima inquadratura",
       "taglio": "parola",
       "taglio_parola": "tiene",
       "vista": {"piano": "intero", "ambiente": "luogo", "lato": "tre_quarti", "mossa": "esce"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    }
   ]
  }
 ]
}
```
`tempi.json`
```json
{
 "versione": 1,
 "scena": "finestrino-001",
 "origine": "misurati",
 "durata": 40.554,
 "frasi": [
  {
   "id": "F1",
   "inizio": 0.06,
   "fine": 2.248,
   "parole": [
    ["Perché", 0.06, 0.36],
    ["il", 0.36, 0.5],
    ["finestrino", 0.5, 1.06],
    ["dell'", 1.06, 1.22],
    ["aereo", 1.22, 1.64],
    ["ha", 1.64, 1.66],
    ["un", 1.66, 1.74],
    ["buco?", 1.74, 2.1]
   ]
  },
  {
   "id": "F2",
   "inizio": 2.668,
   "fine": 6.105,
   "parole": [
    ["Non", 2.668, 2.868],
    ["è", 2.868, 3.008],
    ["un", 3.008, 3.128],
    ["vetro", 3.128, 3.408],
    ["solo:", 3.408, 3.768],
    ["sono", 4.048, 4.228],
    ["tre", 4.228, 4.428],
    ["lastre,", 4.428, 4.948],
    ["una", 4.948, 5.108],
    ["dietro", 5.108, 5.488],
    ["l'", 5.488, 5.608],
    ["altra.", 5.608, 5.868]
   ]
  },
  {
   "id": "F3",
   "inizio": 6.425,
   "fine": 8.927,
   "parole": [
    ["Quella", 6.425, 6.625],
    ["che", 6.625, 6.765],
    ["tocchi", 6.765, 7.105],
    ["tu", 7.105, 7.245],
    ["serve", 7.245, 7.525],
    ["solo", 7.525, 7.845],
    ["contro", 7.845, 8.205],
    ["i", 8.205, 8.365],
    ["graffi.", 8.365, 8.865]
   ]
  },
  {
   "id": "F4",
   "inizio": 9.287,
   "fine": 12.474,
   "parole": [
    ["Ma", 9.287, 9.447],
    ["lassù", 9.447, 9.767],
    ["la", 9.767, 9.847],
    ["cabina", 9.847, 10.227],
    ["è", 10.227, 10.267],
    ["piena", 10.267, 10.567],
    ["d'", 10.567, 10.587],
    ["aria,", 10.587, 10.867],
    ["e", 10.867, 11.187],
    ["fuori", 11.187, 11.507],
    ["ce", 11.507, 11.627],
    ["n'", 11.627, 11.707],
    ["è", 11.707, 11.767],
    ["molta", 11.767, 11.967],
    ["meno.", 11.967, 12.267]
   ]
  },
  {
   "id": "F5",
   "inizio": 12.814,
   "fine": 16.459,
   "parole": [
    ["Quell'", 12.814, 13.014],
    ["aria", 13.014, 13.094],
    ["spinge:", 13.094, 13.634],
    ["più", 13.634, 13.994],
    ["di", 13.994, 14.134],
    ["mezzo", 14.134, 14.454],
    ["chilo", 14.454, 14.834],
    ["su", 14.834, 15.014],
    ["ogni", 15.014, 15.194],
    ["centimetro", 15.194, 15.774],
    ["quadrato.", 15.774, 16.314]
   ]
  },
  {
   "id": "F6",
   "inizio": 16.879,
   "fine": 20.432,
   "parole": [
    ["Il", 16.879, 17.039],
    ["buco", 17.039, 17.359],
    ["sta", 17.359, 17.499],
    ["nella", 17.499, 17.719],
    ["lastra", 17.719, 18.139],
    ["di", 18.139, 18.239],
    ["mezzo,", 18.239, 18.719],
    ["e", 18.719, 19.059],
    ["lascia", 19.059, 19.399],
    ["passare", 19.399, 19.899],
    ["l'", 19.899, 20.039],
    ["aria.", 20.039, 20.199]
   ]
  },
  {
   "id": "F7",
   "inizio": 20.852,
   "fine": 24.387,
   "parole": [
    ["Così", 20.852, 21.092],
    ["la", 21.092, 21.172],
    ["pressione", 21.172, 21.692],
    ["è", 21.692, 21.772],
    ["uguale", 21.772, 22.112],
    ["sui", 22.112, 22.312],
    ["due", 22.312, 22.412],
    ["lati,", 22.412, 22.932],
    ["e", 22.932, 23.112],
    ["quella", 23.112, 23.332],
    ["lastra", 23.332, 23.752],
    ["riposa.", 23.752, 24.232]
   ]
  },
  {
   "id": "F8",
   "inizio": 24.787,
   "fine": 27.579,
   "parole": [
    ["Tutta", 24.787, 25.107],
    ["la", 25.107, 25.187],
    ["spinta", 25.187, 25.587],
    ["arriva", 25.587, 25.967],
    ["sull'", 25.967, 26.267],
    ["ultima,", 26.267, 26.647],
    ["quella", 26.647, 26.867],
    ["esterna.", 26.867, 27.447]
   ]
  },
  {
   "id": "F9",
   "inizio": 28.068,
   "fine": 31.487,
   "parole": [
    ["E", 28.068, 28.188],
    ["se", 28.188, 28.308],
    ["si", 28.308, 28.468],
    ["rompe?", 28.468, 28.968],
    ["Quella", 29.308, 29.548],
    ["di", 29.548, 29.728],
    ["mezzo", 29.728, 30.068],
    ["è", 30.068, 30.168],
    ["lì,", 30.168, 30.488],
    ["pronta", 30.708, 30.928],
    ["a", 30.928, 31.048],
    ["reggere.", 31.048, 31.368]
   ]
  },
  {
   "id": "F10",
   "inizio": 31.907,
   "fine": 35.059,
   "parole": [
    ["Dal", 31.907, 32.067],
    ["buco", 32.067, 32.347],
    ["esce", 32.347, 32.607],
    ["anche", 32.607, 32.727],
    ["l'", 32.727, 32.867],
    ["umidità,", 32.867, 33.327],
    ["così", 33.587, 33.747],
    ["il", 33.747, 33.907],
    ["vetro", 33.907, 34.207],
    ["si", 34.207, 34.327],
    ["appanna", 34.327, 34.607],
    ["meno.", 34.607, 34.867]
   ]
  },
  {
   "id": "F11",
   "inizio": 35.479,
   "fine": 39.804,
   "parole": [
    ["Ecco", 35.479, 35.719],
    ["a", 35.719, 35.779],
    ["cosa", 35.779, 35.959],
    ["serve", 35.959, 36.379],
    ["quel", 36.379, 36.619],
    ["buco:", 36.619, 37.099],
    ["tiene", 37.399, 37.759],
    ["a", 37.759, 37.859],
    ["riposo", 37.859, 38.339],
    ["la", 38.339, 38.499],
    ["lastra", 38.499, 38.979],
    ["di", 38.979, 39.059],
    ["riserva.", 39.059, 39.699]
   ]
  }
 ]
}
```

### 10.2 Perche' il ghiaccio galleggia
Diverso in tutto: salto di scala, ciano, luce fredda, ritmo calmo, altri costruttori, camera spesso ferma. Tempi stimati (`stima`), non misurati.

`scena.json`
```json
{
 "versione": 1,
 "id": "ghiaccio-001",
 "catalogo": "0f0bdffda572fba3",
 "formato": "verticale",
 "lingua": "it",
 "seme": 907,
 "domanda": "Perché il ghiaccio galleggia?",
 "risposta": "Gelando, l'acqua si allarga e diventa più leggera",
 "struttura": "salto_di_scala",
 "aspetto": {"tinta": "ciano", "luce": "studio_freddo", "ritmo": "calmo"},
 "fatti": [
  {
   "id": "S1",
   "origine": "fonte",
   "soggetto": "ghiaccio",
   "proprieta": "densità",
   "valore": 916.7,
   "unita": "kg/m³",
   "decimali": 0,
   "condizione": "0 °C, 1 atmosfera",
   "citazione": "",
   "sito": "https://en.wikipedia.org/wiki/Properties_of_water",
   "verifica": "da_riaprire"
  },
  {
   "id": "S2",
   "origine": "fonte",
   "soggetto": "acqua liquida",
   "proprieta": "densità",
   "valore": 999.8,
   "unita": "kg/m³",
   "decimali": 0,
   "condizione": "0 °C, 1 atmosfera",
   "citazione": "",
   "sito": "https://en.wikipedia.org/wiki/Properties_of_water",
   "verifica": "da_riaprire"
  },
  {
   "id": "S3",
   "origine": "calcolo",
   "soggetto": "ghiaccio",
   "proprieta": "densità rispetto all'acqua",
   "valore": 0.9169,
   "unita": "",
   "decimali": 2,
   "conto": "rapporto",
   "da": ["S1", "S2"]
  },
  {
   "id": "S4",
   "origine": "calcolo",
   "soggetto": "ghiaccio che galleggia",
   "proprieta": "parte fuori dall'acqua",
   "valore": 8.31,
   "unita": "%",
   "decimali": 0,
   "conto": "complemento",
   "da": ["S3"]
  },
  {
   "id": "S5",
   "origine": "calcolo",
   "soggetto": "acqua che gela",
   "proprieta": "aumento di volume",
   "valore": 9.07,
   "unita": "%",
   "decimali": 0,
   "conto": "aumento",
   "da": ["S2", "S1"]
  }
 ],
 "soggetti": {
  "vasca": {"costruttore": "vasca", "parametri": {"oggetto": "ghiaccio", "densita_relativa": {"fatto": "S3"}}},
  "molecole": {"costruttore": "molecole", "parametri": {"sostanza": "acqua", "stato": "liquido"}}
 },
 "atti": [
  {
   "id": "A1",
   "causa": "il ghiaccio è acqua, eppure non affonda",
   "continua": false,
   "stato": {"vasca": {"immerso": 0}},
   "frasi": [
    {
     "id": "F1",
     "testo": "Perché il ghiaccio galleggia?",
     "detto": "Perché il ghiaccio galleggia?",
     "fatti": [],
     "sottotitoli": ["Perché il ghiaccio", "*galleggia*?"],
     "immagini": [
      {
       "id": "I1",
       "parola": "galleggia",
       "volta": 1,
       "parte": "vasca.oggetto",
       "evento": "immerge",
       "argomenti": {},
       "prima": "il cubo è sospeso sopra l'acqua",
       "dopo": "entra, risale e resta a galla",
       "taglio": "frase",
       "vista": {"piano": "intero", "ambiente": "vuoto", "lato": "davanti", "mossa": "ferma"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    },
    {
     "id": "F2",
     "testo": "È acqua anche lui, eppure non affonda.",
     "detto": "È acqua anche lui, eppure non affonda.",
     "fatti": [],
     "sottotitoli": ["È acqua anche lui,", "eppure *non affonda*."],
     "immagini": [
      {
       "id": "I2",
       "parola": "affonda",
       "volta": 1,
       "parte": "vasca.emersa",
       "evento": "accende",
       "argomenti": {},
       "prima": "un cubo nell'acqua",
       "dopo": "si accende la punta che resta fuori",
       "taglio": "frase",
       "vista": {"piano": "macro", "ambiente": "vuoto", "lato": "basso", "mossa": "scorre"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    }
   ]
  },
  {
   "id": "A2",
   "causa": "gelando le molecole si agganciano in una griglia piena di vuoti",
   "continua": false,
   "stato": {},
   "frasi": [
    {
     "id": "F3",
     "testo": "Il segreto è nelle sue molecole.",
     "detto": "Il segreto è nelle sue molecole.",
     "fatti": [],
     "sottotitoli": ["Il segreto è", "nelle sue *molecole*."],
     "immagini": [
      {
       "id": "I3",
       "parola": "molecole",
       "volta": 1,
       "parte": "molecole.tutte",
       "evento": "zoom_scala",
       "argomenti": {"da": "vasca.oggetto"},
       "prima": "il cubo grande",
       "dopo": "le molecole una per una",
       "taglio": "no",
       "vista": {"piano": "medio", "ambiente": "vuoto", "lato": "tre_quarti", "mossa": "entra"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    },
    {
     "id": "F4",
     "testo": "Da liquide scivolano e stanno strette.",
     "detto": "Da liquide scivolano e stanno strette.",
     "fatti": [],
     "sottotitoli": ["Da liquide *scivolano*", "e stanno strette."],
     "immagini": [
      {
       "id": "I4",
       "parola": "scivolano",
       "volta": 1,
       "parte": "molecole.tutte",
       "evento": "scorre",
       "argomenti": {},
       "prima": "molecole vicine",
       "dopo": "scorrono una sull'altra",
       "taglio": "no",
       "vista": {"piano": "medio", "ambiente": "vuoto", "lato": "tre_quarti", "mossa": "gira"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    },
    {
     "id": "F5",
     "testo": "Quando gelano, si agganciano in una griglia piena di vuoti.",
     "detto": "Quando gelano, si agganciano in una griglia piena di vuoti.",
     "fatti": [],
     "sottotitoli": ["Quando gelano,", "si agganciano in una *griglia*", "piena di *vuoti*."],
     "immagini": [
      {
       "id": "I5",
       "parola": "griglia",
       "volta": 1,
       "parte": "molecole.tutte",
       "evento": "trasforma",
       "argomenti": {"in": "solido"},
       "prima": "ammassate e in disordine",
       "dopo": "una griglia ordinata",
       "taglio": "frase",
       "vista": {"piano": "medio", "ambiente": "vuoto", "lato": "davanti", "mossa": "ferma"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      },
      {
       "id": "I6",
       "parola": "vuoti",
       "volta": 1,
       "parte": "molecole.vuoti",
       "evento": "accende",
       "argomenti": {},
       "prima": "buchi che non si notano",
       "dopo": "i buchi si accendono",
       "taglio": "parola",
       "vista": {"piano": "macro", "ambiente": "vuoto", "lato": "davanti", "mossa": "entra"},
       "nascondi": [],
       "insieme": [],
       "etichette": [{"ancora": "molecole.vuoti", "testo": "vuoto"}],
       "misura": null
      }
     ]
    }
   ]
  },
  {
   "id": "A3",
   "causa": "le stesse molecole occupano più spazio, quindi pesano meno a parità di volume",
   "continua": true,
   "stato": {},
   "frasi": [
    {
     "id": "F6",
     "testo": "Le molecole sono le stesse, ma lo spazio cresce.",
     "detto": "Le molecole sono le stesse, ma lo spazio cresce.",
     "fatti": ["S5"],
     "sottotitoli": ["Le molecole sono le stesse,", "ma lo *spazio* cresce."],
     "immagini": [
      {
       "id": "I7",
       "parola": "spazio",
       "volta": 1,
       "parte": "molecole.tutte",
       "evento": "confronta",
       "argomenti": {"con": "liquido"},
       "prima": "la griglia da sola",
       "dopo": "accanto al liquido è più grande",
       "taglio": "frase",
       "vista": {"piano": "medio", "ambiente": "vuoto", "lato": "alto", "mossa": "esce"},
       "nascondi": [],
       "insieme": [],
       "etichette": [{"ancora": "molecole.tutte", "fatto": "S5"}],
       "misura": null
      }
     ]
    },
    {
     "id": "F7",
     "testo": "Così, a parità di spazio, il ghiaccio pesa meno.",
     "detto": "Così, a parità di spazio, il ghiaccio pesa meno.",
     "fatti": ["S3"],
     "sottotitoli": ["Così, a parità di spazio,", "il ghiaccio *pesa meno*."],
     "immagini": [
      {
       "id": "I8",
       "parola": "pesa",
       "volta": 1,
       "parte": "molecole.scatola",
       "evento": "conta",
       "argomenti": {"confronto": "solido_liquido"},
       "prima": "due scatole uguali, vuote",
       "dopo": "in quella del ghiaccio ne entrano meno",
       "taglio": "frase",
       "vista": {"piano": "medio", "ambiente": "vuoto", "lato": "davanti", "mossa": "ferma"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    }
   ]
  },
  {
   "id": "A4",
   "causa": "l'acqua lo spinge su finché ne resta fuori una punta",
   "continua": false,
   "stato": {},
   "frasi": [
    {
     "id": "F8",
     "testo": "L'acqua lo spinge su, e ne resta fuori meno di un decimo.",
     "detto": "L'acqua lo spinge su, e ne resta fuori meno di un decimo.",
     "fatti": ["S4"],
     "sottotitoli": ["L'acqua lo *spinge* su,", "e ne resta *fuori*", "meno di un decimo."],
     "immagini": [
      {
       "id": "I9",
       "parola": "spinge",
       "volta": 1,
       "parte": "vasca.acqua",
       "evento": "spinge",
       "argomenti": {"su": "oggetto"},
       "prima": "il cubo è tutto sotto",
       "dopo": "l'acqua lo solleva",
       "taglio": "frase",
       "vista": {"piano": "sezione", "ambiente": "vuoto", "lato": "fianco", "mossa": "ferma"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      },
      {
       "id": "I10",
       "parola": "fuori",
       "volta": 1,
       "parte": "vasca.emersa",
       "evento": "confronta",
       "argomenti": {"con": "oggetto"},
       "prima": "un cubo solo",
       "dopo": "la punta fuori contro tutto il resto",
       "taglio": "no",
       "vista": {"piano": "sezione", "ambiente": "vuoto", "lato": "fianco", "mossa": "entra"},
       "nascondi": [],
       "insieme": [],
       "etichette": [{"ancora": "vasca.emersa", "fatto": "S4"}],
       "misura": null
      }
     ]
    },
    {
     "id": "F9",
     "testo": "Ecco perché resta a galla: gelando, si allarga.",
     "detto": "Ecco perché resta a galla: gelando, si allarga.",
     "fatti": [],
     "sottotitoli": ["Ecco perché resta a galla:", "gelando, si *allarga*."],
     "immagini": [
      {
       "id": "I11",
       "parola": "allarga",
       "volta": 1,
       "parte": "vasca.oggetto",
       "evento": "allontana",
       "argomenti": {},
       "prima": "il cubo da vicino",
       "dopo": "la vasca intera, come all'inizio",
       "taglio": "frase",
       "vista": {"piano": "intero", "ambiente": "vuoto", "lato": "davanti", "mossa": "esce"},
       "nascondi": [],
       "insieme": [],
       "etichette": [],
       "misura": null
      }
     ]
    }
   ]
  }
 ]
}
```
`tempi.json`
```json
{
 "versione": 1,
 "scena": "ghiaccio-001",
 "origine": "stima",
 "durata": 28.572,
 "frasi": [
  {"id": "F1", "inizio": 0.06, "fine": 1.81, "parole": [["Perché", 0.06, 0.482], ["il", 0.482, 0.656], ["ghiaccio", 0.656, 1.202], ["galleggia?", 1.202, 1.81]]},
  {
   "id": "F2",
   "inizio": 2.23,
   "fine": 4.62,
   "parole": [["È", 2.23, 2.342], ["acqua", 2.342, 2.702], ["anche", 2.702, 3.062], ["lui,", 3.062, 3.298], ["eppure", 3.478, 3.9], ["non", 3.9, 4.136], ["affonda.", 4.136, 4.62]]
  },
  {
   "id": "F3",
   "inizio": 5.04,
   "fine": 6.952,
   "parole": [["Il", 5.04, 5.214], ["segreto", 5.214, 5.698], ["è", 5.698, 5.81], ["nelle", 5.81, 6.17], ["sue", 6.17, 6.406], ["molecole.", 6.406, 6.952]]
  },
  {
   "id": "F4",
   "inizio": 7.372,
   "fine": 9.656,
   "parole": [["Da", 7.372, 7.546], ["liquide", 7.546, 8.03], ["scivolano", 8.03, 8.638], ["e", 8.638, 8.75], ["stanno", 8.75, 9.172], ["strette.", 9.172, 9.656]]
  },
  {
   "id": "F5",
   "inizio": 10.076,
   "fine": 13.732,
   "parole": [
    ["Quando", 10.076, 10.498],
    ["gelano,", 10.498, 10.92],
    ["si", 11.1, 11.274],
    ["agganciano", 11.274, 11.944],
    ["in", 11.944, 12.118],
    ["una", 12.118, 12.354],
    ["griglia", 12.354, 12.838],
    ["piena", 12.838, 13.198],
    ["di", 13.198, 13.372],
    ["vuoti.", 13.372, 13.732]
   ]
  },
  {
   "id": "F6",
   "inizio": 14.152,
   "fine": 17.138,
   "parole": [
    ["Le", 14.152, 14.326],
    ["molecole", 14.326, 14.872],
    ["sono", 14.872, 15.17],
    ["le", 15.17, 15.344],
    ["stesse,", 15.344, 15.766],
    ["ma", 15.946, 16.12],
    ["lo", 16.12, 16.294],
    ["spazio", 16.294, 16.716],
    ["cresce.", 16.716, 17.138]
   ]
  },
  {
   "id": "F7",
   "inizio": 17.558,
   "fine": 20.662,
   "parole": [
    ["Così,", 17.558, 17.856],
    ["a", 18.036, 18.148],
    ["parità", 18.148, 18.57],
    ["di", 18.57, 18.744],
    ["spazio,", 18.744, 19.166],
    ["il", 19.346, 19.52],
    ["ghiaccio", 19.52, 20.066],
    ["pesa", 20.066, 20.364],
    ["meno.", 20.364, 20.662]
   ]
  },
  {
   "id": "F8",
   "inizio": 21.082,
   "fine": 24.578,
   "parole": [
    ["L'", 21.082, 21.194],
    ["acqua", 21.194, 21.554],
    ["lo", 21.554, 21.728],
    ["spinge", 21.728, 22.15],
    ["su,", 22.15, 22.324],
    ["e", 22.504, 22.616],
    ["ne", 22.616, 22.79],
    ["resta", 22.79, 23.15],
    ["fuori", 23.15, 23.51],
    ["meno", 23.51, 23.808],
    ["di", 23.808, 23.982],
    ["un", 23.982, 24.156],
    ["decimo.", 24.156, 24.578]
   ]
  },
  {
   "id": "F9",
   "inizio": 24.998,
   "fine": 28.052,
   "parole": [
    ["Ecco", 24.998, 25.296],
    ["perché", 25.296, 25.718],
    ["resta", 25.718, 26.078],
    ["a", 26.078, 26.19],
    ["galla:", 26.19, 26.55],
    ["gelando,", 26.73, 27.214],
    ["si", 27.394, 27.568],
    ["allarga.", 27.568, 28.052]
   ]
  }
 ]
}
```

