import Foundation

/// Cosa scrive la pagina Regole accanto a ogni riga: chi la fa rispettare e perche' una non vale. Senza schermo, cosi' si prova.
enum PaginaRegole {
    struct Nota: Equatable {
        enum Segno: Equatable { case app, insieme, ai, ferma, attenzione }
        var segno: Segno, testo: String
        var icona: String {
            switch segno {
            case .app: "checkmark.shield"
            case .insieme: "checkmark.circle.badge.questionmark"
            case .ai: "sparkles"
            case .ferma: "nosign"
            case .attenzione: "exclamationmark.triangle"
            }
        }
    }
    /// Chi fa rispettare una frase, detto com'e'.
    static func chi(_ testo: String) -> Nota {
        let l = RegolaLetta.leggi(testo)
        switch l.chi {
        case .app: return Nota(segno: .app, testo: "La controlla l'app")
        case .insieme: return Nota(segno: .insieme, testo: "Una parte la controlla l'app, il resto e' affidato all'AI")
        case .ai: return Nota(segno: .ai, testo: "Affidata all'AI: di solito la segue, non e' garantito")
        case .nessuno: return Nota(segno: .ferma, testo: "Non vale: " + (l.vietata ?? ""))
        }
    }
    static func nota(_ r: Regola, in v: RegoleVive) -> Nota {
        guard r.attiva else { return Nota(segno: .ferma, testo: "Spenta") }
        // la stessa coppia si dice una volta sola, sulla riga che non vince
        if let c = v.contrasti().first(where: { $0.b == r.id }), let a = v.voci.first(where: { $0.id == c.a }) { return Nota(segno: .attenzione, testo: "In contrasto: vale invece \"\(a.testo)\"") }
        return chi(r.testo)
    }
    static func nota(_ s: RegolaDiSerie, _ libro: LibroRegole, _ canale: String?, in v: RegoleVive) -> Nota? {
        if let r = libro.serie(s.id, canale) {
            if !r.attiva { return Nota(segno: .ferma, testo: "Spenta da te") }
            if r.testo != s.testo { return RegolaLetta.leggi(r.testo).vietata != nil ? chi(r.testo) : Nota(segno: .attenzione, testo: "Cambiata da te. " + chi(r.testo).testo) }
        }
        return v.ferme.contains(s.tema) ? Nota(segno: .attenzione, testo: "Si fa da parte: una tua regola parla di questo") : nil
    }
    /// Da rimettere com'era: solo quello scritto per questa pagina (dal canale si torna a come vale per tutti).
    static func cambiata(_ s: RegolaDiSerie, _ libro: LibroRegole, _ canale: String?) -> Bool { libro.voce(LibroRegole.idSerie(s.id, canale)) != nil }
    /// Le frasi del testo libero che non valgono, col motivo.
    static func ferme(_ testo: String) -> [String] { RegoleVive.frasi(testo).compactMap { f in RegolaLetta.leggi(f).vietata.map { "\"\(f)\" non vale: \($0)." } } }
    /// Quante regole non entrano nelle istruzioni di qualche agente.
    static func diTroppo(_ v: RegoleVive) -> Int { Set(RegoleVive.Ruolo.allCases.flatMap { v.per($0).fuori.map(\.id) }).count }

    static let ordine = "In alto comanda di piu'. Prima di tutto vengono le protezioni, poi quello che chiedi per un video preciso, le regole del canale, quelle per tutti i canali e infine quelle dell'app."
}
