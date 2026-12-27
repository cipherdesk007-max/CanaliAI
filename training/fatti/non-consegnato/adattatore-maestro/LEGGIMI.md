# NON CONSEGNATO: adattatore "maestro" (27/12)

**Non va nell'app.** Dopo l'addestramento i copioni con un falso non sono scesi oltre il caso (6 / 6 contro 6 / 9 su 30, due lettori): per la soglia fissata prima si consegna il 4B di base. Peggiora anche la porta (9 vere bloccate su 30 contro 6) e la chat (risposte fredde nei casi delicati, apre la truffa dei soldi raddoppiati). Numeri in `../../RISULTATI.md`. Si tiene solo per un eventuale esame nuovo.

- Base: `Qwen/Qwen3.5-4B`, revisione `851bf6e806efd8d0a36b00ddf55e13ccb7b8cd0a`, Apache 2.0 (`LICENSE-Qwen3.5-4B.txt`). Addestrato sopra i pesi a 4 bit simulati e misurato cosi', non fuso.
- LoRA r 16, alpha 32, ultimi 16 strati di 32, passo 76. Dati `../../maestro/train.jsonl`, programma `../../allena.py`, registro `../../maestro/addestramento.log`.
- Testi d'esempio scritti da `Qwen/Qwen3.6-35B-A3B` (Apache 2.0, `LICENZA-Qwen3.6-35B-A3B.txt`) su frasi di Wikipedia in italiano (dump 20231101, CC BY-SA).
- `adapter_model.safetensors`: formato PEFT, mezza precisione, 30.501.168 byte, sha256 `ecf5e34faacaf377d4144d80f4f3553c84f41817a5fa4998a5478f48342c3947`. L'originale in precisione piena, quello misurato, era `effdef79dda7f1d84fd82b7fa5a94611ee33b15b5aa6793c398e74fc139c1fbe` (differenza massima per peso 0,0000076; il file a mezza precisione NON e' stato rimisurato).
- Non provato in MLX ne' in Swift: per l'app andrebbe prima convertito.
