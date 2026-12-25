# Agganci da mettere nei file esistenti

Sono tutti in `agganci.patch`, preparata su `f4b539b`: `git apply training/pc/studio/agganci.patch`. Se i file sono cambiati, a mano:

| File | Punto | Riga |
|---|---|---|
| `training/pc/motore.py` | `main()`, prima di `gui.avvia_server` | `from studio.innesto import innesta` e `innesta(m)` |
| `training/pc/CanaliAI-PC.command` | installazione librerie | `-r studio/requisiti.txt` nei due `pip install`, lo stesso file dentro `TIMBRO`, e `onnxruntime, imageio_ffmpeg` nel controllo degli import |
| `CanaliAI/Store/AppStore.swift` | fine di `init` | `MacStudio.shared.avvia(self)` |
| `CanaliAI/Store/AppStore.swift` | `team` | `AgentTeam(engine: MacStudio.shared.scrittore(engine))` |
| `CanaliAI/Store/AppStore.swift` | `render`, dopo il controllo del copione | `if await MacStudio.shared.prova(project, canale: channel, store: self) { return }` |
| `CanaliAI/Views/AgentsView.swift` | sotto `USBSection()` | `MacStudioSection()` |

`innesto.py` aggiunge il resto mentre il programma gira: coda, dialogo sul cavo e scheda «Video», senza toccare `gui.py` e `gui.html`.
Si appoggia a questi nomi, da non cambiare senza aggiornarlo: `Motore.prossimo / esegui / spegni / sessione / figlio / interrotto / blocco /
sveglia / _sveglio`, `motore.batteria`, `Telefono._fai / _p / afc`, `gui.azione / crea_handler / HERE` e, in `gui.html`, gli `id` `t-…`,
`nav` e le funzioni `comando`, `numero`, `cifre`, `durata`.
