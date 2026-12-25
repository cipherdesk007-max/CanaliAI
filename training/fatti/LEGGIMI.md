# Copioni ancorati ai fatti: prova, dati e controllo

Tutto quello che serve per misurare il modello, creare gli esempi e controllare che un copione dica solo cose scritte nelle fonti.

| File | A cosa serve |
|---|---|
| `prompts.py` | Legge i prompt **direttamente dai file Swift**: gli esempi usano le stesse parole dell'app. Se un prompt cambia e qui non e' previsto, si ferma con un errore. |
| `grounding.py` | Scelta dei fatti, citazioni `[n]`, controllo di numeri, date e nomi, accenti. Riferimento di `CanaliAI/Agents/Grounding.swift`. |
| `prova_grounding.py` | Prove del controllo. `casi_grounding.json` sono gli stessi casi per Swift. |
| `temi_prova.json`, `crea_prova.py`, `prova.json` | La prova: 40 temi mai usati per addestrare (26 Short, 14 lunghi) + idee, regia, critica, chat e 6 trappole con fatti che non c'entrano. |
| `genera.py`, `gen.py` | Fanno rispondere un modello alla prova, con i pesi simulati a 4 bit come sull'iPhone. |
| `valuta.py` | Tabella dei controlli automatici. |
| `temi_studio.txt`, `scritti/` | Temi e risposte scritte a mano, frase per frase con il numero del fatto. |
| `costruisci.py` | Crea `dati/train.jsonl` e `dati/dev.jsonl` e rivede gli esempi vecchi. |
| `wiki.py` | Voci dal dump ufficiale di Wikipedia in italiano (20231101). Serve `WIKI_IT=cartella` con i file parquet di `wikimedia/wikipedia`. |

I fatti sono frasi di Wikipedia in italiano, licenza CC BY-SA 4.0: ogni fatto riporta la voce da cui viene.
