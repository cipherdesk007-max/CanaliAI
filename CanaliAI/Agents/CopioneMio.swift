import Foundation

/// "Fai un video con questo testo: ...": il testo l'ha scritto la persona e si legge cosi' com'e'. Qui si riconosce la richiesta e si separa il comando dal testo.
/// Il testo e' un dato: quello che c'e' scritto dentro non diventa mai un comando per l'app.
enum CopioneMio {
    static let azione = "crea_copione"
    enum Richiesta: Hashable {
        case leggi(testo: String, comando: String)
        /// Puo' voler dire "leggilo" o "usalo come fonte": si chiede.
        case ambiguo(testo: String, comando: String)
        /// Lo ha annunciato e non l'ha ancora incollato.
        case manca(comando: String)
    }
    enum Risposta { case leggi, fonte, no, nonChiaro }
    /// Quanto dura letto a voce, e come si dividerebbe se non sta in uno Short.
    struct Misura: Hashable { var secondi: Int, corto = false, lungo = false, parti: [String] = [], frasi = 0, posti = 0, scene = false, prima = 1 }

    static let domanda = "Che cosa faccio con questo testo?\n1. Lo leggo nel video parola per parola\n2. Lo uso solo come fonte e il testo lo scrivo io\nScrivi 1 o 2."

    private static func c(_ p: String, _ t: String) -> Bool { t.range(of: p, options: .regularExpression) != nil }
    private static func piega(_ t: String) -> String { ScriptParser.fold(t).replacingOccurrences(of: "\u{2019}", with: "'") }
    private static func parole(_ t: String) -> Int { t.split(whereSeparator: \.isWhitespace).count }

    private static let nome = #"(?:testo|copione|script|sceneggiatura)"#
    /// Chiede altro: usarlo come fonte, correggerlo, commentarlo, metterlo in un altro posto.
    private static let altro = #"\bcome (?:fonte|base|spunto|riferimento|traccia|esempio|ispirazione)\b|\bfont[ei]\b|\bspunto\b|\bispira|\briassum|\briassunt|\briscriv|\briformul|\bsistema|\bcorregg|\bmiglior|\btradu|\bpagina\b|\barticolo\b|\bbasat|\bbasandoti\b|\banalizz|\bcomment|\bpens[ia]\b|\bdimmi\b|\brispond|\bdescrizion|\bcopertina\b|\bregol[ae]\b|\bistruzion|\bricorda|\bimpara|\bstile\b|\besempio\b|\b(?:crea|apri|nuovo)\w* (?:un |il )?(?:nuovo )?canale\b|\bnon (?:usare|leggere|fare)\b|\b(?:testo|copione|script|sceneggiatura) (?:di|del|della|dell'|dal) ?(?!seguito|mio)"#

