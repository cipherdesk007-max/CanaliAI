# Regole e appunti per le fasi 2, 3 e 4 (29/12). Solo appunti: niente e' cominciato

## Fase 2, dati
1. Prima di tutto i copioni approvati o corretti dall'utente: formato e controlli in `utente.py`. Il progetto e' pubblico, quindi quei file stanno fuori dal repository e il programma si rifiuta di leggerli o scriverli dentro. L'app deve ancora saperli esportare cosi'. Oggi `RaccoltaEsempi.swift` salva scena e tempi, non il testo di prima, la catena o il consenso.
2. Le domande d'esame non entrano mai. `controlla_esami.py` esce con errore se ne trova una; `monta` lo fa da solo e in quel caso cancella i dati. L'esame da 280 qui non c'e': chi ce l'ha lancia `python controlla_esami.py --altri ESAME280.txt dati/v2/train.jsonl dati/v2/dev.jsonl`.
3. Il controllo vede parole uguali o quasi uguali; non vede una domanda d'esame rifatta con parole tutte diverse.

## Fase 3, dove si addestra (da fare)
- Quaderno Colab diviso in sessioni che ripartono dall'ultimo salvataggio (pesi dell'adattatore, stato dell'ottimizzatore, passo, ordine degli esempi: gli stessi di `ripresa.pt` in `allena.py`).
- Lo stesso addestramento per un Mac M3: stessi dati, stessi numeri, stesso formato finale. Da misurare prima la memoria.

## Fase 4, quando esce la 2.0 (proposta da approvare PRIMA della gara)
Regola del proprietario: esce solo se batte la base in P5 e non perde nell'esame da 280, con una differenza che non puo' essere un caso.
- P5, 90 temi, due lettori alla cieca, i criteri gia' scritti di `p5_esito.py`: devono valere tutti e quattro, e in piu' i falsi devono calare davvero (limite alto al 95% sotto zero).
- Esame da 280, stessi casi per tutti e due: McNemar sui casi giusti e sbagliati. "Non perde" = limite basso al 95% (una coda) della differenza almeno -3 punti, e nessuna parte dell'esame peggiore con p < 0,05.
- Una gara sola per candidata. Se se ne provano altre, si dice quante, e la soglia p < 0,05 si divide per quel numero.
- P5 non e' piu' un esame vergine: i difetti visti li' hanno guidato i dati nuovi. P6 e P6b, mai usati, si riportano accanto; se dicono il contrario di P5 la 2.0 non esce.

## T4 contro la macchina di qui: come si decide (scritto il 29/12 alle 18:13 UTC, prima di vedere i risultati della T4)
1. Velocita': temi lavorati all'ora in `temi.jsonl` e `paragrafi.jsonl`, dal primo all'ultimo, senza la preparazione. In un'ora i copioni sono pochi, i temi di piu': la velocita' si misura sui temi.
2. Resa: copioni che passano i controlli E la lettura uno per uno, sul totale dei temi, contando insieme le due macchine (stesso maestro, stessi controlli). Se la T4 da sola ha una resa molto diversa si cerca il motivo prima di usarla.
3. Copioni buoni all'ora = velocita' per resa. Qui, con il controllo anticipato, circa 2 l'ora (7 buoni in 3,4 ore).
4. Ore che mancano = (300 - buoni) / (buoni all'ora di T4 e qui insieme):
   - almeno 12 l'ora sulla T4: si va a 300 come chiesto, con sessioni piu' lunghe (ORE 9);
   - da 5 a 12: 300 si puo', ma in piu' giorni; si dice quanti e decide il proprietario;
   - meno di 5: la T4 gratuita non basta; si propone un numero piu' basso, mai controlli piu' larghi.
La gratuita di Colab puo' fermarsi quando vuole: le ore si contano come ore di scheda, non come giorni promessi.

## Prima prova sulla T4 (29/12)
Un'ora di lavoro: 494 voci guardate, 129 temi, 37 copioni accettati (qui circa 3 l'ora). La lettura uno per uno e' in corso; la soglia di 12 buoni l'ora chiede che ne reggano almeno 12 su 37, tolti anche gli uguali agli esami e quelli nati da un brano gia' usato.

