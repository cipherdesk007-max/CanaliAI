import Foundation

/// La pagina che disegna, vista da Swift (contratto, sezione 4). Quella vera e' Render/PaginaWebKit.swift; nelle prove ce n'e' una finta.
protocol PaginaScena: Sendable {
    func esito() async throws -> EsitoPagina
    func carica(_ scena: Data, _ tempi: Data) async throws -> EsitoPagina
    func linea() async throws -> LineaScena
    func conti(_ ids: [String]?) async throws -> ContiScena
    func ferma(_ id: String, lato: Int) async throws -> FermaScena
    func libera() async
}

/// Dalla scena scritta alla scheda, e dalla scheda a quello che serve per disegnare gli atti (li disegnano telefono e Mac: Store/Insieme.swift). Senza sapere niente di WebKit o AVFoundation.
struct Officina: Sendable {
    let cartella: CartellaGiro, giro: Giro
    var log: @Sendable (String, String) async -> Void = { _, _ in }

    struct Preparata: Sendable { var scena: Scena, linea: LineaScena, difetti: [ErroreScena] }

    func apri(_ p: any PaginaScena, _ s: Scena, _ t: TempiScena) async throws -> LineaScena {
        let e = giro.controllo.controlla(s, tempi: t).filter(\.blocca)
        if let e = e.first ?? giro.controllo.forma(s, tempi: t) { throw ErroreGiro.nonRiuscito("La scena non e' in ordine: \(e.messaggio.isEmpty ? e.codice : e.messaggio).") }
        let r = try await p.carica(s.json(), t.json())
        guard r.ok else {
            let c = r.errori?.first { $0.blocca }
            await log("Pagina", "scena rifiutata: " + (r.errori ?? []).map { "\($0.codice) \($0.dove) \($0.messaggio)" }.joined(separator: "; "))
            throw ErroreGiro.nonRiuscito("Il motore 3D non ha accettato la scena: \(c?.messaggio ?? "motivo sconosciuto").")
        }
        let l = try await p.linea()
        guard l.ok, l.intera else { throw ErroreGiro.nonRiuscito("Il motore 3D ha dato una linea del tempo con dei buchi: mi fermo.") }
        return l
    }

    /// Dopo un aggiornamento dell'app il catalogo dei soggetti e' un altro: la scena vale ancora se passa lo stesso controllo.
    private func aggiornata(_ s: Scena) throws -> Scena {
        guard s.catalogo != giro.catalogo.impronta else { return s }
        switch Compilatore(giro.catalogo, controllo: giro.controllo).verificata(s) {
        case .success(let x): return x
        case .failure(let p): throw ErroreGiro.nonRiuscito("L'app e' stata aggiornata e questa scena non va piu' bene cosi'. \(p.testo) Le frasi ci sono ancora: cambia quell'immagine, o crea di nuovo il video.")
        }
    }

