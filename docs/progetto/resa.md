# Perche' un 3D sembra professionale e il nostro no

> **Rivisto il 25/12/2026 dopo la critica.** Cambiati: racconto e portata della prova A, obiettivo sulle scintille, campioni e costi, definizione di copertura.
Studio del 25/12/2026. Nessun file dell'app e' stato modificato. Prove in `/tmp/claude-0/s/504466622366/scratchpad/progetto/resa-prove`.

Segni: **MISURATO** (come), **LETTO** (fonte), **LETTO-estratto** (visto nel riassunto di una ricerca, pagina non aperta), **IPOTESI** (come verificarla).

## 0. In breve
1. **Il motore non e' la causa.** I difetti che si vedono nascono da quattro scelte nel nostro codice: rilievo che scintilla, luce sotto pelle finta, luce d'ambiente senza ombra propria, foschia che parte da zero metri. Lo stesso WebGL porta le scintille sulle labbra da 26,3 a 16,7 per mille col solo filtro e a 5,2 con **quattro** ritocchi insieme (MISURATO su **una** scena, un fotogramma, 360x640: indizio forte, non dimostrazione).
2. **Piu' campioni non bastano.** Da 8 a 32 campioni il tempo sale di circa 2,7 volte e le scintille calano solo da 26,3 a 23,7 per mille (MISURATO). Si stava pagando nel posto sbagliato.
3. **Il secondo limite sono i modelli**, non la luce: labbra a imbuto, celle a giraffa, scatole a spigolo vivo. Nessun effetto finale li salva.
4. **Motore consigliato (decisione di costo, non dimostrazione di qualita'): restare su Three.js/WebGL 2** dentro la pagina, uguale su iPhone e Mac, e usare Blender solo in officina, per preparare i modelli una volta. RealityKit e Metal: no adesso. WebGPU: solo come prova.

## 1. Cosa ho visto e cosa no
- Esempi: immagini pubbliche ferme. Le immagini davvero diverse sono 2 per le labbra e 3 per l'architettura (MISURATO in `video.md`). **Movimento, durata e montaggio degli esempi: ignoti.** Tutto cio' che dico sul loro movimento sarebbe invenzione, quindi non lo dico.
- Con che programma siano fatti: ignoto. L'aspetto del video di architettura (ombre a bordo netto, foschia, vetri semplici) e' compatibile con un motore in tempo reale: IPOTESI, verificabile solo chiedendo all'autore.
- Nostri: `anteprima`, `q3d`, `esempi`. I fotogrammi di `esempi` sono di un ramo ancora in lavorazione, piu' nuovo di `anteprima`.
- iPhone e Mac non li ho: **nessun tempo qui e' misurato sul telefono**. I miei tempi vengono da un disegno via software (SwiftShader) su una macchina carica: valgono solo come confronto rozzo.

## 2. Gli esempi in numeri
MISURATO sui fotogrammi con `mis.py` e `m2.py`. "Luminosita'" e' il valore a schermo 0-1. "Scintille" = pixel molto piu' chiari dei vicini. Gli esempi sono piccoli e compressi, e la compressione toglie scintille: il divario vero e' un po' minore.

| | Esempio | Nostro | Che cosa vuol dire |
|---|---|---|---|
| Labbra: area del soggetto | 43,6% del fotogramma intero (61,5% se si tolgono i 250 px in alto) | 45% (`anteprima`), 41% (ramo nuovo), misurati col ritaglio | da noi e' piu' piccolo: il confronto giusto e' col 61,5. **D'ora in poi si misura solo sul fotogramma intero, con la mappa a colori piatti** |
| Labbra: saturazione tipica | 0,64 | 0,78, poi 0,71 | rosso troppo carico |
| Labbra: luminosita' tipica | 0,32 | 0,23-0,24 | carne piu' scura: sembra lacca |
| Labbra: scintille per mille | 0,17 | 36, poi 26 | la "grattugia" bianca |
| Labbra: dettaglio fine rispetto alla luce | 2,8% | 12,8%, poi 8,2% | rilievo troppo forte e troppo fitto |
| Citta', parte vicina: 5% piu' scuro | 0,10 | 0,32 | da noi manca il nero: velo grigio |
| Citta', parte vicina: distacco scuro-chiaro | 0,48 | 0,36 | immagine piatta |
| Citta', parte vicina: colori forti (95%) | 0,59 | 0,33 | da loro il palazzo arancio stacca, da noi e' uno fra tanti |
| Atomi: saturazione tipica / forte | 0,06 / 0,59 | - | quasi tutto grigio, pochi colori: per questo i colori contano |

**La lezione degli esempi:** forme semplici, pochi colori, luce ampia, neri veri da vicino, un solo soggetto enorme. Non c'e' un effetto speciale che ci manca.

## 3. Le prove fatte
### Prova A: labbra, stessa scena, una causa alla volta
Immagine: `resa-prove/labbra-AB.png` (da sinistra: com'e', senza luce rossa, con filtro delle scintille, tutto insieme). 360x640, 8 campioni.

| Variante | Scintille /1000 | Dettaglio fine | Rosso medio (R,G,B) |
|---|---|---|---|
| com'e' oggi | 26,3 | 8,2% | 0,54 0,19 0,20 |
| com'e', 2 campioni | 38,3 | 9,7% | uguale |
| com'e', 32 campioni | 23,7 | 8,0% | uguale |
| senza luce rossa finta | 30,1 | 10,6% | 0,41 0,16 0,18 |
| filtro scintille | 16,7 | 7,5% | uguale |
| **filtro + rilievo a meta' + luce rossa al 25% + controluce al 30%** | **5,2** | 5,5% | 0,44 0,17 0,17 |
| lo stesso, con 2 campioni | 13,4 | 6,4% | uguale |

MISURATO. Conclusioni: l'alone rosso sparisce togliendo **una riga** di luce. Il filtro **da solo**, a 8 campioni, porta 26,3 -> 16,7: utile ma non basta. I **quattro ritocchi insieme** (filtro, rilievo a meta', luce rossa al 25%, controluce al 30%) arrivano a 5,2, e a 13,4 con 2 campioni: e' tutto il pacchetto, non il filtro, che a 2 campioni batte la scena attuale a 32. L'obiettivo "sotto 3 col filtro" e' **smentito da questa stessa prova**.
**Quanto vale:** una scena, un fotogramma fermo, 360x640, scena con gli interruttori cancellata. Va rifatta con codice salvato, 1080x1920, tre soggetti (labbra, cellula, metallo), 30 fotogrammi in movimento, e con il filtro da solo a 2 e a 8 campioni. Resta da fare: il colore e' ancora troppo scuro e la forma e' sbagliata.

