import Foundation

/// "Rifallo meglio" per gli Short spiegati: riparte dalla cartella del video, cambia solo quello che e' debole e tiene da parte la versione di prima.
/// Che cosa cambiare e quando tenerlo lo decide Agents/Giro/Miglioria.swift; qui ci sono modello, motore 3D, foto e file.
extension AppStore {
    func haPrima(_ id: UUID) -> Bool {
        guard let p = projects.first(where: { $0.id == id }), p.giro == true, p.youtubeVideoId == nil else { return false }
        return cartellaGiro(id)?.haPrima == true
    }

    func migliora(_ id: UUID, richiesta: String = "") async -> EsitoMigliora {
        func no(_ t: String) -> EsitoMigliora { .init(video: id, testo: t) }
        guard let p = projects.first(where: { $0.id == id }) else { return no("Non trovo piu' questo video.") }
        guard p.giro == true, let suo = cartellaGiro(id)?.lavoro, suo.scena != nil else { return no("Di questo video non c'e' piu' il copione da cui ripartire: crealo di nuovo.") }
        guard busy == nil, SchedeGiro.shared.lavoro[id] == nil, p.status != .rendering, p.status != .uploading else { return no("Sto lavorando: riprova appena finisco.") }
        // gia' su YouTube: li' il file non si cambia. Si lavora su una copia, che entra nell'elenco solo se e' davvero migliore
        let online = p.youtubeVideoId != nil || p.status == .uploaded, qui = online ? copiaDaMigliorare(p) : p
        guard let c = cartellaGiro(qui.id), var l = c.lavoro else { if online { togliGiro(qui.id) }; return no("Non riesco a scrivere sul telefono: controlla lo spazio libero.") }
        busy = "Miglioro il video"; SchedeGiro.shared.lavoro[id] = "Guardo che cosa migliorare: non chiudere l'app"
        func fine() { busy = nil; SchedeGiro.shared.lavoro[id] = nil; previewFrame = nil; SchedeGiro.shared.giro += 1 }
        let m: Miglioria, creato: (cambi: [String], no: [String])
        do {
            let difetti = c.figure.scena == (l.scena.flatMap { try? $0.json() }.map { CartellaGiro.impronta($0) } ?? "") ? c.figure.difetti : []
            creato = try await rifaiNonRiconosciuti(&l, c)
            guard let g = giro(team, creati: l.creati) else { throw ErroreGiro.nonRiuscito("In questa versione mancano i soggetti 3D.") }
            var x = try await g.migliora(l, chiesto: richiesta, difetti: difetti)
            await MLXEngine.shared.unload()
            if x.daRigirare { 
                let o = Officina(cartella: c, giro: g, log: { [weak self] a, t in await MainActor.run { self?.log(a, t) } }), pagina = pagina, prima = x
                x = try await LavoroGPU.rifai(.pagina, aspettaPrima: false) { try await o.paragona(prima, pagina) }
            }
            try Task.checkCancellation()
            m = x
        } catch {
            await MLXEngine.shared.unload(); fine()
            if online { togliGiro(qui.id) }
            if error is CancellationError || Task.isCancelled { return no("Fermato: il video e' rimasto com'era.") }
            log("Riparatore", error.localizedDescription)
            return no("Non sono riuscito a migliorarlo: \(error.localizedDescription) Il video e' rimasto com'era.")
        }
        fine()
        let detti = creato.cambi + m.cambi.map(\.dice), rimasti = creato.no + m.no
        for t in detti { log("Riparatore", t) }
        let coda = rimasti.isEmpty ? "" : "\nNon ci sono riuscito:\n" + rimasti.prefix(4).map { "• \($0)." }.joined(separator: "\n")
        guard m.daRigirare || !creato.cambi.isEmpty else {
            if !online, m.dopo.dubbi != m.prima.dubbi { try? c.salva(m.dopo); modifica(id) { self.applica(m.dopo, a: &$0) }; SchedeGiro.shared.giro += 1 }
            if online { togliGiro(qui.id) }
            return .init(video: id, testo: (detti.isEmpty ? "Ho riguardato \"\(p.youtubeTitle)\" e da solo non trovo niente che possa rendere migliore, quindi non lo rifaccio uguale." : detti.prefix(4).map { $0.prefix(1).uppercased() + $0.dropFirst() + "." }.joined(separator: "\n") + "\nIl resto lo lascio com'e'.") + coda + "\nChe cosa non ti piace? Per esempio: \"va piu' veloce\", \"la frase 3 non si capisce\", \"fai vedere meglio il finale\".", chiede: true)
        }
        // la versione di prima si tiene da parte; se non c'e' posto non si cambia niente
        // questa non e' ancora stata girata e di quella col video ne ho gia' una da parte: "quella di prima" resta il video, non una bozza di mezzo
        let bozza = !online && p.status != .rendered && c.haPrima && c.diPrima("video.mp4") != nil
        if online { update(qui) } else if !bozza {
            do {
                var altri: [String: URL] = [:]
                if p.status == .rendered, let v = videoURL(p) { altri["video.mp4"] = v; if let t = p.thumbnailFile { altri["video.jpg"] = videosDir.appendingPathComponent(t) } }
                try c.conserva(progetto: JSONEncoder().encode(p), altri: altri)
            } catch { return no("Non c'e' spazio per tenere da parte la versione di prima, quindi non ho cambiato niente. Libera un po' di spazio e riprova.") }
        }
        modifica(qui.id) { $0.approvato = nil }       // l'ok valeva per l'altra versione
        await nuovaScena(qui.id, c, m.dopo, regista: true)
        guard schedaPronta(qui.id) else {
            let perche = SchedeGiro.shared.avviso[qui.id] ?? "le figure nuove non sono riuscite"
            if online { projects.removeAll { $0.id == qui.id }; togliGiro(qui.id); save() }
            else if bozza { try? c.salva(suo); modifica(id) { self.applica(suo, a: &$0); $0.status = .draft }; SchedeGiro.shared.giro += 1 }
            else { _ = tornaPrima(id) }
            return no("Non sono riuscito a migliorarlo (\(perche)). Il video e' rimasto com'era.")
        }
        let testa = online ? "\"\(p.youtubeTitle)\" e' gia' su YouTube e li' un video non si puo' sostituire: ho fatto una copia migliorata, da pubblicare a parte quando vuoi tu. Quello online resta com'e'.\nHo cambiato:" : "Ho cambiato solo questo:"
        return .init(video: qui.id, testo: testa + "\n" + detti.map { "• \($0)." }.joined(separator: "\n") + "\nIl resto e' rimasto com'era." + coda + (online ? "" : "\nSe preferivi l'altra: \"torna a quella di prima\"."), cambiato: true)
    }

