# Come scrivere il prompt per YT Manager AI

Un messaggio solo, da incollare nella chat dell'app. L'app legge la voce cosi' com'e' scritta e fa vedere le scene scritte: non sceglie lei.

## Il formato

```
Canale: il nome del canale
Argomento: la domanda del video
Protagonista: che cos'e', com'e' fatto. Colore: uno solo
Pezzi: tre o quattro pezzi, solo se una frase ne parla
Altre cose:
- nome: com'e' fatta, colore

1. Voce: la frase da leggere.
   Si vede: cosa: che cosa; dove: il posto; cambia: che cosa succede; etichetta: parola corta
2. Voce: ...
```

- `etichetta` serve solo ogni tanto. `dove` si puo' lasciare fuori: resta il posto della frase prima.
- Va bene anche una tabella (Voce, Cosa, Dove, Cambia, Etichetta), coi grassetti o tutto in maiuscolo.
- Se manca un pezzo il video si fa lo stesso, e l'app dice che cosa mancava.

## Le regole che contano

1. **Un protagonista solo**, lo stesso in quasi tutte le frasi. Il disegno si fa una volta e torna sempre uguale.
2. **Forma semplice e un colore solo.** Quello che si riconosce dal contorno. Niente persone, marchi, personaggi, scritte dentro il disegno.
3. **Voce e scena dicono la stessa cosa.** Se la scena dice "si riempiono d'acqua", anche la voce deve dire che si riempiono e di che cosa: da li' il motore prende il liquido e il suo colore.
4. **Un cambiamento per frase**, preso dall'elenco sotto. Con altre parole l'app prende il piu' vicino e lo dice.
5. Nella riga `cosa` si usano gli stessi nomi scritti in testata.
6. Un pezzo nascosto dentro (casse, motore) si puo' riempire, svuotare o indicare anche sulla cosa intera. Per vederlo aperto si scrive in `cosa`: `il sottomarino tagliato a meta'`. Una cosa sola per video si puo' aprire, e i disegni aperti riescono meno di quelli interi.
7. Due frasi vicine: cambiamento o posto diverso, se no sembrano la stessa immagine.
8. I fatti sono di chi scrive il prompt: l'app non li controlla.

## I numeri

{{numeri}}

## Che cosa puo' succedere (`cambia`)

{{cambi}}

## Due o tre cose insieme

Si scrivono tutte e due in `cosa` (o in `cambia`), coi nomi della testata.

{{insieme}}

## I posti (`dove`)

Va bene qualsiasi posto detto in poche parole: l'app lo traduce e lo disegna. Se il disegno non viene, il motore ne fa uno semplice dello stesso tipo. Questi sono provati nella lettura:

{{posti}}

## Che cosa non sa fare

Persone e facce, scritte lunghe, mappe, grafici con numeri veri, un pezzo che si stacca e cambia forma, due cambiamenti diversi nello stesso momento, girare attorno a una cosa e vederne il retro (la figura e' un disegno, non un modello 3D completo).

## Un esempio completo

```
{{sottomarino-scene}}
```

## Lo stesso, con una tabella

```
{{piramide-scene}}
```
