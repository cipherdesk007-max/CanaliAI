import Foundation

/// "Pubblica" mette un video online: si fa solo se l'utente lo ORDINA adesso, con parole sue. Domande ("l'hai pubblicato?"), racconti
/// ("chi ha pubblicato la Divina Commedia?") e rinvii ("aspetta a pubblicare", "pubblica quando...") non bastano.
/// Nel dubbio la chat mostra il video col pulsante Pubblica: un tocco e' una conferma chiara.
enum Consenso {
    /// Parole che rimandano, negano o mettono una condizione, ovunque siano nella frase.
    private static let freni = #"\b(?:non|no|aspett\w*|attend\w*|prima|quando|dopo|finche|appena|se|solo se|mai|evita|domani|stasera|stanotte|lunedi|martedi|mercoledi|giovedi|venerdi|sabato|domenica|piu tardi|poi|ancora|forse|alle \d+|tra (?:un|una|\d+)|fra (?:un|una|\d+)|fermo|ferma|annulla)\b"#
    private static let avvio = #"^(?:(?:e|ok|okay|si|va bene|bene|benissimo|perfetto|ottimo|grande|bello|bellissimo|mi piace|dai|allora|quindi|ora|adesso|subito|per favore|per piacere|ciao|l'ultimo|il video|lo short|questo)\s+)*"#
    private static let verbo = #"(?:pubblica|pubblical[oaie]|pubblicamel[oaie]|carical[oaie]|caricamel[oaie]|(?:carica|mettil[oaie]|metti|manda|mandal[oaie])(?=.*\b(?:youtube|online|on line)\b)|carica(?=$|\s+(?:il |lo |l'|quest\w* )?(?:video|short|ultimo)\b))"#
    /// Dopo il verbo: niente, oppure qualcosa che indica un video ("la pubblica amministrazione" non lo e').
    private static let dopo = #"(?=$|\s+(?:l'|il |lo |la |i |gli |le |quest|quell|tutt|su |sul |online|on line|youtube|video|short|ultim|ora|adesso|subito|pure|anche|per favore|per piacere|grazie|\d))"#
    private static let altrove = #"\b(?:facebook|instagram|tiktok|twitter|linkedin|telegram|whatsapp|blog|sito|articolo|post|commento|foto)\b"#

    static func pubblica(_ testo: String) -> Bool {
        let t = piega(testo)
        guard !t.contains("?"), !c(freni, t), !c(altrove, t) else { return false }
        return t.components(separatedBy: CharacterSet(charactersIn: ".,;:!…\n()")).contains { pezzo in
            let p = pezzo.split(separator: " ").joined(separator: " ")
            return c(avvio + verbo + dopo, p)
        }
    }

    private static func piega(_ s: String) -> String {
        s.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "it_IT")).replacingOccurrences(of: "’", with: "'")
    }
    private static func c(_ r: String, _ s: String) -> Bool { s.range(of: r, options: .regularExpression) != nil }
}
