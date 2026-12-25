# Agganci nei file esistenti

Già applicati: ecco dove sono, per non toglierli per sbaglio.

| File | Punto | Riga |
|---|---|---|
| `training/pc/motore.py` | `main()`, prima di `gui.avvia_server` | `from studio.innesto import innesta` e `innesta(m)` |
| `training/pc/CanaliAI-PC.command` | installazione librerie | `-r studio/requisiti.txt` nei due `pip install`, lo stesso file dentro `TIMBRO`, e `onnxruntime, imageio_ffmpeg` nel controllo degli import |
| `CanaliAI/Store/AppStore.swift` | fine di `init` | `Sottofondo.shared.avvia(self)` e poi `MacStudio.shared.avvia(self)` |
| `CanaliAI/Store/AppStore.swift` | `team` | `AgentTeam(engine: MacStudio.shared.scrittore(engine))` |
| `CanaliAI/Store/AppStore.swift` | `render`, dopo il controllo del copione | `if await MacStudio.shared.prova(project, canale: channel, store: self) { return }` |
| `CanaliAI/Store/AppStore.swift` | `runAutopilot`, prima di `await render(p)` | `if MacStudio.shared.affida(p, altri: …, store: self) { continue }` |
| `CanaliAI/Store/AppStore.swift` | `runAutopilot`, dopo il ciclo dei video di un canale | `await MacStudio.shared.raccogli(self)` e poi `uploadPending`; con «Coda sul Mac» si fa dopo il ciclo di tutti i canali |
| `CanaliAI/Views/EditorView.swift` | sotto «Renderizza video» | `MacFalloButton(project: p, store: store, prima: save, dopo: reload)` |
| `CanaliAI/Views/AgentsView.swift` | sotto `USBSection()` | `MacStudioSection()` |

`innesto.py` aggiunge il resto mentre il programma gira: coda, dialogo sul cavo e scheda «Video», senza toccare `gui.py` e `gui.html`.
Si appoggia a questi nomi, da non cambiare senza aggiornarlo: `Motore.prossimo / esegui / spegni / sessione / figlio / interrotto / blocco /
sveglia / _sveglio`, `motore.batteria`, `Telefono._fai / _p / afc`, `gui.azione / crea_handler / HERE` e, in `gui.html`, gli `id` `t-…`,
`nav` e le funzioni `comando`, `numero`, `cifre`, `durata`.

# Motore dei testi: perché llama.cpp

Provato a dicembre 2026. Il motore si cambia con una classe in `testo.py` (`MOTORI`).

| | llama.cpp | Colibrì 2.4.0 |
|---|---|---|
| Pronto per Mac Intel | sì, pacchetto ufficiale `macos-x64` | no, solo Apple Silicon: servono Xcode tools, Homebrew e libomp |
| Ascolto | file socket, nessuna porta | porta su 127.0.0.1; socket non documentato |

Velocità su 4 core AVX2 in un container, non su quel Mac (parti di parola al secondo, lettura / scrittura):

| Modello | File | Lettura | Scrittura |
|---|---|---|---|
| Qwen3.5 4B Q4_K_M | 2,7 GB | 27,8 | 3,9 |
| Qwen3.5 9B Q4_K_M | 5,7 GB | 14,7 | 3,2 |
| Ternary-Bonsai-2 9B Q2_0 | 2,6 GB | 8,1 | 2,5 |

Bonsai 9B è un file GGUF e gira anche con llama.cpp: occupa metà memoria del 9B normale, ma sulla sola CPU è più lento di tutti e due.
Per questo non è nel catalogo. Bonsai 27B (7,9 GB) sarebbe circa tre volte più lento ancora (stima dalle dimensioni, non provato). Flint (18-25 GB) e Inkling-2-Mini (9-18 GB) leggono dal disco
e su questo Mac non sono stati provati.
