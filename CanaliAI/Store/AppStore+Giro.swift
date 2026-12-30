import AVFoundation
import SwiftUI
import UIKit

/// Che cosa sta facendo l'app con la scheda di un video spiegato. Quello che c'e' da vedere sta nella cartella del video.
@MainActor final class SchedeGiro: ObservableObject {
    static let shared = SchedeGiro()
    @Published var lavoro: [UUID: String] = [:]         // "Preparo le figure..."
    @Published var avviso: [UUID: String] = [:]
    @Published var giro = 0                             // cambia quando cambia un file
    var suono: AVAudioPlayer?
    var saltati: [DisegnoSaltato] = []                  // del lavoro in corso, prima di passare nel suo file
}

/// Il giro nuovo degli Short che spiegano, collegato all'app: scrittura, scheda, correzioni, voce, atti, unione.
extension AppStore {
    /// Il catalogo dei soggetti 3D dentro l'app. nil = questa versione non ce l'ha: gli Short si fanno sulla strada di prima.
    static let catalogoGiro: Catalogo? = {
        guard let r = SceneSchemeHandler.root, let d = try? Data(contentsOf: r.appendingPathComponent("catalogo.json")) else { return nil }
        do { let c = try JSONDecoder().decode(Catalogo.self, from: d); return c.pronti.isEmpty ? nil : c } catch { diary("Catalogo 3D non leggibile: \(error)"); return nil }
    }()
    static let controlloGiro: ControlloScena? = catalogoGiro.map { c in
        func schema(_ n: String) -> SchemaJSON.J? { SceneSchemeHandler.root.flatMap { try? Data(contentsOf: $0.appendingPathComponent("contratto/" + n)) }.flatMap { try? SchemaJSON.leggi($0) } }
        return ControlloScena(catalogo: c, schemaScena: schema("scena.schema.json"), schemaTempi: schema("tempi.schema.json"))
    }
    var giriDir: URL { docs.appendingPathComponent("Giri", isDirectory: true) }
    func cartellaGiro(_ id: UUID) -> CartellaGiro? { try? CartellaGiro(giriDir.appendingPathComponent(id.uuidString)) }
    func togliGiro(_ id: UUID) { try? FileManager.default.removeItem(at: giriDir.appendingPathComponent(id.uuidString)) }

    func giro(_ team: AgentTeam, creati: [String: SoggettoCreato]? = nil, regole: String = "", esclusi: [String] = []) -> Giro? {
        guard let c = Self.catalogoGiro?.senza(esclusi).con(creati), let k = Self.controlloGiro else { return nil }
        var g = Giro(catalogo: c, controllo: k, chiedi: { agente, s, p, come in
            guard let e = team.engine else { throw ErroreGiro.nonRiuscito("Manca il modello dell'AI: scaricalo dalle Impostazioni, poi riprova.") }
            if let r = team.record { await r(agente, PromptRecord(system: s, prompt: p)) }
            return try await EngineLimits.$temperature.withValue(come.temperatura) {
                try await EngineLimits.$taglio.withValue(.init(topP: come.topP, topK: come.topK)) {
                    try await PassoAI.$pensa.withValue(come.pensa) { try await team.chiedi(e, s, p, tetto: come.tetto) }
                }
            }
        }, log: { a, t in await team.log(a, t) })
        g.regole = regole; g.daSolo = autopilotRunning; g.ricettario = EsempiStore.shared.raccolta.ricettario
        g.ignote = { w in await MainActor.run { Self.paroleIgnote(w) } }
        return g
    }
    /// Le parole che il correttore italiano del telefono non conosce. Se l'italiano non c'e' non si boccia niente.
    private static func paroleIgnote(_ w: [String]) -> Set<String> {
        guard let it = UITextChecker.availableLanguages.first(where: { $0.hasPrefix("it") }) else { return [] }
        let c = UITextChecker()
        return Set(w.filter { c.rangeOfMisspelledWord(in: $0, range: NSRange(location: 0, length: ($0 as NSString).length), startingAt: 0, wrap: false, language: it).location != NSNotFound })
    }
    var pagina: @Sendable () async throws -> any PaginaScena {
        { [weak self] in await MainActor.run { PaginaWebKit(scritta: "Faccio le immagini 3D: non chiudere l'app") { self?.previewFrame = $0 } } }
    }

    /// Idee che si possono mostrare bene in 3D per prime; le altre restano in fondo.
    static func primaMostrabili(_ idee: [String], lungo: Bool) -> [String] {
        guard !lungo, let c = catalogoGiro else { return idee }
        func bene(_ i: String) -> Bool { c.adatti(i).contains(where: c.spiega(costruttore:)) }
        return idee.filter(bene) + idee.filter { !bene($0) }
    }

    /// Che cosa si vede davvero nello Short, per dire com'e' andata ogni regola sul disegno.
    func disegno(_ id: UUID, _ r: RegoleVive) -> RegoleVive.Disegno? {
        guard let l = cartellaGiro(id)?.lavoro, let s = l.scena else { return nil }
        let c = r.volute.conta(s)
        return .init(tinta: s.aspetto.tinta, vicine: c.vicine, tagliate: c.tagliate, dentro: c.dentro, spaccati: c.spaccati, schemi: c.schemi, scritte: c.scritte, passo: l.passo)
    }

    // MARK: scrittura

    /// Le fonti di uno Short su una domanda, scelte dall'AI. nil = non e' il caso, o l'AI non c'e': vale la ricerca di prima.
    func fontiScelte(_ domanda: String, team: AgentTeam, canale: Channel, pagine: [LinkReader.Page]) async -> FontiScelte.Esito? {
        guard Self.catalogoGiro != nil, canale.language.hasPrefix("it"), WebResearch.enabled, team.engine != nil, FontiScelte.adatta(domanda), let g = giro(team) else { return nil }
        // le pagine che hai mandato tu si guardano per prime
        let tuoi = pagine.prefix(4).filter { !$0.isVideo }.flatMap { p in FontiScelte.tuoi(testo: p.text, titolo: p.title, url: p.url.absoluteString) } + SapereStore.paragrafi(domanda)      // e quello che ha gia' studiato
        do {
            let e = try await FontiScelte.cerca(domanda, tuoi: tuoi, web: CandidatiWeb(), quando: Siti.chiesto ? .subito : .dopo, dillo: { t in await team.log("Ricercatore", t) }, chiedi: g.chiedi)
            if case .nonRiuscita(let m) = e { log("Ricercatore", m + ": cerco nel modo di prima"); return nil }
            return e
        } catch {
            if !(error is CancellationError) { log("Ricercatore", "l'AI non e' riuscita a scegliere le fonti: cerco nel modo di prima") }
            return nil
        }
    }

