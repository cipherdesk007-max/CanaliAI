# CanaliAI PC — il computer fa da cervello e da palestra

Funziona su **Mac Intel con macOS 13** (provato con Python 3.9–3.12, PyTorch 2.2.2,
transformers 4.51.3, peft 0.15.2), ma anche su Mac con chip Apple, Linux e Windows.

## Avvio
1. Copia la cartella `training` sul Mac.
2. Doppio clic su `training/pc/CanaliAI-PC.command`. Se macOS lo blocca: tasto destro → Apri.
   - La prima volta installa tutto in `~/CanaliAI-PC` (5–10 minuti) e scarica il modello base:
     Qwen3-1.7B con 16 GB di RAM o più, altrimenti Qwen3-0.6B.
   - Quando macOS chiede "accettare connessioni in entrata?", rispondi **Consenti**.
3. Nella finestra compare il **codice di abbinamento** (6 cifre).
4. Sull'iPhone: **Impostazioni → PC collegato**. Il PC compare da solo: toccalo e scrivi il codice.

Da quel momento gli agenti dell'app usano il modello del PC.

## Addestramento dal telefono
Nell'app, **Impostazioni → PC collegato → Addestra il modello sul PC**:
- l'app manda al PC i tuoi video migliori (le versioni finali, con le tue correzioni);
- il PC li aggiunge agli esempi iniziali e fa l'addestramento LoRA;
- a fine training risponde da solo con il modello nuovo.

Lo stato lo vedi con **Aggiorna stato training**.

Tempi sul Mac Intel, stimati da un primo addestramento in corso con la GPU AMD (non ancora finito):
- **la prima volta**: 1 passata, circa 30 minuti con 1.7B o circa 10 minuti con 0.6B;
- **le volte dopo**: parte dal modello già addestrato e impara solo i video nuovi, quindi pochi minuti.

Per la modalità più veloce, con il modello 0.6B, avvia così: `BASE=Qwen/Qwen3-0.6B ./CanaliAI-PC.command`.
Mentre addestra, il PC non risponde agli agenti.

## Opzioni
```
python canaliai_pc.py --base Qwen/Qwen3-0.6B         # modello base diverso
python canaliai_pc.py --backend http://localhost:8080/v1  # usa llama.cpp/altro server per rispondere
python train_torch.py --model Qwen/Qwen3-1.7B --data ~/CanaliAI-PC/dati --out ./out   # training a mano
```

## Modello DENTRO l'iPhone (MLX, offline)
Il Mac Intel non può creare modelli MLX: MLX funziona solo sui chip Apple.
Usa il notebook `training/colab/CanaliAI_training_iPhone.ipynb` su Google Colab, con la GPU T4 gratuita:
- addestra Qwen3-4B;
- lo converte in MLX 4-bit;
- lo carica su Hugging Face.

Poi nell'app vai in **Impostazioni → Motore MLX → ID Hugging Face**.

## Via cavo USB (senza Wi-Fi): `CanaliAI-USB.command`
Collega l'iPhone al Mac, sbloccalo e tocca **Autorizza**. Poi fai doppio clic su `CanaliAI-USB.command` e scegli:
1. **Controlla**: trova l'iPhone e l'app, anche se l'hai installata con LiveContainer.
2. **Configura**: scrive nell'app le impostazioni pronte, cioè il Client ID Google, l'autopilota e il caricamento automatico. Alla prossima apertura l'app le applica da sola.
3. **Una volta**: lo script fa questi passi in fila:
   1. legge dall'iPhone i tuoi video migliori (e salva il registro dell'app in `~/CanaliAI-PC/registro-iphone.txt`);
   2. addestra il modello con LoRA sul Mac, anche Intel. La prima volta parte dal modello base (1 passata,
      circa 30 minuti con 1.7B su Mac Intel); dopo impara **solo gli esempi nuovi** (pochi minuti);
   3. lo converte nel formato MLX 4-bit con `mlx_export.py`, che non richiede MLX e dà pesi identici a quelli di `mlx_lm.convert`;
   4. lo copia nell'app in `File > CanaliAI > Models`: prima in una cartella temporanea e poi lo scambia,
      così se il cavo si stacca a metà il modello vecchio resta intatto;
   5. imposta il motore "MLX · Sul telefono" (le altre impostazioni dell'app non vengono toccate).

   Se il modello sull'iPhone è già l'ultimo, non ricopia niente.
6. **Automatico** (consigliato): lascia la finestra aperta. Ogni volta che colleghi l'iPhone fa da solo il punto 3,
   solo se c'è qualcosa di nuovo. Durante il training puoi staccare il telefono: il modello nuovo
   lo copia la prossima volta che lo ricolleghi.

Dopo, l'iPhone lavora offline con il **tuo** modello. Il server Wi-Fi e il cavo usano le stesse cartelle
e non addestrano mai insieme.

Da terminale:
```
python usb_sync.py stato | registro | dati | configura --client-id ID | modello CARTELLA | tutto | auto
python mlx_export.py CARTELLA_HF CARTELLA_MLX
```
Puoi anche mettere a mano in File > CanaliAI un file `canaliai-setup.json`, con campi come
`{"engine":"mlx","mlxModel":"local:NOME","googleClientId":"…","fullAuto":true}`.

## Palestra: `CanaliAI-Palestra.command`
Serve a far diventare il modello sempre più preciso nel formato dell'app.
- **Parla**: scrivi un argomento. Il modello scrive copione e regia con gli stessi prompt dell'app
  e lo script controlla ogni regola: JSON valido, 5-7 frasi, gancio corto, chiusura con invito a iscriversi,
  titolo, hashtag, tag, stili e oggetti 3D validi, prima scena "reveal".
- **Esercizi**: fa N video di prova su argomenti nuovi per i 4 canali. Tiene **solo** quelli che passano
  tutte le regole e li salva in `~/CanaliAI-PC/dati/esercizi-train.jsonl`. Alla fine ti dice quali errori fa più spesso.
- **Esercizi + addestra**: dopo gli esercizi chiede a CanaliAI PC (che deve essere aperto) di ripassare
  solo gli esempi nuovi.

```
python palestra.py parla
python palestra.py esercizi -n 20 [--argomenti miei.txt] [--addestra] [-v]
```
I video veri che fai con l'app restano gli esempi più importanti. Gli esercizi servono a fissare il formato.
Non usare la palestra mentre il Mac sta addestrando: la RAM serve al training.