    /// Figure ferme e conti coi tempi stimati. I difetti si aggiustano prima col codice, poi col modello (`ridisegna`, una volta sola: la pagina si chiude per fargli posto).
    /// Si tiene sempre la versione con meno difetti.
    func scheda(_ pagina: @Sendable () async throws -> any PaginaScena, ridisegna: Bool = true) async throws -> Preparata {
        guard var l = cartella.lavoro, let s0 = l.scena else { throw ErroreGiro.nonRiuscito("Manca il copione.") }
        var s = try aggiornata(s0)
        var p = try await pagina()
        // qualunque cosa vada storta la pagina si chiude: se no resta sopra l'app e l'AI non torna piu' in memoria
        do {
        var linea = try await apri(p, s, .stima(s)), difetti = try await p.conti(nil).difetti
        for g in 0..<4 where !difetti.isEmpty {
            var x = s
            for e in difetti { x = Giro.ripara(x, e, Compilatore(giro.catalogo, controllo: giro.controllo), giro: g) ?? x }
            if x == s { break }
            let n = try await apri(p, x, .stima(x)), d = try await p.conti(nil).difetti
            if d.count < difetti.count { (s, linea, difetti) = (x, n, d) } else if g > 1 { break }
        }
        let duri = difetti.filter { e in s.immagini.contains { $0.id == e.dove } }
        if ridisegna, !duri.isEmpty {
            await p.libera()
            do {
                let (x, no) = try await giro.ridisegna(l, s, duri.map { ($0.dove, $0.messaggio) })
                if !no.isEmpty { await log("Riparatore", no.map { "\($0.key): \($0.value)" }.joined(separator: "; ")) }
                p = try await pagina()
                if x != s {
                    let n = try await apri(p, x, .stima(x)), d = try await p.conti(nil).difetti
                    if d.count < difetti.count { (s, linea, difetti) = (x, n, d) }
                }
            } catch is CancellationError { throw CancellationError() } catch {
                await log("Riparatore", error.localizedDescription)
                await p.libera()        // se era aperta tiene il turno del 3D: una seconda pagina lo aspetterebbe per sempre
                p = try await pagina()
            }
        }
        // il modello non ce l'ha fatta: immagine semplice. Mai fermarsi per una scena
        for g in 0..<4 {
            let restano = difetti.filter { e in s.immagini.contains { $0.id == e.dove } }
            if restano.isEmpty { break }
            var x = s
            for e in restano { x = Giro.semplice(x, e.dove, Compilatore(giro.catalogo, controllo: giro.controllo), giro: g) ?? x }
            if x == s { continue }
            let n = try await apri(p, x, .stima(x)), d = try await p.conti(nil).difetti
            if d.count < difetti.count { (s, linea, difetti) = (x, n, d); await log("Riparatore", "immagini semplici al posto di: " + restano.map(\.dove).joined(separator: ", ")) }
        }
        // la pagina deve avere la versione scelta prima di fare le figure
        linea = try await apri(p, s, .stima(s))
        l.scena = s
        try cartella.salva(l)
        var f = cartella.figure
        f.difetti = difetti
        for m in s.immagini {
            try Task.checkCancellation()
            // la figura dipende da tutto l'atto fino a quel punto
            let atto = s.atti.first { $0.immagini.contains { $0.id == m.id } }!, k = CartellaGiro.impronta(try Scena.scrittore.encode(atto), try Scena.scrittore.encode(s.aspetto), try Scena.scrittore.encode(s.soggetti), Data(s.catalogo.utf8), try atto.posto.flatMap { s.posti?[$0] }.map { try Scena.scrittore.encode($0) } ?? Data())
            if f.impronte[m.id] == k, cartella.c_e(m.id + ".jpg") { continue }
            let r = try await p.ferma(m.id, lato: 540)
            guard r.ok, let j = r.jpeg.flatMap({ Data(base64Encoded: $0) }), !j.isEmpty else { throw ErroreGiro.nonRiuscito("Il motore 3D non e' riuscito a fare la figura: \(s.nome(m.id)).") }
            try cartella.scrivi(j, m.id + ".jpg")
            f.impronte[m.id] = k; f.visto[m.id] = nil; f.giudizi?[m.id] = nil
            try cartella.scrivi(f, "conti.json")
        }
        f.difetti = try await p.conti(nil).daMostrare
        f.scena = CartellaGiro.impronta(try s.json())
        try cartella.scrivi(f, "conti.json")
        await p.libera()
        return .init(scena: s, linea: linea, difetti: difetti)
        } catch { await p.libera(); throw error }
    }

    /// Tutto quello che serve per disegnare gli atti, qui o sul Mac: gli stessi byte per tutti e due, e i tagli al fotogramma.
    struct DaDisegnare: Sendable { var scena: Data, tempi: Data, linea: LineaScena }

    /// Prima degli atti: scena e tempi veri nel motore 3D, linea del tempo, conti. Con la stessa scena e gli stessi tempi non si rifa' (app chiusa, video in coda).
    func prepara(_ tempi: TempiScena, _ pagina: @Sendable () async throws -> any PaginaScena) async throws -> DaDisegnare {
        guard var s = try cartella.lavoro?.scena.map(aggiornata) else { throw ErroreGiro.nonRiuscito("Manca il copione.") }
        try cartella.scrivi(tempi, "tempi.json")
        let tj = try tempi.json()
        var sj = try s.json(), k = CartellaGiro.impronta(sj, tj)
        if let l = cartella.linea(k), l.intera { return .init(scena: sj, tempi: tj, linea: l) }
        let p = try await pagina()
        do {
            var l = try await apri(p, s, tempi)
            guard l.atti.map(\.id) == s.atti.map(\.id) else { throw ErroreGiro.nonRiuscito("Il motore 3D ha perso un atto.") }
            // i conti si rifanno coi tempi veri: qui si cambia solo una figura nera, una volta (OfficinaNera.swift); il resto si dice
            var f = cartella.figure
            f.difetti = try await p.conti(nil).daMostrare
            try cartella.scrivi(f, "conti.json")
            if !f.difetti.isEmpty { await log("Conti", f.difetti.map { "\(s.nome($0.dove)): \($0.messaggio)" }.joined(separator: "; ")) }
            if let e = f.difetti.first(where: { $0.codice == "immagine_nera" }) {
                guard let n = try await senzaNere(p, s, tempi, f) else { throw ErroreGiro.nonRiuscito("\(s.nome(e.dove)): l'immagine esce nera: cambiala sulla scheda.") }
                s = n.scena; l = n.linea; sj = try s.json(); k = CartellaGiro.impronta(sj, tj)
            }
            try cartella.segna(l, k)
            await p.libera()
            return .init(scena: sj, tempi: tj, linea: l)
        } catch { await p.libera(); throw error }
    }
}
