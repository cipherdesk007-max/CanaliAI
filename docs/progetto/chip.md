# Il chip e il telefono: dove va il tempo, la memoria, il calore

> **Rivisto il 25/12/2026 dopo la critica.** Cambiati: conclusioni 1, 2, 3 e 8; velocita' dell'AI; conti rifatti su 38 s = 1.140 fotogrammi col 4B (tabella 6.0, l'unica valida); triangoli delle citta'; ricetta dei campioni unica in `PROGETTO.md` 3.4.

Studio del 25/12/2026. Solo lettura: nessun codice dell'app modificato. Base letta: `v3-uno` (f3281c3), con differenze di `v3-qualita`, `v3-esempi`, `v3-fresco`.

Come leggere i segni:
- **MISURATO**: contato qui, su questo computer. Vale per quantita' (token, triangoli, byte), **mai per i tempi del telefono**.
- **LETTO**: codice o pagina aperti da me, con link. **LETTO-estratto**: visto solo nel riassunto della ricerca, perche' il sito non e' raggiungibile da qui. Pesa meno: va riaperto.
- **IPOTESI**: conto mio. Accanto c'e' la misura (M1-M5, sezione 9) che la conferma o la butta.

**Nessun tempo di questo rapporto e' stato misurato sul telefono.** Non esiste ancora nemmeno un numero reale del 15 Pro Max dentro il progetto: `docs/motore.md` lo dice da solo.

## 1. Conclusioni

1. **Il tempo di uno Short e' quasi tutto nel 3D.** Vale col 2B di oggi. Col 4B e la catena dei perche' la scrittura sale a 2,5-4,5 minuti e pesa quanto il 3D: tabella 6.0. (IPOTESI, M2 e M4.)
2. **`takeSnapshot` e' un collo di bottiglia, ma non per il motivo che si pensa.** Non e' una copia lenta della CPU: e' un'attesa. Ogni fotogramma aspetta in fila 2-4 aggiornamenti dello schermo, e intanto la GPU sta ferma. Costo fisso stimato 35-65 ms a fotogramma, cioe' 30-60 s a Short. Quanto pesa in percentuale e' IPOTESI fino a M2.
3. **Se la geometria costi poco NON e' provato.** Per le scene leggere (7.000-75.000 triangoli per passata, MISURATO) e' probabile che contino i pixel. Per le citta' nuove no: 2-7 milioni di triangoli per passata (tabella 4.4 bis), cioe' 16-55 milioni a fotogramma con 8 campioni, circa 66-90 volte di piu'. Prima versione di questo rapporto sbagliata: diceva "via libera" senza averle contate. Finche' non c'e' M2 con la citta' intera e a meta', **si costruisce sui luoghi isolati (0,2-1,2 milioni) e sulla scienza**.
4. **Il codice sceglie la qualita' una volta sola, a telefono fresco, e tollera fino a 400 ms a fotogramma.** Se il telefono poi rallenta del 40%, non se ne accorge. Caso peggiore ammesso: 400 s per passata, e il rifacimento automatico puo' raddoppiarli.
5. **Il calore decide il risultato di una serie, non di un singolo Short.** Primo Short: chip quasi pieno. Dal terzo di fila bisogna contare sul 60-70% (LETTO-estratto, prove di giochi).
6. **Con l'app dietro niente 3D e niente MLX**, senza eccezioni utili per noi. iOS 27 ha aperto uno spiraglio (Neural Engine in sottofondo), ma chiede un permesso che LiveContainer non passa.
7. **C'e' una strada nuova non considerata in `docs/motore.md`:** Apple pubblica la ricetta ufficiale per Qwen3.5 2B e 4B su iPhone con Core AI. Serve iOS **27.2**. Da provare dopo, non adesso: non e' chiaro come usare i nostri adattatori.
8. **Il guadagno va speso in immagini migliori, non in fretta.** Obiettivo provvisorio: scheda del video in 3-6 minuti, Short finito in 6-15. Nessuna promessa in secondi all'utente prima di M2, M4 e M5.

## 2. Il telefono

| Cosa | Valore | Da dove | Perche' ci interessa |
|---|---|---|---|
| Banda della memoria | 51,2 GB/s (LPDDR5-6400) | LETTO-estratto, [cpu-monkey](https://www.cpu-monkey.com/en/cpu-apple_a17_pro) | mette il tetto alla scrittura dell'AI |
| GPU | 6 core, circa 2,15 TFLOPS | LETTO-estratto, [91mobiles](https://www.91mobiles.com/processor/apple-a17-pro-pdp). Apple non pubblica TFLOPS | tetto teorico del 3D |
| Famiglia grafica | Apple9: memoria interna dinamica, ray tracing e mesh shading in hardware | LETTO, [Apple](https://developer.apple.com/videos/play/tech-talks/111375/) | conta usare numeri a 16 bit: "FP16 executes at peak throughput" |
| Neural Engine | con pesi **e** attivazioni a 8 bit usa un percorso veloce nato con A17 Pro | LETTO, [guida coremltools](https://github.com/apple/coremltools/blob/main/docs-guides/source/opt-quantization-overview.md) | utile per modelli piccoli (occhi, voce), non prova nulla sui modelli di testo |
| Core Neural nella GPU (NAX) | **non c'e'** | LETTO, `is_nax_available()` in [MLX](https://github.com/ml-explore/mlx/blob/cfc675e9e59cb6ee29a647cf8fe87ef844eff879/mlx/backend/metal/device.cpp) vuole generazione 18 o piu' sui telefoni | i numeri di iPhone 17/18 **non si possono trasferire** al 15 Pro Max, soprattutto per la lettura della domanda |
| Codifica video | H.264, HEVC in hardware | IPOTESI forte: la scheda ufficiale Apple non si apre da qui | non e' un limite: 1080x1920 a 30 e' poco lavoro |

### Come cala nel tempo
- GPU: 70% di stabilita' su 3DMark Wild Life; fino al 50% dopo un'ora. CPU: 78% dopo 30 minuti. LETTO-estratto, [GSMArena](https://m.gsmarena.com/apple_iphone_15_pro_max-review-2618p5.php).
- Notebookcheck titola "fino al 40% in meno"; intervallo 16,4-25 in Wild Life Extreme, cioe' il 66% nel punto basso. LETTO-estratto, [fonte](https://www.notebookcheck.com/Apple-iPhone-15-Pro-Max-drosselt-in-unserem-GPU-Stresstest-bis-zu-40-ist-trotzdem-schneller-als-iPhone-14-Pro-Max.756382.0.html).
- Uso questi fattori: **1,0** fresco, **0,65** a regime, **0,5** dopo un'ora o in carica in un posto caldo. L'ultimo pezzo ("in carica") e' IPOTESI. M5.
- Sono prove con la GPU al 100%. Il nostro ciclo oggi la lascia ferma una parte del tempo, quindi scalda meno. **Se si toglie l'attesa della cattura, il telefono si scaldera' di piu'**: il guadagno reale sul lungo sara' minore di quello sul primo Short.
- iOS da' solo quattro gradini: nominal, fair, serious, critical ([LETTO](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.enum)). Nessuno dei quattro e' una temperatura. Per vedere il calo **prima** del gradino bisogna guardare i nostri ms a fotogramma: e' un termometro migliore e gratis.

### Cosa e' vietato con l'app dietro
| Lavoro | Si puo'? | Fonte |
|---|---|---|
| GPU: 3D e MLX | no, il comando torna con errore `notPermitted` | LETTO, [Apple](https://developer.apple.com/documentation/metal/preparing-your-metal-app-to-run-in-the-background) |
| GPU con `BGContinuedProcessingTask` | la documentazione dice "su dispositivi supportati"; un tecnico Apple: "won't help on the iPhone (it's not available there)" | LETTO, [guida](https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados), [forum](https://developer.apple.com/forums/thread/807957) |
| Neural Engine, da iOS 27 | si', ma con il permesso `continued-processing.inference`; senza, dietro e' vietato **sempre** | LETTO, [Apple](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.background-tasks.continued-processing.inference) |
| Tutto questo in LiveContainer | no: "Entitlements from the guest app are not applied to the host app" | LETTO, [README](https://github.com/LiveContainer/LiveContainer) |

Conseguenza: la Modalita' notte (schermo acceso, app davanti) e' la scelta giusta e resta. Il commento in `Sottofondo.swift` e' corretto sulla GPU, ma non conosce la novita' sul Neural Engine.

## 3. Memoria

### Quanta ne concede iOS
- Apple non pubblica il limite. La funzione giusta e' `os_proc_available_memory()`, che l'app usa gia'.
- Con il permesso "increased memory limit": circa **6.144 MB** su iPhone 16 Pro Max da 8 GB, misura di uno sviluppatore, senza risposta di Apple. LETTO, [forum](https://developer.apple.com/forums/thread/834805). Stesso numero citato per un 15 Pro Max: LETTO-estratto, [forum](https://developer.apple.com/forums/thread/854762).
- Senza permesso: le cifre in rete vanno da 3 a 4 GB e si contraddicono. **Non lo sappiamo.** M1.
- **LiveContainer chiede il permesso** nei suoi due file, `entitlements.xml` e `LiveProcess.entitlements` (LETTO, [file](https://github.com/LiveContainer/LiveContainer/blob/main/entitlements.xml)). Chiederlo non basta: deve averlo anche il profilo di firma. Si controlla in LiveContainer: impostazioni > JIT-Less Mode Diagnose > Entitlement File ([LETTO](https://github.com/LiveContainer/LiveContainer/discussions/388)).
- L'ospite vive nel processo di LiveContainer: il suo limite e' il nostro, e la memoria di LiveContainer si toglie dalla nostra. (IPOTESI: il README descrive `dlopen` + salto all'avvio, non lo dice in modo esplicito.)

### Quanta ne serve, fase per fase
| Fase | App | Fuori dall'app | Stato |
|---|---|---|---|
| Scrittura 2B | circa 1,5-1,7 GiB | - | conto di `BudgetMemoria`; i pesi (0,99 GiB) sono sommati dal file |
| Scrittura 4B | 2,9-3,2 GiB | - | come sopra |
| Scrittura 9B ternario | 3,15-3,5 GiB | - | come sopra |
| Voce | almeno 0,8 GB liberi richiesti dal codice; file 0,4 GB | - | LETTO, `SupertonicEngine.loaded` |
| 3D | 0,15-0,3 GB (IPOTESI) | 0,13-0,3 GB di superfici, piu' le texture | conto sotto |

Superfici del 3D a 1080x1920 (conto, non misura): due immagini HDR del compositore 33 MB, immagine del campione 17 MB, profondita' 25 MB, canvas 25 MB, ombra 2048² 17 MB, bagliore circa 15 MB. **Totale circa 130 MB.** Con 4 campioni o meno si accende anche l'MSAA 4x: circa **+100 MB**. Quindi abbassare i campioni **aumenta** la memoria.
Una texture 4096² non compressa con le sue riduzioni pesa 89 MB; l'ombra 4096² di `citta-cielo.js` 67 MB. Dieci texture 4K = 0,9 GB: e' qui che la scena puo' morire. Preferire 1024-2048 o formati compressi.

WebKit disegna in processi separati dall'app. Il loro limite non e' il nostro e `os_proc_available_memory()` **non lo vede**. Se muoiono loro, esce la pagina nera o cade la pagina. Il codice riconosce il nero ma non misura quanto manca. (IPOTESI su quanto valga quel limite.)

**La regola "mai AI e 3D insieme" (`cediAl3D`) e' giusta** e non va toccata: 3,5 GiB di modello piu' il 3D su un telefono da 8 GB e' il modo piu' facile di farsi chiudere.

## 4. Dove passa il tempo oggi: Short di 30 s = 900 fotogrammi
(Descrive il codice di oggi. Per il progetto vale 38 s = 1.140 fotogrammi: tabella 6.0.)

### 4.1 Scrittura
Token contati col vocabolario vero di Qwen3.5 sulle prove `scratchpad/fresco` (**MISURATO**):

| Caso | Chiamate | Letti | Scritti |
|---|---|---|---|
| Oggi (`v3-uno`), tutto bene | 6 | 3.397 | 468 |
| Oggi, una cosa falsa e Critico scontento | 8 | 5.256 | 925 |
| Con `v3-fresco`, tutto bene | 4 | 2.426 | 325 |
| Con `v3-fresco`, caso difficile | 6 | 3.396 | 414 |

Tetto teorico: ogni token rilegge tutti i pesi, quindi banda diviso pesi. 2B: 51,2/1,06 = **48 token/s**. 4B: 51,2/2,37 = **22**. 9B: 51,2/2,55 = **20**.
Riscontro debole: 31 token/s per Qwen3.5 2B su iPhone 15 Pro (LETTO-estratto, [Loci](https://askloci.ai/speed/iphone-15-pro/), pagina non raggiungibile da qui). Il "16 per il 4B" veniva da un blog senza link: **tolto come dato**. Il 64% del tetto applicato al 4B darebbe 14; usiamo la forbice **12-16** come IPOTESI, uguale in tutti i rapporti. A telefono caldo (0,65) scende a 8-10. Per il 9B stimo **10-14** (IPOTESI): e' piu' vicino al 4B nei byte, ma ruota i dati in float32 prima di ogni strato (LETTO, `HadamardQuantized.swift` 3.33.0).

| Modello | Lettura (IPOTESI) | Scrittura | Tempo per 3.397 + 468 token |
|---|---|---|---|
| 2B | 300/s | 31/s | circa 26 s |
| 4B | 150/s | 12-16/s | circa 52-62 s |
| 9B | 100/s | 12/s | circa 73 s |

Piu' 1-4 s di caricamento. Sulla lettura non ho trovato nessuna misura per A17 Pro: M4.

**Attenzione al futuro:** se il modello descrive anche le scene 3D, i conti cambiano. Le descrizioni in `scrive/es` sono di 401-672 token l'una (MISURATO). Otto scene da 500 = 4.000 token: 4-5,5 min col 4B. Percio' il modello **non descrive la scena**: sceglie costruttore, evento e parametri in righe corte. Un copione completo di 15-18 immagini costa cosi' 571-665 token (MISURATO).

### 4.2 Voce
Supertonic gira sulla CPU: 5 prese da 12 passi (LETTO nel codice). Una presa costa 0,26 secondi di CPU per secondo di voce (misurato in `voce-candidati.md` su un server carico; il numero di passi usato la' non e' scritto).
Conto: 28 s x 0,26 x 5 = 36 s di CPU; se quella misura era a 8 passi, 55. Con 4 thread e core piu' veloci: **6-25 s** (IPOTESI). Il codice si difende gia': se supera 2 s di lavoro per secondo di voce toglie prese, mai sotto 2.

### 4.3 Il 3D, un fotogramma alla volta
Quello che succede davvero (LETTO: `SceneRenderer.encode`, `realism.js`, e WebKit `WKWebView.mm` / `WKWebViewIOS.mm`):

1. `seek(t)`: 9 aggiornamenti della scena e **8 passate complete**, ognuna con la sua ombra 2048², sommate in HDR. Poi bagliore, colore, grana.
2. Si aspetta un `requestAnimationFrame`. WebKit li tiene vicini a 60 al secondo di serie (LETTO, `PreferPageRenderingUpdatesNear60FPSEnabled`): 0-17 ms.
3. `takeSnapshot` con `afterScreenUpdates = true` aspetta **la prossima presentazione** della pagina, **poi** la fine di una transazione grafica, **poi** un altro giro della coda principale.
4. Solo allora chiede al sistema (`CARenderServerSnapshot`) di copiare la pagina in una superficie video.
5. La CPU ridisegna l'immagine, 8,3 MB, in un altro buffer con interpolazione "alta" anche se la misura e' identica: 7,5 GB copiati a Short.
6. Il buffer va al codificatore; se e' pieno si aspetta a colpi di 5 ms.

Tutto e' **in fila**: mentre si aspettano i passi 2-6 la GPU non comincia il fotogramma dopo.

Conto (IPOTESI, M2): fisso F = 8-17 (passo 2) + 17-35 (passo 3) + 3-6 (passo 4) + 3-7 (passo 5-6) = **circa 35-65 ms**. GPU G = **30-150 ms** a chip fresco. La forbice di G e' larga perche' dipende dai pixel coperti, non dai triangoli.

| Situazione | G | F | 900 fotogrammi | Quota della cattura |
|---|---|---|---|---|
| Scena leggera, fresco | 30 | 35 | 58 s | circa 55-60% |
| **Media, fresco** | 80 | 45 | **112 s** | 36% |
| **Media, caldo (0,6)** | 133 | 45 | **160 s** | 25% |
| Pesante e caldo | 300 | 65 | 328 s | 18% |
| Massimo che il codice accetta | 400 | 45 | 400 s | 10% |

Il massimo viene da `frameBudget`: min(400, 720.000/fotogrammi). Resta **400 ms** fino a 1.800 fotogrammi (60 s), quindi anche a 40 s: 1.200 x 0,4 = 8 minuti, **piu' la cattura**, per ogni passata. Sotto quella soglia non si tocca niente.

Tolto il riscontro "30 al secondo" dal forum Apple: era uno sviluppatore, nel 2020, **su macOS** ([thread](https://developer.apple.com/forums/thread/129274)). Non dice niente del nostro telefono: 35-65 ms restano IPOTESI fino a M2.

Prima e dopo i 900 fotogrammi:
- controllo iniziale: 90 fotogrammi a 1 campione, da 1 a 4 giri: 2-15 s (IPOTESI);
- un fotogramma su 5 viene riletto dalla CPU per il controllo: altra attesa della GPU;
- **se il controllo trova un difetto nuovo si rifa' tutto**, sotto i 75 s di durata. Raddoppia la voce piu' cara.

### 4.4 Quanto e' pesante la scena (MISURATO)
Contate le chiamate WebGL in Chrome su 4 scene, look "cinematic":

| | Triangoli, 1 campione | Triangoli, 8 campioni | Chiamate, 8 campioni |
|---|---|---|---|
| `v3-uno` | 6.906 - 75.440 | 55.143 - 603.415 | 183 - 375 |
| `v3-qualita` (modelli veri) | 14.546 - 71.506 | 116.263 - 571.943 | 55 - 287 |

I numeri comprendono ombre e passate finali. Per confronto, i pixel sono 2,07 milioni x 8 = **16,6 milioni a fotogramma** prima delle sovrapposizioni. La sola somma degli 8 campioni muove circa 0,53 GB a fotogramma, cioe' almeno 10 ms di banda.
**4.4 bis. Le scene nuove, contate dopo la critica** (MISURATO dai registri `esempi/citta/*.log`, una passata; con 8 campioni moltiplicare per 8):

| Scena | Triangoli | Scena | Triangoli |
|---|---|---|---|
| stadio in citta' | 6.855.742 | casa, spaccato | 938.728 |
| terrazze, citta' intera | 4.987.946 | diga, spaccato | 651.328 |
| terrazze, spaccato | 3.486.282 | castello | 610.836 |
| stazione | 3.209.760 | casa | 583.204 |
| torre | 2.185.362 | ponte | 502.078 |
| nave, dettaglio | 1.246.604 | diga / nave | 292.598 / 202.226 |

Le scene di scienza non hanno un conteggio salvato: aggiungerlo a M2.

Perche' conta: nei fotogrammi degli esempi si vedono una distesa di sfere, solchi modellati sulle labbra, una citta' intera con foschia. (Ho visto 4 immagini per esempio, non i video.) Quella ricchezza e' **geometria e luce ambiente**, non piu' campioni. Se il chip abbia margine li' lo dice M2, non questo conto.

### 4.5 Il resto
Musica e volume 2-10 s, unione audio e video 1-3 s, copertine 3-10 s (IPOTESI). Il video finale non viene ricompresso: passa cosi' com'e' (LETTO, `Muxer`). Bene: una sola compressione.

## 5. Le alternative ufficiali per ogni collo di bottiglia

### Cattura
| Strada | Cosa cambia | Contro | Giudizio |
|---|---|---|---|
| A. `afterScreenUpdates = false` con un segno di controllo | salta il passo 3; F stimato 20-35 ms | puo' prendere il fotogramma vecchio: serve un numero disegnato in un angolo, letto e poi coperto | facile, da provare subito |
| B. **WebCodecs nella pagina**: `new VideoFrame(canvas)` -> `VideoEncoder` -> pezzi H.264 all'app | niente foto, niente copia, GPU mai ferma; F stimato 3-10 ms. Alla app arrivano circa 50 KB a fotogramma invece di 8,3 MB | **sottotitoli, titoli ed etichette oggi sono HTML sopra il canvas**: vanno disegnati nel canvas, altrimenti spariscono | **la strada giusta**, dopo M3 |
| C. Metal nativo con `CVPixelBuffer`, oppure [`RealityRenderer`](https://developer.apple.com/documentation/realitykit/realityrenderer) (iOS 18+) | massimo controllo, 16 bit, ombre meglio gestite | si riscrivono tutte le scene, i look e il controllo qualita'; il Mac userebbe un motore diverso | no adesso |
| SceneKit | - | `SCNRenderer` segnato 8.0-26.0 nella documentazione | da scartare |

Su B, cosa e' certo e cosa no:
- WebKit costruisce il `VideoFrame` direttamente dal canvas (LETTO, [WebCodecsVideoFrame.cpp](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/Modules/webcodecs/WebCodecsVideoFrame.cpp)). Interfaccia video presente su iOS da 16.4 (LETTO-estratto, [caniuse](https://caniuse.com/webcodecs)).
- **Nelle app non e' garantito**: l'interruttore dipende da `defaultPeerConnectionEnabledAvailable()` (LETTO, `UnifiedWebPreferences.yaml`). In LiveContainer va provato con `VideoEncoder.isConfigSupported`.
- Esiste una segnalazione di qualita' scarsa del codificatore, su Mac e del 2023, mentre iOS risultava normale (LETTO-estratto, [bug 258060](https://bugs.webkit.org/show_bug.cgi?id=258060)). Quindi si confronta l'immagine, non solo il tempo.
- Rete di sicurezza: se manca o viene male, resta la strada di oggi.

### GPU
1. **Campioni.** Prima versione: "4 bastano se la scena e' ferma". Ritirata: `resa.md` mostra scintille e copie che crescono sotto 8, e a 4 si accende l'MSAA (+100 MB). **Mai sotto 8 nel video finale**; 16 solo per primi piani. Tabella unica in `PROGETTO.md` 3.4.
2. **Rimisurare in corsa** a ogni stacco e adattare la scena successiva. Oggi si misura una volta, a freddo.
3. **Ombra non rifatta 8 volte** quando la luce si sposta poco: 2-4 ombre distribuite. L'ammorbidimento va guardato a occhio.
4. **Spendere in geometria sul soggetto** (pieghe, smussi), con versioni semplici per cio' che e' lontano. Quanto se ne puo' spendere: M2.
5. Bagliore a meta' risoluzione e calcoli a 16 bit negli shader nostri.
6. **Tetto da 400 ms**: non toccarlo prima di M2. Con 16 campioni e cupola il conto da' 205 ms a freddo e circa 340 a caldo: un tetto a 150 spegnerebbe proprio i primi piani belli.

### Codifica
Oggi: H.264, 12 Mbit/s, profilo High. Sono circa 45 MB per 30 s. Non e' un collo di bottiglia. Se si usa VideoToolbox: `RealTime = false`, frequenza prevista dichiarata, e risparmio energetico spento quando l'utente aspetta (LETTO, [Apple](https://developer.apple.com/documentation/videotoolbox/encoding-video-for-offline-transcoding)). HEVC darebbe piu' qualita' a parita' di peso, ma YouTube ricomprime comunque: guadagno da dimostrare.

### Scrittura
Versioni lette: **mlx-swift-lm 3.33.0**, **mlx-swift 0.33.1**, MLX **0.32.5** (`cfc675e`).

| Cosa dice il codice | Conseguenza |
|---|---|
| Sui telefoni MLX spedisce al massimo 20 operazioni o 40 MB per blocco di comandi | blocchi corti: la pausa tra i token funziona bene |
| Il limite interno di MLX e' il minore tra 1,5 volte quello consigliato e il 95% della RAM | **non protegge dal limite di iOS**: fa bene l'app a controllare da sola |
| La cache, se non si imposta, arriva a quel limite | giusto fissarla a 64-128 MB, come gia' si fa. Sul forum, passare da 512 a 64 MB ha evitato la chiusura |
| Il caricamento legge i pesi a pezzi, in parallelo | serve tenerne conto nel picco: M4 |
| Contesto compresso: 150 -> 114-122 token/s su M5 Max | a 4.096 token risparmia poco e rallenta. **No**, `motore.md` ha ragione |
| `HadamardQuantizedLinear` esclusa dagli adattatori | il 9B non puo' imparare lo stile |

Un'incoerenza da sistemare quando si programma: `project.yml` fissa mlx-swift-lm con `exactVersion`, ma lascia **mlx-swift libero** (`from: 0.33.0`). Tutto quello che abbiamo letto vale solo per 0.33.1.

**Core AI (iOS 27).** LETTO, [Apple](https://developer.apple.com/documentation/coreai) e [ricetta Qwen3.5](https://github.com/apple/coreai-models/blob/main/models/qwen3_5/README.md):
- 2B e 4B su iPhone: si', da **27.2**. Il 9B: no, solo Mac.
- 4 bit a tavolozza. Costa qualita': perplessita' (piu' bassa e' meglio) da 14,26 a 16,38 per il 2B, da 10,96 a 12,55 per il 4B.
- Nessuna velocita' dichiarata e nessun cenno agli adattatori.
- Attrazione: se usa il Neural Engine lascia fresca la GPU per il 3D. Che lo usi davvero sul nostro A17 e' IPOTESI.
- Decisione: **MLX resta.** Core AI e' una prova separata, solo se M5 dice che la scrittura scalda troppo.

## 6. Il bilancio

### 6.0 Il bilancio unico (questo vale; le tabelle sotto raccontano il codice di oggi)
38 s, 1.140 fotogrammi, Qwen3.5 4B, 5 chiamate. **Tutto IPOTESI** tranne i token dell'Autore e i fotogrammi. Freddo = primo Short; caldo = dopo due di fila (AI 0,65, GPU 0,6).

| Passo | Letti / scritti | Freddo | Caldo |
|---|---|---|---|
| Notaio: schede fatto | 1.000 / 450 | 35-44 s | 68 s |
| Spiegatore: catena dei perche' | 800 / 250 | 21-26 s | 40 s |
| Autore: atti e immagini | 1.600 / 650 | 51-65 s | 100 s |
| Riparatore, 2 giri | 1.800 / 200 | 24-29 s | 44 s |
| Occhio, 5 immagini piccole | 700 / 80 | 10-11 s | 17 s |
| Due caricamenti del modello, 5 scene, 15 immagini ferme | - | 30-60 s | 60-90 s |
| **Scheda del video pronta** | **5.900 / 1.630** | **circa 3-4 min** | **circa 5,5-6 min** |
| Voce, 5 prese | - | 8-34 s | 12-50 s |
| Musica, avvio, unione | - | 20-35 s | 30-45 s |
| 3D media, 8 campioni (80 ms) + cattura 45 | - | 142 s | 203 s |
| oppure 3D tutto primo piano 16 + cupola (205 ms) + cattura 45 | - | 285 s | 441 s |
| **Dall'ok al video** | | **circa 3-6 min** | **circa 4-9 min** |
| **Totale** | | **circa 6-10 min** | **circa 10-15 min** |

Con la cattura nuova (F 10 invece di 45) si tolgono 40 s. Un rifacimento completo aggiungerebbe di nuovo tutto il 3D: per questo si rifa' solo l'atto difettoso.

### Tempo
| Voce | Oggi (forbice) | Oggi, caso medio | Come dovrebbe essere | Perche' |
|---|---|---|---|---|
| Scrittura | 20-75 s | 26 s (2B) | 60-120 s | piu' cura: e' qui che nasce la spiegazione |
| Voce | 6-25 s | 15 s | 15 s | va bene cosi' |
| Musica, volume | 2-10 s | 5 s | 5 s | |
| Avvio e controllo del 3D | 5-25 s | 10 s | 10 s | |
| 3D: GPU | 27-270 s | 72-120 s | 90-110 s | stessi secondi, scene piu' ricche |
| 3D: attese della cattura | 30-60 s | 40 s | 3-10 s | strada B |
| Rifacimento | 0 o raddoppio del 3D | 0 | solo la scena difettosa | |
| Unione, copertine | 4-13 s | 8 s | 8 s | |
| **Totale** | **circa 1,5-8 min**; oltre 13 nel caso estremo con rifacimento | **circa 3-4 min** | **circa 3,5-5 min** | |

Tutta la tabella e' IPOTESI, tranne i token e il numero di fotogrammi.

### Memoria
| | Oggi | Come dovrebbe essere |
|---|---|---|
| Picco dell'app | nella scrittura: 1,5-3,5 GiB | uguale, con almeno 0,5 GB liberi veri |
| Durante il 3D | modello scaricato | uguale |
| Processi della pagina | circa 0,13-0,3 GB piu' texture, non sorvegliati | tetto alle texture: 0,4 GB a scena, liberate allo stacco |

### Calore
| | Oggi | Come dovrebbe essere |
|---|---|---|
| Di giorno | nessuna pausa del 3D fino a "critico" (LETTO, `Notte.respiro`) | ritmo regolare dall'inizio, come in `v3-fresco` |
| Segnale usato | i 4 gradini di iOS | anche i nostri ms a fotogramma: +25% sulla stessa scena = sta calando |
| GPU occupata nel 3D | circa 60-75%, per via delle attese | circa 80-90%: **scalda di piu'**, quindi il ritmo regolare diventa obbligatorio |
| Tre Short di fila | terzo stimato 1,4-1,6 volte piu' lento nella parte GPU | pausa breve durante voce e testo, non durante il 3D |

## 7. Cosa NON fare
- Non abbassare la risoluzione o i 30 fotogrammi: si vede subito e non tocca le attese.
- Non togliere la cattura attuale prima di avere M3 superata.
- Non far girare voce e 3D insieme "per guadagnare tempo": 15 s risparmiati, piu' memoria e piu' calore.
- Non contare su iPad, iPhone 17/18 o Mac per stimare questo telefono.
- Non puntare sul lavoro ad app chiusa.

## 8. Ordine consigliato
1. Le cinque misure (mezza giornata, codice di sola misura).
2. Sottotitoli ed etichette dentro il canvas: serve alla strada B e rende la strada A piu' leggera.
3. Strada B con ritorno automatico a quella di oggi.
4. Campioni per scena, nuova misura a ogni stacco, rifacimento della sola scena difettosa.
5. Spendere il guadagno in geometria e luce sulle scene che spiegano.
6. Unire il ritmo di `v3-fresco`.

## 9. Le cinque misure sul telefono vero

**Come:** 15 Pro Max, dentro LiveContainer, batteria sopra il 50%, senza custodia, fuori carica, 10 minuti di riposo prima. Ogni prova tre volte, si tiene la mediana. Scrivere versione esatta di iOS (27.0, 27.1 o 27.2 cambia le possibilita').

**M1. Memoria concessa.** All'avvio: memoria occupata + `os_proc_available_memory()`. Annotare la voce "Entitlement File" di LiveContainer.
- Circa 6 GB: 9B e 4B entrano. Tra 3,5 e 5: 4B tranquillo, 9B al limite. Sotto 3,2: solo 2B, e la firma e' la prima cosa da sistemare.

**M2. Un fotogramma smontato.** Tre scene (leggera, soggetto grande, citta'), 150 fotogrammi, a 1, 4 e 8 campioni. Quattro cronometri separati: disegno con `flush()`, `requestAnimationFrame`, `takeSnapshot`, copia piu' codifica. In piu' una scena con 10 volte i triangoli.
- Se attese + cattura superano 25 ms: strada B prioritaria. Se sono sotto 15: non serve, si lavora solo sulla GPU.
- Se 10 volte i triangoli costano meno del 20%: via libera alle scene ricche.
- **Obbligatoria: `terrazze` con la citta' intera (5,0 milioni), a meta' e senza citta' (solo edificio)**, a freddo e dopo 10 minuti. Se la citta' intera supera 250 ms a freddo, niente citta' intere: edificio, primo cerchio di case e sagome lontane.

**M3. WebCodecs in LiveContainer.** `isConfigSupported` per H.264 1080x1920; poi 300 fotogrammi. Confronto con la cattura attuale: ms, numero di fotogrammi, colore, nitidezza su un gradiente scuro e su un testo.
- Passa se: 300 su 300, costo fisso sotto 12 ms, differenza non visibile affiancando i fotogrammi.

**M4. L'AI vera.** La "Prova di velocita'" che l'app ha gia', con la domanda dello Sceneggiatore (1.142 token), per 2B, 4B e 9B: caricamento, lettura, scrittura, picco, minimo libero.
- Ripetere **a telefono caldo**, subito dopo un rendering. Il 4B va usato di serie se scrive almeno a 9 token/s a freddo con 0,5 GB liberi (sotto, la scheda supera i 6 minuti). Il 9B solo se sopra 10 e se i testi, letti alla cieca, sono preferiti.

**M5. Tre Short veri di fila.** Ms a fotogramma ogni 30 s, gradino di calore, batteria, tempo per fase. Una serie fuori carica e una in carica.
- Terzo Short entro 1,3 volte il primo: va bene. Oltre 1,6, o "serious" prima della fine del secondo: ritmo regolare obbligatorio e meno campioni.

## 10. Limiti di questo studio
- Nessuna prova su iPhone. Le velocita' della GPU (G) sono la parte piu' incerta: possono sbagliare di 2 volte.
- Siti non raggiungibili da qui: GSMArena, Notebookcheck, askloci, arXiv, Wikipedia, supporto Apple. I numeri presi da li' sono segnati LETTO-estratto e vanno riaperti.
- Il codice WebKit letto e' il ramo principale di oggi, non per forza quello dentro la versione di iOS del telefono.
- Il conteggio dei triangoli usa 4 scene e uno stile. Le citta' sono state aggiunte dopo (4.4 bis); la scienza no.
- Script del conteggio: `progetto/tmp-mlx/conta.js`.
