# Programma per il Mac: per chi ci mette le mani

La guida per chi lo usa è `README.md` (nello zip diventa `LEGGIMI.txt`). Lo zip si fa con `bash tools/consegna_mac.sh`: questo file,
`tests/`, `campione/`, `training/data` e gli altri materiali non ci entrano.

## Come impara
- Di serie non c'è nessun adattatore e nessun esempio. Il primo nasce vuoto (`train_torch.py`, `FORMA`) sul modello base e impara solo da `~/CanaliAI-PC/dati`.
- **Spento** (`motore.ADDESTRA = False`): né da solo né a comando, finché non c'è un esame vero del risultato (studio-cervello/PIANO.md, sezione 3). Quello che segue vale quando si riaccende.
- Le regole con origine "programmatore" non entrano mai negli esempi (`dati._del_programmatore`).
- Per cominciare servono 30 esempi (`dati.MINIMO`: scelta prudente, non misurata). Uno su sei, da 5 a 10, va in `controllo-valid.jsonl` e non si impara mai.
- Dopo il primo continua sempre lo stesso adattatore: esempi nuovi (massimo 60 per giro) più un ripasso di quelli già imparati.
- Partendo da vuoto, se l'errore sugli esempi di controllo non è più basso di quello del modello base, si scarta. Dopo, si scarta se supera di oltre 0,10 il migliore avuto finora.
- Si addestra solo se l'iPhone scrive con lo stesso modello (`modello_base` in `canaliai-app-stato.json` contro `comune.BASE`, oggi Qwen3.5 2B): vedi `motore.ostacolo`.
- Gli adattatori fatti così hanno `"origine": "utente"` in `canaliai.json`. Gli altri venivano dal modello di partenza della 3.0: `motore.togli_partenza` li toglie, e l'app non li usa.
- L'esame dei 3 video è un lavoro a parte: se si interrompe si rifà solo l'esame. Usa le istruzioni dei tuoi video: con le sole chat si salta.
- Se l'iPhone rifiuta la copia riprova dopo 1, 5, 30 minuti, poi ogni 2 ore; staccando e riattaccando il cavo riprova subito.
- Lavora sulla CPU: la GPU dei Mac Intel non è supportata da PyTorch per questo.

## I video
Gli **Short** li disegnano insieme telefono e Mac, un atto per uno, oppure il telefono da solo: la qualità è la stessa. I **video lunghi** si disegnano
solo col Mac collegato: senza, l'app prepara testo e voce e scrive "Collega il Mac per finirlo". Chi è più veloce fa più atti. Se stacchi il cavo gli
atti finiti restano; dopo 60 secondi il telefono si riprende quelli di uno Short. Voce, musica e unione le fa il telefono. Al primo collegamento l'app
controlla da sola 10 fotogrammi: se le due macchine non disegnano uguale, ogni video lo fa una macchina sola. L'addestramento aspetta che i video siano finiti.

Con **Coda sul Mac** (app: Impostazioni, Aiuto dal Mac) l'iPhone scrive e il Mac fa tutti i video, fino a 8 in fila: scritti i copioni puoi bloccare il
telefono, col cavo collegato. La finestra dice in alto cosa sta facendo, quanto manca, quanti ne restano e verso che ora finisce.
Voce, musica, scene e controlli sono gli stessi. Dettagli in `studio/PROTOCOLLO.md`.

La scena 3D la manda l'iPhone col cavo: qui non ce n'è una copia.

## File
| File | Cosa fa |
|---|---|
| `motore.py` | il motore: telefono, coda dei lavori, stato. Vive quanto la finestra che lo ha acceso |
| `figli.py` | i processi avviati (Chrome, llama-server, disegni...): elenco, chiusura, guardiano per quando il motore muore di colpo |
| `studio/vita.py` | l'app sull'iPhone è aperta, lasciata o chiusa? |
| `telefono.py` | tutto quello che passa dal cavo (elenco dei file scambiati in cima) |
| `train_torch.py` / `esame.py` | addestramento e prova del modello, in processi separati |
| `dati.py` | esempi, regole, cosa imparare |
| `quaderno.py` | le regole, le stesse dell'iPhone: si uniscono nei due versi, vale la modifica più recente |
| `adattatori.py` / `converti_adattatore.py` | adattatore attuale e precedente, formato dell'iPhone (MLX) |
| `gui.py` + `gui.html` / `finestra.py` | la pagina, solo su questo Mac, e la finestra che accende il motore e lo spegne quando si chiude |
| `studio/` | i video e i testi fatti dal Mac per l'iPhone; `atti.py` e `fai_atti.py`: gli atti divisi col telefono |
| `ripartenza.py` | la ripartenza da zero, una volta sola: cosa va via, cosa resta |
| `studio/revisore.py` | la seconda AI: domanda, schema della risposta, filtro dei rilievi |
| `report.py` | risultato e zip per Claude |
| `tests/` | prove con un iPhone finto e con un Mac finto |

In `~/CanaliAI-PC`: `dati/` esempi, `regole.json`, `modelli/adattatori/`, `lavoro/` (addestramento in corso), `risultati/` registri.

## Prove
```
~/CanaliAI-PC/env/bin/python -m unittest discover -s training/pc/tests -v
INSIEME=2 bash training/pc/tests/tutte_insieme.sh ~/CanaliAI-PC/env/bin/python
docker run --rm -v "$PWD/training:/t:ro" bash:3.2 bash /t/pc/tests/prova_installer.sh /t/pc
```