    /// "Torna a quella di prima": lavoro, figure e, se c'era, il video gia' girato.
    @discardableResult func tornaPrima(_ id: UUID) -> String {
        guard busy == nil, haPrima(id), let c = cartellaGiro(id) else { return busy == nil ? "Non ho una versione di prima di questo video." : "Sto lavorando: riprova appena finisco." }
        guard let d = try? c.riprendi(), let v = try? JSONDecoder().decode(VideoProject.self, from: d), let l = c.lavoro else { return "La versione di prima non si legge: resta quella di adesso." }
        let fm = FileManager.default
        var girato = false
        if v.status == .rendered, let nome = v.videoFile, let u = c.diPrima("video.mp4") {
            let qui = videosDir.appendingPathComponent(nome)
            try? fm.removeItem(at: qui)
            girato = (try? fm.moveItem(at: u, to: qui)) != nil
            if girato, let t = v.thumbnailFile, let j = c.diPrima("video.jpg") { let k = videosDir.appendingPathComponent(t); try? fm.removeItem(at: k); try? fm.moveItem(at: j, to: k) }
        }
        c.scordaPrima()
        modifica(id) { p in
            self.applica(l, a: &p)      // rimette anche le frasi nella descrizione; titolo, data e copertina restano quelli di adesso
            p.shots = v.shots; p.audioSignature = v.audioSignature
            p.status = girato ? .rendered : .draft
            if girato { p.videoFile = v.videoFile; p.thumbnailFile = v.thumbnailFile }
            p.lastError = girato ? nil : "E' tornata la versione di prima: tocca Fallo per girarla."
        }
        SchedeGiro.shared.avviso[id] = nil; SchedeGiro.shared.giro += 1
        return girato ? "Fatto: e' tornata la versione di prima, video compreso." : "Fatto: e' tornata la versione di prima. Il video va girato di nuovo: tocca \"Fallo\" nella scheda, o scrivi \"rifallo uguale\"."
    }

