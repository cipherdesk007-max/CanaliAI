import Foundation

/// I soggetti che non ho pronti: si creano mentre si scrive il video, si guardano sulla scheda, e quelli approvati restano.
extension AppStore {
    var libreriaCreati: LibreriaCreati { LibreriaCreati(cartella: docs.appendingPathComponent("Soggetti creati", isDirectory: true), rete: ScultoreModello.scelta.rawValue) }
    /// Fatti dall'AI e non ancora approvati: stanno li' dentro, cosi' la pulizia e l'aggiornamento li trattano come gli altri.
    var creatiInProva: CreatiInProva { CreatiInProva(cartella: libreriaCreati.cartella.appendingPathComponent(CreatiInProva.nome, isDirectory: true), rete: ScultoreModello.scelta.rawValue) }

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
        }, ritaglia: { d, b in OcchioVision.ritaglia(d, b) }, guardaTutte: { viste, serve, ogni in
            let c = FileManager.default.temporaryDirectory.appendingPathComponent("creati-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: c) }
            @Sendable func sguardo(_ v: FotoCreata.Vista) throws -> Sguardo {
                .init(immagini: try v.jpeg.map { d in let u = c.appendingPathComponent(UUID().uuidString + ".jpg"); try d.write(to: u); return u }, domanda: v.domanda, tetto: v.tetto)
            }
            return try await MLXEngine.shared.guardaInsieme(viste.map(sguardo), serve: serve) { n, seconda, r in try ogni(n, seconda, r).map(sguardo) }
        }, log: { [weak self] t in await MainActor.run { self?.log("Scultore", t) } })
    }

    /// Le figure disegnate dall'AI. nil = il disegnatore non e' scaricato, o manca chi guarda quello che esce: si fa come sempre, con le foto libere.
    /// Un modello alla volta: quello di testo si libera qui, il Pittore si libera da solo, l'occhio pure, e lo Scultore e il profondimetro prendono il turno loro.
    /// `rifai`: "Rifallo", quella che c'era gia' non si riusa.
    func figuraGenerata(_ chiedi: @escaping Giro.Chiedi, rifai: Bool = false) -> FiguraGenerata? {
        guard Pittore.pronto else { return nil }
        guard Livelli.dirImmagini != nil else { log("Scultore", "per disegnare le figure serve anche il modello che guarda le immagini: uso le foto libere"); return nil }
        @Sendable func dillo(_ t: String) async { await MainActor.run { [weak self] in self?.log("Scultore", t) } }
        var taglio = fotoCreata()
        // un disegno sta su un fondo tutto uguale: la sagoma si puo' ripulire
        taglio.scontorna = { d in
            await MLXEngine.shared.unload()
            return await LavoroGPU.intero(.modello) { await Task.detached(priority: .userInitiated) { autoreleasepool { OcchioVision.scontorna(d, disegno: true) } }.value }
        }
        let ritaglio = taglio
        var F = FiguraGenerata(chiedi: chiedi, disegna: { testi, seme in
            await MLXEngine.shared.unload()
            // turno, calore e uscite dall'app li guarda il Pittore
            return try await Pittore.shared.disegna(testi, lato: FiguraGenerata.lato, seme: seme, cosa: "figura", basta: FiguraGenerata.aCaldo) { fatte, tutte in if fatte > 0 { await dillo("figura \(fatte) di \(tutte)") } }
        }, foto: ritaglio, profondita: { await Profondimetro.misura($0) }, log: dillo)
        F.inglese = { cosa in
            let nome = cosa.prefix(1).uppercased() + cosa.dropFirst()
            return await ReteImmagini().prendi(Archivi.soggetti([nome])).flatMap { Archivi.leggiSoggetti($0)[nome]?.inglese }
        }
        // come e' fatta davvero: due o tre immagini libere, solo da guardare. Il modello di testo si libera prima, l'occhio si apre una volta e si libera da solo; con le ricerche spente non si cerca
        // a caldo prima si aspetta (Pittore, Scultore3D, guardaInsieme); questo e' "ho aspettato tanto ed e' ancora caldo"
        F.caldo = { RitmoVivo.soloIlMeglio }
        F.esito = { cosa, genere, manca in
            if let m = manca { RitmoVivo.saltato(m.dice); await MainActor.run { SchedeGiro.shared.saltati.append(.init(cosa: cosa, genere: genere, perche: m)) } }
            else if genere == .figura { RitmoVivo.disegnato() }
        }
        if WebResearch.enabled, Permessi.ora.internet {
            let rete = ReteImmagini(), cassetto = CassettoImmagini.standard
            F.riferimenti = { nomi in
                await Riferimenti.guarda(nomi, prendi: { u in
                    let nome = "g-\(CassettoImmagini.impronta(u.absoluteString)).dat"
                    if let d = cassetto.leggi(nome, entro: CassettoImmagini.durataRisposte) { return d }
                    guard let d = await rete.prendi(u) else { return nil }
                    cassetto.scrivi(nome, d)
                    return d
                }, caldo: { RitmoVivo.soloIlMeglio }, occhio: { foto in
                    final class Dette: @unchecked Sendable { var r: [Int: String] = [:] }      // una risposta alla volta
                    let dette = Dette()
                    do {
                        if let f = try await ritaglio.guardaInsieme(foto.map { .init(jpeg: [$0], domanda: Riferimenti.domandaCieca, tetto: 40) }, ogni: { n, _, r in dette.r[n] = r; return nil }) { await dillo("non ho finito di guardare le immagini libere: \(f)") }
                    } catch { await dillo("non ho potuto guardare le immagini libere: \(error.localizedDescription)") }
                    return foto.indices.map { dette.r[$0] }
                })
            }
        }
        F.tenute = creatiInProva; F.libreria = libreriaCreati; F.riusa = !rifai
        guard Scultore3D.pronto, let cat = Self.catalogoGiro else { return F }
        let apri = pagina
        F.scolpisci = { figure, seme in
            await MLXEngine.shared.unload()
            // memoria e attese le guarda lo Scultore; se dopo una lunga attesa e' ancora caldo non si comincia nemmeno: il rilievo costa molto meno
            try await RitmoVivo.fresco("oggetti in 3D")
            guard !RitmoVivo.soloIlMeglio else { throw FiguraGenerata.Caldo() }
            return try await Scultore3D.shared.scolpisci(figure, seme: seme, avanza: { fatti, tutti in if fatti > 0, fatti % 4 == 0 || fatti == tutti { await dillo("3D: passo \(fatti) di \(tutti)") } })
                .map { s in s.map { Oggetto3D(splat: $0.splat, camera: [Double($0.giro), Double($0.altezza)]) } }
        }
        F.lati = { O in
            await MLXEngine.shared.unload()          // modello e pagina 3D mai insieme in memoria
            return await Provino.attorno(O, catalogo: cat, pagina: apri, log: dillo)
        }
        return F
    }

    /// Le immagini sono scelte, ma qualche frase nomina una cosa che la figura del video non sa mostrare: si disegna. Non ferma mai il video.
    func disegnaMancanti(_ l: inout Giro.Lavoro, cartella: CartellaGiro, team: AgentTeam) async {
        guard l.scena != nil, let g = giro(team, creati: l.creati, esclusi: l.esclusi ?? []), !g.frasiDaDisegnare(l).isEmpty, let F = figuraGenerata(g.chiedi) else { return }
        // un grafico fatto coi numeri di una frase vale piu' di una figura: gli si tiene il posto
        let numeri = Componenti.buchi(g.frasiDaRiempire(l)).contains { $0.genere.daDati }
        do {
            let n = try await g.conFigure(l, F, libreria: libreriaCreati, riservati: numeri ? 1 : 0)
            if n.scena != l.scena { l = n; try cartella.salva(l) }
        } catch { if !(error is CancellationError) { log("Scultore", "figure non disegnate: \(error.localizedDescription). Il video si fa con quelle che ho") } }
        await MLXEngine.shared.unload()
    }

    /// Quelli che c'erano piu' quelli nuovi. Vuoto = non ci sono riuscito.
    func creaSoggetti(_ domanda: String, creati: [String: SoggettoCreato], fonti: [String], team: AgentTeam, esclusi: [String] = []) async throws -> (creati: [String: SoggettoCreato], perche: String?) {
        guard let cat = Self.catalogoGiro, let g = giro(team) else { return (creati, nil) }
        log("Scultore", "vedo se manca un soggetto e lo creo")
        let F = fotoCreata(), libreria = libreriaCreati
        var C = Creatore(catalogo: cat.senza(esclusi).con(creati), chiedi: g.chiedi, foto: { await F.crea($0, parti: $1) }, libreria: libreria, log: { [weak self] t in await MainActor.run { self?.log("Scultore", t) } })
        if var D = figuraGenerata(g.chiedi) { D.coppie = true; D.vedere = team.memory.figure; let D = D; C.disegna = { cose in try await D.crea(cose.map { .init(cosa: $0, materia: Materie.trova($0, frasi: [], fonti: fonti)) }, domanda: domanda, seme: .random(in: 1...999_999)) } }
        let e = try await C.crea(domanda, fonti: fonti)
        for n in e.note { log("Scultore", n) }
        if !e.falliti.isEmpty { log("Scultore", "non sono riuscito a creare: \(e.falliti.joined(separator: ", ")). Il video si fa con quello che ho") }
        // chi viene dalla libreria ed e' ancora piatto: si prova il 3D
        return (creati.merging(await inTondo(e.creati, team)) { a, _ in a }, e.perche)
    }

    /// Le figure approvate e ancora piatte, col 3D se adesso si puo' fare e se viene (FiguraGenerata.inTondo). Non ferma mai il video. `tranne`: gia' provate in questo giro.
    func inTondo(_ creati: [String: SoggettoCreato], tranne: Set<String> = [], _ team: AgentTeam) async -> [String: SoggettoCreato] {
        let piatte = creati.filter { !tranne.contains($0.key) && $0.value.via == .foto && $0.value.generata }
        guard !piatte.isEmpty, Scultore3D.pronto, let g = giro(team), let F = figuraGenerata(g.chiedi) else { return creati }
        do {
            let t = try await F.inTondo(piatte, seme: .random(in: 1...999_999))
            await MLXEngine.shared.unload()
            return creati.merging(t) { $1 }
        } catch { return creati }
    }

    /// Un soggetto creato puo' venire irriconoscibile, scolpito o da foto: finita la figura, il modello che guarda le immagini dice che cosa ci vede, senza sapere che cosa doveva essere. Informa, non boccia: decide la persona.
    func guardaCreati(_ id: UUID, _ c: CartellaGiro) async {
        guard var l = c.lavoro, l.creatiVisti != true else { return }
        let mie = l.creatiUsati.compactMap { s -> (s: SoggettoCreato, f: URL)? in
            guard s.cosa, s.foto?.propria != true, l.creatiGuardati?[s.chiave] == nil, let f = l.figura(di: s.chiave), c.c_e(f + ".jpg") else { return nil }
            return (s, c.file(f + ".jpg"))
        }
        guard !mie.isEmpty else { return }
        var visti: [Int: (ok: Bool, nome: String)] = [:], prima: (ok: Bool, nome: String) = (false, "")
        do {
            // una apertura del modello per tutte (MLXEngine.guardaInsieme)
            let fermata = try await MLXEngine.shared.guardaInsieme(mie.map { .init(immagini: [$0.f], domanda: FotoCreata.domandaCieca, tetto: 12) }) { n, inglese, r in
                let s = mie[n].s
                if inglese { visti[n] = s.inglese.map { FotoCreata.inglese(r, $0) } == true ? (true, s.nome) : prima; return nil }
                let e = FotoCreata.riconosciuto(r, s)
                // in italiano sbaglia piu' spesso: prima di dare un avviso si chiede anche in inglese
                guard !e.ok, s.inglese != nil else { visti[n] = e; return nil }
                prima = e
                return .init(immagini: [mie[n].f], domanda: FotoCreata.domandaCiecaInglese, tetto: 12)
            }
            if let p = fermata { log("Scultore", "non ho finito di guardare le figure create: \(p)") }
        } catch { if !(error is CancellationError) { log("Scultore", "non ho potuto guardare le figure create: \(error.localizedDescription)") } }
        var no: [String] = []
        for (n, e) in visti.sorted(by: { $0.key < $1.key }) {
            let s = mie[n].s
            l.creatiGuardati = (l.creatiGuardati ?? [:]).merging([s.chiave: (e.ok ? "si: " : "no: ") + e.nome.lowercased()]) { $1 }
            if !e.ok { no.append("\(s.nome) (l'AI ci vede: \(e.nome.lowercased()); prova Rifallo\(s.generata ? "" : ", con un'altra foto libera"))") }
        }
        try? c.salva(l)
        if !no.isEmpty { SchedeGiro.shared.avviso[id] = "Forse non si riconosce: \(no.joined(separator: ", ")). Oppure usa una foto tua." }
    }

    /// "Va bene": il soggetto resta nella libreria, e per lui non c'e' piu' niente da guardare prima di pubblicare.
    func approvaCreati(_ id: UUID) {
        guard busy == nil, let c = cartellaGiro(id), var l = c.lavoro else { return }
        l.creatiVisti = true
        do { try c.salva(l); for s in l.creatiUsati where s.cosa { try creatiInProva.approva(s, in: libreriaCreati) }; for o in l.oggettiFatti where o.nuovo { try libreriaOggetti.salva(o) } } catch { SchedeGiro.shared.avviso[id] = error.localizedDescription }
        modifica(id) { $0.creato = nil }
        SchedeGiro.shared.giro += 1
    }

    /// "Rifallo" e "Usa una foto": cambia solo il soggetto; le frasi restano, le immagini si riscelgono perche' le parti possono essere altre.
    /// `disegna`: lo rifa' il disegnatore dell'AI, da capo.
    func rifaiCreato(_ id: UUID, _ chiave: String, via: SoggettoCreato.Via, mia: Data? = nil, disegna: Bool = false) async {
        guard RitmoVivo.video != nil else { return await RitmoVivo.$video.withValue(RitmoVivo.nessuno) { await rifaiCreato(id, chiave, via: via, mia: mia, disegna: disegna) } }
        guard busy == nil, let c = cartellaGiro(id), var l = c.lavoro, let vecchio = l.creati?[chiave], vecchio.cosa, let cat = Self.catalogoGiro, let g0 = giro(team) else { return }
        busy = "Rifaccio \(vecchio.nome)"; SchedeGiro.shared.lavoro[id] = busy; SchedeGiro.shared.saltati = []
        if disegna { RitmoVivo.ricomincia() }
        func fine(_ avviso: String?) { busy = nil; SchedeGiro.shared.lavoro[id] = nil; SchedeGiro.shared.avviso[id] = avviso }
        do {
            if vecchio.generata { creatiInProva.togli(chiave); if vecchio.via == .macchie { libreriaCreati.segna(chiave, LibreriaCreati.tentativi3D) } }          // non piaceva: nel prossimo video non deve tornare, nemmeno rifatto dal disegno approvato
            if let p = vecchio.foto?.credito?.pagina { l.scartate = Array(Set((l.scartate ?? []) + [p])).sorted() }
            let F = fotoCreata(scartate: Set(l.scartate ?? []))
            var nuovo: SoggettoCreato?
            if let d = mia { nuovo = await F.propria(vecchio.nome, d, parti: vecchio.parti.map(\.dice)) } else if disegna {
                guard let D = figuraGenerata(g0.chiedi, rifai: true) else { fine("Adesso non posso disegnarlo: servono il disegnatore e il modello che guarda le immagini, da scaricare una volta. Puoi usare una foto libera o una tua."); return }
                let sue = l.scena?.frasi.filter { f in f.immagini.contains { l.scena?.soggetti[String($0.parte.prefix { $0 != "." })]?.costruttore == chiave } }.map(\.testo) ?? []
                nuovo = try await D.crea([.init(cosa: vecchio.nome, frasi: sue, materia: Materie.trova(vecchio.nome, frasi: l.scena?.frasi.map(\.testo) ?? [], fonti: l.fonti.filter { $0.lingua != "en" }.map(\.testo)))], domanda: l.domanda, seme: .random(in: 1...999_999)).values.first
            } else {
                let C = Creatore(catalogo: cat, chiedi: g0.chiedi, foto: { await F.crea($0, parti: $1) }, log: { [weak self] t in await MainActor.run { self?.log("Scultore", t) } })
                nuovo = try await C.crea(l.domanda, cose: [vecchio.nome], fonti: l.fonti.map(\.testo), solo: via, seme: 1).creati.values.first
            }
            guard var n = nuovo else {
                await MLXEngine.shared.unload()
                let caldo = disegna && SchedeGiro.shared.saltati.contains { $0.perche == .caldo }
                fine(caldo ? "Il telefono e' ancora caldo: resta quello di prima. Riprova quando si e' raffreddato." : mia != nil ? "Da questa foto non riesco a staccare bene il soggetto: provane una dove si vede intero, su uno sfondo diverso." : "Non ci sono riuscito: resta quello di prima. Puoi usare una foto tua.")
                return
            }
            n.parole = Array((vecchio.parole + n.parole.filter { !vecchio.parole.contains($0) }).prefix(8))
            // una figura messa apposta in una frase sola sparirebbe riscegliendo le immagini: se le parti che si vedono ci sono ancora, cambia solo lei
            if vecchio.generata || n.generata, let g = giro(team, creati: l.creati, esclusi: l.esclusi ?? []), var x = g.sostituisci(l, chiave, n) {
                raccogliSaltati(&x)
                await MLXEngine.shared.unload()
                fine(nil)
                await nuovaScena(id, c, x)
                return
            }
            l.creati?[chiave] = n; l.creatiVisti = nil; l.creatiGuardati?[chiave] = nil
            // le frasi corrette a mano sulla scheda restano quelle
            if let s = l.scena, let f = l.frasi, s.frasi.count == f.count { for i in f.indices { l.frasi?[i].testo = s.frasi[i].testo } }
            l.scena = nil
            guard let g = giro(team, creati: l.creati) else { fine(nil); return }
            try await g.immagini(&l)
            await MLXEngine.shared.unload()
            raccogliSaltati(&l)
            fine(nil)
            await nuovaScena(id, c, l)
        } catch { await MLXEngine.shared.unload(); fine(error is CancellationError ? nil : error.localizedDescription) }
    }

    /// I disegni saltati da quando si e' cominciato passano nel lavoro del video: la scheda li dice.
    func raccogliSaltati(_ l: inout Giro.Lavoro) {
        l.segnaSaltati(SchedeGiro.shared.saltati)
        SchedeGiro.shared.saltati = []
    }

    /// Il "Rifallo" dei disegni saltati: gli stessi passi di quando si scrive il video, solo per quelli che mancano. Quello che c'e' gia' non si tocca.
    func rifaiSaltati(_ id: UUID) async {
        guard RitmoVivo.video != nil else { return await RitmoVivo.$video.withValue(RitmoVivo.nessuno) { await rifaiSaltati(id) } }
        guard busy == nil, let c = cartellaGiro(id), var l = c.lavoro, let da = l.saltati, !da.isEmpty, let g0 = giro(team, creati: l.creati, esclusi: l.esclusi ?? []) else { return }
        guard Pittore.pronto else { SchedeGiro.shared.avviso[id] = "Per disegnare serve il disegnatore: si scarica una volta da Impostazioni > Intelligenza artificiale."; return }
        busy = "Rifaccio i disegni saltati"; SchedeGiro.shared.lavoro[id] = busy; SchedeGiro.shared.avviso[id] = nil; SchedeGiro.shared.saltati = []
        RitmoVivo.ricomincia()
        let prima = l, inizio = Date()
        func fermo() -> Bool { Task.isCancelled || RitmoVivo.fermata(da: inizio) }
        // chi c'e' gia' ma non disegnato (una foto libera), o disegnato e ancora piatto: cambia solo lui, come fa "Rifallo" sulla sua riga
        let mie = da.filter { $0.genere != .posto }.compactMap { s in l.creati?.first { $0.value.nome == s.cosa && $0.value.via != .macchie && (s.genere == .tondo || !$0.value.generata) } }
        if !mie.isEmpty, let D = figuraGenerata(g0.chiedi) {
            let testi = l.scena?.frasi.map(\.testo) ?? [], fonti = l.fonti.filter { $0.lingua != "en" }.map(\.testo)
            let R = mie.map { FiguraGenerata.Richiesta(cosa: $0.value.nome, frasi: [], materia: Materie.trova($0.value.nome, frasi: testi, fonti: fonti)) }
            let nuove = (try? await D.crea(R, domanda: l.domanda, seme: .random(in: 1...999_999))) ?? [:]
            for (k, v) in mie {
                guard var n = nuove[v.nome], let g = giro(team, creati: l.creati, esclusi: l.esclusi ?? []) else { continue }
                n.parole = Array((v.parole + n.parole.filter { !v.parole.contains($0) }).prefix(8))
                if let x = g.sostituisci(l, k, n) { l = x }
            }
        }
        if !fermo(), da.contains(where: { $0.genere == .figura }) { await disegnaMancanti(&l, cartella: c, team: team) }
        if !fermo(), da.contains(where: { $0.genere == .posto }) { l.posti?.disegnati = nil; await mettiPosti(&l, cartella: c, team: team) }
        await MLXEngine.shared.unload()
        let fermata = fermo(), nuovi = SchedeGiro.shared.saltati
        if !fermata { l.saltati = nil }      // fermato: la lista di prima resta, meno quello che intanto c'e'
        raccogliSaltati(&l)
        // provati e basta: nessuna frase li chiede piu', o non hanno trovato posto. Si dice, e non restano in lista per sempre
        let persi = fermata ? [] : Set(da.map(\.cosa)).subtracting(nuovi.map(\.cosa)).filter { n in !(l.creati ?? [:]).values.contains { $0.nome == n && $0.generata } && !(l.posti?.voci ?? [:]).values.contains { $0.dice == n && $0.immagine != nil } }.sorted()
        busy = nil; SchedeGiro.shared.lavoro[id] = nil
        if l.scena != prima.scena || l.creati != prima.creati { await nuovaScena(id, c, l) } else { do { try c.salva(l) } catch { SchedeGiro.shared.avviso[id] = error.localizedDescription } }
        SchedeGiro.shared.giro += 1
        if !persi.isEmpty { SchedeGiro.shared.avviso[id] = "In questo video non trovano posto: \(persi.joined(separator: ", ")). Restano le figure di prima." }
    }
}