## Metro unico per dire "buono" (29/12 sera)
Due letture con metri diversi: la mia ne teneva 16 su 25, quella separata 5 su 37 ("nel dubbio no"). Vale la seconda. Un copione e' buono solo se si risponde SI a tutte:
1. ogni frase dice quello che dice la fonte, con la stessa prudenza ("si ipotizza" non diventa certo) e senza assoluti aggiunti (sempre, solo, esclusivamente, perfettamente);
2. la domanda ha la risposta intera, nell'ordine giusto, e niente che parli d'altro;
3. nessuna idea ridetta nel corpo (la frase finale puo' riassumere);
4. le parole che la gente non conosce sono spiegate, o non ci sono;
5. italiano naturale da dire a voce, frasi legate;
6. una persona qualunque lo ascolterebbe volentieri.
Nel dubbio, no. Un errore della fonte conta come errore. Le prime due righe pesano di piu': un copione falso non si corregge, si toglie.
Riletti con questo metro i miei 16: ne restano 7 (timpani, stelle lente, muco, Atacama, cenere, brezza, carne). Con i 5 della T4, tolto il doppione sulla carne: 11 su 300.
`metro.py` controlla da solo i punti 1 e 4: sui copioni gia' letti segna 31 dei 53 bocciati e 5 degli 11 buoni, che vengono riscritti, non buttati.

## FERMO, 30 dicembre, per decisione dell'utente
Decisione riferita dalla sessione principale alle 04:43 UTC: ci si ferma sull'app e quindi anche sulla 2.0 per il telefono (arriva un Mac nuovo, con un'AI piu' grande). Maestro e produzione spenti; nessun addestramento e' mai partito per il primo passo. **Non si riavvia niente senza un nuovo ordine.**

**Dove siamo** (passo 1: Riparatore e Controllore; un lettore solo, non alla cieca)

| | approvati | scartati | da leggere | validi dopo i controlli | servono |
|---|---|---|---|---|---|
| Riparatore | 52 | 16 | 7 | 51 | 100 |
| Controllore, false | 172 | 109 | 44 | 154 | 120 |
| Controllore, vere | 368 | 34 | 55 | 316 | 80 |

"Validi dopo i controlli" e' contato sugli approvati, PRIMA del confronto sul senso con le domande d'esame, che manca per 192 temi su 211: puo' ancora scendere. Temi passati al maestro: 266 su 493. Per gli altri 227 servono circa 4 ore e mezza su una macchina come questa (72 secondi a tema); le riparazioni arriverebbero intorno a 100, al limite: possono non bastare.

**Da decidere prima di addestrare**: le vere sono il doppio delle false; usarle tutte puo' spingere il Controllore ad approvare troppo. `monta` oggi le mette tutte: va limitato il loro numero (non ancora scritto).

**Se il modello cambia** (AI piu' grande sul Mac): misurare prima gli errori della base nuova. Riparatore e Controllore sono stati scelti perche' li' sbagliava la 4B; un modello piu' grande puo' sbagliare altrove.

**Che cosa e' salvato qui**: `dati/v2/locale/` (tutti i temi e gli esempi grezzi), `dati/v2/passo1/letti.json` (le letture), `dati/v2/grezzi/`. **Fuori dal progetto**, da rifare se la macchina sparisce: il maestro (GGUF, 13,7 GB, indirizzo e impronta in `colab.py`), llama.cpp (versione in `colab.py`), Wikipedia italiana (indirizzo in `colab.py`), le richieste dell'esame da 280 in un file di testo, una per riga (le ha la sessione dell'esame; non vanno messe qui).

**Come si riparte** (solo dopo un nuovo ordine)
1. `mkdir -p $CART`, poi copiare li' `dati/v2/grezzi/*` e dopo `dati/v2/locale/*`; `quesiti_locali.json` va chiamato `quesiti.json`.
2. Accendere il maestro (`dati/v2/locale/avvia_maestro.sh`, percorsi da adattare), aspettare che `/health` risponda.
3. `ORE=11 RIP=120 python filone.py 8101 passi`: riprende dai temi non fatti.
4. `python passo1.py leggere rip no`, leggere TUTTO, `python passo1.py segna ...`; delle vere basta arrivare a 80 valide.
5. `python passo1.py temi`, `python filone.py 8101 doppioni_passo1`, `E280=FILE python passo1.py monta`. Se si rifiuta, mancano esempi: non si abbassa la soglia.
6. Solo dopo: i due lettori umani, poi il quaderno Colab (mai provato su una T4).

## Primo passo della 2.0: solo Riparatore e Controllore (scritto il 29/12, prima dei dati e dell'addestramento)
Perche' solo questi due: sono gli unici passi dell'uso dell'app dove la base sbaglia abbastanza da poter dimostrare un miglioramento (Riparatore 28 su 41, Controllore 77 su 86). Chat e porta non entrano: niente da dimostrare, e i casi delicati si tengono nel codice dell'app.
- **Dati**: Riparatore 100, Controllore 120 false e 80 vere, un decimo da parte su domande diverse. Tutti dal maestro aperto; via le false assurde. Prima di addestrare si leggono TUTTE le riparazioni e almeno 50 righe del Controllore: al massimo 2 errori su 50.
- **I dati hanno un solo lettore, non alla cieca** (30/12): lette finora 52 riparazioni buone e 16 scartate, 172 frasi false buone e 109 scartate, 368 vere buone e 34 scartate. **La seconda lettura alla cieca manca**: il tentativo del 30/12 e' stato fermato dai controlli di sicurezza prima di dare un giudizio e non e' stato ripetuto. L'utente ha dato l'ok all'addestramento il 30/12 (riferito dalla sessione principale): si monta e si addestra solo alle soglie scritte sopra, contate DOPO i controlli. `passo1.py monta` si rifiuta sotto le soglie, con esempi non letti o con temi non confrontati con le domande d'esame; toglie anche i motivi tagliati a meta', le frasi vere ricopiate dalla fonte e chi somiglia a un esame, compreso quello da 280. Prova del 30/12: 156 esempi, 0 trovati contro 1372 domande.
- **Esame**: P6b, gia' congelato. **Esce solo se** il Riparatore migliora per tutti e due i lettori alla cieca (p < 0,05), il Controllore non approva piu' false della base e approva al massimo 2 vere in meno, gli altri criteri "non peggio" di P6 reggono, e l'esame da 280 non si perde. Altrimenti resta l'AI di oggi e si scrive com'e' andata.
- **Probabilita' di dimostrarlo**, simulata, un lettore solo: se corregge il 60% degli errori della base e ne guasta il 2%, 71%; se ne corregge il 40%, 28%.
- Chi fa i dati ha letto le risposte della base su P6b il 29/12: nessun caso di quell'esame puo' entrare o ispirare i dati.
- **Lettori dell'esame**: due persone, non modelli (30/12). `foglio.py fai` crea dalle risposte della base e del modello nuovo un foglio da telefono per ciascuna, con ordini diversi, e la chiave a parte; `foglio.py conta` applica la regola di P6b. Al massimo 41 casi, circa 20-30 minuti a testa (stima, mai cronometrata). Provato solo con risposte finte. Chi legge non deve vedere prima i casi ne' la chiave.
- **Ancora scoperto**: gli altri criteri "non peggio" di P6 chiedono due lettori anche per 45 risposte della chat e per i copioni (80 temi, due testi l'uno). Quel foglio non c'e'. Le regole non si toccano: senza quella lettura il modello non esce.
- **Disegno deciso prima dell'addestramento (30/12)**: i pesi nuovi lavorano SOLO nei passi Riparatore e Controllore; autore, spiegatore, porta e chat restano alla base. Quindi un adattatore a parte, non un file fuso. Condizioni, tutte da soddisfare prima di uscire:
  1. **Identita'**: sull'app, dopo aver tolto l'adattatore, le risposte della base sono identiche lettera per lettera a quelle di una base mai toccata (stesse richieste, stesso seme, temperatura 0 e temperature vere), anche dopo piu' cambi di fila. Se non lo sono, chat e porta si rifanno e si rileggono come da regola.
  2. **Telefono**: tempo del cambio, memoria e calore misurati su un iPhone 15 Pro Max durante un copione intero.
  3. **Esame uguale all'uso**: P6 si fa con i pesi nuovi solo in quei due passi.
  4. Regola di uscita e soglie invariate, **copioni compresi**: due lettori umani anche li'.
  Stato: l'app sa gia' togliere e mettere un adattatore senza ricaricare i pesi, ma ne sceglie uno per tutti i passi: la scelta per passo e' codice da scrivere (riferito dalla sessione dell'app). A ogni cambio si rileggono le istruzioni, quindi conviene raggruppare i passi. **Nessuna delle condizioni e' stata provata.**
- Quaderno: `../colab/YT-Manager-AI-2.0-passo1.ipynb`. Spento; senza dati approvati si ferma da solo. **Mai provato su una T4.**
