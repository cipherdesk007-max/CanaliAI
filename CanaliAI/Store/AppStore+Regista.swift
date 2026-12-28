import Foundation

@MainActor
extension AppStore {
    /// Guarda le figure appena fatte come farebbe una persona; quelle con un difetto grosso si cambiano e si riguardano. Se non migliora torna quella di prima.
    func rivedi(_ id: UUID, _ c: CartellaGiro, _ pagina: @escaping @Sendable () async throws -> any PaginaScena) async {
        guard let l0 = c.lavoro, let s0 = l0.scena, Livelli.dirImmagini != nil, Livelli.calore != .caldo, Livelli.calore != .critico else { return }
        let mie = Giro.daRiguardare(s0)
        guard !mie.isEmpty else { return }
        let chiedo = Giro.registaPrompt(l0.domanda)
        var rifatte = 0
        func guarda(_ m: String) async throws -> String? {
            if let g = c.figure.giudizi?[m] { return g.isEmpty ? nil : g }
            guard c.c_e(m + ".jpg") else { return nil }
            let d = Giro.difettoVisto(try await MLXEngine.shared.look(images: [c.file(m + ".jpg")], prompt: chiedo, maxTokens: 90))
            var f = c.figure
            f.giudizi = (f.giudizi ?? [:]).merging([m: d ?? ""]) { $1 }
            try c.scrivi(f, "conti.json")
            return d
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
            for (n, m) in mie.enumerated() {
                try Task.checkCancellation()
                SchedeGiro.shared.lavoro[id] = "Riguardo le figure: \(n + 1) di \(mie.count)"
                guard let male = try await guarda(m) else { continue }
                log("Regista", "\(m): \(male)")
                guard rifatte < Giro.rifatteMassime, Livelli.calore != .caldo, Livelli.calore != .critico else { continue }
                rifatte += 1
                SchedeGiro.shared.lavoro[id] = "Una figura non va: la rifaccio"
                var fatto = false
                for k in 0..<2 {
                    guard let g = giro(team, creati: buono.creati), let x = g.altraFigura(buono, m, giro: k) else { break }
                    try await disegna(x)
                    if try await guarda(m) == nil { buono = c.lavoro ?? x; fatto = true; break }
                }
                if fatto { log("Regista", "\(m): cambiata, ora va") } else { try await disegna(buono); log("Regista", "\(m): non ho trovato di meglio, resta quella di prima") }
            }
        } catch {
            if c.lavoro?.scena != buono.scena { try? await disegna(buono) }
            if !(error is CancellationError) { log("Regista", error.localizedDescription) }
        }
        await MLXEngine.shared.unload()
        SchedeGiro.shared.lavoro[id] = "Preparo le figure: non chiudere l'app"
    }
}
