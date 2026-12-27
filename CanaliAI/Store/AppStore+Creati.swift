import Foundation

/// I soggetti che non ho pronti: si creano mentre si scrive il video, si guardano sulla scheda, e quelli approvati restano.
extension AppStore {
    var libreriaCreati: LibreriaCreati { LibreriaCreati(cartella: docs.appendingPathComponent("Soggetti creati", isDirectory: true)) }

    /// La strada B sul telefono: archivi liberi, sagoma di Vision, il modello che guarda. Il modello di testo si libera prima di Vision; quello che guarda si libera da solo.
    func fotoCreata(scartate: Set<String> = []) -> FotoCreata {
        let rete = ReteImmagini(), cassetto = CassettoImmagini.standard
        @Sendable func risposta(_ u: URL) async -> Data? {
            let nome = "r-\(CassettoImmagini.impronta(u.absoluteString)).json"
            if let d = cassetto.leggi(nome, entro: CassettoImmagini.durataRisposte) { return d }
            if let d = await rete.prendi(u) { cassetto.scrivi(nome, d); return d }
            return cassetto.leggi(nome)
        }
        @Sendable func trova(_ cosa: String) async -> (soggetto: Soggetto, foto: [Candidata])? {
            let intero = cosa.prefix(1).uppercased() + cosa.dropFirst()
            var titoli = [intero]
            for t in Soggetti.titoli(cosa) where !titoli.contains(t) { titoli.append(t) }
            guard let d = await risposta(Archivi.soggetti(Array(titoli.prefix(6)))) else { return nil }
            let voci = Archivi.leggiSoggetti(d)
            guard let s = titoli.lazy.compactMap({ voci[$0] }).first, FotoCreata.fotografabile(s) else { return nil }
            var c: [Candidata] = []
            func buone() -> [Candidata] { Archivi.ordina(c, s, verticale: true).filter { !$0.filmato && !scartate.contains($0.credito.pagina) } }
            if let x = await risposta(Archivi.commons(s, .ritrae)) { c += Archivi.leggiCommons(x, ritrae: true) }
            if buone().count < FotoCreata.provate, let x = await risposta(Archivi.commons(s, .testo)) { c += Archivi.leggiCommons(x, ritrae: false) }
            if buone().count < 2, let x = await risposta(Archivi.openverse(s)) { c += Archivi.leggiOpenverse(x) }
            return (s, buone())
        }
        return FotoCreata(cerca: { cosa in
            let prima = await trova(cosa)
            if let p = prima, !p.foto.isEmpty { return p }
            // niente foto libere con quel nome: lo stesso soggetto detto in un altro modo (SapereChat.swift)
            return await SapereStore.altroNome(cosa, engine: MLXEngine.shared) { n in await trova(n).flatMap { $0.foto.isEmpty ? nil : $0 } } ?? prima
        }, scarica: { c in await rete.prendi(c.file) }, scontorna: { d in
            await MLXEngine.shared.unload()
            return await LavoroGPU.intero(.modello) { await Task.detached(priority: .userInitiated) { autoreleasepool { OcchioVision.scontorna(d) } }.value }
        }, guarda: { jpeg, domanda, tetto in
            var f: [URL] = []
            defer { for u in f { try? FileManager.default.removeItem(at: u) } }
            for d in jpeg { let u = FileManager.default.temporaryDirectory.appendingPathComponent("creato-\(UUID().uuidString).jpg"); f.append(u); try d.write(to: u) }
            return try await MLXEngine.shared.look(images: f, prompt: domanda, maxTokens: tetto)
        }, ritaglia: { d, b in OcchioVision.ritaglia(d, b) }, log: { [weak self] t in await MainActor.run { self?.log("Scultore", t) } })
    }

    /// Quelli che c'erano piu' quelli nuovi. Vuoto = non ci sono riuscito.
    func creaSoggetti(_ domanda: String, creati: [String: SoggettoCreato], fonti: [String], team: AgentTeam, esclusi: [String] = []) async throws -> (creati: [String: SoggettoCreato], perche: String?) {
        guard let cat = Self.catalogoGiro, let g = giro(team) else { return (creati, nil) }
        log("Scultore", "vedo se manca un soggetto e lo creo")
        let F = fotoCreata(), libreria = libreriaCreati
        let C = Creatore(catalogo: cat.senza(esclusi).con(creati), chiedi: g.chiedi, foto: { await F.crea($0, parti: $1) }, libreria: libreria, log: { [weak self] t in await MainActor.run { self?.log("Scultore", t) } })
        let e = try await C.crea(domanda, fonti: fonti)
        for n in e.note { log("Scultore", n) }
        if !e.falliti.isEmpty { log("Scultore", "non sono riuscito a creare: \(e.falliti.joined(separator: ", ")). Il video si fa con quello che ho") }
        return (creati.merging(e.creati) { a, _ in a }, e.perche)
    }

