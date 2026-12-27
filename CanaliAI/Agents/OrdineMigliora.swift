import Foundation

/// Com'e' andato "Rifallo meglio", gia' detto in parole semplici.
struct EsitoMigliora: Hashable, Sendable {
    /// Il video migliorato: lo stesso, o la copia se quello era gia' su YouTube.
    var video: UUID, testo: String
    /// Il video e' da rigirare. `chiede`: non ho cambiato niente e ho chiesto che cosa non piace.
    var cambiato = false, chiede = false
}

/// "Rifallo", "rifallo meglio", "non mi piace, miglioralo", "rifai il video sui ricci ma piu' veloce": riparte da quello che c'e' e lo migliora.
struct OrdineMigliora: Hashable {
    /// Le parole che dicono quale video (vuoto = quello di cui si parla) e che cosa ha chiesto la persona (vuoto = non l'ha detto).
    var quale = "", richiesta = ""
    /// Ha detto "uguale": si rigira lo stesso copione. `meglio` = l'ha detto apposta, non solo "rifai".
    var uguale = false, meglio = false

    private static let inizio = #"^(?:(?:ok|okay|si'?|no|va bene|bene|bello|dai|allora|e|ma|poi|ora|adesso|ciao|grazie|per favore|per piacere)[ ,.!:]+)*"#
        + #"(?:(?:(?:questo|il)(?: video| short)? )?non (?:mi|ci) (?:piace|convince)(?: (?:molto|tanto|per niente|proprio|cosi'?|com'e'|il video|questo video|questo))*[ ,.;:!]+(?:(?:quindi|allora|e|per favore)[ ,]+)?)?"#
    private static let suo = #"(?:(?:rifa|rigira|migliora|perfeziona|sistema|rifacciamo|miglioriamo|rigeneral?)l[oa]|rifall[oa]|rifammel[oa]|(?:falla|fallo|rendil[oa]|rifai) (?=(?:meglio|piu'?|meno)\b))"#
    private static let nome = #"(?:rifai|rifa|rifacciamo|rigenera|rigira|migliora|perfeziona|sistema)(?: (?:da capo|di nuovo|ancora|meglio))? (?=(?:il |lo |la |l'|quest[oa] |quel |quell[oa] |quell')?(?:mio |nostro )?(?:ultim[oa]\b|video\b|shorts?\b|puntata\b|quello\b))"#
    /// Un altro momento, una condizione o una domanda: non e' un ordine da eseguire adesso.
    private static let dopo = #"^[ ,]*(?:(?:quando|se|dopo|domani|dopodomani|piu'? tardi|stasera|poi|appena)\b|come (?:quest|quell|il link))"#
    /// Da qui in poi non e' piu' il nome del video: e' quello che si vuole diverso.
    private static let stacco = #"(?: |, ?|: ?|; ?)(?=(?:ma|pero'?|con|senza|facendo|cambiando|mettendo|che sia|piu'?|meno|meglio)\b)|[,:;.] ?"#

    static func leggi(_ scritto: String) -> OrdineMigliora? {
        let s = scritto.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        // stessa lunghezza dell'originale: la richiesta resta scritta come l'hai scritta tu
        let t = ScriptParser.foldSame(s)
        guard !t.isEmpty, t.count <= 400, !t.hasSuffix("?") else { return nil }
        func dopoDi(_ p: String) -> Range<String.Index>? { t.range(of: inizio + p, options: .regularExpression) }
        func coda(_ i: String.Index) -> String { String(s[s.index(s.startIndex, offsetBy: t.distance(from: t.startIndex, to: i))...]) }
        var o = OrdineMigliora(), resto: String
        // prima col nome: "rifai meglio l'ultimo short" parla di quello
        if let r = dopoDi(nome) {
            let dopo = coda(r.upperBound), f = ScriptParser.foldSame(dopo)
            o.meglio = t[r].range(of: #"miglior|perfezion|sistema|meglio|non (?:mi|ci) "#, options: .regularExpression) != nil
            if let k = f.range(of: stacco, options: .regularExpression) {
                let a = f.distance(from: f.startIndex, to: k.lowerBound), b = f.distance(from: f.startIndex, to: k.upperBound)
                o.quale = String(dopo.prefix(a)); resto = String(dopo.dropFirst(b))
            } else { o.quale = dopo; resto = "" }
            // "uguale" puo' stare anche attaccato al nome: "rifai l'ultimo video uguale"
            if let u = ScriptParser.find(uguali, in: ScriptParser.foldSame(o.quale)) { o.uguale = true; o.quale.removeSubrange(u) }
        } else if let r = dopoDi(suo + #"(?![a-z])"#) ?? dopoDi(suo) {
            resto = coda(r.upperBound)
            let detto = String(t[r])
            o.meglio = detto.range(of: #"miglior|perfezion|sistema|rendil| $|non (?:mi|ci) "#, options: .regularExpression) != nil
        } else { return nil }
        let f = ScriptParser.fold(resto)
        if f.range(of: dopo, options: .regularExpression) != nil || f.contains("?") { return nil }
        if ScriptParser.find(uguali, in: f) != nil { o.uguale = true; resto = "" }
        resto = ScriptParser.replace(#"^[ ,.;:!]*(?:(?:ma|pero'?|e|pure|subito|adesso|ora|di nuovo|da capo|ancora|un po'?(?= *$)|per favore|per piacere|grazie|tutto|il video|lo short)(?![a-z])['’]?[ ,.;:!]*)*"#, in: resto, with: "")
        if let m = ScriptParser.find(#"^(?:molto )?(?:meglio|migliore|piu'? bello|piu'? bella)\b[ ,.;:!]*(?:(?:ma|e|pero'?|con|per favore|grazie)\b[ ,]*)?"#, in: ScriptParser.foldSame(resto)) {
            let n = ScriptParser.foldSame(resto).distance(from: ScriptParser.foldSame(resto).startIndex, to: m.upperBound)
            o.meglio = true; resto = String(resto.dropFirst(n))
        }
        o.richiesta = resto.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!"))
        o.quale = o.quale.trimmingCharacters(in: .whitespaces)
        return o
    }
    private static let uguali = #"\b(?:uguale(?: identico)?|identic[oa]|tale e quale|cosi'? com'?\s?e'?(?=$|[ .,!])|com'?\s?era|(?:con )?lo stesso(?: copione| testo)?(?=$|[ .,!]))"#

    /// "Torna a quella di prima".
    static func torna(_ s: String) -> Bool {
        let t = ScriptParser.fold(s).replacingOccurrences(of: "\u{2019}", with: "'")
        return !t.contains("?") && t.range(of: #"^(?:(?:ok|no|dai|ma|allora|per favore)[ ,.!]+)*(?:(?:torna|ritorna|torniamo) (?:a|alla|al|con) (?:quell[oa]|versione|video) (?:di prima|precedente)|(?:rimetti|ridammi|rivoglio|voglio|preferivo) (?:quell[oa]|la versione|il video) (?:di prima|precedente)|era meglio (?:prima|quell[oa] di prima)|annulla (?:le modifiche|i miglioramenti))[ .!]*$"#, options: .regularExpression) != nil
    }
}