### Prova B: distesa di sfere, luce attuale contro cupola con ombre
Immagine: `resa-prove/sfere-AB.png` (emisfero attuale; cupola a 8; cupola a 32; esempio). Al posto della luce d'ambiente senza ombre, una luce che a ogni campione arriva da un punto diverso della cupola, con la sua ombra.
- MISURATO: tempo +28% a parita' di campioni (15,9 contro 20,5 s via software, macchina carica: indicativo).
- Guadagno visto: spariscono la macchia d'ombra netta e la dominante azzurra; le sfere si scuriscono dove si toccano.
- **Limite onesto:** con sola cupola le zone lontane diventano troppo scure, e a 8 campioni si perdono del tutto. L'esempio ha anche un riempimento frontale ampio. Serve quindi cupola + riempimento debole senza ombre; 16 campioni solo nei primi piani. Costo: 16 campioni con cupola = 2 x 1,28 = **2,56 volte** gli 8 di oggi. Non e' una ricetta gia' pronta.

## 4. Smontaggio della resa: perche' funziona, com'e' da noi
| Voce | Perche' conta | Noi oggi (LETTO nel codice) | Giudizio |
|---|---|---|---|
| **Forma** | l'occhio riconosce la sagoma prima di tutto | labbra = un profilo unico spinto lungo la bocca (`scienza-organici.js`, `PROFILO`): esce un imbuto, col collo sotto il labbro | **grave** |
| **Bordi smussati** | nel vero nessuno spigolo e' infinitamente affilato e il bordo prende luce ([manuale Blender](https://docs.blender.org/manual/en/dev/modeling/meshes/editing/edge/bevel.html), LETTO-estratto) | `objects.js` usa scatole smussate; **scienza e citta' no**: `BoxGeometry` pura per cubo, magnete, teca, blocco di pelle, auto | medio, facile |
| **Materiali fisici** | dielettrici riflettono circa 4% di fronte e di piu' di taglio ([Filament](https://github.com/google/filament/blob/main/docs/Filament.md.html), LETTO) | il modello c'e' gia' (`MeshPhysicalMaterial`): bene. Errore: lacca quasi ovunque, e su pelle e labbra segue pure il rilievo | regolazione |
| **Scintille** | un rilievo piu' fine di un pixel va trasformato in ruvidita'. Filament allarga la ruvidita' di base **e** della lacca ([codice](https://github.com/google/filament/blob/main/shaders/src/surface_shading_lit.fs), LETTO) | Three.js r170 calcola la correzione da `nonPerturbedNormal`, cioe' la superficie **senza** il nostro rilievo ([codice](https://github.com/mrdoob/three.js/blob/r170/src/renderers/shaders/ShaderChunk/lights_physical_fragment.glsl.js), LETTO). Quindi il nostro rilievo non e' mai filtrato | **grave, poche righe** |
| **Rilievo** | deve sfumare con la distanza | `scienza-mat.js` lo ricava da differenze fra pixel vicini (`dFdx`): stesso valore in blocchi di 2x2. I rumori fini (`vn(vP*70.)`) non sfumano mai. La citta' invece lo fa bene, con `fwidth` | **grave** |
| **Sotto pelle** | la luce entra, si sparge ed esce vicino: ammorbidisce il passaggio luce-ombra. Senza, anche mappe ottime non sembrano pelle ([GPU Gems 3](https://developer.nvidia.com/gpugems/GPUGems3/gpugems3_ch14.html), LETTO-estratto) | non sparge niente: **somma** un rosso, piu' un bordo rosso ovunque guardi di taglio (`pow(nv,3.)*.5`). E' un contorno luminoso, non pelle | **grave** |
| **Luce diffusa** | una luce grande da' passaggi morbidi | pannelli morbidi solo nei riflessi; la luce vera e' un punto lontano con raggio 0,45 a circa 9 unita', cioe' 2-3 gradi | medio |
| **Ombre morbide** | l'ombra e' netta al contatto e sfuma lontano | `scienza`: 8 copie della stessa ombra. Citta': `shadow.radius` impostato ma **senza effetto** con `PCFSoftShadowMap` ([codice ombre r170](https://github.com/mrdoob/three.js/blob/r170/src/renderers/shaders/ShaderChunk/shadowmap_pars_fragment.glsl.js), LETTO: quel ramo non usa il raggio) | medio |
| **Occlusione** | dove due cose si toccano arriva meno luce: da' peso e contatto | `scienza`: **nessuna**. Citta': una mappa dall'alto. Modelli veri di `v3-qualita`: gia' calcolata nei vertici, bene | **grave** |
| **Riflessi** | servono ambienti ricchi, non sfondi vuoti | `scienza`: 5 rettangoli in una stanza nera. `v3-qualita`: 18 ambienti fotografici | facile |
| **Foschia** | separa i piani lontani, ma lascia i neri vicini | parte dalla camera: 11% a 150 m e 22% a 300 m col meteo "velato", che e' quello di serie (conto con la nostra formula) | **grave, una riga** |
| **Colore** | curva unica che tenga la tinta nelle luci forti. AgX porta i colori forti verso il bianco come una camera ([Blender 4.0](https://wiki.blender.org/release_notes/4.0/color_management/), LETTO-estratto) | tre curve diverse secondo lo stile; la scienza e' fissata su ACES | medio |
| **Profondita' di campo** | dirige lo sguardo, se il soggetto resta nitido | la camera si sposta uguale per tutti i pixel: con N campioni si vedono **N copie nette**, non una sfocatura. Spiega i doppi contorni di rover e montagna (IPOTESI: rifarli a 32 campioni) | **grave quando i campioni calano** |
| **Mosso** | 180 gradi = meta' fotogramma, abitudine del cinema | c'e', stesso limite delle N copie | regolazione |
| **Antialias** | bordi puliti | buono da 8 campioni in su; il codice puo' scendere a 2 | tenere almeno 8 |
| **Grana** | rompe le bande nei neri a 8 bit | 0,014 in scienza va bene; 0,035 in "cinematic" sporca gli oggetti chiari | abbassare |
| **Movimento** | sezione 6 | oggetti che galleggiano e pulsano sempre | **grave, facile** |

**Regola per non vedere le copie** (conto): distanza fra copie sotto 1,5 pixel. Con 8 campioni la sfocatura non superi circa 4 pixel di diametro e il mosso 12 pixel. Con 32 campioni: 8 e 48 pixel. Oltre serve una sfocatura fatta dopo, sulla profondita'.

## 5. Difetto per difetto, con la causa
| Fotogramma | Si vede | Causa |
|---|---|---|
| `anteprima/1-scienza`, labbra | punti bianchi | rilievo non filtrato + lacca che lo segue. MISURATO, prova A |
| stesso | alone rosso | termine finto sotto pelle + controluce a 30. MISURATO, prova A |
| stesso | pelle a scaglie piatte | celle troppo grandi e derivata a blocchi 2x2 |
| stesso | righello falso | **MISURATO**: 131 pixel per 8,4 mm, ma 65 pixel per "5 cm". Errore di **12 volte**. Il righello ha lunghezza fissa (18% del lato corto) e il testo viene dal copione: `scale()` in `scienza.js` |
| `1-scienza`, pelle | blocco da catalogo | spigoli vivi, disegno stirato sui lati, celle di grasso tutte uguali, vasi appoggiati come cavi |
| stesso | etichette addosso | la posizione non evita gli altri riquadri |
| `esempi/scienza`, molla e pendolo | ombra staccata e netta | luce laterale quasi puntiforme, nessun contatto |
| stesso, pendolo | scia di palline fantasma | copie disegnate, non mosso vero |
| stesso, caffeina | carbonio perso nel nero | materiale quasi nero su fondo `#010102`, poco bordo |
| stesso, Terra | macchia bianca sull'oceano e riga sull'equatore | riflesso del pannello e giunzione del disegno (IPOTESI: togliere una cosa per volta) |
| stesso, Luna | crateri a stampino | tutti con la stessa sezione, niente mari ne' raggi |
| stesso, galassia | bordo dritto del rettangolo | la dissolvenza non arriva a zero prima del bordo |
| stesso, buco nero | tutto nero | lo shader **non compila** (`modelMatrix` non dichiarata nel frammento, MISURATO in `c.log`). Lavoro in corso, ma il controllo deve bocciarlo |
| `esempi/citta` | velo grigio, neri a 0,32 | foschia da zero metri: il 12% di grigio chiaro in luce lineare, a schermo, porta il nero verso 0,3 (conto) |
| stesso | tutto alla stessa importanza | palazzo protagonista poco piu' saturo dei vicini |
| stesso | linee bianche sui tetti e sull'acqua | riflessi sottili piu' piccoli di un pixel |
| `q3d/g_f` | oggetti veri ma da videogioco | controluce azzurro e viola uguale per tutto, prato e terra stirati, soggetto piccolo, sottotitolo sopra |
| `anteprima/3-spazio`, rover | contorni doppi | poche copie di sfocatura |
| stesso, rover | ruote azzurre | colore del modello sbagliato: va corretto nel modello, non con la luce |
| `4-montagna` | ghiaccio di plastica, contorni doppi | neve troppo lucida e azzurra + copie |

**Una nota sui tempi:** la scena di citta' ha 5,0 milioni di triangoli e 51.685 copie (MISURATO in `esempi/citta/a.log`). Per 8 campioni sono circa 40 milioni a fotogramma. E' il punto da provare sul telefono prima di aggiungere altro.

## 6. Movimento
- Il moto uniforme sembra meccanico; partenze e arrivi graduali no ([web.dev](https://web.dev/articles/the-basics-of-easing), LETTO-estratto). Le nostre curve in `math.js` sono giuste: e' l'uso che sbaglia.
- LETTO in `main.js`: ogni oggetto **galleggia** (`sin(lt*1.3)`), **oscilla** di mezzo radiante, **pulsa** coi bassi (2,5%) ed entra con rimbalzo. In una spiegazione il movimento deve voler dire qualcosa: se tutto si muove sempre, nulla spiega. Effetto giocattolo.
- Regole proposte (IPOTESI, da votare in confronto alla cieca):
  1. Un movimento per frase, legato alla parola detta.
  2. Arrivo senza rimbalzo per scienza e luoghi. Rimbalzo solo se l'oggetto e' davvero elastico.
  3. Le parti partono sfasate di 2-4 fotogrammi, non insieme.
  4. Finita l'azione, il soggetto sta fermo; si muove solo la camera, piano.
  5. Camera su una curva sola per inquadratura. Quella della citta' (`citta-luogo.js`) e' gia' fatta bene.
  6. Nessun tremolio a mano nello spazio, nel microscopico e nelle sezioni.

## 7. Quale motore
### WebGL 2 / Three.js nella pagina (oggi)
- Fa gia': materiali fisici, ombre, luce HDR, somma di campioni. L'occlusione calcolata sullo schermo (`GTAOPass`) e' gia' tra i moduli di Three.js r170 (LETTO).
- Manca: raggi veri. Per i nostri soggetti si aggira con cupola campionata e modelli preparati.
- **Stesso codice su iPhone e Mac** (LETTO: `training/pc/studio/pagina.js` disegna la stessa pagina). Vantaggio enorme: una scena corretta si corregge per tutti e due.
### WebGPU
- Acceso di serie in iOS 26 (LETTO-estratto, [stato](https://github.com/gpuweb/gpuweb/wiki/Implementation-Status)). Nella vista web di un'app: solo una risposta sul [forum Apple](https://developer.apple.com/forums/thread/770862), quindi IPOTESI. Verifica: leggere `navigator.gpu` nell'app in LiveContainer.
- Da solo **non cambia l'aspetto**. Serve per i raggi: [three-gpu-pathtracer](https://github.com/gkjohnson/three-gpu-pathtracer) oggi richiede WebGPU e Three.js r188 (LETTO); noi siamo a r170. Nessun tempo su iPhone trovato.
### RealityKit in Swift
- `RealityRenderer` disegna su una texture Metal, da iOS 18 ([Apple](https://developer.apple.com/documentation/realitykit/realityrenderer), LETTO).
- iOS 27 aggiunge luce sotto pelle vera ([Apple](https://developer.apple.com/documentation/realitykit/physicallybasedmaterial/subsurfaceweight-swift.property), LETTO) e ombre morbide con dimensione della luce, documentate per i faretti ([Apple](https://developer.apple.com/documentation/realitykit/spotlightcomponent/shadow/lightsize), LETTO). Prima l'ombra era a bordo netto ([WWDC26, 279](https://developer.apple.com/videos/play/wwdc2026/279/), LETTO).
- Contro: le impostazioni della camera pubblicate sono solo antialias, sfondo e curva tonale (LETTO): sfocatura e occlusione vanno scritte da noi. Si riscrivono tutte le scene, e **quelle funzioni non girano sul Mac del 2017** (chiedono macOS 27).
### SceneKit
- Ha gia' occlusione, sfocatura e mosso nella camera (LETTO), ma Apple lo tiene in sola manutenzione ([Apple](https://developer.apple.com/documentation/realitykit/bringing-your-scenekit-projects-to-realitykit), LETTO-estratto). Non si comincia oggi un progetto li'.
### Metal scritto da noi
- Massimo controllo e raggi in hardware: Apple dichiara fino a 4 volte piu' veloce del calcolo software (LETTO-estratto). Ma significa rifare il motore. Il guadagno rispetto a WebGL corretto e' piccolo finche' i modelli sono questi.
### Blender sul Mac Intel 2017
- 4.5 LTS e' l'ultima versione per Intel, curata fino a luglio 2027; la 5.0 chiede Apple Silicon (LETTO-estratto, [annuncio](https://devtalk.blender.org/t/deprecation-and-removal-of-macos-intel-builds-in-blender-5-0/38835)).
- Cycles sulla scheda grafica AMD/Intel: tolto dalla 4.3; ultima la 4.2 (LETTO-estratto, [annuncio](https://devtalk.blender.org/t/cycles-remove-support-of-metal-with-amd-intel-gpus-for-4-3-and-onwards/35098)). Dalla 4.3 resta il processore.
- EEVEE su Radeon di quegli anni: segnalati [nero in anteprima su Pro 580](https://projects.blender.org/blender/blender/issues/122729) e [blocco su iMac](https://projects.blender.org/blender/blender/issues/117944), versioni di prova (LETTO-estratto). Oggi: da provare sul Mac vero, di cui non conosciamo la scheda.
- Tempo: uno Short da 30 s ha 900 fotogrammi. A 30 s l'uno sono 7,5 ore (conto). I tempi veri su quel Mac non li ho.
- **Uso giusto: officina.** Modellare, smussare, calcolare occlusione e rilievo **una volta**, salvare il modello compatto e usarlo su iPhone e Mac. E' lo schema gia' avviato in `v3-qualita/CanaliAI/Resources/Scene/modelli`.

### Decisione
**Three.js/WebGL 2 corretto + modelli preparati in Blender.** Perche': le cause misurate sono nostre e si tolgono qui; una sola scena per due macchine; nessuna riscrittura mentre si alza la qualita'. Si riapre la scelta solo se, dopo i primi 13 punti della lista, un confronto alla cieca dice ancora "non basta" e il motivo e' la luce, non la forma.

## 8. Costo per fotogramma
| Voce | Costo | Stato |
|---|---|---|
| Chip grafico A17 Pro | circa 2,15 TFLOPS; cala al 60-70% a caldo | LETTO-estratto, `chip.md` |
| Disegno di oggi, 1080x1920, 8 campioni | 30-150 ms a fresco | IPOTESI, conto in `chip.md` |
| Cattura del fotogramma | 35-65 ms fissi | IPOTESI, `chip.md` |
| Limite accettato dal codice | 400 ms per uno Short da 30 s | LETTO, `Models.swift` |
| Filtro scintille | trascurabile: poche operazioni | IPOTESI: i miei tempi sono troppo rumorosi per dirlo |
| Cupola con ombre | +28% via software | MISURATO sulla prova; sul telefono IPOTESI |
| Occlusione sullo schermo | 0,5 ms su PS4 a 1080p ([Activision](https://www.iryoku.com/downloads/Practical-Realtime-Strategies-for-Accurate-Indirect-Occlusion.pdf)); 2,39 ms su grafica integrata Intel ([XeGTAO](https://github.com/GameTechDev/XeGTAO)) | LETTO-estratto / LETTO. Su A17: 1-3 ms per passata, IPOTESI |
| Sotto pelle sullo schermo | 0,49 ms a 1080p su Radeon HD 7970 ([Jimenez](https://graphics.unizar.es/papers/Separable-Subsurface-Scattering.pdf)) | LETTO-estratto. Su A17: 1-2 ms, IPOTESI |
| Smussi e modelli preparati | piu' triangoli, zero passate | IPOTESI |

Conto rifatto su 38 s = 1.140 fotogrammi: 80 ms x 2,56 = **205 ms a freddo e circa 340 a caldo**. Tutto lo Short cosi' = 4,8 minuti a freddo, 7,4 a caldo, cattura compresa. Quindi 16 campioni **solo nelle immagini in primo piano** (circa un terzo del video), 8 altrove. Nella citta' mai, finche' non c'e' M2. Tabella unica: `PROGETTO.md` 3.4.

## 9. Lista ordinata: guadagno visibile diviso lavoro
Voti 1-5 miei (IPOTESI, tranne dove c'e' una prova). Indice = guadagno / lavoro.

| # | Cosa | Guadagno | Lavoro | Indice | Come si controlla |
|---|---|---|---|---|---|
| 1 | Filtro scintille su ruvidita' e lacca, dalla superficie **con** il rilievo | 5 | 1 | 5 | col solo filtro sotto 17 per mille (oggi 26); sotto 6 dopo i punti 1, 2 e 12 insieme. Sotto 3 e' un desiderio, non un risultato |
| 2 | Togliere il bordo rosso finto; controluce al 30% | 5 | 1 | 5 | nessun bordo piu' rosso dell'interno |
| 3 | Foschia che comincia dopo il soggetto, sotto il 2% da vicino | 4 | 1 | 4 | 5% piu' scuro sotto 0,15 nella parte vicina |
| 4 | Righello calcolato dalla stessa scala della quota | 4 | 1 | 4 | errore sotto 5% (oggi 12 volte) |
| 5 | Via galleggiamento, pulsazione e rimbalzi negli Short che spiegano | 4 | 1 | 4 | fermo dopo l'azione |
| 6 | Tavolozza: fondo e contorno quasi grigi, protagonista saturo, al massimo 3 tinte | 4 | 1 | 4 | confronto con i valori della sezione 2 |
| 7 | Soggetto piu' grande e mai sotto il testo | 4 | 1 | 4 | copertura sul fotogramma intero, mappa a colori piatti: 40% primo quadro e macro, 25% medio |
| 8 | Limite a sfocatura e mosso secondo i campioni; mai sotto 8 nel video finale, ne' sul telefono ne' sul Mac | 3 | 1 | 3 | nessun contorno doppio |
| 9 | Ambienti fotografici di `v3-qualita` anche per la scienza | 3 | 1 | 3 | riflessi con forme vere |
| 10 | Una sola curva di colore (AgX, da confrontare alla cieca) | 3 | 1 | 3 | tinta stabile nelle luci |
| 11 | Cupola con ombre + riempimento debole (8 campioni; 16 nei primi piani); luce chiave 5-7 volte piu' grande | 5 | 2 | 2,5 | contatto visibile, nessuna ombra netta |
| 12 | Rilievi che sfumano con la distanza, come gia' fa la citta' | 4 | 2 | 2 | nessuno sfarfallio su 30 fotogrammi |
| 13 | Smussi su ogni spigolo di scienza e veicoli | 3 | 2 | 1,5 | filo di luce sui bordi |
| 14 | **Modelli veri** per i 20 soggetti piu' usati, partendo da labbra e pelle, preparati in Blender | 5 | 4 | 1,25 | riconosciuto in mezzo secondo da chi non sa il titolo |
| 15 | Sotto pelle vero sullo schermo, solo per pelle, foglie, cera | 3 | 3 | 1 | passaggio luce-ombra morbido, senza bordo |
| 16 | Prova dei raggi in WebGPU | 3 | 5 | 0,6 | solo se la decisione si riapre |

**Ordine di lavoro:** quello della tabella. Unica eccezione: i modelli veri (punto 14) hanno indice basso ma sono **obbligatori**, perche' dopo i punti prima saranno il limite rimasto. Vanno cominciati in parallelo.

**Licenze:** il metodo di Jimenez ha codice pubblico con obbligo di citazione (LETTO, [separable-sss](https://github.com/iryoku/separable-sss)); XeGTAO e' MIT (LETTO). Modelli: solo fonti con licenza scritta, nome dell'autore salvato col file.

## 10. Prove che decidono, sul telefono
1. Labbra, sfere e citta' a 8 e 16 campioni: ms per fotogramma, a freddo e dopo 10 minuti.
2. Citta' con meta' triangoli: se il tempo scende molto, il collo sono i triangoli.
3. `navigator.gpu` dentro l'app in LiveContainer.
4. Confronto alla cieca: coppie nostro prima/dopo ed esempio, a 5 persone, domanda sola: "quale sembra fatto da un professionista?".
5. Sul Mac: modello della scheda grafica e versione di macOS, poi una scena EEVEE con Blender 4.5.

## 11. Cosa non so
- Come si muovono gli esempi e con cosa sono fatti.
- Ogni tempo reale su A17 Pro e sul Mac.
- Per ripetere la prova A: `ab.js` e i misuratori sono in `resa-prove`, ma la copia della scena con gli interruttori e' stata cancellata; va rifatta da `v3-esempi` (interruttori su sss, rilievo, filtro, controluce in `scienza-mat.js` e `scienza.js`).
- Se la prova A regge a 1080x1920: fatta a 360x640, dove un pixel copre 3 volte piu' rilievo.
- Pagine non raggiungibili da qui (webkit.org, manuale Blender, threejs.org): quelle voci sono segnate LETTO-estratto.
