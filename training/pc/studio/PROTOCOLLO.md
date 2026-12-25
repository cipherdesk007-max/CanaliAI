# Lavori tra iPhone e Mac (versione 1)

Con il cavo collegato il Mac può fare i video e scrivere i testi. Senza cavo, o se il Mac sbaglia, l'iPhone fa tutto da solo.
Tutto passa da file nella cartella Documents dell'app (AFC, solo USB): nessuna porta, nessuna rete.

| Metà | Codice |
|---|---|
| App | `CanaliAI/Store/MacProtocollo.swift` (formato e decisioni), `CanaliAI/Store/MacStudio.swift` (uso nell'app) |
| Mac | `studio/protocollo.py` (controlli), `studio/studio.py` (coda e cavo) |

## File in `Documents/lavori-mac/`

| File | Chi scrive | Cosa contiene |
|---|---|---|
| `mac.json` | Mac, ogni 4-9 s | `{v, mac, video:{pronto, secondi_per_secondo, secondi_fissi, motivo}, testo:{pronto, modello, parole_al_secondo, motivo}, occupato}` |
| `scena/<sha256>/` | app | `index.html` e `scene.bundle.js` dell'app installata; il nome è lo sha256 dei due file uno dopo l'altro |
| `<ID>/lavoro.json` | app | `{v, id, tipo, creato, video \| testo}` |
| `<ID>/presa.json` | Mac | "lo faccio io" |
| `<ID>/stato.json` | Mac | `{v, id, fase, progresso, mancano_s, dettaglio}`; fasi: `in_coda copione voce audio immagini unione consegna errore` |
| `<ID>/anteprima.jpg` | Mac | ultimo fotogramma, piccolo |
| `<ID>/consegna/` | Mac | `esito.json` più `video.mp4` e `miniatura.jpg`, con byte e sha256 di ogni file |
| `<ID>/ritirato.json` | app | "ci penso io" |

`<ID>` è un UUID maiuscolo. Ogni altro nome viene ignorato, e i percorsi si costruiscono solo con ID, impronte e nomi fissi.

- **`video`**: progetto, regole del canale (mai account o email), `spec` della scena, `audio` (battute già divise in pezzi da leggere,
  ritmo, musica, seme), `scena` (impronta).
- **`testo`**: istruzioni e domanda già scritte dall'app. La risposta torna com'è, e la controlla l'app con ScriptParser come sempre.

## Regole
1. **Tutto o niente.** Cartelle e file compaiono con un cambio di nome, mai a metà.
2. **Decide l'app.** Un lavoro finisce in un modo solo: l'app importa `consegna/` oppure scrive `ritirato.json` e fa da sola.
   Se c'è già `consegna/` non si può ritirare; se è ritirato, una consegna arrivata dopo non vale.
3. **Quando l'app fa da sola**: niente segni di vita dal Mac per 60 s, lavoro non preso entro 90 s, avanzamento fermo per 12 minuti
   (4 per i testi), fase `errore`, oppure consegna rovinata (byte, sha256, numero di scene).
4. **Un orologio solo.** L'età dei file si legge dalla loro data sull'iPhone, quindi l'ora del Mac non conta.
5. **Il Mac non rifà niente.** Se il cavo si stacca continua e consegna al ritorno, a meno che l'app abbia ritirato il lavoro.
   Dopo un crash riparte dall'ultimo pezzo da 5 secondi. Lo stesso progetto chiesto due volte vale una volta sola.
6. **L'app che si chiude** ricorda il lavoro affidato: al riavvio lo importa, lo aspetta o lo rifà.
7. **Versioni diverse**: il Mac risponde `errore`, l'app ignora un `mac.json` di un'altra versione. In tutti e due i casi lavora l'iPhone.

## Chi fa il video
Il Mac misura da solo i millesimi a fotogramma su più aspetti e formati, e la voce. Poi corregge con i tempi veri degli ultimi 5 video.
L'app misura i video fatti dall'iPhone. Il Mac lavora se il suo tempo previsto è almeno il 5% più basso.
Finché l'iPhone non ha mai fatto un video si prova il Mac, se è sotto i 20 secondi per secondo di video. Nelle impostazioni si può forzare.