    /// Copia di un video gia' online: stesso copione e stesse figure, senza niente di quello che riguarda YouTube. La pubblica solo la persona.
    private func copiaDaMigliorare(_ p: VideoProject) -> VideoProject {
        var q = VideoProject(channelId: p.channelId, topic: p.topic)
        q.youtubeTitle = p.youtubeTitle; q.description = p.description; q.tags = p.tags; q.shots = p.shots; q.format = p.format; q.kind = p.kind; q.seed = p.seed
        q.palette = p.palette; q.look = p.look; q.lookVariant = p.lookVariant; q.mood = p.mood; q.hookType = p.hookType; q.brandPalette = p.brandPalette
        q.giro = true; q.factsChecked = p.factsChecked; q.fonti = p.fonti; q.crediti = p.crediti; q.indicazioni = p.indicazioni; q.regole = p.regole
        q.tenuto = true
        let da = giriDir.appendingPathComponent(p.id.uuidString), a = giriDir.appendingPathComponent(q.id.uuidString), fm = FileManager.default
        try? fm.createDirectory(at: a, withIntermediateDirectories: true)
        for f in (try? fm.contentsOfDirectory(atPath: da.path)) ?? [] where ["lavoro.json", "conti.json"].contains(f) || f.hasPrefix("I") { try? fm.copyItem(at: da.appendingPathComponent(f), to: a.appendingPathComponent(f)) }
        if let c = cartellaGiro(q.id), var l = c.lavoro {
            l.id = q.id.uuidString.lowercased(); l.scena?.id = l.id
            try? c.salva(l)
            // i conti valgono ancora: e' cambiato solo il nome
            var f = c.figure
            if let j = try? l.scena?.json() { f.scena = CartellaGiro.impronta(j); try? c.scrivi(f, "conti.json") }
        }
        return q
    }

    /// I soggetti creati che l'AI, guardando la figura, non ha riconosciuto: si prova l'altra strada (foto o scultura) e si tiene solo se adesso si riconosce.
    /// Una foto della persona, o un soggetto che ha approvato, non si toccano.
    private func rifaiNonRiconosciuti(_ l: inout Giro.Lavoro, _ c: CartellaGiro) async throws -> (cambi: [String], no: [String]) {
        var si: [String] = [], no: [String] = []
        guard l.creatiVisti != true, let cat = Self.catalogoGiro, let g0 = giro(team) else { return (si, no) }
        for s in l.creatiUsati where s.foto?.propria != true && l.creatiGuardati?[s.chiave]?.hasPrefix("no") == true {
            try Task.checkCancellation()
            if let k = s.foto?.credito?.pagina { l.scartate = Array(Set((l.scartate ?? []) + [k])).sorted() }
            let F = fotoCreata(scartate: Set(l.scartate ?? [])), altra: SoggettoCreato.Via = s.via == .foto && !s.generata ? .scultura : .foto      // una figura dell'AI che non si riconosce: una foto vera
            let C = Creatore(catalogo: cat, chiedi: g0.chiedi, foto: { await F.crea($0, parti: $1) }, log: { [weak self] t in await MainActor.run { self?.log("Scultore", t) } })
            do {
                guard var n = try await C.crea(l.domanda, cose: [s.nome], fonti: l.fonti.map(\.testo), solo: altra, seme: 1).creati.values.first else { no.append("\(s.nome): non mi e' venuto meglio, resta quello di prima. Puoi usare una foto tua"); continue }
                n.parole = Array((s.parole + n.parole.filter { !s.parole.contains($0) }).prefix(8))
                var creati = l.creati ?? [:]; creati[s.chiave] = n
                guard let g = giro(team, creati: creati) else { continue }
                var x: Giro.Lavoro
                if s.generata, let y = g.sostituisci(l, s.chiave, n) { x = y } else { x = try await g.scambia(l, s.chiave, n) }
                await MLXEngine.shared.unload()
                // la figura vera, guardata senza sapere che cosa doveva essere
                guard let scena = x.scena, let dove = x.figura(di: s.chiave) else { continue }
                let p = try await pagina(), jpeg: Data?, off = Officina(cartella: c, giro: g)
                do {
                    var prima = Int.max
                    if let v = l.scena, (try? await off.apri(p, v, .stima(v))) != nil { prima = try await p.conti(nil).difetti.count }
                    _ = try await off.apri(p, scena, .stima(scena))
                    if try await p.conti(nil).difetti.count > prima { await p.libera(); no.append("\(s.nome): rifatto aveva piu' difetti, resta quello di prima"); continue }
                    jpeg = try await p.ferma(dove, lato: 540).jpeg.flatMap { Data(base64Encoded: $0) }
                    await p.libera()
                } catch { await p.libera(); throw error }
                guard let jpeg else { no.append("\(s.nome): la figura nuova non e' riuscita, resta quella di prima"); continue }
                let e = FotoCreata.riconosciuto(try await F.guarda([jpeg], FotoCreata.domandaCieca, 12), n)
                guard e.ok else { no.append("\(s.nome): anche rifatto non si riconosce, resta quello di prima. Puoi usare una foto tua"); continue }
                x.creatiGuardati = (x.creatiGuardati ?? [:]).merging([s.chiave: "si: " + e.nome.lowercased()]) { $1 }
                l = x
                si.append("\(s.nome): non si riconosceva, l'ho rifatto \(altra == .foto ? "da una foto libera" : "scolpendolo") e ora si riconosce")
            } catch { if error is CancellationError || Task.isCancelled { throw CancellationError() }; log("Scultore", error.localizedDescription); no.append("\(s.nome): non sono riuscito a rifarlo, resta quello di prima") }
        }
        return (si, no)
    }
}
