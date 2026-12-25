import Foundation

/// L'UNICA regola che dice se un video si puo' fare e se si puo' caricare. Tutti (autopilota, chat, editor) passano da `decidi`.
enum Regia {
    enum Ordine: CaseIterable { case utente, autopilota }
    enum Esito: Equatable {
        case si, chiedi(String), no(String)
        var ok: Bool { self == .si }
        var perche: String { switch self { case .si: "" case .chiedi(let s), .no(let s): s } }
    }
    struct Produzione {
        var modo: ChiDecide?
        var ordine: Ordine
        /// Stato dell'idea nel piano; nil = argomento non ancora scelto.
        var idea: StatoIdea?
        var acceso = true          // autopilota del canale
    }
    struct Uscita {
        var modo: ChiDecide?
        var ordine: Ordine
        /// Non troppo simile agli altri video del canale. Senza valore di serie apposta: chi chiama deve averlo controllato davvero.
        var originale: Bool
        var pronto = true          // il file del video c'e'
        var testoVero = true       // non sono le vecchie frasi fisse
        var giaSu = false
        var collegato = true
        var daSolo = true          // "carica da solo" acceso nelle impostazioni
        var approvato = false      // hai visto titolo, copertina e testo di QUESTA versione
        var fatti = true           // numeri e nomi ritrovati nelle fonti
        var richieste = true       // durata, frasi e divieti chiesti da te rispettati
    }
    enum Azione { case produrre(Produzione), caricare(Uscita) }

    static func decidi(_ a: Azione) -> Esito {
        switch a {
        case .produrre(let r):
            if r.ordine == .utente { return .si }                          // l'hai chiesto tu, adesso
            if !r.acceso { return .no("L'autopilota di questo canale e' spento.") }
            switch r.idea {
            case .scartata: return .no("Questa idea l'hai scartata.")
            case .fatta, .inCorso: return .no("Questa idea e' gia' in lavorazione o fatta.")
            case .ferma: return .chiedi("Questa idea si e' fermata: guardala nel piano.")
            case .approvata: return .si
            case .proposta, nil:
                switch r.modo {
                case nil, .lui: return .si
                case .insieme: return .chiedi("Aspetto che approvi un'idea.")
                case .io: return .no("Su questo canale decidi tu: dimmi che video fare.")
                }
            }
        case .caricare(let r):
            if r.giaSu { return .no("Questo video e' gia' su YouTube.") }
            if !r.pronto { return .no("Il video non e' ancora pronto.") }
            if !r.testoVero { return .no("Questo video usa le vecchie frasi fisse: va rifatto.") }
            if !r.collegato { return .no("Collega prima il canale YouTube.") }
            if r.ordine == .autopilota && !r.daSolo { return .no("Il caricamento automatico e' spento.") }
            if r.approvato { return .si }                                  // l'ok copre anche i dubbi: te li ha mostrati
            if !r.richieste { return .chiedi("Non rispetta tutto quello che avevi chiesto: guarda e decidi.") }
            if r.modo == .insieme || (r.modo == .io && r.ordine == .autopilota) { return .chiedi("Prima di pubblicare guarda titolo, copertina e testo.") }
            if r.ordine == .utente { return .si }
            if !r.fatti { return .chiedi("I fatti non sono stati controllati: leggilo e decidi.") }
            if !r.originale { return .chiedi("Somiglia troppo a un altro video del canale.") }
            return .si
        }
    }

    /// Firma stabile (uguale a ogni avvio) di quello che vede il pubblico.
    /// `altri`: testi che andranno online insieme al video (titoli e descrizioni tradotti): senza un nuovo ok non cambiano nemmeno quelli.
    static func impronta(_ p: VideoProject, copertina: String, altri: [String] = []) -> String {
        let s = ([p.youtubeTitle, p.descriptionWithoutChapters, p.tags.joined(separator: ","), copertina] + altri).joined(separator: "\u{1}")
        return String(s.utf8.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1) }, radix: 36)
    }

    /// Quasi uguale a un video gia' caricato sullo stesso canale: stesso titolo, o copione con quasi meta' delle terne di parole in comune.
    /// UNIONE (v3-canale/v3-storie): sostituire il corpo con `Pubblicazione.decidi(p, tutti: tutti)` / `Originalita.valuta(p, tutti: tutti).daSolo`, che fa di piu'.
    static func originale(_ p: VideoProject, tutti: [VideoProject]) -> Bool {
        func terne(_ x: VideoProject) -> Set<String> {
            let w = ScriptParser.words(x.shots.map(\.narration).joined(separator: " "))
            return w.count < 12 ? [] : Set((0...(w.count - 3)).map { w[$0..<($0 + 3)].joined(separator: " ") })
        }
        let mie = terne(p), titolo = ScriptParser.words(p.youtubeTitle)
        return !tutti.contains { q in
            guard q.id != p.id, q.channelId == p.channelId, q.youtubeVideoId != nil else { return false }
            if !titolo.isEmpty && ScriptParser.words(q.youtubeTitle) == titolo { return true }
            let sue = terne(q)
            return !mie.isEmpty && !sue.isEmpty && Double(mie.intersection(sue).count) / Double(mie.union(sue).count) >= 0.45
        }
    }
}