    /// Lo Short spiegato, scritto dal giro nuovo. false = qui non si puo' (niente catalogo, altra lingua, soggetto che non sappiamo mostrare): si usa la strada di prima.
    func scriviGiro(_ p: inout VideoProject, team t: AgentTeam, canale: Channel, richieste: Indicazioni? = nil) async throws -> Bool {
        var team = t
        SchedeGiro.shared.saltati = []
        guard let fisso = Self.catalogoGiro, canale.language.hasPrefix("it"), WebResearch.enabled, team.engine != nil, giro(team) != nil else { return false }
        let gia = team.memory.fontiScelte      // paragrafi interi scelti dall'AI: si usano cosi' come sono
        var libreria = team.memory.library, scelti = gia ? libreria : SceltaFatti.scegli(libreria, domanda: p.topic, limite: MetodoFrasi.fonti)
        // prima i soggetti pronti, poi quelli creati e approvati altre volte: solo se non bastano si crea
        var creati = libreriaCreati.nominati(p.topic), cat = fisso.con(creati)
        let squadra = team
        if !gia { (libreria, scelti) = await SceltaFatti.raccogli(libreria, domanda: p.topic, catalogo: cat, limite: MetodoFrasi.fonti, dillo: { t in await squadra.log("Ricercatore", t) }, altre: { await squadra.researcher(topic: $0, channel: canale) }) }
        if !gia, SceltaFatti.chiedeIlMotivo(p.topic), !SceltaFatti.haIlMotivo(scelti, domanda: p.topic) { throw AgentError.rejected(FontiScelte.avviso(p.topic, lette: [])) }
        team.memory.library = libreria
        // un soggetto pronto che ha solo il nome in comune con la domanda (la pelle di una persona, per i serpenti) in questo video non c'e'
        // prima il catalogo; se la domanda chiede un procedimento o un'idea senza forma, lo schema; se e' una cosa che manca, si crea
        let via = try await giro(team, creati: creati.isEmpty ? nil : creati)?.avvio(p.topic, titoli: scelti.map(\.title)) ?? .init()
        let esclusi = via.esclusi, schema = via.schema, manca = via.manca
        cat = fisso.senza(esclusi).con(creati)
        var provato = false, viste: Set<String> = []      // viste = per loro il 3D si e' gia' provato qui
        if manca || !schema && Creatore.piuCose(p.topic) {
            let e = try await creaSoggetti(p.topic, creati: creati, fonti: scelti.map(\.text), team: team, esclusi: esclusi)
            viste = Set(e.creati.keys).subtracting(creati.keys); creati = e.creati; provato = true
            cat = fisso.senza(esclusi).con(creati)
            // non c'e' e non si riesce a crearlo: non ci si ferma, si spiega con uno schema
            if manca, creati.isEmpty { log("Scultore", Creatore.nonRiuscito("Non ho una figura per questa domanda.", perche: e.perche) + " La spiego con uno schema") }
        }
        // un lavoro sulla stessa domanda rimasto a meta' (app chiusa): si riprende da li'
        let tema = p.topic
        let orfano = ((try? FileManager.default.contentsOfDirectory(at: giriDir, includingPropertiesForKeys: nil)) ?? []).lazy.compactMap { u -> (UUID, Giro.Lavoro)? in
            guard let id = UUID(uuidString: u.lastPathComponent), !self.projects.contains(where: { $0.id == id }), let c = try? CartellaGiro(u), let l = c.lavoro, l.domanda == tema else { return nil }
            return (id, l)
        }.first
        if let o = orfano { p.id = o.0; log("Autore", "riprendo il lavoro lasciato a meta' su \"\(p.topic)\"") }
        guard let cartella = cartellaGiro(p.id) else { return false }
        var inizio = orfano?.1 ?? Giro.Lavoro(id: p.id.uuidString.lowercased(), seme: p.seed, domanda: p.topic, fonti: scelti.map { .init(titolo: $0.title, testo: $0.text, url: $0.url, lingua: $0.da?.lingua == "en" ? "en" : nil) })
        if PortaUtente.shared.consuma(p.topic) { inizio.forzata = true; log("Autore", "vado avanti anche senza conferma: l'hai scelto tu, il pilota automatico non pubblica questo video") }
        if gia, orfano == nil { inizio.accettati = Set(scelti.map(\.title)).sorted() }
        if inizio.creati == nil, !creati.isEmpty, !schema { inizio.creati = await inTondo(creati, tranne: viste, team) }
        if inizio.scena == nil { inizio.schema = schema || manca && creati.isEmpty ? true : nil; inizio.esclusi = esclusi.isEmpty ? nil : esclusi }
        inizio.esempio = inizio.esempio ?? EsempiStore.shared.scelto(p.topic)
        guard var g = giro(team, creati: inizio.creati, regole: team.memory.lessonsBlock(.copione) + team.memory.indicazioni, esclusi: esclusi) else { return false }
        g.vedere = team.memory.figure
        let quanto = RegoleVive.di(canale.id).durata(lungo: false)
        // "anche se dura 80 secondi" vale piu' della regola del canale, per questo video
        if let m = quanto?.massimo.map({ max($0, team.memory.circa ?? 0) }) { g.massimo = min(g.massimo, Double(m)); g.secondi = min(g.secondi, Double(m) * 0.7) }
        if let m = quanto?.minimo { g.secondi = min(max(g.secondi, Double(m)), g.massimo) }
        // i secondi chiesti per questo video valgono piu' della regola: circa quelli, ma la spiegazione finisce
        if let s = richieste?.secondi { g.massimo = min(96, Double(s) * 1.2); g.secondi = max(24, Double(s) * 0.75) }
        let mie = RegoleVive.di(canale.id)
        if let m = quanto?.massimo, team.memory.circa == nil, richieste?.secondi == nil, g.massimo < 90 { g.regole += "\n- Al massimo \(m) secondi: circa \(Int(Double(m) * 2.3)) parole in tutto. Unisci i passi vicini, ma finisci la spiegazione." }
        mie.collega(&g, seme: p.seed, richieste: richieste)
        if inizio.passo == nil { inizio.passo = mie.passo }
        do {
            // un soggetto pronto sembrava andare bene e invece non c'entra: si crea quello giusto; se non ci si riesce, lo schema. Si riprende da dove si era
            var l = try await g.scriviComunque(inizio, crea: provato ? nil : { try await self.creaSoggetti(tema, creati: $0, fonti: scelti.map(\.text), team: squadra, esclusi: esclusi).creati },
                                               salvato: { cartella.lavoro }) { try cartella.salva($0) }
            cat = fisso.senza(l.esclusi).con(l.creati)
            p.giro = true
            let altri = projects.filter { $0.channelId == canale.id && $0.giro == true && $0.id != p.id }.sorted { $0.createdAt > $1.createdAt }.prefix(10).compactMap { cartellaGiro($0.id)?.lavoro?.scena }
            // somiglia a uno degli ultimi: si rifanno le viste, i fatti e gli eventi restano quelli
            if let s = l.scena {
                let d = Compilatore(cat, controllo: g.controllo).diversa(s, da: Array(altri))
                if d.scena != s { l.scena = d.scena; try cartella.salva(l); log("Art director", "somigliava a un altro video: ho rifatto le viste") }
                if let v = d.resta { log("Art director", "attenzione, somiglia ancora a un altro video: \(v)") }
            }
            await disegnaMancanti(&l, cartella: cartella, team: squadra)      // le cose nominate che la figura non sa mostrare (AppStore+Creati.swift)
            await riempiBuchi(&l, id: p.id, cartella: cartella, team: squadra)      // quello che manca lo scrive nel laboratorio (AppStore+Componenti.swift)
            await mettiPosti(&l, cartella: cartella, team: squadra)      // dove succede ogni atto, col fondale disegnato (AppStore+Fondali.swift)
            raccogliSaltati(&l); try cartella.salva(l)
            // due immagini di fila non sono mai uguali
            if let s = l.scena { await g.ultimaMano(&l); if l.scena != s { try cartella.salva(l) } }
            // come vuoi le figure: per ultimo, quando ci sono tutte
            if let s = l.scena, !g.figure.niente {
                let c = fisso.senza(l.esclusi).con(l.creati), n = Compilatore(c, controllo: ControlloScena(catalogo: c, schemaScena: g.controllo.schemaScena, schemaTempi: g.controllo.schemaTempi)).volute(s, g.figure)
                if n != s { l.scena = n; try cartella.salva(l); log("Art director", "figure come dicono le tue regole") }
            }
            applica(l, a: &p)
            return true
        } catch ErroreGiro.nonSo(let s) {
            togliGiro(p.id); fuoriCatalogo(&p, s)
            return false
        } catch let e as ErroreGiro {
            togliGiro(p.id)
            if case .nonConferma(let n) = e { PortaUtente.shared.ferma(.init(canale: canale.id, domanda: p.topic, testo: n.testo + "\n" + NonConferma.avviso), pilota: autopilotRunning) }
            throw AgentError.rejected(e.localizedDescription)
        }
    }