    /// Un soggetto creato puo' venire irriconoscibile, scolpito o da foto: finita la figura, il modello che guarda le immagini dice che cosa ci vede, senza sapere che cosa doveva essere. Informa, non boccia: decide la persona.
    func guardaCreati(_ id: UUID, _ c: CartellaGiro) async {
        guard var l = c.lavoro, l.creatiVisti != true else { return }
        var no: [String] = []
        for s in l.creatiUsati where s.cosa && s.foto?.propria != true && l.creatiGuardati?[s.chiave] == nil {
            guard let f = l.figura(di: s.chiave), c.c_e(f + ".jpg"), let r = try? await MLXEngine.shared.look(images: [c.file(f + ".jpg")], prompt: FotoCreata.domandaCieca, maxTokens: 12) else { continue }
            var e = FotoCreata.riconosciuto(r, s)
            // in italiano sbaglia piu' spesso: prima di dare un avviso si chiede anche in inglese
            if !e.ok, let nome = s.foto?.inglese, let q = try? await MLXEngine.shared.look(images: [c.file(f + ".jpg")], prompt: FotoCreata.domandaCiecaInglese, maxTokens: 12), FotoCreata.inglese(q, nome) { e = (true, s.nome) }
            l.creatiGuardati = (l.creatiGuardati ?? [:]).merging([s.chiave: (e.ok ? "si: " : "no: ") + e.nome.lowercased()]) { $1 }
            if !e.ok { no.append("\(s.nome) (l'AI ci vede: \(e.nome.lowercased()); prova Rifallo, con un'altra foto libera)") }
        }
        try? c.salva(l)
        if !no.isEmpty { SchedeGiro.shared.avviso[id] = "Forse non si riconosce: \(no.joined(separator: ", ")). Oppure usa una foto tua." }
    }

    /// "Va bene": da qui il pilota automatico puo' pubblicare, e il soggetto resta nella libreria.
    func approvaCreati(_ id: UUID) {
        guard busy == nil, let c = cartellaGiro(id), var l = c.lavoro else { return }
        l.creatiVisti = true
        do { try c.salva(l); for s in l.creatiUsati where s.cosa { try libreriaCreati.salva(s) }; for o in l.oggettiFatti where o.nuovo { try libreriaOggetti.salva(o) } } catch { SchedeGiro.shared.avviso[id] = error.localizedDescription }
        modifica(id) { $0.creato = nil }
        SchedeGiro.shared.giro += 1
    }

    /// "Rifallo" e "Usa una foto": cambia solo il soggetto; le frasi restano, le immagini si riscelgono perche' le parti possono essere altre.
    func rifaiCreato(_ id: UUID, _ chiave: String, via: SoggettoCreato.Via, mia: Data? = nil) async {
        guard busy == nil, let c = cartellaGiro(id), var l = c.lavoro, let vecchio = l.creati?[chiave], vecchio.cosa, let cat = Self.catalogoGiro, let g0 = giro(team) else { return }
        busy = "Rifaccio \(vecchio.nome)"; SchedeGiro.shared.lavoro[id] = busy
        func fine(_ avviso: String?) { busy = nil; SchedeGiro.shared.lavoro[id] = nil; SchedeGiro.shared.avviso[id] = avviso }
        do {
            if let p = vecchio.foto?.credito?.pagina { l.scartate = Array(Set((l.scartate ?? []) + [p])).sorted() }
            let F = fotoCreata(scartate: Set(l.scartate ?? []))
            var nuovo: SoggettoCreato?
            if let d = mia { nuovo = await F.propria(vecchio.nome, d, parti: vecchio.parti.map(\.dice)) } else {
                let C = Creatore(catalogo: cat, chiedi: g0.chiedi, foto: { await F.crea($0, parti: $1) }, log: { [weak self] t in await MainActor.run { self?.log("Scultore", t) } })
                nuovo = try await C.crea(l.domanda, cose: [vecchio.nome], fonti: l.fonti.map(\.testo), solo: via, seme: 1).creati.values.first
            }
            guard var n = nuovo else {
                await MLXEngine.shared.unload()
                fine(mia != nil ? "Da questa foto non riesco a staccare bene il soggetto: provane una dove si vede intero, su uno sfondo diverso." : "Non ci sono riuscito: resta quello di prima. Puoi usare una foto tua.")
                return
            }
            n.parole = Array((vecchio.parole + n.parole.filter { !vecchio.parole.contains($0) }).prefix(8))
            l.creati?[chiave] = n; l.creatiVisti = nil; l.creatiGuardati?[chiave] = nil
            // le frasi corrette a mano sulla scheda restano quelle
            if let s = l.scena, let f = l.frasi, s.frasi.count == f.count { for i in f.indices { l.frasi?[i].testo = s.frasi[i].testo } }
            l.scena = nil
            guard let g = giro(team, creati: l.creati) else { fine(nil); return }
            try await g.immagini(&l)
            await MLXEngine.shared.unload()
            fine(nil)
            await nuovaScena(id, c, l)
        } catch { await MLXEngine.shared.unload(); fine(error is CancellationError ? nil : error.localizedDescription) }
    }
}
