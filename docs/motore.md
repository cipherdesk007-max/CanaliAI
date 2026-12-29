# Il motore AI sul telefono: cosa usa, perche', cosa resta da misurare

Verificato sul codice di **mlx-swift-lm 3.33.0** (`ca661dc`) e mlx-swift 0.33.1. Niente qui e' stato provato su un iPhone:
i numeri di memoria marcati "stima" e tutte le velocita' vanno confrontati con la schermata **Impostazioni > Chip e prestazioni**.

## Modelli

Pesi del testo sommati dalle intestazioni safetensors; la parte che guarda le immagini non viene letta quando si usa solo il testo
(`ModelComponentsProviding`, `Qwen35Checkpoint.swift`).

| | file | testo in memoria | contesto | minimo / comodo (stima) | impara (LoRA) |
|---|---|---|---|---|---|
| Ternary Bonsai 2 9B, 2 bit (`prism-ml/Ternary-Bonsai-2-9B-mlx-2bit`) | 3,46 GB | 2,37 GiB | 32 KiB/token | 3,15 / 3,50 GiB | no |
| Qwen3.5 4B, 4 bit (`mlx-community/Qwen3.5-4B-MLX-4bit`) | 3,03 GB | 2,20 GiB | 32 KiB/token | 2,89 / 3,23 GiB | si', con un addestramento fatto per il 4B |
| Qwen3.5 2B, 4 bit (`mlx-community/Qwen3.5-2B-4bit`) | 1,72 GB | 0,99 GiB | 12 KiB/token | circa 1,5 / 1,7 GiB | si' (quello di oggi) |

- "Comodo" e' la soglia della scelta automatica, "minimo" quella della scelta a mano (senza contare gli adattatori). Il conto e' in
  `BudgetMemoria`: pesi, contesto (4096 token + stato ricorrente di 49 MiB), lavoro di lettura, cache MLX, istruzioni gia' lette, vocabolario, margine.
- Ordine automatico: 4B, 9B, 2B, fra quelli scaricati che entrano (`ModelTier.grandi`). Il 4B viene prima perche' controlli e prove sono fatti col 4B, che pesa e scalda
  meno. Se un modello grande e' gia' in memoria e basta, resta quello. Il 9B normale a 4 bit no: 4,69 GiB di soli pesi.
