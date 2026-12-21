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

Su un Intel senza GPU il training è lento: circa 15–40 minuti con 0.6B e 1–3 ore con 1.7B.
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
