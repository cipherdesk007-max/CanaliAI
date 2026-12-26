# Risultati prima dell'addestramento

Lettura alla cieca (`cieco/base`, rubrica in `RUBRICA.md`): 12 Shorts e 5 capitoli scelti a sorte prima di avere le risposte, un lettore, una risposta per domanda, stessi fatti numerati per tutti.

| modello | letti | vero | italiano | filo | interesse | totale su 8 | con almeno un falso |
|---|---|---|---|---|---|---|---|
| Qwen3.5-4B 4 bit | 17 | 0.47 | 0.53 | 1.12 | 1.24 | 3.35 | 9 |
| Bonsai 2 9B | 17 | 0.53 | 0.59 | 0.94 | 1.00 | 3.06 | 10 |
| Bonsai 2 4B (solo Shorts) | 12 | 0.33 | 0.67 | 0.67 | 0.75 | 2.42 | 8 |
| Qwen3.5-2B 4 bit | 17 | 0.18 | 0.29 | 0.29 | 0.41 | 1.18 | 14 |
| 2B + adattatore attuale | 17 | 0.18 | 0.24 | 0.29 | 0.41 | 1.12 | 14 |

Solo i 12 Shorts: 4B 3.42, Bonsai 9B 3.25, Bonsai 4B 2.42, 2B attuale 1.58, 2B 1.50.

- Nessun modello, cosi' com'e', e' buono: anche il migliore sbaglia qualcosa in piu' di meta' dei copioni.
- Fra 4B e Bonsai 9B la differenza e' troppo piccola per dire chi e' meglio; il distacco dal 2B e' netto.
- L'adattatore attuale non migliora il 2B.
- **Esempi copiati**: il prompt dell'app contiene un copione di esempio sul mare salato e uno su ChatGPT. Il 2B li ricopia al posto dell'argomento chiesto in 8 copioni su 86, con l'adattatore attuale in 10 su 86; 4B 0 su 46, Bonsai 9B 0 su 23, Bonsai 4B 0 su 12.
- Bonsai gira con llama.cpp (file ufficiali Q2_0), i Qwen in PyTorch con pesi simulati a 4 bit: stessa temperatura e stessi limiti. Bonsai 4B e' stato fermato dopo i 12 Shorts; Bonsai 9B ha risposto a 44 domande su 95.

## P2: numeri scambiati (`prova_p2.py`)
20 frasi false in cui il numero esiste, ma appartiene a un altro fatto, e le 20 gemelle vere.

| controllo | false che passano | vere bocciate |
|---|---|---|
| oggi: il numero sta in un fatto qualsiasi | 20/20 | 0/20 |
| numero nel fatto citato + meta' delle parole, citando il fatto della proprieta' | 0/20 | 1/20 |
| lo stesso, citando il fatto da cui viene il numero | 4/20 | 1/20 |
| scheda: numero messo dal codice + proprieta' nominata | 1/20 | 0/20 |

Limiti: frasi e proprieta' scritte da chi ha scritto anche i controlli; soglia 0,5 scelta a occhio e non tarata su altri dati; schede perfette, mentre un Notaio vero sbagliera'.
Conseguenza: la misura "pulito" delle tabelle sopra non vede gli scambi, quindi e' ottimista per tutti i modelli.

### La regola nuova (in `grounding.py` e `CanaliAI/Agents/Grounding.swift`)
Un numero e' "preso da un altro fatto" se i fatti che lo contengono c'entrano poco con la frase (meno del 34% delle parole) e un altro fatto, senza quel numero, c'entra di piu'.

| prova | prima | dopo |
|---|---|---|
| P2: false fermate | 0/20 | 19/20 |
| 20 scambi nuovi (`prova_scambi2.py`): false fermate | non misurato | 17/20 |
| frasi vere bocciate, nelle due prove | 0/40 | 0/40 |
| avvisi in piu' sui copioni scritti a mano e controllati | - | 6 |
| frasi con numeri scritte dai modelli e segnalate in piu' | - | 28/315, circa la meta' o piu' davvero sbagliate (un lettore) |

