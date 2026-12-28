# YT Manager AI: allenamento

**Per il tuo Mac (anche Intel): usa `pc/CanaliAI-PC.command`, con un doppio clic. Le istruzioni sono in [`pc/README.md`](pc/README.md); lo zip da consegnare si fa con `bash tools/consegna_mac.sh`.**
Per ora l'addestramento lì è spento (`motore.ADDESTRA`).

**`data/seed-*.jsonl` e `seed_examples.json` non sono dell'utente e non vanno nel prodotto**: non entrano nell'app e nemmeno nel programma del Mac.
Restano qui solo come materiale di prova (`tools/prove/canale`) e per gli esperimenti a mano di questa pagina.

Il resto di questa pagina (distillazione con un modello grande su Mac con chip Apple, Colab) e' una strada alternativa, fuori dal prodotto.
`train.sh` e il quaderno Colab si fermano con un errore se trovano un file `seed-*`: spostali prima fuori da `data/`.

---

# Specializzare i modelli locali (sul Mac)

I modelli piccoli che girano sull'iPhone (Qwen3 4B, Gemma 4 E4B) di base sono generici. Qui li specializziamo sui
lavori degli agenti di YT Manager AI: copioni da Shorts, regia 3D, giudizio del Critico e scelta degli argomenti.
La tecnica è la **distillazione + LoRA**:

1. un **modello insegnante grande** sul Mac (colibri, Ollama o LM Studio) fa il lavoro degli agenti con le stesse
   identiche istruzioni dell'app;
2. si tengono solo i risultati migliori: voto del Critico ≥ 8/10 e QA superato;
3. su quegli esempi si addestra un **adattatore LoRA** per il modello piccolo, che poi va sull'iPhone.

Col tempo si aggiungono anche i **video veri** pubblicati dall'app, con le tue correzioni, e solo quelli andati sopra la
mediana di visualizzazioni del loro canale. Così il modello impara dai risultati.

Serve un Mac con chip Apple (M1 o successivo), meglio con 16 GB di RAM o più.

## 1. Dati

Per gli esperimenti ci sono 32 esempi scritti da un'AI (`seed_examples.json` → `data/seed-*.jsonl`), non dall'utente.
Non entrano nel prodotto.

**Distillazione con un modello grande** (consigliata: punta ad almeno 1.000-2.000 esempi):

```bash
cd distill
```

```bash
swift run -c release distill --server http://localhost:8000/v1 --model NOME-MODELLO --channels ../channels.example.json --per-channel 60 --out ../data
```

- colibri: `coli serve` → `http://localhost:8000/v1`
- Ollama: `ollama serve` → `http://localhost:11434/v1` (es. `--model qwen3:32b`)
- LM Studio: avvia il server → `http://localhost:1234/v1`

Modifica `channels.example.json` con i tuoi canali, così il modello impara proprio le tue nicchie.

**Dati dall'app:** *Agenti → Esporta dati di addestramento → Invia al Mac*, poi metti `canaliai-training.jsonl` in `data/`.

## 2. Addestramento

```bash
./train.sh
```

Con le impostazioni predefinite usa `mlx-community/Qwen3-4B-4bit`, fa 800 iterazioni e allena solo le risposte (`--mask-prompt`).
Su un M2 con 16 GB ci vogliono da 20 a 60 minuti. Alla fine prova il modello su un esempio di validazione.

Per un'altra base, ad esempio Gemma 4 E4B, che è molto buona in italiano:

```bash
BASE=mlx-community/gemma-4-e4b-it-4bit ./train.sh
```

## 3. Sull'iPhone

Carica il modello fuso su Hugging Face (account gratuito; il repository deve essere **pubblico**, perché l'app scarica senza token):

```bash
HF_REPO=tuonome/canaliai-qwen3-4b ./train.sh
```

Poi nell'app: *Impostazioni → Motore AI: MLX → ID Hugging Face* = `tuonome/canaliai-qwen3-4b`.

## Consigli

- Rifai la distillazione e l'addestramento ogni mese, con i dati nuovi esportati dall'app.
- Se le risposte peggiorano o si ripetono: meno iterazioni (`ITERS=400`) oppure più dati diversi.
- Lo strumento `distill` compila gli stessi file Swift dell'app (collegamenti in `distill/Sources/distill`):
  se cambi le istruzioni degli agenti nell'app, i nuovi dati le usano in automatico.
