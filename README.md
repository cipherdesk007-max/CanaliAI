# YT Manager AI

Un'app per iPhone, con un programma facoltativo per il Mac, che da una frase scritta in chat fa un video per YouTube: cerca i fatti, scrive il testo, disegna le scene in 3D, ci mette voce e musica.
L'intelligenza artificiale lavora sui tuoi dispositivi, senza un server nostro.
A video finito ti fa vedere titolo, copertina e testo, e lo pubblica sul canale che scegli tu.

![Otto scene prese dai video dell'app](docs/immagini/scene.jpg)

*Fotogrammi disegnati dal motore dell'app durante le prove: come nasce un fulmine, come scende un sottomarino, come vola un'ape. Qui i testi sono di prova, scritti da noi.*

## Com'è fatta

### Sul Mac

Mentre disegna la sua parte di uno Short:

![La finestra del Mac mentre disegna l'atto 4 di 4 di "Come nasce un fulmine?"](docs/immagini/mac-disegna.png)

*È il programma vero, ma acceso su un computer di prova Linux con un iPhone finto: per questo il telefono si chiama "iPhone di prova" e risulta libero. Per fare presto la prova disegna solo una parte dei fotogrammi.*

### Sull'iPhone

| Si scrive in chat | Prepara il video | Si guarda la scheda | I canali |
|---|---|---|---|
| ![La chat](docs/immagini/app-chat.jpg) | ![Il video in preparazione](docs/immagini/app-lavoro.jpg) | ![La scheda da guardare prima di fare il video](docs/immagini/app-scheda.jpg) | ![I canali](docs/immagini/app-canali.jpg) |

*App vera su un iPhone simulato, con testi e canali di prova.*

## Come lavorano insieme

Il telefono comanda, il Mac aiuta. Si parlano solo col **cavo USB**.

| | Fa l'iPhone | Fa il Mac, se è collegato |
|---|---|---|
| Chat, canali, piano di pubblicazione | sì | |
| Fonti e testo | sì | solo se accendi "Testi più curati col Mac" |
| Rileggere il testo in cerca di errori grossi | sì, coi suoi controlli | una seconda lettura: propone, scegli tu |
| Figure create dall'AI | sì | |
| Disegno delle scene | sì, negli Short | sì, una parte per uno |
| Voce, musica, unione del video | sì | solo con "Coda sul Mac": allora fa tutto il video lui |
| Caricamento su YouTube | sì | mai |

- Uno **Short** si divide in parti, gli atti: chi è più veloce ne disegna di più. Al primo collegamento l'app controlla che le due macchine disegnino uguale; se no ogni video lo fa una sola.
- Se stacchi il cavo il lavoro fatto resta, e il telefono va avanti da solo.
- I **video lunghi** si disegnano solo col Mac collegato.
- Senza Mac tutto il resto funziona lo stesso.
- Se chiudi la finestra del Mac si ferma tutto; quando la riapri continua da dove era.

Guida del programma per il Mac: [training/pc/README.md](training/pc/README.md).

## Dove gira

> **Per ora è provato solo sui nostri due dispositivi: iPhone 15 Pro Max e MacBook Pro 2017 (Intel).**
> Tutto il resto di questa tabella è previsto, non provato: potrebbe funzionare male o non funzionare.

| | Serve | Provato | Previsto, non provato |
|---|---|---|---|
| **iPhone** | iOS 18 o più nuovo. Circa 12 GB liberi per i modelli AI, da scaricare una volta sola col Wi-Fi | iPhone 15 Pro Max | Altri iPhone con iOS 18, se la memoria basta (qui sotto) |
| **Mac** (facoltativo) | macOS 13.3 o più nuovo, almeno 14 GB liberi, corrente attaccata, cavo dell'iPhone | MacBook Pro 2017, Intel | Altri Mac Intel e Mac con chip Apple |

**Quanta memoria serve sull'iPhone.** Conta quella che iOS lascia all'app in quel momento, non solo quella del telefono. I numeri sono conti nostri, non misure:

| AI che scrive | Memoria libera per l'app | Quando si usa |
|---|---|---|
| 4B, quella di serie | circa 3,2 GB (almeno 2,9 se la scegli tu) | se ci sta |
| 2B, più piccola | circa 1,5 GB | se per la 4B non c'è posto: i testi possono venire peggio |

L'app sceglie da sola e lo scrive in *Impostazioni > Chip e prestazioni*. Non c'è una versione per iPad, Android o Windows.

## Installarla

**iPhone**

1. Scarica `CanaliAI.ipa` dalla release [**ultima**](https://github.com/cipherdesk007-max/YT-Manager-AI/releases/tag/ultima).
2. Il file non è firmato e non viene dall'App Store: installalo con Sideloadly, AltStore o LiveContainer, che usano il tuo Apple ID. Con un Apple ID gratuito dopo 7 giorni va reinstallata.
3. Apri l'app e tocca *Scarica tutto* in cima alla chat: arrivano i modelli AI, presi dal progetto [YT-Manager---Ai-Model](https://github.com/cipherdesk007-max/YT-Manager---Ai-Model). La voce è già dentro.

Se hai un Mac con Xcode puoi compilarla tu: [docs/tecnico.md](docs/tecnico.md#compilare-lapp).

**Mac**

Lo zip del programma non è ancora nella release: per ora si crea dal progetto con `bash tools/consegna_mac.sh`.
Poi apri lo zip e fai doppio clic su `CanaliAI-PC.command`: installa tutto da solo. I passi, compreso l'avviso di sicurezza di macOS, sono nella [guida](training/pc/README.md).

L'app e il programma si chiamano YT Manager AI, ma file, cartelle e bundle ID hanno ancora il nome di prima, CanaliAI: così aggiornando non si perde niente.

## Collegare YouTube

Si fa una volta sola, è gratis, e l'app ti guida passo per passo.

1. Nella [Google Cloud Console](https://console.cloud.google.com/) crea un progetto e abilita **YouTube Data API v3**.
2. *Schermata consenso OAuth*: tipo **Esterno**. Aggiungi tra gli **utenti di test** gli account Google dei tuoi canali.
3. *Credenziali > Crea ID client OAuth*: tipo **iOS**. L'ID pacchetto da scrivere è quello che ti mostra l'app.
4. *Pubblico > Pubblica app > Conferma*: se resta in prova, Google scollega i canali ogni 7 giorni. Google può dire "app non verificata": è la tua app, tocca *Avanzate* e continua.
5. Copia l'ID client nell'app, in *Impostazioni > Google / YouTube*.
6. *Canali > Collega un canale YouTube*. Ripeti per ogni canale.

## Che cosa non fa

- **Non chiede e non salva password.** L'accesso si fa nella pagina di Google; l'app conserva solo il permesso, nel Portachiavi dell'iPhone.
- **Non paga niente.** Nel suo browser non apre pagine di pagamento e non scrive i dati della carta.
- **Non pubblica di testa sua.** Un canale nuovo parte su *Insieme*: ti mostra tutto e aspetta il tuo ok. Pubblica senza chiedere solo se per quel canale scegli tu *Fa tutto lui*.
- **Non spaccia per vero quello che è inventato.** Storie e duelli sono detti come finzione, e i video dichiarano il contenuto sintetico.
- **Non scarica i video degli altri.** Da un link di YouTube legge titolo, descrizione e durata.

## Limiti da sapere

- **Può sbagliare.** I fatti vengono da fonti lette davvero e passano dei controlli, ma guarda sempre il video prima di pubblicarlo. Anche una figura può venire male.
- **Ci vuole tempo.** Uno Short chiede parecchi minuti, e il telefono scalda: se scalda l'app rallenta.
- **Tieni l'app aperta davanti.** iOS non lascia usare la scheda grafica alle app dietro: AI e 3D si fermano, e riprendono quando torni. Con la *Coda sul Mac* puoi bloccare il telefono, a cavo collegato.
- **YouTube ha un massimo al giorno** di caricamenti e modifiche; finito quello, l'app aspetta il giorno dopo.
- **YouTube non premia i video fatti in serie.** L'app non carica da sola un video troppo simile agli altri del canale, ma tenere un tema vero sta a te. Nessun guadagno è garantito.
- **L'addestramento sul Mac per ora è spento.** La nostra AI, fatta partendo da un modello aperto, è in lavorazione: a che punto è lo dice il [progetto dei modelli](https://github.com/cipherdesk007-max/YT-Manager---Ai-Model).

## Per chi sviluppa

| Cartella | Contenuto |
|---|---|
| `CanaliAI/` | L'app: Swift, SwiftUI e il motore 3D in `Resources/Scene` |
| `training/pc/` | Il programma per il Mac: Python e una pagina HTML |
| `tools/prove/`, `tools/tests/` | Le prove |
| `tools/telefono/` | La prova su un iPhone simulato |
| `docs/tecnico.md` | Come funziona ogni parte, con i file |
| `docs/motore.md` | L'AI sul telefono: memoria, velocità, scelte |
| `docs/novita.md` | Che cosa cambia nell'ultima versione |
| `project.yml` | Il progetto Xcode, generato con XcodeGen |

```bash
bash tools/prove/tutte.sh
```

```bash
bash training/pc/tests/tutte_insieme.sh
```

La prima riga prova la logica dell'app, la seconda il programma del Mac con un telefono finto. A ogni modifica su `main` GitHub compila l'app e la mette nella release "ultima".

## Crediti e licenze

| Che cosa | Di chi | Licenza |
|---|---|---|
| Motore 3D: parte da cinematic-3d-video, con Three.js | gli autori dei due progetti | [MIT](CanaliAI/Resources/Scene/LICENSE-cinematic-3d-video.txt) |
| AI che scrive e guarda | Qwen3.5, convertito da mlx-community; per il Mac da Unsloth | Apache 2.0 |
| AI che disegna | Bonsai Image 4B di Prism ML, da FLUX.2 klein 4B; parti di flux-2-swift-mlx | [Apache 2.0](CanaliAI/Resources/Licenze-disegno/Licenza-Bonsai-Image-Apache-2.0-e-NOTICE.txt), [MIT](CanaliAI/Resources/Licenze-disegno/Licenza-flux-2-swift-mlx-MIT.txt) |
| Dal disegno al 3D | TripoSplat di VAST, DINOv3 di Meta, Idol, Depth Anything V2 Small | [MIT](CanaliAI/Resources/Licenze-disegno/Licenza-TripoSplat-MIT.txt), [DINOv3](CanaliAI/Resources/Licenze-disegno/Licenza-DINOv3-Meta.txt), [Apache 2.0](CanaliAI/Resources/Licenze-disegno/Licenza-Idol-Apache-2.0.txt), [Apache 2.0](CanaliAI/Resources/Licenze-disegno/Licenza-Depth-Anything-V2-Small-Apache-2.0.txt) |
| Voce | Supertonic 3 di Supertone | [OpenRAIL-M](CanaliAI/Resources/Licenze-voce/Licenza-Supertonic3-modello-OpenRAIL-M.txt), codice [MIT](CanaliAI/Resources/Licenze-voce/Licenza-Supertonic-codice-MIT.txt) |
| Motore della voce | ONNX Runtime di Microsoft | [MIT](CanaliAI/Resources/Licenze-voce/Licenza-ONNXRuntime-MIT.txt), [terze parti](CanaliAI/Resources/Licenze-voce/Licenza-ONNXRuntime-terze-parti.txt) |
| Lettura delle pagine web, elenco dei modelli 3D liberi, nomi | Readability, htmldate, Objaverse, WordNet; fatti da Wikipedia | [scritte qui](CanaliAI/Resources/Licenze-fonti/Licenze-fonti.txt) |
| Mappe | Natural Earth | [scritta qui](CanaliAI/Resources/Scene/LICENSE-natural-earth.txt) |
| Caratteri | Figtree | [OFL 1.1](CanaliAI/Resources/Scene/caratteri/LICENZA-figtree.txt) |
| Idee riprese, non codice | [Off Grid AI](https://github.com/off-grid-ai/OGAM), [colibri](https://github.com/JustVugg/colibri) | MIT, Apache 2.0 |

La licenza della voce ha limiti che valgono per chi la usa: per esempio, non si diffonde una voce generata senza dire che è generata.
Le foto e i filmati liberi che l'app usa nei video restano dei loro autori: nome e licenza finiscono nella descrizione del video.