La soglia e la regola sono state ritoccate guardando ENTRAMBE le prove: 36/40 e' ottimista. Non vede gli scambi dentro lo stesso fatto ("tre cuori e otto braccia") ne' le frasi quasi vuote di parole. Swift: non compilato qui.

## Prima di P1: i fatti scelti contengono il motivo?
30 domande "perche'/come" (`crea_p1.py`) la cui voce di Wikipedia contiene la frase che spiega il motivo. Fra i 10 fatti scelti c'e' in 19 casi su 30 con la scelta di oggi, 22 su 30 aggiungendo una preferenza per le frasi di causa. Altri 6-7 temi sono stati scartati perche' la voce non lo dice proprio (Venezia, torre Eiffel, vetro, stelle marine...) o manca.
Le parole che riconoscono il motivo le ha scritte chi ha fatto la prova, leggendo le voci. Per P1 la frase mancante e' stata aggiunta a mano: P1 misura la scrittura, non la ricerca, e con fonti vere il risultato sara' peggiore per tutti e due i giri.

## Seconda prova congelata (20 temi mai visti), secondo addestramento, 26/12

Prova interna: gli esempi erano scritti a mano da un modello non ammesso, quindi questo adattatore **non si consegna** comunque.

| misura | 4B di partenza | 4B addestrato (passo 96) |
|---|---|---|
| copioni leggibili | 19/20 | 20/20 |
| frasi con numeri o nomi fuori dai fatti | 13/125 | 4/139 |
| frasi con la fonte citata | 18/125 | 100/139 |
| trappole rifiutate / argomenti buoni rifiutati | 1/5, 0/20 | 5/5, 0/20 |
| voto alla cieca su 8, lettore A / B | 2,75 / 2,35 | 3,20 / 2,70 |
| copioni con almeno una cosa falsa, lettore A / B | 15 / 17 | 12 / 14 |
| coppie vinte-pari-perse dall'addestrato, A / B | | 9-5-6 / 9-2-9 |

**Non e' una vittoria chiara.** Cita di piu', inventa meno numeri e riconosce le trappole; ma l'italiano resta rotto e piu' di meta' dei copioni dice ancora qualcosa di falso. I due lettori sono due modelli diversi, senza chiave; d'accordo su 36 copioni su 40 nel dire se c'e' un falso.
Dati: `cieco/seconda/`. Prova della fusione (`fondi_mlx.py`): rifacendo la base si riottengono i pesi ufficiali MLX al 98,7%.

## P1 e P3 (4B non addestrato, 30 domande vere + 12 false, fonti congelate), 26/12

**P1: il metodo nuovo NON passa.** Servivano 20 coppie su 30.

| | lettore A | lettore B |
|---|---|---|
| preferito il nuovo (schede, catena, atti) | 12 | 11 |
| preferito il vecchio (giro di oggi) | 18 | 19 |
| copioni con un falso, nuovo / vecchio | 20 / 15 | 16 / 16 |
| copioni da cui si capisce la risposta, nuovo / vecchio | 23 / 21 | 19 / 21 |

I due lettori scelgono uguale in 27 coppie su 30 (10 nuovo, 17 vecchio). Il nuovo vince quando il vecchio racconta la storia dell'oggetto invece di spiegarlo (paracadute, estintore, Mar Morto); perde per testi telegrafici, ripetuti, o fuori tema quando le schede sono sbagliate (camaleonti).
Forma: 0 copioni nuovi su 30 passano tutti i controlli, nemmeno dopo la riprova (eventi inesistenti 27, parola dell'immagine non nella frase 24, numero di atti 20, numero di frasi 6).

**P3: la porta ferma 12 false su 12, ma blocca anche 9 domande vere su 30** (obiettivo: meno di 2). Da solo il modello scrive su 12 false su 12. Dei 9 errori, 4 sono copie non riconosciute, 5 giudizi troppo severi.

Limiti: i lettori sono due modelli, non persone; una sola risposta per metodo; la frase col motivo e' stata aggiunta a mano dove mancava; inviti finali tolti dai due lati.