    // MARK: il testo scritto da te

    func misuraTesto(_ testo: String) -> CopioneMio.Misura { TestoTuo.misura(CopioneMio.titolo(testo).corpo) }
    /// Un video con le tue parole, una per una: il codice divide in frasi e sceglie le immagini, nessuno riscrive e nessuno controlla i fatti.
    /// nil = non si fa: il motivo e' in `createFailure`.
    func creaDalTesto(channel canale: Channel, testo: String, titolo: String? = nil, conFoto: Bool = false) async -> VideoProject? {
        guard let misura = RitmoVivo.video else { return await RitmoVivo.$video.withValue(UUID()) { await creaDalTesto(channel: canale, testo: testo, titolo: titolo, conFoto: conFoto) } }
        // col prompt completo si dicono solo le voci, e le scene scritte comandano le immagini (RegiaScritta.swift)
        let chat = ChatStore.shared, scene = CopioneScene.leggi(testo), (suo, intero) = CopioneMio.titolo(testo), corpo = scene?.testo ?? intero, nome = titolo ?? suo
        createFailure = ""
        guard busy == nil else { createFailure = "Sto lavorando: riprova quando ho finito."; avvisa(createFailure); return nil }
        if let no = senzaAI { createFailure = no; avvisa(no); return nil }
        let daGuardare = CopioneScene.perControllo(testo) ?? testo
        if let no = NoVero.trova(daGuardare)?.risposta(daGuardare) ?? Permessi.ora.ferma(daGuardare).map(Permessi.spento) ?? CopioneMio.avviso(TestoTuo.misura(intero)) { createFailure = no; avvisa(no); return nil }
        let scheda = chat.apri(.copione, "Preparo il tuo testo: \(nome)", canale: canale.id)
        busy = "Preparo il tuo testo"
        var p = VideoProject(channelId: canale.id, topic: nome), fatto = false
        defer { busy = nil; chat.chiudi(scheda, ok: fatto, nota: fatto ? nil : createFailure, progetto: fatto ? p.id : nil) }
        SchedeGiro.shared.saltati = []
        RitmoVivo.apri(misura, daSolo: autopilotRunning)   // il diario del calore, come per gli Short scritti dall'AI: se no il tempo di figure e posti non si legge da nessuna parte
        defer { RitmoVivo.chiudi(riuscito: fatto, nuovo: fatto ? p.id : nil, scritto: fatto, perche: fatto ? nil : DiarioCalore.perche(fermato: Task.isCancelled, detto: createFailure)) }
        p.kind = .short; p.format = .vertical; p.youtubeTitle = nome; p.seed = Int.random(in: 1...9999)
        let team = self.team, frasi = TestoTuo.frasi(corpo)
        do {
            if let scene, canale.language.hasPrefix("it"), let cartella = cartellaGiro(p.id), let g = giro(team) {
                do {
                    var l = try await g.daScene(scene, id: p.id.uuidString.lowercased(), seme: p.seed, figura: figuraGenerata(g.chiedi)) { try cartella.salva($0) }
                    if conFoto { l.regia?.note.append("le foto che hai aggiunto non le uso: con le scene scritte si vede quello che c'e' scritto") }
                    try cartella.salva(l)
                    await mettiPosti(&l, cartella: cartella, team: team)
                    raccogliSaltati(&l); try cartella.salva(l)
                    p.giro = true
                    applica(l, a: &p)
                } catch {
                    togliGiro(p.id)
                    if error is CancellationError || Task.isCancelled { throw error }
                    log("Autore", "le scene scritte non le ho potute montare: \(error.localizedDescription) Tengo le tue frasi e le immagini le scelgo io")
                    chat.post("Le tue scene non le ho potute seguire: \(error.localizedDescription) Tengo le tue frasi e le immagini le scelgo io.")
                }
            }
            let creati = p.giro == true ? [:] : libreriaCreati.nominati(nome + " " + corpo)
            if p.giro != true, !conFoto, var g = giro(team, creati: creati.isEmpty ? nil : creati), canale.language.hasPrefix("it") {      // la scena spiegata non sa mostrare le foto: con le tue si usano le scene di prima
                guard let cartella = cartellaGiro(p.id) else { throw ErroreGiro.nonRiuscito("Non riesco a scrivere sul telefono: controlla lo spazio libero.") }
                do {
                    var inizio = TestoTuo.lavoro(id: p.id.uuidString.lowercased(), seme: p.seed, domanda: nome, frasi: frasi), l: Giro.Lavoro
                    let via = try await g.avvio(nome, frasi: frasi), esclusi = via.esclusi
                    if !esclusi.isEmpty, let h = giro(team, creati: creati.isEmpty ? nil : creati, esclusi: esclusi) { g = h; inizio.esclusi = esclusi }
                    if via.schema { inizio.schema = true } else if !creati.isEmpty {
                        inizio.creati = await inTondo(creati, team)
                        if inizio.creati != creati, let h = giro(team, creati: inizio.creati, esclusi: esclusi) { g = h }
                    }
                    // manca il soggetto: si crea, come per gli Short scritti dall'AI, e si riparte dalle stesse frasi; se non ci si riesce, lo schema
                    l = try await g.scriviComunque(inizio, crea: { try await self.creaSoggetti(nome, creati: $0, fonti: frasi, team: team, esclusi: esclusi).creati }, salvato: { cartella.lavoro }) { try cartella.salva($0) }
                    if let c = Self.catalogoGiro { g = g.con(c.senza(l.esclusi).con(l.creati)) }
                    let altri = projects.filter { $0.channelId == canale.id && $0.giro == true }.sorted { $0.createdAt > $1.createdAt }.prefix(10).compactMap { cartellaGiro($0.id)?.lavoro?.scena }
                    if let s = l.scena { l.scena = Compilatore(g.catalogo, controllo: g.controllo).diversa(s, da: Array(altri)).scena; try cartella.salva(l) }
                    await disegnaMancanti(&l, cartella: cartella, team: team)
                    await riempiBuchi(&l, id: p.id, cartella: cartella, team: team)
                    await mettiPosti(&l, cartella: cartella, team: team)
                    raccogliSaltati(&l); try cartella.salva(l)
                    p.giro = true
                    applica(l, a: &p)
                } catch ErroreGiro.nonSo(let s) { togliGiro(p.id); fuoriCatalogo(&p, s) } catch { togliGiro(p.id); throw error }
            }
            if p.giro != true {
                // le scene di prima, con le stesse parole: al massimo 12, quindi due frasi corte stanno insieme
                var righe = frasi
                while righe.count > RuleBook.maxShots, let k = righe.indices.dropLast().min(by: { righe[$0].count + righe[$0 + 1].count < righe[$1].count + righe[$1 + 1].count }) { righe[k] += " " + righe.remove(at: k + 1) }
                p.shots = await team.director(script: .init(youtubeTitle: nome, description: "", tags: [], lines: righe), channel: canale)
                var prova = p; RuleBook.enforce(&prova, channel: canale)
                guard p.shots.map(\.narration) == righe, prova.shots.map(\.narration) == righe else { throw ErroreGiro.nonRiuscito((p.fuoriCatalogo.map { $0 + " " } ?? "") + "Con le scene di prima dovrei cambiare le tue parole, quindi non lo faccio.") }
                p.description = corpo; p.tags = Array(Grounding.keywords(corpo).prefix(6)); p.factsChecked = false
            }
            try Task.checkCancellation()
        } catch {
            createFailure = error is CancellationError || Task.isCancelled ? "Creazione del video fermata." : error.localizedDescription
            log("Autore", createFailure)
            if !Task.isCancelled { avvisa(createFailure) }
            await MLXEngine.shared.unload()
            return nil
        }
        p = withLook(p)
        await rifinisci(&p, team: team, canale: canale, richieste: nil)
        await team.copertinista(&p, channel: canale)
        update(p); fatto = true
        log("Autore", "il testo e' il tuo, parola per parola: i fatti non li ho controllati")
        await MLXEngine.shared.unload()
        return p
    }
    /// Lo si dice e lo si segna: l'elenco decide quali soggetti 3D costruire dopo.
    private func fuoriCatalogo(_ p: inout VideoProject, _ s: String) {
        p.fuoriCatalogo = s
        log("Autore", s + " Faccio il video con le scene di prima: guardalo tu prima di pubblicarlo.")
        try? FileManager.default.createDirectory(at: giriDir, withIntermediateDirectories: true)
        let f = giriDir.appendingPathComponent("mancanti.txt")
        var righe = ((try? String(contentsOf: f, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
        if !righe.contains(p.topic) { righe.append(p.topic) }
        try? righe.suffix(300).joined(separator: "\n").write(to: f, atomically: true, encoding: .utf8)
    }

    /// Quello che serve al resto dell'app (Editor, sottotitoli, lingue, originalita'): una scena per frase, titolo e descrizione dai fatti.
    func applica(_ l: Giro.Lavoro, a p: inout VideoProject) {
        guard let s = l.scena else { return }
        let vecchi = p.shots, stili: [ShotStyle] = [.reveal, .turntable, .flythrough]
        p.shots = s.frasi.enumerated().map { i, f in
            if vecchi.indices.contains(i), vecchi[i].narration == f.testo { return vecchi[i] }
            return Shot(style: stili[i == 0 ? 0 : 1 + i % 2], narration: f.testo, duration: max(RuleBook.minShot, Double(f.testo.count) * 0.07))
        }
        p.format = .vertical
        // una frase corretta sulla scheda si corregge anche nella descrizione
        if vecchi.count == s.frasi.count { for (v, f) in zip(vecchi, s.frasi) where v.narration != f.testo { p.description = p.description.replacingOccurrences(of: Giro.dice(v.narration), with: Giro.dice(f.testo)) } }
        if p.youtubeTitle.isEmpty { p.youtubeTitle = String(s.domanda.prefix(90)) }
        if p.description.isEmpty {
            // solo frasi passate al controllo, la risposta per prima: la spiegazione dello Spiegatore non l'ha confermata nessuno
            let buone = s.frasi.filter { l.dubbi?[$0.id] == nil }.map { Giro.dice($0.testo) }.filter { !$0.isEmpty }
            p.description = l.tuo == true ? s.frasi.map(\.testo).joined(separator: " ") : ((buone.last.map { [$0] } ?? []) + buone.dropLast()).joined(separator: " ")
            p.tags = Array(Grounding.keywords(l.domanda).prefix(6))
        }
        let usate = Set((l.citate ?? [:]).values.joined()), schede = (l.schede ?? []).filter { usate.contains($0.id) }
        var fonti: [FonteVideo] = []
        for k in schede where k.sito.hasPrefix("http") && !fonti.contains(where: { $0.url == k.sito }) { fonti.append(FonteVideo(titolo: k.titolo, sito: k.sito.contains("wikipedia.org") ? "Wikipedia" : URL(string: k.sito)?.host ?? k.sito, url: k.sito, licenza: k.sito.contains("wikipedia.org") ? "CC BY-SA" : nil)) }
        if !fonti.isEmpty { p.fonti = Array(fonti.prefix(5)); p.description = Fonti.conFonti(p.description, p.fonti!) }
        // i pezzi 3D fatti da altri si citano per obbligo di licenza, se nel video si vedono
        let crediti = Self.catalogoGiro?.con(l.creati).crediti(s) ?? []
        p.crediti = crediti.isEmpty ? nil : crediti
        p.description = Attribuzioni.unisci(p.description, crediti)
        p.factsChecked = l.fattiProvati      // il pilota automatico pubblica solo se passano tutte
        p.creato = l.creatiUsati.isEmpty || l.creatiVisti == true ? nil : true
        p.immaginiSemplici = (l.immaginiSemplici ?? [:]).isEmpty ? nil : true
    }

    // MARK: scheda

    /// Le figure ferme e i conti. Quelle gia' buone non si rifanno.
    /// `regista`: l'AI riguarda le figure e rifa' quelle venute male. Dopo una scelta fatta a mano dalla persona no: ha deciso lei.
    @discardableResult func preparaScheda(_ id: UUID, regista: Bool = true) async -> Bool {
        guard let c = cartellaGiro(id), SchedeGiro.shared.lavoro[id] == nil else { return false }
        let mio = busy == nil
        if mio { busy = "Preparo le figure della scheda" }
        SchedeGiro.shared.lavoro[id] = "Preparo le figure: non chiudere l'app"
        defer { SchedeGiro.shared.lavoro[id] = nil; SchedeGiro.shared.giro += 1; if mio { busy = nil }; previewFrame = nil }
        await oggettiDelloSchema(id, c)
        SchedeGiro.shared.lavoro[id] = "Preparo le figure: non chiudere l'app"
        guard let g = giro(team, creati: c.lavoro?.creati) else { return false }
        // la seconda AI: il Mac collegato rilegge la scheda mentre qui si disegna (AppStore+RevisoreMac.swift)
        // le scene scritte dalla persona non le cambia nessuno: niente AI che riguarda e rifa'
        let regista = regista && c.lavoro?.scritta != true
        let dalMac: Task<RiletturaMac?, Never>? = regista ? Task { await rileggeIlMac(c) } : nil
        defer { dalMac?.cancel() }
        do {
            let o = Officina(cartella: c, giro: g, log: { [weak self] a, t in await MainActor.run { self?.log(a, t) } }), pagina = pagina
            let r = try await LavoroGPU.rifai(.pagina, aspettaPrima: false) { try await o.scheda(pagina, ridisegna: c.lavoro?.scritta != true) }      // le figure gia' fatte restano
            await MLXEngine.shared.unload()
            SchedeGiro.shared.avviso[id] = r.difetti.isEmpty ? nil : "Da guardare: " + r.difetti.prefix(3).map { "\(c.lavoro?.scena?.nome($0.dove) ?? $0.dove): \($0.messaggio)" }.joined(separator: "; ")
            await guardaCreati(id, c)
            if regista {
                SchedeGiro.shared.lavoro[id] = "Riguardo la scheda"
                let r = await withTaskCancellationHandler { await dalMac?.value } onCancel: { dalMac?.cancel() }
                await rivedi(id, c, pagina, dalMac: r?.figure ?? [:])
            }
            if let l = c.lavoro { modifica(id) { self.applica(l, a: &$0) } }
            return true
        } catch {
            await MLXEngine.shared.unload()
            if !(error is CancellationError) { SchedeGiro.shared.avviso[id] = error.localizedDescription; log("Scheda", error.localizedDescription) }
            return false
        }
    }
    /// In chat, appena scritto: le figure, poi "Fallo" lo dice la persona.
    func presentaScheda(_ p: VideoProject, chat: ChatStore) async {
        chat.post("Scritto: \"\(p.youtubeTitle)\". Ora preparo le figure della scheda.", projectId: p.id)
        await preparaScheda(p.id)
        guard !Task.isCancelled else { return }
        let dubbi = cartellaGiro(p.id)?.lavoro?.dubbi?.count ?? 0, pronta = schedaPronta(p.id)
        let quante = cartellaGiro(p.id)?.lavoro?.immaginiSemplici?.count ?? 0
        let regia = cartellaGiro(p.id)?.lavoro?.regia
        let figure: String = regia != nil ? " Ho seguito le tue scene." + (quante == 0 ? "" : " Frasi con un'immagine diversa o piu' semplice di quella scritta: \(quante).") + (CopioneScene.dice(regia!.note).map { " Diverso da come l'hai scritto:\n\($0)\n" } ?? "") + " Se il disegno somiglia a quello che volevi lo vedi solo tu: guarda l'anteprima prima di pubblicarlo." : quante == 0 ? "" : " Frasi con un'immagine semplice: \(quante), nella scheda c'e' scritto quali e perche'. Questo video il pilota automatico non lo pubblica."
        let nuovi = cartellaGiro(p.id)?.lavoro?.creatiVisti == true ? [] : cartellaGiro(p.id)?.lavoro?.creatiUsati ?? []
        let nuoviOggetti = cartellaGiro(p.id)?.lavoro?.oggettiFatti.filter(\.nuovo).map(\.nome) ?? []
        let veri = nuovi.filter(\.cosa), tutto = cartellaGiro(p.id)?.lavoro?.schema == true
        let schema: String = (!nuovi.contains { $0.via == .schema } ? "" : tutto ? " Non ho una figura che faccia vedere questa cosa: la spiego con uno schema, coi nomi presi dalle frasi. Guarda nella scheda se ogni figura dice quello che dice la frase." : " Dove la frase dice un'azione che la figura non sa mostrare c'e' uno schema, coi nomi presi dalla frase: guarda nella scheda se dice la stessa cosa.") + (nuoviOggetti.isEmpty ? "" : " Per \(nuoviOggetti.joined(separator: ", ")) ho preso un modello 3D o una foto libera: se ti piace tocca Va bene nella scheda e resta per i prossimi video, se no Rifallo.")
        let creato: String = veri.isEmpty ? schema : schema + " Non avevo pronto: \(veri.map(\.nome).joined(separator: ", ")). L'ho creato apposta \(Set(veri.map(\.comeFatto)).sorted().joined(separator: " e ")): guardalo nella scheda, puoi rifarlo o usare una foto tua."
        let mancano = DisegnoSaltato.frase(cartellaGiro(p.id)?.lavoro?.saltati).map { " \($0) Nella scheda tocca Rifallo quando il telefono e' fresco." } ?? ""
        chat.post((pronta ? "La scheda e' pronta: guarda l'Anteprima, tocca Modifica per cambiare qualcosa, Fallo per girarlo." : "Il copione c'e', le figure non ancora: apri il video e tocca \"Prepara le figure\".")
                  + (cartellaGiro(p.id)?.lavoro?.tuo == true ? " Le parole sono le tue, una per una. I fatti non li ho controllati: il pilota automatico non pubblica questo video." : "")
                  + (dubbi > 0 ? " Frasi da controllare, segnate nella scheda: \(dubbi)." : "") + figure + creato + mancano + (SchedeGiro.shared.avviso[p.id].map { " " + $0 } ?? ""),
                  tasti: .init(.scheda, [.init("Senti la voce", TastiChat.senti, resta: true), .init("Fallo", TastiChat.fallo), .init("Apri il video", TastiChat.apri, resta: true)]),
                  projectId: p.id, image: pronta ? "Giri/\(p.id.uuidString)/I1.jpg" : nil)
        chat.mostraComponenti(p.id, store: self)
    }
    func avvisoScheda(_ id: UUID) -> String? { SchedeGiro.shared.avviso[id] }
    func schedaPronta(_ id: UUID) -> Bool {
        guard let c = cartellaGiro(id), let s = c.lavoro?.scena, s.catalogo == Self.catalogoGiro?.impronta, let j = try? s.json() else { return false }
        return c.figure.scena == CartellaGiro.impronta(j) && s.immagini.allSatisfy { c.c_e($0.id + ".jpg") }
    }

    /// La scena corretta: si salva, il video gia' fatto e' da rifare, si rifanno solo le figure cambiate.
    func nuovaScena(_ id: UUID, _ c: CartellaGiro, _ nuova: Giro.Lavoro, regista: Bool = false) async {
        var l = nuova
        if let s = l.scena, let g = giro(team, creati: l.creati) { l.immaginiSemplici = g.immaginiSemplici(s, senza: l.senzaImmagine ?? []) }
        do { try c.salva(l) } catch { SchedeGiro.shared.avviso[id] = error.localizedDescription; return }
        modifica(id) { p in
            self.applica(l, a: &p)
            if p.status == .rendered || p.status == .failed { p.status = .draft; p.lastError = "La scheda e' cambiata: tocca Fallo per rifare il video." }
        }
        await preparaScheda(id, regista: regista)
    }
    func cambiaImmagine(_ id: UUID, _ immagine: String, _ fai: (Compilatore, Scena) -> Result<Scena, Problema>) async {
        guard busy == nil, let c = cartellaGiro(id), var l = c.lavoro, let s = l.scena, let cat = Self.catalogoGiro?.con(l.creati) else { return }
        switch fai(Compilatore(cat, controllo: Self.controlloGiro), s) {
        case .failure(let e): SchedeGiro.shared.avviso[id] = e.testo
        case .success(let x): SchedeGiro.shared.avviso[id] = nil; l.scena = x; await nuovaScena(id, c, l)
        }
    }
    /// "Voglio vedere...": la riscrive l'AI, con i soggetti che ci sono.
    func chiediImmagine(_ id: UUID, _ immagine: String, _ richiesta: String) async {
        guard busy == nil, let c = cartellaGiro(id), var l = c.lavoro, let s = l.scena, let g = giro(team, creati: l.creati) else { return }
        // una figura fatta di schema: si cambia l'oggetto o l'azione (Agents/Giro/RitoccoSchema.swift)
        if let m = s.immagini.first(where: { $0.id == immagine }), SchemaVideo.suo(m.parte), let cat = Self.catalogoGiro?.con(l.creati) { await chiediSchema(id, c, l, RitoccoSchema(catalogo: cat, controllo: Self.controlloGiro ?? g.controllo), immagine, richiesta); return }
        busy = "L'AI cambia l'immagine"; SchedeGiro.shared.lavoro[id] = busy
        do {
            let (x, no) = try await g.ridisegna(l, s, [(immagine, richiesta)])
            await MLXEngine.shared.unload()
            busy = nil; SchedeGiro.shared.lavoro[id] = nil
            if let p = no[immagine] { SchedeGiro.shared.avviso[id] = "Non ci sono riuscito: \(p). L'immagine e' rimasta com'era."; return }
            SchedeGiro.shared.avviso[id] = nil
            l.scena = x; await nuovaScena(id, c, l)
        } catch { await MLXEngine.shared.unload(); busy = nil; SchedeGiro.shared.lavoro[id] = nil; SchedeGiro.shared.avviso[id] = error.localizedDescription }
    }
    private func chiediSchema(_ id: UUID, _ c: CartellaGiro, _ l: Giro.Lavoro, _ ritocco: RitoccoSchema, _ immagine: String, _ richiesta: String) async {
        switch ritocco.leggi(l, immagine, richiesta) {
        case .no(let t): SchedeGiro.shared.avviso[id] = t
        case .fatto(let n, let nota):
            await nuovaScena(id, c, n)
            if let nota { SchedeGiro.shared.avviso[id] = nota }
        case .cerca(let cosa, let per, let nota):
            guard let a = attrezzista(team) else { SchedeGiro.shared.avviso[id] = "Per cercare \(cosa) serve il modello AI: scaricalo in Impostazioni."; return }
            busy = "Cerco \(cosa)"; SchedeGiro.shared.lavoro[id] = busy
            var avviso: String?, n: Giro.Lavoro?
            do {
                let e = try await a.trova([cosa], domanda: l.domanda)
                if var o = e.oggetti.first { o.nome = per; n = ritocco.monta(l, o, via: e.vie[cosa] ?? "chiesto"); if n == nil { avviso = "La figura di \(cosa) non passa il controllo: e' rimasta quella di prima." } }
                else { avviso = "Per \(cosa) non trovo una figura che si riconosca: e' rimasta quella di prima." }
            } catch { avviso = error is CancellationError ? nil : error.localizedDescription }
            await MLXEngine.shared.unload()
            busy = nil; SchedeGiro.shared.lavoro[id] = nil
            if let n { await nuovaScena(id, c, n) }
            if let a = avviso ?? (n == nil ? nil : nota) { SchedeGiro.shared.avviso[id] = a }
        }
    }
    /// La frase riscritta da te vale, ma se nelle fonti non c'e' resta un dubbio: il pilota automatico non pubblica.
    func cambiaFrase(_ id: UUID, _ frase: String, _ testo: String) async {
        guard busy == nil, let c = cartellaGiro(id), var l = c.lavoro, let s = l.scena, let cat = Self.catalogoGiro?.con(l.creati) else { return }
        // nel testo tuo le cifre sono le tue; se no un numero nuovo vale solo se e' scritto in una delle frasi lette
        let tuo = l.tuo == true
        l.riscrivi(frase, testo)
        // in uno schema i nomi vengono dalla frase: cambiata la frase, il disegno si rifa'
        if l.schema == true, let g = giro(team), let i = s.frasi.firstIndex(where: { $0.id == frase }), l.frasi?.count == s.frasi.count {
            busy = "Rifaccio lo schema"
            defer { busy = nil }
            for k in s.frasi.indices { l.frasi?[k].testo = s.frasi[k].testo }
            l.frasi?[i].testo = testo; l.frasi?[i].dubbio = tuo || Giro.dice(testo).isEmpty ? nil : "l'hai scritta tu: controlla che sia vera"; l.scena = nil
            do {
                try await g.immagini(&l)
                await MLXEngine.shared.unload()
                SchedeGiro.shared.avviso[id] = nil; busy = nil
                await nuovaScena(id, c, l)
            } catch { await MLXEngine.shared.unload(); SchedeGiro.shared.avviso[id] = error.localizedDescription }
            return
        }
        let numeri = tuo ? [] : LettoreFatti.numeri(testo, citate: l.citate?[frase] ?? [], schede: l.schede ?? [], domanda: l.domanda)
        switch Compilatore(cat, controllo: Self.controlloGiro, comeScritto: tuo).cambia(s, frase: frase, testo: testo, schede: (l.schede ?? []) + numeri) {
        case .failure(let e): SchedeGiro.shared.avviso[id] = e.testo
        case .success(let (x, note)):
            l.scena = x
            l.schede = (l.schede ?? []) + numeri
            var dubbi = l.dubbi ?? [:]
            if !tuo, !Giro.dice(testo).isEmpty { dubbi[frase] = "l'hai scritta tu: controlla che sia vera" } else { dubbi[frase] = nil }
            l.dubbi = dubbi
            l.mie = Array(Set(l.mie ?? []).union([frase])).sorted()
            // un passo di schema diceva la frase vecchia: si rifa' da quella nuova
            if let g = giro(team, creati: l.creati), let n = g.passoNuovo(l, frase) { l = n }
            SchedeGiro.shared.avviso[id] = note.isEmpty ? nil : note.joined(separator: " ")
            await nuovaScena(id, c, l)
        }
    }
    /// La persona ha letto la frase e la fonte e dice che va bene.
    func confermaFrase(_ id: UUID, _ frase: String) {
        guard busy == nil, let c = cartellaGiro(id), var l = c.lavoro else { return }     // intanto un altro passo riscriverebbe il file
        l.dubbi?[frase] = nil
        try? c.salva(l)
        modifica(id) { $0.factsChecked = l.fattiProvati }
        SchedeGiro.shared.giro += 1
    }
    /// L'occhio: che cosa si riconosce nelle figure, senza sapere il titolo. Informa, non boccia.
    func occhio(_ id: UUID) async {
        guard busy == nil, let c = cartellaGiro(id), let s = c.lavoro?.scena else { return }
        busy = "L'AI guarda le figure"; SchedeGiro.shared.lavoro[id] = busy
        defer { busy = nil; SchedeGiro.shared.lavoro[id] = nil; SchedeGiro.shared.giro += 1 }
        var f = c.figure
        do {
            for m in s.immagini where f.visto[m.id] == nil && c.c_e(m.id + ".jpg") {
                f.visto[m.id] = Giro.visto(try await MLXEngine.shared.look(images: [c.file(m.id + ".jpg")], prompt: Giro.occhioPrompt, maxTokens: TettoGiro.occhio))
                try c.scrivi(f, "conti.json")
                SchedeGiro.shared.giro += 1
            }
        } catch { if !(error is CancellationError) { SchedeGiro.shared.avviso[id] = error.localizedDescription } }
    }

    // MARK: voce

    /// La voce con musica, una volta sola: la stessa di "Senti" finisce nel video.
    private func voceGiro(_ p: VideoProject, _ canale: Channel, _ c: CartellaGiro, _ s: Scena, rifai: Bool = false) async throws -> CartellaGiro.Voce {
        var q = narrationRequest(p, channel: canale)
        q.lines = s.frasi.map(\.detto)
        let passo = c.lavoro?.passo      // "rifallo piu' veloce" (Agents/Giro/Miglioria.swift)
        if let x = passo { q.svelta = x }
        if q.music, let cat = Self.catalogoGiro { q.eventi = TempiScena.suoni(s, cat) }
        // un suono che si sposta e' un altro audio; senza musica non ce ne sono e la voce gia' fatta vale ancora
        let suoni = q.eventi.flatMap { try? Scena.scrittore.encode($0) } ?? Data()
        let k = CartellaGiro.impronta(Data(q.lines.joined(separator: "\n").utf8), Data([q.voiceId, q.language, "\(q.music)", "\(q.seed)", q.look ?? "", (q.mood ?? "") + (passo.map { "|\($0)" } ?? "")].joined(separator: "|").utf8) + suoni)
        // quella di riserva vale solo per finire un video gia' cominciato
        if let v = c.voce(k), v.riserva == nil || (!rifai && c.c_e("linea.json")) { return v }
        if VoiceEngine.isNatural(canale.voiceIdentifier), !VoiceModelStore.isReady {
            let prima = busy
            busy = "Scarico la voce naturale (\(VoiceModelStore.totalMB) MB, solo questa volta)"
            if await !VoiceModelStore.shared.downloadAndWait(wifiOnly: true) { log("Voce", VoiceModelStore.shared.state.message) }
            busy = prima
        }
        c.togli("voce.json")
        var n = try await VoiceEngine().buildNarration(q, to: c.file("voce.caf"))
        if let x = TempiScena.svelta(n.shotDurations.reduce(0, +)) {
            q.svelta *= x
            log("Voce", String(format: "dura %.0f secondi: la rifaccio %@", n.shotDurations.reduce(0, +), x > 1 ? "un po' piu' svelta" : "un po' piu' distesa"))
            n = try await VoiceEngine().buildNarration(q, to: c.file("voce.caf"))
        }
        // di poco sopra il massimo di una tua regola: la voce un filo piu' svelta, il testo resta intero
        else if let m = RegoleVive.di(canale.id).durata(lungo: false)?.massimo, case let d = n.shotDurations.reduce(0, +), d > Double(m), d <= Double(m) * 1.1 {
            q.svelta *= d / Double(m) * 1.01
            log("Voce", String(format: "dura %.0f secondi, la tua regola dice %d: la rifaccio un filo piu' svelta", d, m))
            n = try await VoiceEngine().buildNarration(q, to: c.file("voce.caf"))
        }
        var t = 0.0, frasi: [CartellaGiro.Voce.Frase] = []
        for (i, d) in n.shotDurations.enumerated() {
            let a = t + RuleBook.speechLead, da = t
            frasi.append(.init(inizio: a, fine: a + n.speechDurations[i], parole: n.wordTimes[i].map { $0.map { $0 + da } }))
            t += d
        }
        let v = CartellaGiro.Voce(impronta: k, durata: t, frasi: frasi, firma: n.signature, effetti: q.eventi == nil ? nil : n.cues, riserva: n.riserva)
        if let x = n.riserva { SchedeGiro.shared.avviso[p.id] = "Questa voce è quella di riserva del telefono: \(x) Chiudi le altre app e tocca Senti: la rifaccio con la voce giusta." }
        try c.scrivi(v, "voce.json")
        return v
    }
    func senti(_ id: UUID) async {
        guard busy == nil, let p = projects.first(where: { $0.id == id }), let ch = channel(p.channelId), let c = cartellaGiro(id), let s = c.lavoro?.scena else { return }
        busy = "Preparo la voce"; SchedeGiro.shared.lavoro[id] = busy
        defer { busy = nil; SchedeGiro.shared.lavoro[id] = nil }
        do {
            await MLXEngine.shared.unload()      // l'AI ancora in memoria faceva passare alla voce di riserva
            _ = try await voceGiro(p, ch, c, s, rifai: true)
            try AVAudioSession.sharedInstance().setCategory(.playback)
            let a = try AVAudioPlayer(contentsOf: c.file("voce.caf"))
            SchedeGiro.shared.suono = a
            a.play()
        } catch { if !(error is CancellationError) { SchedeGiro.shared.avviso[id] = error.localizedDescription } }
    }

    // MARK: video

    /// Voce con musica, tempi delle parole e linea del tempo: da qui in poi gli atti li puo' disegnare chiunque dei due, telefono o Mac.
    private func daDisegnare(_ p: inout VideoProject, _ canale: Channel, _ c: CartellaGiro, _ g: Giro, _ s: Scena) async throws -> Officina.DaDisegnare {
        await MLXEngine.shared.unload()
        let v = try await voceGiro(p, canale, c, s)
        let tempi = TempiScena.daVoce(s, frasi: v.frasi.map { ($0.inizio, $0.fine, $0.parole) }, durata: v.durata) { [weak self] e in self?.log("Voce", "\(e.dove): \(e.messaggio)") }
        var da = 0.0
        for i in p.shots.indices where v.frasi.indices.contains(i) {
            let fine = i + 1 < v.frasi.count ? v.frasi[i + 1].inizio - RuleBook.speechLead : v.durata
            p.shots[i].duration = fine - da; p.shots[i].speech = v.frasi[i].fine - v.frasi[i].inizio
            p.shots[i].wordTimes = v.frasi[i].parole.flatMap { w in w.count == p.shots[i].narration.split(separator: " ").count ? w.map { $0 - da } : nil }
            da = fine
        }
        p.audioSignature = v.firma
        let o = Officina(cartella: c, giro: g, log: { [weak self] a, t in await MainActor.run { self?.log(a, t) } }), pagina = pagina
        return try await LavoroGPU.rifai(.pagina, aspettaPrima: false) { try await o.prepara(tempi, pagina) }
    }

    /// Per la coda insieme al Mac: figure, voce e linea del tempo, senza disegnare gli atti. nil = non si puo': lo fa `render`, che dice perche'.
    func preparaGiro(_ progetto: VideoProject) async -> (VideoProject, Officina.DaDisegnare)? {
        guard let c = cartellaGiro(progetto.id), let g = giro(team, creati: c.lavoro?.creati), let canale = channel(progetto.channelId) else { return nil }
        if VoiceEngine.isNatural(canale.voiceIdentifier), !VoiceModelStore.isReady { return nil }      // lo scaricamento lo racconta `render`
        if !schedaPronta(progetto.id) { guard await preparaScheda(progetto.id) else { return nil } }
        guard var p = projects.first(where: { $0.id == progetto.id }), let s = c.lavoro?.scena else { return nil }
        if progetto.soloAMano == true { p.soloAMano = true }       // promesso nella schermata della coda
        let cartello = Cartello(self)
        cartello.scrivi("Voce e musica: \(p.youtubeTitle)")
        defer { cartello.togli() }
        p.status = .rendering; p.lastError = nil
        update(p)
        do {
            let q = try await daDisegnare(&p, canale, c, g, s)      // prima: cambia `p` (durate, firma della voce)
            return (p, q)
        } catch {
            modifica(p.id) { $0.status = .draft }
            log("Mac", "non riesco a preparare \(p.youtubeTitle) (\(error.localizedDescription))")
            return nil
        }
    }

    /// "Fallo": voce, tempi delle parole, un atto per volta (telefono e, col cavo, anche Mac), unione. Riparte dagli atti gia' finiti.
    func renderGiro(_ progetto: VideoProject, channel canale: Channel) async {
        guard let c = cartellaGiro(progetto.id), let g = giro(team, creati: c.lavoro?.creati) else { errorMessage = "Questo video usa il giro nuovo, ma in questa versione mancano i soggetti 3D."; return }
        var p = progetto
        // il diario si apre prima dell'attesa e delle figure: se si ferma li' si sa che si e' fermato, e perche'
        RitmoVivo.apri(p.id, lungo: p.isLong, daSolo: autopilotRunning || ModalitaNotte.shared.attiva)
        var fermato = false
        defer {
            let ora = projects.first { $0.id == progetto.id }, ok = ora?.status == .rendered
            RitmoVivo.chiudi(riuscito: ok, girato: ok, perche: ok ? nil : DiarioCalore.perche(fermato: fermato || Task.isCancelled, detto: ora?.lastError))
        }
        // caldo, o batteria sotto il 20% senza carica: si aspetta prima di voce e figure, con la chat ancora libera. Se le figure ci sono e c'e' il Mac, comincia lui
        do { try await primaDelVideo(colMac: schedaPronta(p.id) && Insieme.shared.puoFarlo(giro: true)) } catch { fermato = true; return }
        guard let adesso = projects.first(where: { $0.id == progetto.id }) else { return }
        p = adesso
        let chat = ChatStore.shared, scheda = chat.apri(.rendering, "Video: \(p.youtubeTitle)", canale: canale.id, progetto: p.id)
        defer { let ora = projects.first { $0.id == progetto.id }; chat.chiudi(scheda, ok: ora?.status == .rendered, nota: ora?.lastError) }
        // con l'automatico nessuno ha aperto la scheda: figure e conti si fanno adesso
        // l'app e' dietro e le figure vogliono la scheda grafica: intanto la voce, che non la usa. E' la stessa di dopo (`voceGiro` la ritrova).
        if !schedaPronta(p.id), PrimoPiano.vivaDietro, let s = c.lavoro?.scena, !VoiceEngine.isNatural(canale.voiceIdentifier) || VoiceModelStore.isReady,
           OrdineFurbo.prossimo([.init(id: "figure", usaGPU: true), .init(id: "voce", usaGPU: false, indipendente: true)], gpu: PrimoPiano.puo(.pagina))?.id == "voce" {
            let cartello = Cartello(self)
            cartello.scrivi("Voce e musica: \(p.youtubeTitle)")
            await MLXEngine.shared.unload()
            _ = try? await voceGiro(p, canale, c, s)
            cartello.togli()
        }
        if !schedaPronta(p.id), await !preparaScheda(p.id) {
            if Task.isCancelled { modifica(p.id) { $0.status = .draft; $0.lastError = "Fermato mentre preparavo le figure: tocca Fallo per riprendere." }; return }
            modifica(p.id) { $0.status = .failed; $0.lastError = SchedeGiro.shared.avviso[progetto.id] ?? "Le figure non sono riuscite." }
            return
        }
        guard let ora = projects.first(where: { $0.id == p.id }), let s = c.lavoro?.scena else { return }
        p = ora
        p.status = .rendering; p.lastError = nil
        update(p)
        let inizio = p
        SchedeGiro.shared.suono?.stop()
        busy = "Faccio il video: \(p.youtubeTitle)"; progress = 0
        defer { busy = nil; previewFrame = nil }
        do {
            let q = try await daDisegnare(&p, canale, c, g, s)
            let base = videosDir.appendingPathComponent(p.id.uuidString), muto = c.file("parziale-tutto.mp4"), final = base.appendingPathExtension("mp4")
            for n in try await Insieme.shared.disegnaGiro(p, q, to: muto, store: self, onFrame: { [weak self] f, _ in
                self?.progress = f * 0.95
                AppStore.diary(String(format: "Rendering: %.0f%%", f * 100))
            }) { log("Rendering", n) }
            log("Rendering", "unisco \(q.linea.atti.count) atti, voce e musica")
            try await Muxer.mux(video: muto, narration: c.file("voce.caf"), to: final)
            c.togli("voce.m4a")
            if let i = s.immagini.first(where: { c.c_e($0.id + ".jpg") }) {
                let t = base.appendingPathExtension("jpg")
                try? FileManager.default.removeItem(at: t); try? FileManager.default.copyItem(at: c.file(i.id + ".jpg"), to: t); p.thumbnailFile = t.lastPathComponent
            }
            c.pulisci()
            progress = 1
            p.videoFile = final.lastPathComponent
            p.status = .rendered
            guard projects.contains(where: { $0.id == p.id }) else { throw CancellationError() }
            await dopoIlVideo(&p, channel: canale, nelRendering: true)
            log("Rendering", "pronto: \(p.youtubeTitle)")
        } catch where error is CancellationError || Task.isCancelled {
            p.status = .draft; p.lastError = "Fermato prima della fine: gli atti gia' fatti restano, tocca Fallo per riprendere."
            log("Rendering", "fermato: \(p.youtubeTitle)")
        } catch let a as Insieme.AspettaMac {
            p.status = .draft; p.lastError = a.localizedDescription
            log("Rendering", "\(p.youtubeTitle): \(a.localizedDescription)")
        } catch {
            p.status = .failed; p.lastError = error.localizedDescription
            log("Rendering", "errore: \(error.localizedDescription)")
        }
        guard projects.contains(where: { $0.id == p.id }) else {
            for e in ["mp4", "jpg"] { try? FileManager.default.removeItem(at: videosDir.appendingPathComponent(p.id.uuidString).appendingPathExtension(e)) }
            togliGiro(progetto.id)
            return
        }
        chiudiRendering(p, da: inizio)
    }
}

extension Indicazioni {
    /// Il giro nuovo segue tono, durata, cose da evitare e una frase finale dettata; un inizio o frasi dettate in mezzo li sa rispettare alla lettera solo la strada di prima.
    var alGiroNuovo: Bool { (30...95).contains(secondi ?? 60) && (frasi ?? []).isEmpty && inizio == nil && (fine?.count ?? 0) <= 140 }
}

extension SapereStore {
    /// Per uno Short su una domanda: le schede studiate, come paragrafi della loro pagina.
    static func paragrafi(_ domanda: String, libreria: Libreria = .shared) -> [FontiScelte.Paragrafo] {
        let v = libreria.trova(domanda, massimo: 12, soloStudio: true)
        return Dictionary(grouping: v, by: \.url).values.sorted { $0.count > $1.count }.prefix(4).map { g in
            .init(voce: g[0].titolo, url: g[0].url, lingua: g[0].da.lingua ?? "it", capitolo: "", posto: 0, frasi: g.map(\.testo), da: g[0].da)
        }
    }
}

/// Le regole dell'utente dentro il giro (Agents/RegoleVive.swift non conosce i suoi tipi).
extension RegoleVive {
    var volute: FigureVolute {
        let f = figure, t = tinteVolute
        return .init(intere: f.contains(.intere), spaccato: f.contains(.spaccato), senzaSchemi: f.contains(.senzaSchemi), senzaScritte: f.contains(.senzaScritte), tinte: t.si, tinteNo: t.no)
    }
    func collega(_ g: inout Giro, seme: Int, richieste: Indicazioni?) {
        g.chiusure = chiusure(seme: seme, dopo: richieste)      // anche senza regole: possono essere chieste in chat
        let evita = richieste?.evita ?? []
        if !evita.isEmpty { g.vietata = { s in evita.contains { Indicazioni.nomina(s, $0) } } }
        guard !voci.isEmpty else { return }
        g.figure = volute
        nonisolated(unsafe) let r = self
        g.guai = { r.guai($0, richieste: richieste) }
        g.vietata = { s in r.nonDire(s, richieste: richieste) || evita.contains { Indicazioni.nomina(s, $0) } }
        g.aggiusta = { r.aggiusta($0) }
    }
}
