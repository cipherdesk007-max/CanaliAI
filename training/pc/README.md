# CanaliAI PC — il computer addestra, l'iPhone fa girare l'AI

Un solo modello: **Qwen3.5 2B** (Alibaba Qwen, 2026), lo stesso sul PC e sull'iPhone.
Sul PC si addestra; sull'iPhone gira offline in formato MLX 4-bit (~1 GB).

## Avvio: un doppio clic
1. Copia la cartella `training` sul Mac (va bene la Scrivania).
2. Doppio clic su `training/pc/CanaliAI-PC.command`. Se macOS lo blocca: tasto destro → Apri.

Fa tutto da solo, in quest'ordine:
1. **Installa** (solo la prima volta, 15-25 minuti) un Python suo con PyTorch recente, in `~/CanaliAI-PC`.
   Usa Miniforge da conda-forge, perché il PyTorch di pip per Mac Intel è fermo alla versione 2.2, troppo vecchia per Qwen3.5.
   Il Python di sistema non viene toccato.
2. **Modello di partenza**: scarica Qwen3.5 2B (~4.5 GB) e ci aggiunge l'addestramento già fatto da Claude
   (cartella `modello-iniziale`: Short e video lunghi sull'AI, regia 3D, calendario, chat).
3. **Addestra** se ci sono esempi nuovi, cioè i tuoi video con 👍 e le chat. Impara solo quelli che non ha ancora visto.
4. **Esame**: 3 video di prova, sempre sugli stessi argomenti, controllati con le regole dell'app. Così i voti si confrontano tra un giro e l'altro.
5. **Converte** il modello per l'iPhone (MLX 4-bit).
6. **Scrive `CanaliAI-risultato.txt` sulla Scrivania.** Dentro trovi computer, versioni, curva della loss, voti dell'esame con le risposte vere del modello, errori e registro.
   **Mandalo a Claude in chat**: lui migliora esempi, prompt e script, e ti manda la versione nuova. Si ripete finché il modello non fa video perfetti.
7. Resta acceso. L'iPhone lo trova in Wi-Fi (**Impostazioni → PC collegato**, con il codice a 6 cifre), oppure usi il cavo.

Tutto quello che succede finisce anche in `~/CanaliAI-PC/risultati/`: registri, risultati e `storico.json` con i voti di ogni giro.
Se qualcosa va storto, il file risultato viene scritto lo stesso, con l'errore.

## Via cavo USB: `CanaliAI-USB.command` (scegli 6, AUTOMATICO)
Ogni volta che colleghi l'iPhone, lo script:
1. prende i dati nuovi;
2. addestra solo quelli;
3. fa l'esame;
4. aggiorna il file risultato;
5. mette il modello nuovo dentro l'app, in `File > CanaliAI > Models`. Lo scambio è sicuro: se il cavo si stacca, il modello vecchio resta.

## Palestra: `CanaliAI-Palestra.command`
- **Parla**: scrivi un argomento e vedi copione, regia e voto.
- **Esercizi**: genera video di prova e tiene solo quelli perfetti come nuovi esempi.
- **Esame**: genera il file risultato da mandare a Claude.

## Tempi (misurati su Linux, CPU a 4 core, bfloat16)
- Un esempio di training richiede circa 8 secondi e 7 GB di RAM. Con 116 esempi e 2 passate fa circa 35 minuti.
- Su un Mac Intel servono probabilmente 2-4 volte di più. Il tempo vero lo trovi nel file risultato.
- Le volte dopo impara solo gli esempi nuovi: pochi minuti.

## A mano
```
~/CanaliAI-PC/env/bin/python canaliai_pc.py --auto        # quello che fa il doppio clic
~/CanaliAI-PC/env/bin/python palestra.py esame -n 6       # esame piu' lungo
~/CanaliAI-PC/env/bin/python report.py                    # riscrive il file risultato
CANALIAI_ESAME=0 ./CanaliAI-PC.command                    # salta l'esame
```


## Modalita' cavo USB dall'app

Dopo il primo avvio di `CanaliAI-PC.command` il Mac ha un servizio che aspetta l'iPhone (parte da solo a ogni accesso).
Nell'app: **Agenti > Col cavo USB > Addestra col cavo**, poi collega il telefono. Il Mac legge dati e richiesta,
addestra con LoRA (esempi nuovi + ripasso dei vecchi, cosi' non dimentica), fa l'esame, scrive `CanaliAI-risultato.txt`
e rimette il modello nell'app. L'avanzamento si vede dal vivo nell'app. Per togliere il servizio: `CanaliAI-USB.command`, scelta 7.


## L'app CanaliAI PC (finestra sul Mac)

`CanaliAI-PC.command` la prima volta installa tutto, poi crea **CanaliAI PC** in Applicazioni (e sulla Scrivania) e la apre.
Da quel momento basta aprire l'app: una finestra con iPhone collegato, servizio del cavo USB, pulsanti
(Addestra, Riaddestra da zero, Aggiorna l'iPhone col cavo, Esame), **avanzamento dal vivo** (fase, passo, loss, minuti
che mancano, registro) chiunque stia addestrando, esame del modello e il **risultato da mandare a Claude** (pulsante Copia).
Se la finestra non si apre, la stessa pagina si apre nel browser (http://127.0.0.1:8765/gui). Senza finestra: `CANALIAI_NO_GUI=1`.
