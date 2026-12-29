# Dati v2: FERMI il 29/12, alle 06:05 UTC

Il proprietario lavora una fase alla volta: prima si finisce l'app. Questa e' la fase 2. **Nessun addestramento e' stato fatto.**

- Risposte da imparare: solo del maestro aperto (`maestro/LEGGIMI.md`: Qwen3.6-35B-A3B, Apache 2.0, impronta del file). Fonti: Wikipedia in italiano, dump 20231101, CC BY-SA. Domande ed etichette passano dai controlli di `dati_v2.py`.
- `grezzi/`: quello che ha scritto il maestro, passo per passo. `train.jsonl`, `dev.jsonl`: rimontati con `python dati_v2.py 8101 monta` (non serve il maestro acceso). Non ancora letti a uno a uno.

| compito | esempi adesso (train + dev) |
|---|---|
| autore | 9 (7 di v1 che passano i controlli di oggi, 2 nuovi) |
| autore_bis (secondo tentativo) | 3 |
| spiegatore | 4 |
| controllore | 12 (9 vere, 3 false) |
| riparatore | 2 |
| chat | 44 (20 azioni, 3 conversazioni, 6 delicate, 9 no, 6 lecite) |
| porta | 0, mai cominciata |
| **totale** | **74** |

Copioni nuovi: 26 prove su 17 domande diverse, in tre giri con controlli via via corretti: passati 0 su 8, 1 su 8, 4 su 10. Dei 5 passati ne restano 2: due tolti alla lettura perche' ripetitivi (finestre, api), uno buono (cuore) tolto per sbaglio mio e da rifare. Il controllo delle ripetizioni, aggiunto per ultimo, non ha ancora finito un copione. Restano 139 domande non provate su 156.

**Per ripartire**: `/home/user/work/v2.sh` se la macchina c'e' ancora; se no riscaricare maestro e Wikipedia, copiare `grezzi/` nella cartella di lavoro (`CART`) e lanciare i passi nell'ordine: copioni, catene, catene2, porta, passi, chat, monta. Un posto solo nel server e `--cache-ram 0`: con due il 35B esce dalla memoria e va molto piu' piano.

## Aggiornamento 29/12, pomeriggio
`locale/` e' la copia del lavoro in corso di `filone.py` (temi finiti, paragrafi, domande scelte, copioni tolti a mano in `letti_no.json`): non sono ancora dati da addestrare. `train.jsonl` e `dev.jsonl` qui accanto sono vecchi e vanno rifatti con `monta`.
Si parte dal paragrafo che spiega e poi si scrive la domanda: con le domande scritte a mente 76 su 95 non trovavano una fonte. Un tema con la catena buona ha fino a quattro tentativi di copione. Misura: 11 copioni accettati su 112 temi, 4 poi tolti alla lettura.
`voci_dump.json`: riserva di voci fatta da `voci_dump.py` (titoli di Wikipedia in italiano con parole comuni, nominati in almeno 12 articoli su un decimo del dump, i piu' nominati per primi). Il maestro ne sceglie una parte in `filone.riserva`. Finita una voce, si usano gli altri suoi brani.
