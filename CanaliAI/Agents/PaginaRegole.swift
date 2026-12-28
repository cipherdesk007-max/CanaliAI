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
        func e(_ x: [String]) -> String { x.joined(separator: ", ") }
        if l.vietata == nil, !l.nonSo.isEmpty {
            let dove = l.nonSo.map(\.dove).joined(separator: " "), non = e(l.nonSo.map(\.cosa)), faccio = detti(l)
            return Nota(segno: .attenzione, testo: faccio.isEmpty ? "Questa non la so ancora fare: \(non). L'ho scritta ma non cambia i video. \(dove)" : "Di questa faccio: \(e(faccio)). Non so ancora fare: \(non). \(dove)")
        }
        if l.vietata == nil, l.controlli.isEmpty, let v = l.vaga { return Nota(segno: .attenzione, testo: "Che cosa vuol dire per te \"\(v)\"? Piu' corti, figure piu' vere, parole piu' semplici? Scrivi quello e la seguo.") }
        if l.vietata == nil, l.controlli.isEmpty, let g = l.gia { return Nota(segno: .app, testo: "La seguo gia' senza regola: \(g)") }
        // negli Short nuovi le figure non le decide un agente che legge le regole, e i colori sono pochi: si dice, con quello che resta vero
        let ferma = l.controlli.lazy.compactMap { c -> String? in switch c { case .look, .paroleCartello, .colori: RegoleVive.disegno(c, .init(tinta: "arancio")).flatMap { $0.nota }; default: nil } }.first { $0.contains("negli Short nuovi") || $0.contains("gli Short nuovi") }
        if l.vietata == nil, let ferma { return Nota(segno: .attenzione, testo: "Vale per i video lunghi. Short nuovi: " + ferma) }
        if l.vietata == nil, l.anchAI, Set(RegoleVive.lettori(testo)).isSubset(of: [.regia]) {
            let f = detti(l)
            return Nota(segno: .attenzione, testo: (f.isEmpty ? "" : "L'app fa: \(e(f)). ") + "\(f.isEmpty ? "Riguarda" : "Il resto riguarda") figure o musica: negli Short nuovi nessun passo lo legge ancora, nei video lunghi lo legge il Regista")
        }
        switch l.chi {
        case .app: return Nota(segno: .app, testo: "La controlla l'app")
        case .insieme: return Nota(segno: .insieme, testo: "L'app fa: \(e(detti(l))). Il resto e' affidato all'AI")
        case .ai: return Nota(segno: .ai, testo: "Affidata all'AI: di solito la segue, non e' garantito")
        case .nessuno: return Nota(segno: .ferma, testo: "Non vale: " + (l.vietata ?? ""))
        }
    }
    /// I controlli, a parole: e' quello che l'app ha capito, cosi' se ha capito male si vede subito.
    static func detti(_ l: RegolaLetta) -> [String] { l.controlli.map(detto).reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
    static func ora(_ m: Int) -> String { String(format: "%d:%02d", m / 60, m % 60) }
    static func detto(_ c: Controllo) -> String {
        switch c {
        case .parole(let l): "mai le parole \(l.joined(separator: ", "))"
        case .temi(let l): "niente \(l.joined(separator: ", "))"
        case .nonIniziare(let l): "mai iniziare con \(l.joined(separator: ", "))"
        case .frase(let f, let d): "\"\(f)\" \(["inizio": "all'inizio", "fine": "alla fine", "dentro": "nel testo", "descrizione": "nella descrizione", "titolo": "nel titolo"][d.rawValue]!)"
        case .durata(let a?, let b?, _): "da \(a) a \(b) secondi"
        case .durata(_, let b?, _): "massimo \(b) secondi"
        case .durata(let a, _, _): "almeno \(a ?? 0) secondi"
        case .parolePerFrase(let n): "massimo \(n) parole per frase"
        case .paroleGancio(let n, _): "prima frase di massimo \(n) parole"
        case .paroleCartello(let n): "scritte di massimo \(n) parole"
        case .caratteriTitolo(let n): "titolo di massimo \(n) lettere"
        case .hashtag(let n, let e): n == 0 ? "niente hashtag" : e ? "\(n) hashtag" : "massimo \(n) hashtag"
        case .senzaTagShorts: "niente #Shorts nel titolo"
        case .senzaEmoji: "niente emoji"
        case .senzaMaiuscole: "niente parole tutte maiuscole"
        case .senzaEsclamativi: "niente punti esclamativi"
        case .numero: "almeno un numero"
        case .domanda(.inizio): "domanda all'inizio"
        case .domanda: "domanda alla fine, dopo la risposta"
        case .tu: "dare del tu"
        case .voi: "dare del voi"
        case .musica(let m): m ? "musica" : "niente musica"
        case .atmosfera(let m): "atmosfera \(m.label.lowercased())"
        case .look(let l): "stile \(l.label.lowercased()) (non negli Short nuovi)"
        case .senzaLook: "niente neon o quello stile"
        case .colori(let si, let no): ((si.isEmpty ? [] : ["colori \(si.map(\.rawValue).joined(separator: ", "))"]) + (no.isEmpty ? [] : ["niente \(no.map(\.rawValue).joined(separator: ", "))"])).joined(separator: ", ")
        case .ore(let h): h.count > 3 ? "uscite fra le \(h.min()!) e le \(h.max()! + 1)" : "uscite alle \(h.sorted().map(String.init).joined(separator: ", "))"
        case .orari(let m): "uscite alle \(m.sorted().map(ora).joined(separator: ", "))"
        case .senzaGiorni: "solo nei giorni che vuoi"
        case .aSettimana(let n): "\(n) a settimana"
        case .alGiorno(let n): "\(n) al giorno"
        case .lingua: "la lingua"
        case .chiediPrima: "chiedo prima di pubblicare"
        case .formato(let l): l ? "solo video lunghi" : "solo Short"
        case .invito: "invito a iscriversi alla fine"
        case .passo(let x): x < 1 ? "voce piu' calma" : "voce piu' svelta"
        case .figure(.intere): "figure intere dove si puo'"
        case .figure(.spaccato): "figura aperta quando si parla del dentro"
        case .figure(.senzaSchemi): "niente schemi"
        case .figure(.senzaScritte): "niente scritte sulle figure (i sottotitoli restano)"
        }
    }
    /// Le ore di un canale scelte nella sua pagina vincono su una regola: si dice, se no sembra ignorata.
    static func oreSue(_ testo: String, _ canali: [Channel]) -> Nota? {
        let mie = RegolaLetta.leggi(testo).controlli.lazy.compactMap { c -> String? in switch c { case .orari, .ore: detto(c).replacingOccurrences(of: "uscite ", with: ""); default: nil } }.first
        guard let mie, let c = canali.first(where: { !($0.orariUscita ?? []).isEmpty }) else { return nil }
        return Nota(segno: .attenzione, testo: "\(c.title) ha gia' le sue ore (\(c.orariUscita!.sorted().map(ora).joined(separator: ", "))): li' valgono quelle. Se vuoi \(mie), spegni \"Scelgo io le ore\" nella pagina del canale.")
    }
    /// La riga nella scheda del video: icona e stato, senza dire "affidata all'AI" di una cosa che nessuno ha guardato.
    static func stato(_ e: EsitoRegola) -> String {
        if e.saltata == true { return "Lasciata da parte" }
        if let ok = e.ok { return ok ? "Seguita, controllata dall'app" : "Non riuscita" }
        if let g = RegolaLetta.leggi(e.testo).gia, e.nota == g { return "Lo fa gia' l'app" }
        return e.nota?.hasPrefix("non ") == true ? "Non seguita" : "Affidata all'AI: guarda tu"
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
