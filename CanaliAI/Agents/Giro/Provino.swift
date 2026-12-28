import Foundation

/// Gli oggetti nuovi da soli sul nero, senza una scritta: cinque per volta nella pagina di sempre, cosi' l'occhio vede proprio quello che si vedra' nel video e niente gli dice che cosa dovrebbe essere.
enum Provino {
    static let perVolta = 5
    static func scena(_ O: [OggettoCreato], catalogo: Catalogo) -> Scena {
        let nomi = ["cosa a", "cosa b", "cosa c", "cosa d", "cosa e"], V = Array(O.prefix(perVolta))
        let passi = V.indices.map { SchemaVideo.Passo(id: "p\($0 + 1)", azione: .mostra, voci: [nomi[$0]]) }
        var c = SoggettoCreato.schema(passi)
        c.schema?.provino = true
        c.schema?.oggetti = V.enumerated().map { i, o in var x = o; x.nome = nomi[i]; return x }
        let testo = "Guarda bene questa cosa particolare, osservandola lentamente con grandissima attenzione."
        // cinque atti ci vogliono sempre: con meno oggetti si ripete il primo
        let atti = (0..<perVolta).map { i in
            Scena.Atto(id: "A\(i + 1)", causa: "provino", continua: false, frasi: [.init(id: "F\(i + 1)", testo: testo, detto: testo, immagini: [
                .init(id: "I\(i + 1)", parola: "questa", parte: "s.p\(i < V.count ? i + 1 : 1)", evento: SchemaVideo.Azione.mostra.evento, prima: "la cosa spenta", dopo: "la cosa accesa", taglio: "frase", vista: .init(piano: "medio", ambiente: "vuoto", lato: "tre_quarti", mossa: "entra"))])])
        }
        return Scena(id: "provino", catalogo: catalogo.impronta, seme: 7, domanda: "Che cosa si vede qui?", risposta: "Una cosa", struttura: "smontaggio", aspetto: .init(tinta: "arancio", luce: "studio_nero", ritmo: "normale"), fatti: [], soggetti: ["s": .init(costruttore: c.chiave, parametri: [:])], atti: atti, creati: [c.chiave: c])
    }

    /// Tutte le figure con una pagina sola. Quello che la pagina non accetta resta nil: vale come "non riuscito", non ferma niente.
    static func disegna(_ O: [OggettoCreato], catalogo: Catalogo, pagina: @Sendable () async throws -> any PaginaScena, log: @Sendable (String) async -> Void = { _ in }) async -> [Data?] {
        var out: [Data?] = Array(repeating: nil, count: O.count)
        guard !O.isEmpty, let p = try? await pagina() else { return out }
        for i in stride(from: 0, to: O.count, by: perVolta) {
            let G = Array(O[i..<min(O.count, i + perVolta)]), s = scena(G, catalogo: catalogo)
            do {
                let r = try await p.carica(s.json(), TempiScena.stima(s).json())
                guard r.ok else { await log("provino rifiutato: " + (r.errori ?? []).prefix(2).map(\.messaggio).joined(separator: "; ")); continue }
                for j in G.indices {
                    if Task.isCancelled { break }
                    if let f = try? await p.ferma("I\(j + 1)", lato: 448), f.ok { out[i + j] = f.jpeg.flatMap { Data(base64Encoded: $0) } }
                }
            } catch { await log("provino non riuscito: \(error.localizedDescription)") }
        }
        await p.libera()
        return out
    }

    // MARK: gli oggetti 3D interi

    static let lati = ["tre_quarti", "fianco", "dietro"]
    /// Un oggetto a macchie da solo, fermo, visto da tre lati. Il nome non passa: la pagina non deve scriverlo e l'occhio non lo deve leggere.
    static func giroAttorno(_ s: SoggettoCreato, catalogo: Catalogo) -> Scena {
        var c = s
        c.nome = "cosa"; c.dice = "una cosa"; c.parole = ["cosa"]; c.parti = []; c.macchie?.zone = nil; c.macchie?.inglese = nil
        let testo = "Guarda bene questa cosa particolare, osservandola lentamente con grandissima attenzione."
        let atti = (0..<perVolta).map { i in
            Scena.Atto(id: "A\(i + 1)", causa: "provino", continua: false, frasi: [.init(id: "F\(i + 1)", testo: testo, detto: testo, immagini: [
                .init(id: "I\(i + 1)", parola: "questa", parte: "s.insieme", evento: "avvicina", prima: "la cosa da lontano", dopo: "la cosa da vicino", taglio: "frase", vista: .init(piano: "intero", ambiente: "vuoto", lato: lati[i % lati.count], mossa: "ferma"))])])
        }
        return Scena(id: "provino", catalogo: catalogo.impronta, seme: 7, domanda: "Che cosa si vede qui?", risposta: "Una cosa", struttura: "smontaggio", aspetto: .init(tinta: "arancio", luce: "studio_nero", ritmo: "normale"), fatti: [], soggetti: ["s": .init(costruttore: c.chiave, parametri: [:])], atti: atti, creati: [c.chiave: c])
    }
    /// Tre JPEG per oggetto, nell'ordine di `lati`; [] = la pagina non l'ha disegnato tutto.
    static func attorno(_ O: [SoggettoCreato], catalogo: Catalogo, pagina: @Sendable () async throws -> any PaginaScena, log: @Sendable (String) async -> Void = { _ in }) async -> [[Data]] {
        var out = [[Data]](repeating: [], count: O.count)
        guard !O.isEmpty else { return out }
        let p: any PaginaScena
        do { p = try await pagina() } catch { await log("non riesco ad aprire la pagina per guardare gli oggetti 3D: \(error.localizedDescription)"); return out }
        for (i, o) in O.enumerated() where !Task.isCancelled {
            let s = giroAttorno(o, catalogo: catalogo)
            do {
                let r = try await p.carica(s.json(), TempiScena.stima(s).json())
                guard r.ok else { await log("oggetto 3D rifiutato dalla pagina: " + (r.errori ?? []).prefix(2).map(\.messaggio).joined(separator: "; ")); continue }
                var v: [Data] = []
                for j in lati.indices { let f = try await p.ferma("I\(j + 1)", lato: 448); if f.ok, let d = f.jpeg.flatMap({ Data(base64Encoded: $0) }) { v.append(d) } }
                if v.count == lati.count { out[i] = v }
            } catch { await log("oggetto 3D non guardato: \(error.localizedDescription)") }
        }
        await p.libera()
        return out
    }
}
