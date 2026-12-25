# CanaliAI

App per iPhone (pensata per iPhone 15 Pro Max) che gestisce più canali YouTube. Agenti AI che girano in locale
scrivono, dirigono e pubblicano video brevi con animazioni 3D e voce sintetica.

```
Analista → Stratega → Sceneggiatore ⇄ Critico → Regista → QA → Voce + musica → Rendering 3D → Editore → YouTube
                ↑                                                                                  │
                └──── memoria del canale + statistiche (visualizzazioni) ◄────────────────────────┘
```

**Su Mac, in 3 comandi:**

```bash
cd ~/Desktop/CanaliAI
```

```bash
./setup.sh
```

Poi in Xcode premi ▶ con l'iPhone collegato. Per avere il file `.ipa`: `./build-ipa.sh`.

**Una volta collegato l'account, fa tutto da solo:** l'Analista legge il canale (descrizione e ultimi titoli) e ne ricava nicchia,
tono, lingua e stile. Poi l'autopilota crea, renderizza, programma e carica i video; con la *Modalita' continua*
ricomincia ogni N ore.

## Cosa c'è dentro

| Parte | Come funziona | File |
|---|---|---|
| **Agenti AI locali** | Cinque ruoli con istruzioni fisse. Rispondono in JSON; una risposta scritta male viene recuperata (`Agents/ScriptParser.swift`) o richiesta in un formato più semplice. Se il testo non arriva, il video non si fa e l'app dice perché: mai frasi già pronte. L'aspetto di ogni video lo sceglie `Agents/LookPicker.swift` (regole in `Resources/Rules/looks.json`). | `Agents/Agents.swift` |
| **Motore AI** | Il modello gira dentro l'iPhone con MLX, senza server: da 2, 4 o 9 miliardi di parametri secondo la memoria libera davvero (*Chip e prestazioni*). Quello da 2 miliardi usa gli adattatori imparati sul Mac. Dove c'è, si può usare Apple Intelligence. Vedi `docs/motore.md`. | `Agents/MLXEngine.swift`, `Agents/ModelTier.swift` |
| **Regole** | Le regole di `cinematic-3d-video` (un eroe per scena, camera sempre in movimento, max 6 parole a schermo, scene ≥ 2 s, palette di 3 colori, area sicura degli Shorts) sono istruzioni per gli agenti **e** controlli automatici del QA. | `Agents/RuleBook.swift` |
| **3D** | Motore Three.js costruito sul template di `cinematic-3d-video` (MIT), con 5 stili: rivelazione titolo, prodotto girevole, volo nel tunnel, città di cubi, sfere astratte. Gli agenti scrivono solo uno *spec* JSON e la pagina lo trasforma in scene. Le scene pulsano col volume della voce. | `Resources/Scene/index.html` |
| **Rendering** | Come `render.mjs`, ma sull'iPhone: orologio virtuale, `window.seek(t)` fotogramma per fotogramma in una WKWebView, poi H.264 con AVAssetWriter. 1080×1920 o 1920×1080, 30 fps. | `Render/SceneRenderer.swift` |
| **Voci** | Voce naturale Supertonic 3 dentro l'iPhone (circa 400 MB, scaricati una volta): più prese per frase e si tiene la migliore. Riserva: voci di Apple o la tua **Voce personale**. Ogni frase decide la durata della sua scena. | `Voice/`, `Render/VoiceEngine.swift` |
| **YouTube multi-account** | OAuth con PKCE, un login per canale (anche brand account), token nel Portachiavi. Caricamento "resumable", pubblicazione programmata, flag "contenuto sintetico" attivo. | `YouTube/` |
| **Memoria che migliora** | Per ogni canale: lezioni del Critico, correzioni del QA, confronto tra video più e meno visti. Il copione del video più visto diventa l'esempio da imitare. Tutto torna nei prompt di ogni nuovo video. | `Store/AppStore.swift`, `Agents/Agents.swift` |
| **Critico** | Dà un voto al copione (gancio, fatti, ritmo); sotto 7/10 lo fa riscrivere. Ogni agente riprova da solo se il JSON non è valido. | `Agents/Agents.swift` |
| **Sottotitoli** | Parola per parola, a gruppi di 4, con animazione "pop" e la parola detta colorata: la tecnica dei migliori Shorts. | `Resources/Scene/index.html` |
| **Musica ed effetti** | Generati dall'app secondo stile e atmosfera, con i tagli sul battito; si abbassano quando parla la voce; nessun copyright. | `Render/MusicEngine.swift`, `Render/SFXEngine.swift`, `Render/AudioMaster.swift` |
| **Miniatura** | Il fotogramma col titolo, caricato in automatico (serve il canale verificato su youtube.com/verify). | `Render/SceneRenderer.swift` |
| **Addestramento** | Distillazione da un modello grande + LoRA sul Mac; esempi scritti a mano già pronti. Vedi `training/README.md`. | `training/` |
| **Editor** | Titolo, descrizione, tag, data di uscita; scene modificabili (stile, forma, narrazione, testo), anteprima 3D dal vivo, rendering, condivisione, caricamento. | `Views/EditorView.swift` |

