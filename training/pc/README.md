# YT Manager AI per Mac (CanaliAI PC): il Mac addestra, l'iPhone fa girare l'AI

Serve solo il cavo USB. Sul Mac c'è un servizio che aspetta l'iPhone, prende gli esempi nuovi, addestra e rimette nell'app
un **adattatore** di circa 30 MB. Il modello base (Qwen3.5 2B) sull'iPhone non cambia mai, quindi non si copiano gigabyte.

## Come si usa
1. Copia la cartella `training` sul Mac e fai doppio clic su `pc/CanaliAI-PC.command` (se macOS lo blocca: tasto destro, Apri).
   La prima volta installa tutto in `~/CanaliAI-PC`. Riaprirlo aggiorna o ripara, senza toccare i tuoi dati.
2. Collega l'iPhone col cavo e sbloccalo. La prima volta tocca **Autorizza**.
3. Il resto è automatico. Parte da solo con almeno 5 esempi nuovi, oppure anche con uno solo se sono passati più di 3 giorni.
   Per partire subito tocca **Addestra** nell'app o nella finestra.

Il cavo serve solo per leggere gli esempi e per copiare il modello: durante l'addestramento puoi staccarlo.
Se il Mac si spegne o il programma si ferma, riprende dall'ultimo punto salvato.
Per togliere tutto: `Togli-CanaliAI-PC.command`.

## La finestra
- **Addestramento**: cosa sta facendo, quanto manca, pausa, ritorno al modello di prima.
- **Regole ed esempi**: scrivi le tue regole, vedi ogni file da cui impara, leggi gli esempi, spegni i file che non vuoi.
- **Esame e risultati**: 3 video di prova dopo ogni addestramento (controlla il formato, non se i fatti sono veri) e il risultato facoltativo per Claude.

- **Video**: il Mac aiuta l'iPhone. **Prepara il Mac** scarica una volta sola voce e modello per i testi.

## I video
L'iPhone sa fare tutto da solo. Col cavo collegato il Mac fa un video mentre l'iPhone ne fa un altro, oppure lo fa al suo posto se è
almeno un quinto più veloce, se l'iPhone è caldo o scarico, o se tocchi **Fallo sul Mac**. Se stacchi il cavo il video torna all'iPhone.

Con **Coda sul Mac** (app: Impostazioni, Aiuto dal Mac) l'iPhone scrive e il Mac fa tutti i video, fino a 8 in fila: scritti i copioni puoi bloccare il
telefono, col cavo collegato. La finestra dice in alto cosa sta facendo, quanto manca, quanti ne restano e verso che ora finisce.
Voce, musica, scene e controlli sono gli stessi. Dettagli in `studio/PROTOCOLLO.md`.

## Come impara
- Continua sempre lo stesso adattatore: esempi nuovi (massimo 60 per giro) più un piccolo ripasso di quelli vecchi.
- Alla fine misura il modello su 7 esempi mai imparati. Se l'errore supera di oltre 0,10 quello del modello migliore avuto finora, lo scarta e lo dice.
- L'esame dei 3 video è un lavoro a parte: se si interrompe si rifà solo l'esame, mai l'addestramento.
- Se l'iPhone rifiuta la copia (di solito è pieno) lo dice e riprova da solo dopo 1, 5, 30 minuti, poi ogni 2 ore; staccando e riattaccando il cavo riprova subito.
- Tiene l'adattatore precedente per tornare indietro.
- Lavora sulla CPU: la GPU dei Mac Intel non è supportata da PyTorch per questo.

## File
| File | Cosa fa |
|---|---|
| `motore.py` | il servizio: telefono, coda dei lavori, stato |
| `telefono.py` | tutto quello che passa dal cavo (elenco dei file scambiati in cima) |
| `train_torch.py` / `esame.py` | addestramento e prova del modello, in processi separati |
| `dati.py` | esempi, regole, cosa imparare |
| `quaderno.py` | le regole, le stesse dell'iPhone: si uniscono nei due versi, vale la modifica più recente |
| `adattatori.py` / `converti_adattatore.py` | adattatore attuale e precedente, formato dell'iPhone (MLX) |
| `gui.py` + `gui.html` / `finestra.py` | la pagina, solo su questo Mac, e la finestra che la mostra |
| `studio/` | i video e i testi fatti dal Mac per l'iPhone |
| `report.py` | risultato e zip per Claude |
| `tests/` | prove con un iPhone finto e con un Mac finto |

In `~/CanaliAI-PC`: `dati/` esempi, `regole.json`, `modelli/adattatori/`, `lavoro/` (addestramento in corso), `risultati/` registri.

## Prove
```
~/CanaliAI-PC/env/bin/python -m unittest discover -s training/pc/tests -v
docker run --rm -v "$PWD/training:/t:ro" bash:3.2 bash /t/pc/tests/prova_installer.sh /t
```