- **Il 9B ternario non puo' usare gli adattatori**: `LoRABase` in `LoRA+Layers.swift` esclude apposta `HadamardQuantizedLinear`
  (issue #800 della libreria). Il Mac sa addestrare solo il 2B, e per ora l'addestramento e' spento (`ADDESTRA` in `training/pc/motore.py`). Confronto di qualita' 9B ternario / 4B a 4 bit / 2B
  addestrato: **non trovato**, va fatto sui video veri.
- Dopo una chiusura improvvisa con un modello grande si torna al 2B finche' l'utente non tocca "Riprova".

## Velocita'

- **Istruzioni gia' lette** (`PrefissiInMemoria`): la chat ha circa 2.800 token di istruzioni sempre uguali, poi lo stato dell'app (circa 160), gli agenti 33-250. ChatSession non puo'
  riusarle quando la domanda cambia, perche' lo stato ricorrente non si riavvolge (`MambaCache`, `maxTrimCount` = 0): si fotografa la memoria al punto giusto.
  Per la chat una foto sola, dove finisce la parte sempre uguale: sul 4B sono circa 137 MiB (2.803 token x 32 KiB + 49 MiB di stato ricorrente) e il limite e' 176,
  quindi due non ci stanno. Dopo il lavoro degli agenti la foto della chat puo' essere uscita: il primo messaggio dopo la rilegge. Conti, non misure sul telefono.
- **Stop anticipato** quando il JSON e' completo; massimo 1000 token (le risposte di esempio arrivano a 220); la chat 500, il browser 220, come nella gara fra modelli.
- **Lettura a blocchi**: 512 (valore della libreria), 1024 in Massima velocita', 256 se scalda.
- **Contesto compresso (KV quantization): no.** 4096 token sono 128 MiB; comprimerli ne risparmia al massimo 64 a 8 bit e fa uscire dal percorso
  compilato (`usesPlainAttentionCacheRoute`).
- **Memoria fissa (wired)**: solo in Massima velocita', mai oltre `maxRecommendedWorkingSetBytes`. Il guadagno su iPhone non e' documentato.
- **MTP (piu' parole insieme): no.** 3.33.0 lo sa fare, e i pesi esistono per il 4B e per il 9B, ma per Qwen3.5 vale solo a temperatura 0
  (`requiresGreedySampling`), con una sola parola indovinata per volta (`maximumBlockSize` = 2), e legge tutta la domanda in un colpo tenendo i risultati
  di ogni posizione: con 2.000 token circa 0,9 GiB in piu'. Prism ML stessa scrive che nella chat va uguale o un po' piu' piano (`MTP.md`).
- **CPU, Neural Engine, Core ML: no, per ora.** Scrivere e' limitato dalla banda della memoria, uguale per tutto il chip
  ([Apple](https://machinelearning.apple.com/research/exploring-llms-mlx-m5)). Su iPhone 17 Pro uno sviluppatore ha misurato la GPU piu' veloce all'inizio
  (48 contro 33 token/s, Gemma 4 E2B) e il Neural Engine piu' costante dopo 10 minuti (22 contro 18)
  ([fonte](https://dev.to/john-rocky/iphone-on-device-llm-the-gpu-wins-the-sprint-the-neural-engine-wins-the-marathon-42lo)). Servirebbe convertire modelli e
  adattatori in un altro formato; il nostro lavoro e' a colpi brevi, dove la GPU vince. Per il calore ci sono le pause.

## Idee di Colibri' (github.com/JustVugg/colibri, Apache 2.0)

- **Scelta in base alla memoria misurata**: fatta.
- **Esperti letti dal disco (modelli da 35B)**: possibile in futuro come modo "lento, massima qualita'", non adesso. Colibri' non cita iOS e chiede
  almeno 8 GB di RAM su computer; [Swiftlet](https://github.com/leonickson1/Swiftlet) dichiara iOS 17+, ma sono 18 GB di download, un secondo motore da
  mantenere e molte letture dalla memoria del telefono. Prima di decidere: provarlo da solo su questo iPhone e guardare token al secondo, calore e batteria.
- **Pesi mappati dal file (mmap)**: interessante, perche' le pagine lette da file di norma non contano nel limite di iOS. MLX in C++ ha il pezzo di
  base (`MetalAllocator::make_buffer`), ma il lettore Swift copia tutto e i tensori dei file non sono allineati alle pagine come vuole Metal: servono file
  reimpacchettati e un lettore nostro. Da provare solo se i modelli grandi non entrano.
- **Istruzioni gia' lette salvate su disco**: la libreria ha `savePromptCache`. Sono circa 84 MB per la chat con un modello grande e servono solo alla prima
  domanda dopo un caricamento. Conviene solo se la prova mostra una "Prima parola" di molti secondi.

## Calore e sicurezza

- Calore, batteria e modo cambiano solo il **ritmo** (`Store/Ritmo.swift`), mai il modello. Un video va "regolare" dall'inizio; rallenta con il lavoro
  degli ultimi minuti, la carica in corso, il calore e se sta salendo. Rallenta subito, riaccelera un passo ogni 3 minuti tranquilli. La chat risponde
  senza pause se il telefono non e' caldo. A calore critico video e rendering aspettano (al massimo 10 minuti), poi vanno pianissimo.
- Le pause sono scelte, non misure. Quanto aiutano lo dice il diario (`Store/DiarioCalore.swift`): Chip e prestazioni > Quanto scalda davvero.
  Coi modelli importati si misura il tempo ma non le parole, e il riposo c'e' solo tra una risposta e l'altra.
- Il 9B legge circa 2,5 GB di pesi per ogni token scritto, il 2B circa 1,06. Per questo contano i token: `tools/prove/fresco/conta.sh COMMIT` fa la
  tabella prima/dopo di ogni domanda al modello. Ogni ruolo ha un tetto (`PassoAI.tetto`).
- In automatico, coi due modelli presenti, solo le traduzioni lunghe (l'ultimo passo) vanno al 2B: un cambio solo.
  Chi scrive in chat in quel momento riceve risposta dal 2B; il modello grande torna alla fine del gruppo. Scelto a mano: sempre quello.
- Dopo 4 minuti senza domande il modello esce dalla memoria.
- Il 3D prende il turno dell'AI (`cediAl3D`): non lavorano mai insieme. Anche l'anteprima dell'editor aspetta.
- Sotto 120 MiB liberi la scrittura si ferma, il modello grande si scarica e la domanda si rifa' col 2B.
- LiveContainer chiede piu' memoria a iOS, ma se la firma la conceda non si puo' sapere: l'app guarda solo `os_proc_available_memory()`.

## Provare la logica senza telefono

`swiftc CanaliAI/Agents/ModelTier.swift tools/prove/main.swift -o /tmp/prove && /tmp/prove` (lo fa anche `verifica.yml`).

## Leggere il rapporto della prova

Riferimenti trovati, tutti su telefoni piu' nuovi (nessuno per A17 Pro): Qwen3.5 2B circa 61 token/s su iPhone 17 Pro con MLX
([sviluppatore](https://dev.to/john-rocky/on-device-llm-on-iphone-which-runtime-is-fastest-mlx-vs-llamacpp-vs-litert-lm-vs-coreml-1b42)); Bonsai 2 9B "fino a" 34 token/s su
iPhone 18 Pro Max (dichiarato da Prism ML). Su iPhone 15 Pro Max ci si aspetta meno; quanto, lo dice solo la prova.

- **Concessa all'app** sotto 3,2 GB circa: il 4B non parte da solo, e nemmeno il 9B, che ne vuole circa 3,5: scrive il 2B. Conta la firma, non il telefono.
- **Minimo libero** sotto 0,3 GB: il modello ci sta a stento, meglio quello piu' piccolo.
- **Prima parola**, primo e secondo numero: la differenza e' il tempo risparmiato dalle istruzioni gia' lette.
- **Temperatura** che sale a "caldo" gia' durante la prova: usare "Fresco e batteria" per i lavori lunghi.