## Da Off Grid AI e colibri

- **[Off Grid AI](https://github.com/off-grid-ai/OGAM)** (MIT, React Native + llama.cpp): da qui vengono la politica "un modello alla volta"
  (il modello MLX viene scaricato dalla memoria prima del rendering 3D) e il collegamento a server compatibili OpenAI sulla rete locale.
  Il codice non è copiato: Off Grid è in React Native, CanaliAI è Swift nativo.
- **[colibri](https://github.com/JustVugg/colibri)** gira su Mac/PC, non sull'iPhone. È utile come "cervello grande" in casa:
  `coli serve` espone un'API compatibile OpenAI su `http://IP-DEL-MAC:8000/v1`. Imposta l'indirizzo in *Impostazioni → Server sulla rete di casa*.

## Compilare il file .ipa (dettagli)

Serve un Mac con Xcode 26 (oppure il Mac gratuito di GitHub Actions).

**Con un Mac:**

```bash
brew install xcodegen
```

```bash
cd CanaliAI && xcodegen generate && open CanaliAI.xcodeproj
```

`setup.sh` fa tutto questo da solo: installa XcodeGen, crea `Local.xcconfig` con il tuo Team e un bundle ID unico,
scarica i pacchetti Swift e apre Xcode. Funziona anche con un Apple ID gratuito (l'app scade dopo 7 giorni e va reinstallata con ▶).
Con l'account sviluppatore a pagamento rispondi "s": l'app avrà più memoria, così regge anche Qwen3 8B.
Al primo avvio Xcode chiede di fidarsi della macro `MLXHuggingFace`: clicca *Trust & Enable*.

**Senza Mac (GitHub Actions):** metti la cartella in un repository GitHub. Il workflow `.github/workflows/build-ipa.yml`
compila un `CanaliAI-unsigned.ipa` (lo trovi in *Actions → Build IPA → Artifacts*). Poi installalo sull'iPhone con
Sideloadly o AltStore, che lo firmano con il tuo Apple ID.

## Collegare YouTube (una volta sola)

1. [Google Cloud Console](https://console.cloud.google.com/) → nuovo progetto → abilita **YouTube Data API v3**.
2. *Schermata consenso OAuth* → tipo "Esterno" → aggiungi come **utenti di test** tutti gli account Google dei tuoi canali.
3. *Credenziali* → *Crea ID client OAuth* → tipo **iOS** → bundle ID `com.canaliai.app`.
4. Copia il Client ID nell'app (*Impostazioni → Google / YouTube*).
5. *Canali → Collega un canale YouTube*: scegli account e canale. Ripeti per ogni canale.

## Limiti da sapere

- **Quota API:** 10.000 unità al giorno per progetto Google Cloud. Un caricamento costa circa 1.600 unità, quindi circa
  **6 video al giorno in totale**. Per averne di più bisogna chiedere un aumento di quota a Google.
- **App non verificata:** finché Google non verifica il progetto, i video caricati tramite API possono restare **privati**.
  Per sbloccarli serve l'*audit* della YouTube API (modulo di Google).
- **Regole di YouTube:** i canali fatti in serie con contenuti ripetitivi vengono demonetizzati ("contenuti non autentici/ripetitivi").
  Per questo gli agenti evitano argomenti già fatti, variano stili e palette, e il QA aggiunge la dichiarazione di contenuto sintetico.
  Mantieni un tema reale per canale e rivedi i video prima di pubblicarli.
- **Background:** iOS sospende le app in background. Autopilota e rendering vanno lasciati in primo piano, con l'iPhone in carica.
- **Tempi:** un video da 40 s sono 1.200 fotogrammi; su A17 Pro aspettati qualche minuto per video.

## Struttura

```
CanaliAI/
├── setup.sh / build-ipa.sh      preparazione su Mac e creazione dell'IPA
├── training/                    distillazione + LoRA per specializzare i modelli
├── project.yml                  progetto XcodeGen (dipendenze MLX incluse)
├── .github/workflows/build-ipa.yml
└── CanaliAI/
    ├── App/CanaliAIApp.swift    schede Canali · Editor · Agenti · Impostazioni
    ├── Models/Models.swift
    ├── Agents/                  RuleBook, motori AI, squadra di agenti
    ├── Render/                  voce, rendering 3D, mux audio/video
    ├── YouTube/                 OAuth multi-account, upload
    ├── Store/AppStore.swift     stato + pipeline + autopilota
    ├── Views/
    └── Resources/Scene/         motore 3D (Three.js r170 + lib di cinematic-3d-video, MIT)
```

Per provare il motore 3D su un computer: `node render.mjs CanaliAI/Resources/Scene/index.html --stills 2,6,10 --sheet`
(con `render.mjs` di cinematic-3d-video), oppure apri la pagina con `?live` da un server locale.

## Novità: PC collegato, training su Mac Intel, browser YouTube
- **CanaliAI PC** (`training/pc/`): programma per il Mac, collegato solo col cavo USB. Addestra il modello e aiuta l'iPhone a fare i video. Guida: `training/pc/README.md`.
- **Modello dentro l'iPhone**: il notebook Colab `training/colab/CanaliAI_training_iPhone.ipynb` addestra il modello sulla GPU gratuita, lo converte in MLX 4-bit e lo carica su Hugging Face.
- **Browser interno**: in ogni canale ci sono "Apri YouTube Studio", le statistiche e il canale; nell'editor "Modifica in YouTube Studio". Usa Safari, quindi gli accessi a Google restano validi.

## Chi decide, piano e profilo

- **Chi decide**, canale per canale: *Decido io* (solo i video che chiedi), *Insieme* (propone, tu approvi, e prima di pubblicare ti mostra titolo, copertina e testo; e' la scelta per i canali nuovi), *Fa tutto lui*. I canali che c'erano gia' restano come prima finche' non scegli. La regola sta in un posto solo: `Regia.decidi`.
- **Piano**: in chat "dammi 3 idee", "ok la 1 e la 3", "questa no", "domani fai uno short su...", "sposta la 2 a venerdi'", "facciamo una serie su...", "ogni venerdi' curiosita' su...". Funziona anche senza modello. Se una frase non e' chiara chiede, non indovina. Le stesse cose si fanno in Canali > canale > Piano. "Aggiungi al piano" segna e basta; un ordine fa solo quel video, senza accendere l'autopilota. Un'idea e' "fatta" solo quando il video c'e': se si rompe resta in Oggi come "Video da rifare".
- **Un ok alla volta**: un "si'" risponde solo all'ultima domanda che vedi; gli altri video pronti aspettano in fila (`Agents/Domande.swift`). Se cambi titolo, testo o copertina dopo l'ok, lo richiede. Se la quota e' finita l'ok resta valido e il video riparte da solo quando l'app e' aperta.
- **Richieste alla lettera**: "di 30 secondi, tono ironico, di' "frase", evita la politica". Le applica e le ricontrolla l'app, non il modello; quelle che non sa fare le dice prima di cominciare.
- **Profilo YouTube**: "controlla il canale" dice cosa manca e prepara testi, copertina, playlist e testi dei video. Niente cambia finche' non confermi il prima/dopo. Foto profilo e nome si cambiano solo in YouTube Studio.
- **Commenti**: serve un permesso Google in piu' (Canali > canale > Commenti). Riassunto, bozze, e ogni risposta parte solo col tuo tocco.
- **Oggi**, in cima a Canali: cosa sta facendo, cosa aspetta te, cosa esce, quota usata.

Prove: `SWC=swiftc bash tools/prove/manager/run.sh` (regole, piano, comandi, testi, quota, API contro un YouTube finto) e `chat.sh` (la chat, l'autopilota e la gestione veri, con modello, video e YouTube finti).