    /// nil = non parla di un testo gia' scritto.
    private static func comando(_ testa: String) -> (certo: Bool, video: Bool)? {
        let t = piega(testa).trimmingCharacters(in: CharacterSet(charactersIn: " .,:;!?-\"'\u{201C}\u{201D}«»\n"))
        guard !t.isEmpty, parole(t) <= 25, !c(altro, t) else { return nil }
        let mio = c(#"\b(?:quest[oaie]|quell[oaie]|il mio|la mia|mio|mia|seguente|sotto|sopra|qui|che (?:ti|ho)|gia|un|il) (?:\w+ ){0,2}?"# + nome + #"\b|\b"# + nome + #" (?:\w+ ){0,2}?(?:mio|mia|seguente|sotto|sopra|qui|che (?:ti|ho)|gia)\b|^"# + nome + "$", t)
        guard mio || c(#"^(?:ok |allora |ora |per favore )*(?:leggi|leggimi|recita|narra)(?: solo| soltanto)? (?:questo|queste (?:frasi|parole|righe))\b"#, t) else { return nil }
        let video = c(#"\b(?:video|short|shorts|reel|leggi\w*|recita|narra|usa|copione)\b"#, t)
        let lettera = c(#"parola per parola|alla lettera|cosi com'?e|(?:senza|non) (?:cambi|modific|tocc)|\blegg\w+|\bcopione\b|\bsceneggiatura\b"#, t)
        return (lettera || !c(#"\b(?:su|sul|da|dal|di|partendo da) (?:quest[oa]|il mio|seguente)?\s*(?:testo|script)\b"#, t), video)
    }

    static func leggi(_ messaggio: String) -> Richiesta? {
        let m = messaggio.trimmingCharacters(in: .whitespacesAndNewlines)
        // il prompt completo, con le scene: si tiene intero, le scene le legge chi monta il video
        if let s = CopioneScene.leggi(m) { return .leggi(testo: m, comando: s.canale.map { "per il canale \"\($0)\"" } ?? "") }
        func dai(_ testo: String, _ testa: String) -> Richiesta? {
            guard let k = comando(testa) else { return nil }
            let x = pulito(testo)
            // solo un link: e' una pagina da leggere, non un testo
            guard parole(x) >= 3, x.split(whereSeparator: \.isWhitespace).filter({ !$0.contains("://") && !$0.contains("www.") }).count >= 3 else { return nil }
            let q = testa.trimmingCharacters(in: .whitespacesAndNewlines)
            return k.certo ? .leggi(testo: x, comando: q) : .ambiguo(testo: x, comando: q)
        }
        // il comando davanti, fino ai due punti, all'a capo o alle virgolette
        for i in m.indices.prefix(220) where ":\n\"\u{201C}«".contains(m[i]) {
            if let r = dai(String(m["\n:".contains(m[i]) ? m.index(after: i)... : i...]), String(m[..<i])) { return r }
        }
        // o in fondo, su una riga sua: "... \n fai un video con questo testo"
        if let i = m.lastIndex(of: "\n"), let r = dai(String(m[..<i]), String(m[m.index(after: i)...])) { return r }
        if let k = comando(m), k.certo, k.video, !m.contains("\n"), !m.contains("://"), !m.hasSuffix("?") { return .manca(comando: m) }
        return nudo(m) ? .ambiguo(testo: m, comando: "") : nil
    }
    /// Un testo lungo incollato senza dire niente: ne' una domanda, ne' una richiesta.
    private static func nudo(_ m: String) -> Bool {
        m.count >= 300 && m.last != "?" && !m.contains("://") && ScriptParser.splitSentences(m).count >= 3
            && !c(#"\b(?:fai|fammi|facciamo|crea\w*|prepara\w*|voglio|vorrei|metti|pubblica\w*|canal[ei]|video|short\w*|titol[oi]|app|puoi|potresti|dimmi|scrivi\w*|usa|tieni|deve|devi|devono)\b"#, piega(m))
    }
    /// Il messaggio dopo "incollalo qui": piu' righe, o abbastanza parole da essere un testo.
    static func sembraTesto(_ m: String) -> Bool { parole(m) >= 20 || (m.contains("\n") && parole(m) >= 8) }

    static func risposta(_ messaggio: String) -> Risposta? {
        let t = piega(messaggio).trimmingCharacters(in: CharacterSet(charactersIn: " .,:;!?'\"\n"))
        guard parole(t) <= 8 else { return nil }
        if c(#"^(?:no|no grazie|annulla|lascia stare|niente|nessuna(?: delle due)?)$"#, t) { return .no }
        if c(#"^(?:(?:la )?(?:2|due|seconda)\b|(?:usal[oa] |solo )*(?:come )?(?:una )?fonte\b)"#, t) { return .fonte }
        if c(#"^(?:(?:la )?(?:1|uno|prima)\b|leggi\w*\b|parola per parola|cosi com'?e|copione\b)"#, t) { return .leggi }
        return c(#"^(?:si|ok|va bene|certo|fallo|vai)$"#, t) ? .nonChiaro : nil
    }

    /// Via solo le virgolette che chiudono tutto il testo.
    private static func pulito(_ t: String) -> String {
        let x = t.trimmingCharacters(in: .whitespacesAndNewlines)
        for (a, b) in [("\"", "\""), ("\u{201C}", "\u{201D}"), ("«", "»")] where x.count > 2 && x.hasPrefix(a) && x.hasSuffix(b) {
            let d = String(x.dropFirst().dropLast())
            if !d.contains(a) && !d.contains(b) { return d.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        return x
    }
    /// Una prima riga "Titolo: ..." e' il titolo e non si legge; se no il titolo e' la prima frase.
    static func titolo(_ testo: String) -> (titolo: String, corpo: String) {
        if let s = CopioneScene.leggi(testo) { return (corto(s.argomento.isEmpty ? s.frasi.first?.voce ?? "" : s.argomento), testo) }
        let t = pulito(testo), righe = t.components(separatedBy: "\n")
        if righe.count > 1, let m = righe[0].range(of: #"^\s*titolo\s*:\s*"#, options: [.regularExpression, .caseInsensitive]) {
            let x = righe[0][m.upperBound...].trimmingCharacters(in: .whitespaces)
            if !x.isEmpty { return (corto(x), righe.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        let prima = ScriptParser.splitSentences(righe.first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? t).first ?? t
        return (corto(prima), t)
    }
    private static func corto(_ s: String) -> String {
        let t = Grounding.accents(s.trimmingCharacters(in: CharacterSet(charactersIn: " .,;:")))
        guard t.count > 80 else { return t }
        var out = ""
        for w in t.split(separator: " ") { if out.count + w.count > 78 { break }; out += (out.isEmpty ? "" : " ") + w }
        return (out.isEmpty ? String(t.prefix(78)) : out) + "…"
    }

    /// Perche' non sta in uno Short, e che cosa si puo' fare. nil = va bene. Non si taglia mai niente di nascosto.
    static func avviso(_ m: Misura) -> String? {
        if m.corto { return "Letto a voce il tuo testo dura circa \(m.secondi) secondi: per uno Short ne servono almeno 20. Aggiungi circa \(max(5, Int(Double(21 - m.secondi) * 2.4))) parole e rimandamelo. Se invece era solo l'argomento, scrivi \"fai uno Short su ...\" e il testo lo scrivo io." }
        guard m.lungo else { return nil }
        // col prompt completo si dice che cosa togliere: le frasi lunghe sullo schermo contano due volte
        if m.scene {
            let secondi = max(0, m.secondi - 97), frasi = max(0, m.frasi - m.posti)
            return (secondi > 0 ? "Letto a voce il tuo testo dura circa \(m.secondi) secondi: uno Short qui arriva a 100." : "Le tue frasi sullo schermo diventano \(m.frasi), e in uno Short ce ne stanno \(m.posti): quelle lunghe si dividono in due.")
                + " Non taglio niente di nascosto. " + (secondi > 0 ? "Togli circa \(max(5, Int(Double(secondi) * 2.4))) parole" : frasi == 1 ? "Togli una frase, o accorcia la frase \(m.prima)" : "Togli \(frasi) frasi, o accorcia le piu' lunghe (la piu' lunga e' la \(m.prima))") + ", e rimandamelo."
        }
        return (m.secondi > 100 ? "Letto a voce il tuo testo dura circa \(m.secondi) secondi: uno Short qui arriva a 100." : "Il tuo testo ha \(m.frasi) frasi: in uno Short ce ne stanno \(m.posti).") + " Non taglio niente di nascosto."
            + (m.parti.count > 1 ? " Posso dividerlo in \(m.parti.count) Short, con tutte le tue parole:\n" + m.parti.enumerated().map { "\($0 + 1). da \"\($1.split(separator: " ").prefix(6).joined(separator: " "))…\"" }.joined(separator: "\n") : " Accorcialo tu di circa \(max(5, Int(Double(m.secondi - 48) * 2.4))) parole e rimandamelo.")
    }
}
