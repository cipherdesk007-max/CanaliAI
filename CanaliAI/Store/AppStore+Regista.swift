import Foundation

@MainActor
extension AppStore {
    /// Guarda le figure appena fatte come farebbe una persona; quelle con un difetto grosso si cambiano e si riguardano. Se non migliora torna quella di prima.
    /// Il modello che guarda si apre una volta per tutte le figure, e al massimo altre due se ce n'e' da rifare: prima si guardano tutte, poi si rifanno insieme, poi si riguardano insieme.
    /// `dalMac`: figura -> che cosa non va secondo il Mac (AppStore+RevisoreMac.swift). Vale come un difetto visto qui.
    func rivedi(_ id: UUID, _ c: CartellaGiro, _ pagina: @escaping @Sendable () async throws -> any PaginaScena, dalMac: [String: String] = [:]) async {
        guard let l0 = c.lavoro, let s0 = l0.scena else { return }
        let mie = Giro.daRiguardare(s0)
        guard !mie.isEmpty else { return }
        let o = MLXEngine.occhi
        guard o.grande != nil || o.piccolo != nil else { log("Regista", "non riguardo le figure. " + MLXEngine.mancaOcchio); return }
        func caldo() -> Bool { Livelli.calore >= .caldo }
        guard !caldo() else { log("Regista", "il telefono e' caldo: non riguardo le figure"); return }
        let chiedo = Giro.registaPrompt(l0.domanda)
        func male(_ m: String) -> String? { c.figure.giudizi?[m].flatMap { $0.isEmpty ? nil : $0 } }
        /// Solo quelle senza un giudizio: il giudizio resta sul file finche' la figura non cambia. false = si e' fermato prima di averle viste tutte.
        func guarda(_ quali: [String]) async throws -> Bool {
            let nuove = quali.filter { c.figure.giudizi?[$0] == nil && c.c_e($0 + ".jpg") }
            guard !nuove.isEmpty else { return true }
            SchedeGiro.shared.lavoro[id] = "Riguardo le figure: \(nuove.count)"
            let fermata = try await MLXEngine.shared.guardaInsieme(nuove.map { .init(immagini: [c.file($0 + ".jpg")], domanda: chiedo, tetto: 90) }) { n, _, r in
                var f = c.figure
                f.giudizi = (f.giudizi ?? [:]).merging([nuove[n]: Giro.difettoVisto(r) ?? ""]) { $1 }
                try c.scrivi(f, "conti.json")
                SchedeGiro.shared.lavoro[id] = "Riguardo le figure: \(n + 1) di \(nuove.count)"
                return nil
            }
            if let p = fermata { log("Regista", "non ho finito di riguardare le figure: \(p)") }
            return fermata == nil
        }
        func disegna(_ nuovo: Giro.Lavoro) async throws {
            await MLXEngine.shared.unload()
            var l = nuovo
            guard let g = giro(team, creati: l.creati) else { throw ErroreGiro.nonRiuscito("In questa versione mancano i soggetti 3D.") }
            if let s = l.scena { l.immaginiSemplici = g.immaginiSemplici(s, senza: l.senzaImmagine ?? []) }
            try c.salva(l)
            let o = Officina(cartella: c, giro: g, log: { [weak self] a, t in await MainActor.run { self?.log(a, t) } })
            _ = try await LavoroGPU.rifai(.pagina, aspettaPrima: false) { try await o.scheda(pagina, ridisegna: false) }
        }
        var buono = l0      // l'ultima versione che va bene: se qualcosa si ferma a meta' si torna a questa
        do {
            var avanti = try await guarda(mie)
            let sue = dalMac.filter { mie.contains($0.key) && !$0.value.isEmpty && male($0.key) == nil }
            if !sue.isEmpty {
                var f = c.figure
                f.giudizi = (f.giudizi ?? [:]).merging(sue) { $1 }
                try c.scrivi(f, "conti.json")
            }
            for m in mie { if let x = male(m) { log("Regista", "\(m): \(x)") } }
            var brutte = Array(mie.filter { male($0) != nil }.prefix(Giro.rifatteMassime))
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
}

extension Giro {
    /// `altraFigura` per piu' figure insieme, cosi' si disegna una volta sola. nil = per nessuna c'e' qualcosa d'altro.
    func altreFigure(_ l: Lavoro, _ ids: [String], giro: Int) -> (lavoro: Lavoro, cambiate: [String])? {
        var x = l, fatte: [String] = []
        for m in ids { if let y = altraFigura(x, m, giro: giro) { x = y; fatte.append(m) } }
        return fatte.isEmpty ? nil : (x, fatte)
    }
}
