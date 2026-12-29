import Foundation

@MainActor
extension AppStore {
    /// Guarda le figure appena fatte come farebbe un montatore: prima il codice (la voce nomina una cosa e se ne vede un'altra, la stessa inquadratura di continuo), poi l'AI. Quelle con un difetto grosso si cambiano e si riguardano; se non migliorano torna quella di prima.
    /// Il modello che guarda si apre una volta per tutte le figure, e al massimo altre due se ce n'e' da rifare: prima si guardano tutte, poi si rifanno insieme, poi si riguardano insieme.
    /// `dalMac`: figura -> che cosa non va secondo il Mac (AppStore+RevisoreMac.swift). Vale come un difetto visto qui.
    func rivedi(_ id: UUID, _ c: CartellaGiro, _ pagina: @escaping @Sendable () async throws -> any PaginaScena, dalMac: [String: String] = [:]) async {
        guard let inizio = c.lavoro, inizio.scena != nil else { return }
        let montate = await daMontatore(id, c, inizio, pagina)
        guard let l0 = c.lavoro, let s0 = l0.scena, let occhio = giro(team, creati: l0.creati) else { return }
        let mie = Giro.daRiguardare(s0)
        guard !mie.isEmpty else { return }
        let o = MLXEngine.occhi
        guard o.grande != nil || o.piccolo != nil else { log("Regista", "non riguardo le figure. " + MLXEngine.mancaOcchio); return }
        func caldo() -> Bool { RitmoVivo.soloIlMeglio }      // prima si aspetta, in guardaInsieme
        guard !caldo() else { log("Regista", "il telefono e' ancora caldo dopo una lunga attesa: non riguardo le figure"); return }
        func male(_ m: String) -> String? { c.figure.giudizi?[m].flatMap { $0.isEmpty ? nil : $0 } }
        /// Solo quelle senza un giudizio: il giudizio resta sul file finche' la figura non cambia. false = si e' fermato prima di averle viste tutte.
        func guarda(_ quali: [String]) async throws -> Bool {
            let l = c.lavoro ?? l0, nuove = quali.filter { c.figure.giudizi?[$0] == nil && c.c_e($0 + ".jpg") }.compactMap { m in occhio.attesa(l, m).map { (id: m, attesa: $0) } }
            guard !nuove.isEmpty else { return true }
            SchedeGiro.shared.lavoro[id] = "Riguardo le figure: \(nuove.count)"
            // la scritta fa dire all'AI quello che legge: si guarda quello che sta sotto
            let fogli = FileManager.default.temporaryDirectory.appendingPathComponent("regista-" + UUID().uuidString)
            try? FileManager.default.createDirectory(at: fogli, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: fogli) }
            let viste: [URL] = nuove.map { x in
                let u = c.file(x.id + ".jpg"), v = fogli.appendingPathComponent(x.id + ".jpg")
                guard let d = try? Data(contentsOf: u), let r = OcchioVision.ritaglia(d, Giro.senzaScritta), (try? r.write(to: v)) != nil else { return u }
                return v
            }
            let fermata = try await MLXEngine.shared.guardaInsieme(viste.map { .init(immagini: [$0], domanda: Giro.registaPrompt(), tetto: 40) }) { n, seconda, r in
                let a = nuove[n].attesa
                let esito: String
                if seconda { esito = Giro.secondoSguardo(r, a) ?? "" } else {
                    switch Giro.primoSguardo(r, a) {
                    case .bene: esito = ""
                    case .male(let x): esito = x
                    case .dubbio: return .init(immagini: [viste[n]], domanda: Giro.sceltaPrompt(a.scelte), tetto: 6)
                    }
                }
                var f = c.figure
                f.giudizi = (f.giudizi ?? [:]).merging([nuove[n].id: esito]) { $1 }
                try c.scrivi(f, "conti.json")
                SchedeGiro.shared.lavoro[id] = "Riguardo le figure: \(n + 1) di \(nuove.count)"
                return nil
            }
            if let p = fermata { log("Regista", "non ho finito di riguardare le figure: \(p)") }
            return fermata == nil
        }
        func disegna(_ l: Giro.Lavoro) async throws { try await ridisegna(l, c, pagina) }
        var buono = l0      // l'ultima versione che va bene: se qualcosa si ferma a meta' si torna a questa
        do {
            var avanti = try await guarda(mie)
            let sue = dalMac.filter { mie.contains($0.key) && !montate.cambiate.contains($0.key) && !$0.value.isEmpty && male($0.key) == nil }
            if !sue.isEmpty {
                var f = c.figure
                f.giudizi = (f.giudizi ?? [:]).merging(sue) { $1 }
                try c.scrivi(f, "conti.json")
            }
            for m in mie { if let x = male(m) { log("Regista", "\(m): \(x)") } }
            // una messa dal codice e venuta male: li' torna com'era, senza provarne altre
            let sbagliate = s0.frasi.filter { f in f.immagini.contains { montate.cambiate.contains($0.id) && male($0.id) != nil } }
            let tornate = Set(sbagliate.flatMap { $0.immagini.map(\.id) })
            var brutte = Array(mie.filter { !tornate.contains($0) && male($0) != nil }.prefix(Giro.rifatteMassime))
            if !sbagliate.isEmpty {
                buono = occhio.daMontatore(inizio, gia: montate.gia.union(sbagliate.map(\.testo)))?.lavoro ?? inizio
                try await disegna(buono)
                log("Regista", sbagliate.map(\.id).joined(separator: ", ") + ": la figura nuova non si riconosce, resta quella di prima")
            }
            for k in 0..<2 where avanti && !brutte.isEmpty && !caldo() {
                try Task.checkCancellation()
                guard let g = giro(team, creati: buono.creati), let x = g.altreFigure(buono, brutte, giro: k) else { break }
                SchedeGiro.shared.lavoro[id] = x.cambiate.count == 1 ? "Una figura non va: la rifaccio" : "\(x.cambiate.count) figure non vanno: le rifaccio"
                try await disegna(x.lavoro)
                avanti = try await guarda(x.cambiate)
                // resta solo quella che, riguardata, non ha piu' difetti; una mai riguardata non conta
                let ora = x.cambiate.filter { c.figure.giudizi?[$0] == "" }
                guard !ora.isEmpty else { continue }
                if ora.count == x.cambiate.count { buono = c.lavoro ?? x.lavoro } else if let y = g.altreFigure(buono, ora, giro: k), y.cambiate == ora { buono = y.lavoro } else { continue }
                brutte.removeAll(where: ora.contains)
                for m in ora { log("Regista", "\(m): cambiata, ora va") }
            }
            if c.lavoro?.scena != buono.scena { try await disegna(buono) }
            for m in brutte { log("Regista", "\(m): non ho trovato di meglio, resta quella di prima") }
        } catch {
            if c.lavoro?.scena != buono.scena { try? await disegna(buono) }
            if !(error is CancellationError) { log("Regista", error.localizedDescription) }
        }
        await MLXEngine.shared.unload()
        SchedeGiro.shared.lavoro[id] = "Preparo le figure: non chiudere l'app"
    }

    private func ridisegna(_ nuovo: Giro.Lavoro, _ c: CartellaGiro, _ pagina: @escaping @Sendable () async throws -> any PaginaScena) async throws {
        await MLXEngine.shared.unload()
        var l = nuovo
        guard let g = giro(team, creati: l.creati) else { throw ErroreGiro.nonRiuscito("In questa versione mancano i soggetti 3D.") }
        if let s = l.scena { l.immaginiSemplici = g.immaginiSemplici(s, senza: l.senzaImmagine ?? []) }
        try c.salva(l)
        let o = Officina(cartella: c, giro: g, log: { [weak self] a, t in await MainActor.run { self?.log(a, t) } })
        _ = try await LavoroGPU.rifai(.pagina, aspettaPrima: false) { try await o.scheda(pagina, ridisegna: false) }
    }

    /// I controlli senza AI (Giro.daMontatore), anche a telefono caldo: si ridisegnano solo le figure cambiate. Una frase si guarda una volta sola: dopo, la sua figura puo' averla scelta la persona.
    /// `cambiate`: le figure messe dal codice; `gia`: le frasi che non doveva toccare.
    private func daMontatore(_ id: UUID, _ c: CartellaGiro, _ l0: Giro.Lavoro, _ pagina: @escaping @Sendable () async throws -> any PaginaScena) async -> (cambiate: Set<String>, gia: Set<String>) {
        guard let s0 = l0.scena, let g = giro(team, creati: l0.creati) else { return ([], []) }
        func segno(_ t: String) -> String { CartellaGiro.impronta(Data(t.utf8)) }
        let chiave = "frasi", prima = c.figure, viste = Set((prima.giudizi?[chiave] ?? "").split(separator: " ").map(String.init))
        var gia = Set(s0.frasi.map(\.testo).filter { viste.contains(segno($0)) })
        func cambiate(_ l: Giro.Lavoro) -> Set<String> { Set(zip(s0.immagini, l.scena?.immagini ?? []).filter { $0 != $1 }.map(\.1.id)) }
        var fatta: (lavoro: Giro.Lavoro, perche: [(frase: String, motivo: String)])? = nil
        do {
            if let x = g.daMontatore(l0, gia: gia) {
                SchedeGiro.shared.lavoro[id] = "Una figura non dice quello che dice la voce: la cambio"
                try await ridisegna(x.lavoro, c, pagina)
                fatta = x
                // i conti della pagina: se la nuova ha un difetto che quella di prima non aveva, in quella frase non si cambia niente
                let duri = c.figure.difetti.filter { ["immagine_nera", "evento_non_avvenuto", "copertura_bassa"].contains($0.codice) && !prima.difetti.contains($0) }.map(\.dove)
                let no = s0.frasi.filter { f in x.perche.contains { $0.frase == f.id } && f.immagini.contains { duri.contains($0.id) } }
                if !no.isEmpty {
                    gia.formUnion(no.map(\.testo))
                    fatta = g.daMontatore(l0, gia: gia)
                    try await ridisegna(fatta?.lavoro ?? l0, c, pagina)
                }
                for p in fatta?.perche ?? [] { log("Regista", "\(p.frase): \(p.motivo)") }
            }
        } catch {
            fatta = nil
            if c.lavoro?.scena != s0 { try? c.salva(l0); if !(error is CancellationError) { try? await ridisegna(l0, c, pagina) } }
            if !(error is CancellationError) { log("Regista", error.localizedDescription) }
        }
        if !Task.isCancelled {
            var f = c.figure
            f.giudizi = (f.giudizi ?? [:]).merging([chiave: Set(s0.frasi.map { segno($0.testo) }).union(viste).sorted().joined(separator: " ")]) { $1 }
            try? c.scrivi(f, "conti.json")
        }
        return (fatta.map { cambiate($0.lavoro) } ?? [], gia)
    }
}

extension Giro {
    /// `altraFigura` per piu' figure insieme, cosi' si disegna una volta sola. nil = per nessuna c'e' qualcosa d'altro.
    func altreFigure(_ l: Lavoro, _ ids: [String], giro: Int) -> (lavoro: Lavoro, cambiate: [String])? {
        var x = l, fatte: [String] = []
        for m in ids { if let y = altraFigura(x, m, giro: giro) { x = y; fatte.append(m) } }
        return fatte.isEmpty ? nil : (x, fatte)
    }
}
