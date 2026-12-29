import Foundation

/// Mentre si prepara un video: le frasi che non fanno vedere niente si riempiono col laboratorio (Agents/Componenti.swift). Non ferma mai il video:
/// ha al massimo quattro minuti, e se non riesce resta la figura di prima.
extension AppStore {
    /// Dopo le immagini, prima di `applica`. Cambia `l` solo se la scena nuova passa tutti i controlli.
    func riempiBuchi(_ l: inout Giro.Lavoro, id: UUID, cartella: CartellaGiro, team: AgentTeam) async {
        guard let motore = team.engine, let base = Self.catalogoGiro?.senza(l.esclusi), var g = giro(team, creati: l.creati, esclusi: l.esclusi ?? []), l.scena != nil else { return }
        let solo = autopilotRunning
        g.daSolo = solo
        // lavora da solo: un video che si spiega gia' non prende niente da approvare, e non si scrive niente di nuovo senza qualcuno che lo guardi
        if solo, (l.immaginiSemplici ?? [:]).isEmpty, l.creatiUsati.isEmpty { return }
        // una frase senza figura che nomina una cosa concreta: la sua foto libera. Se non c'e' resta il soggetto del video, e non si chiede niente
        if !solo, !(l.senzaImmagine ?? []).isEmpty, Permessi.ora.internet, (try? await RitmoVivo.fresco("foto per una frase")) != nil, !RitmoVivo.soloIlMeglio {
            let F = fotoCreata()
            do {
                let n = try await g.conFoto(l, libreria: libreriaCreati) { await F.crea($0, parti: []) }
                if n.scena != l.scena { l = n; try? cartella.salva(l); g = giro(team, creati: l.creati, esclusi: l.esclusi ?? []) ?? g; g.daSolo = solo }
            } catch { if !(error is CancellationError) { log("Immagini", "foto per una frase non cercata: \(error.localizedDescription)") } }
        }
        let frasi = g.frasiDaRiempire(l), senza = Set(l.senzaImmagine ?? []), accese = Set(ImparaStore.shared.abilita.filter { $0.stato == .attiva }.compactMap(\.programma))
        // scrivere da zero un effetto o un'animazione costa minuti e spesso non viene: solo per una frase senza nessuna figura. Numeri e schemi si'
        let buchi = Componenti.buchi(frasi.filter { f in senza.contains(f.id) || Componenti.manca(f.testo, frase: f.id)?.genere.daDati == true })
        var esito = ComponentiVideo()
        if !buchi.isEmpty {
            var entro = Date().addingTimeInterval(Componenti.minuti * 60), lab = Laboratorio.dellApp(motore), tenuti = ArchivioProgrammini.dellApp.tutti.filter { $0.genere != nil && accese.contains($0.id) }
            try? cartella.scrivi(l, "prima-dei-disegni.json")
            for b in buchi where !Task.isCancelled {
                if tenuti.isEmpty, solo { break }
                let attesa = Date()
                guard (try? await RitmoVivo.fresco("disegno animato")) != nil else { break }
                entro += Date().timeIntervalSince(attesa)      // il riposo non toglie tempo al lavoro
                guard !RitmoVivo.soloIlMeglio else { log("Laboratorio", "il telefono e' ancora caldo dopo una lunga attesa: resta la figura di prima"); break }
                log("Laboratorio", "manca \(b.genere.dice) per \"\(b.testo)\"")
                let e = await Componenti.fai(b, lab: lab, tenuti: tenuti, entro: entro, soloTenuti: solo, guarda: { d, q in
                    let u = FileManager.default.temporaryDirectory.appendingPathComponent("componente-\(UUID().uuidString).jpg")
                    defer { try? FileManager.default.removeItem(at: u) }
                    try d.write(to: u)
                    return try await MLXEngine.shared.look(images: [u], prompt: q, maxTokens: 60)
                }, passo: { [weak self] t in await self?.log("Laboratorio", t) })
                switch e {
                case .fatto(let f):
                    let d = DisegnoVideo(genere: b.genere.rawValue, programma: f.programma.id.uuidString, fotogrammi: f.fotogrammi)
                    if let n = g.con(base.con(l.creati)).mettiDisegno(l, frase: b.frase, d, dice: "\(b.genere.dice): \(b.titolo)") {
                        l = n
                        var v = ComponentiVideo.Voce(b, stato: .daMostrare); v.programma = f.programma; v.riusabile = f.riusabile; v.nuovo = f.nuovo
                        esito.voci.append(v)
                        log("Laboratorio", "\(b.genere.dice) \(f.nuovo ? "fatto e provato" : "che avevi tenuto, coi dati nuovi")")
                    } else { log("Laboratorio", "\(b.genere.dice) c'e', ma in questa scena non entra: resta la figura di prima") }
                case .no(_, let p):
                    log("Laboratorio", "non ci sono riuscito (\(p.joined(separator: "; "))): il video si fa con quello che ho")
                }
            }
        }
        try? cartella.salva(l)
        if esito.voci.isEmpty { cartella.togli(ComponentiVideo.nomeFile) } else { try? cartella.scrivi(esito, ComponentiVideo.nomeFile) }
        await MLXEngine.shared.unload()
    }

    /// La figura della scheda per quella frase, da mostrare in chat.
    func figuraDisegno(_ id: UUID, _ frase: String) -> String? {
        guard let c = cartellaGiro(id), let m = c.lavoro?.scena?.frasi.first(where: { $0.id == frase })?.immagini.first, c.c_e(m.id + ".jpg") else { return nil }
        return "Giri/\(id.uuidString)/\(m.id).jpg"
    }
    /// "No": la frase torna con la figura che aveva.
    func togliDisegno(_ id: UUID, _ frase: String) async -> Bool {
        guard busy == nil, let c = cartellaGiro(id), let l = c.lavoro, let prima = c.leggi(Giro.Lavoro.self, "prima-dei-disegni.json"), let g = giro(team, creati: l.creati, esclusi: l.esclusi ?? []),
              let n = g.togliDisegno(l, frase: frase, prima: prima) else { return false }
        await nuovaScena(id, c, n)
        return true
    }
    /// Una foto della persona, o libera con la sua attribuzione, dentro una frase. nil = fatto; se no, che cosa non va.
    func fotoNellaFrase(_ id: UUID, _ frase: String, _ d: Data, nome: String, credito: CreditoImmagine?) async -> String? {
        guard busy == nil else { return "Sto lavorando a un'altra cosa: rimandamela quando ho finito." }
        guard let c = cartellaGiro(id), let l = c.lavoro, let g = giro(team, creati: l.creati, esclusi: l.esclusi ?? []) else { return "Quel video non c'e' piu'." }
        busy = "Metto la foto nel video"
        let s = await fotoCreata().propria(nome, d)
        await MLXEngine.shared.unload()
        busy = nil
        guard var s else { return "Da questa foto non riesco a staccare bene il soggetto: ne serve una dove si vede intero, su uno sfondo diverso." }
        if let k = credito { s.foto?.propria = nil; s.foto?.credito = .init(id: k.id, titolo: k.titolo, autore: k.autore, licenza: k.licenza.nome, archivio: k.archivio, pagina: k.pagina) }
        guard let n = g.mettiFoto(l, frase: frase, s) else { return "In questa scena non c'e' posto per un'altra foto." }
        await nuovaScena(id, c, n)
        return nil
    }
}
