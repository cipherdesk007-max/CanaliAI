import Foundation

extension Officina {
    /// Una figura che esce nera coi tempi veri si cambia da sola, una volta: prima un altro piano, se non basta un'altra figura per la stessa frase. Parole, frasi e voce restano quelle.
    /// Vale solo se riaperta nel motore 3D non e' piu' nera e gli altri difetti non crescono. nil = non c'e' di meglio: la scena resta com'era e si dice alla persona.
    func senzaNere(_ p: any PaginaScena, _ s: Scena, _ tempi: TempiScena, _ prima: CartellaGiro.Figure) async throws -> (scena: Scena, linea: LineaScena)? {
        func nera(_ e: ErroreScena) -> Bool { e.codice == "immagine_nera" }
        guard var l = cartella.lavoro else { return nil }
        l.scena = s
        let nere = prima.difetti.filter(nera).map(\.dove), comp = Compilatore(giro.catalogo, controllo: giro.controllo, comeScritto: l.tuo == true), json = try s.json()
        for modo in 0..<2 {
            try Task.checkCancellation()
            var x = l
            for id in nere {
                guard let ora = x.scena else { break }
                if modo == 0 { if let y = Giro.ripara(ora, .init("immagine_nera", id), comp, giro: 0) { x.scena = y } } else if let y = giro.altraFigura(x, id, giro: 0) { x = y }
            }
            guard let n = x.scena, n != s, n.frasi.map(\.testo) == s.frasi.map(\.testo), n.immagini.map(\.id) == s.immagini.map(\.id) else { continue }
            do {
                let linea = try await apri(p, n, tempi)
                var f = cartella.figure
                f.difetti = try await p.conti(nil).daMostrare
                guard linea.atti.map(\.id) == n.atti.map(\.id), !f.difetti.contains(where: nera), f.difetti.count < prima.difetti.count else { continue }
                // le figure della scheda che dipendono da quelle cambiate, cosi' la scheda dice il vero
                if f.scena == CartellaGiro.impronta(json) {
                    for a in n.atti where s.atti.first(where: { $0.id == a.id }) != a {
                        for m in a.immagini {
                            guard let j = try await p.ferma(m.id, lato: 540).jpeg.flatMap({ Data(base64Encoded: $0) }), !j.isEmpty else { throw ErroreGiro.nonRiuscito("figura non fatta") }
                            try cartella.scrivi(j, m.id + ".jpg")
                            f.impronte[m.id] = nil; f.visto[m.id] = nil; f.giudizi?[m.id] = nil
                        }
                    }
                    f.scena = CartellaGiro.impronta(try n.json())
                }
                try cartella.salva(x)
                try cartella.scrivi(f, "conti.json")
                await log("Conti", nere.map { "\(s.nome($0)): usciva nera, l'ho cambiata da sola (\(modo == 0 ? "vista da un'altra distanza" : "un'altra figura per la stessa frase"))" }.joined(separator: "; "))
                return (n, linea)
            } catch { if error is CancellationError || Task.isCancelled { throw CancellationError() }; await log("Conti", "figura nera, un cambio non va: \(error.localizedDescription)") }
        }
        return nil
    }
}
