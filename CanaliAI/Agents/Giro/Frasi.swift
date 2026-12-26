import Foundation

/// Una frase del video con le schede che la reggono. `dubbio`: che cosa non torna (nil = passata al controllo).
struct FraseDetta: Codable, Hashable, Sendable { var testo: String, citate: [String], dubbio: String? = nil }

/// Le frasi scritte dall'Autore: lettura, difetti, scelta. Fino a `scelta` e' il riferimento misurato (p1.py: leggi_frasi, stessa, difetti_frasi, tieni),
/// con le stesse soglie e le stesse parole: i difetti tornano al modello nel secondo tentativo.
enum Frasi {
    struct Riga: Hashable, Sendable { var testo: String, fonti: [Int] }        // fonti: da 1, come le vede il modello
    typealias Difetti = (detti: [String], cattive: Set<Int>)

    private static let forma = try! NSRegularExpression(pattern: #"^\s*(?:\d+[.)]\s*|[-*]\s*)?(.+?)\s*\|\s*\[?(\d+(?:\s*[,e]\s*\d+)*)\]?\s*$"#)
    static func leggi(_ raw: String, fonti: Int) -> [Riga] {
        raw.replacingOccurrences(of: "```", with: "").components(separatedBy: "\n").compactMap { l in
            guard let m = forma.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)), let a = Range(m.range(at: 1), in: l), let b = Range(m.range(at: 2), in: l),
                  l[a].range(of: #"\w{2}"#, options: .regularExpression) != nil else { return nil }
            return Riga(testo: l[a].trimmingCharacters(in: CharacterSet(charactersIn: " \"")), fonti: l[b].split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.filter { (1...max(1, fonti)).contains($0) })
        }
    }

    /// "Una seconda volta" e' un passo nuovo, non una ripetizione.
    private static let ordine: Set<String> = ["prima", "seconda", "terza", "primo", "secondo", "terzo", "due", "tre", "altra", "altro", "nuovo", "non", "mai", "senza"]
    static func stessa(_ a: String, _ b: String) -> Bool {
        ordine.intersection(ScriptParser.words(a)) == ordine.intersection(ScriptParser.words(b)) && (ScriptParser.similar(a, b) || Grounding.jaccard(ScriptParser.content(a), ScriptParser.content(b)) > 0.5)
    }
    static func parole(_ t: String) -> Int { t.split(whereSeparator: \.isWhitespace).count }
    /// Numeri e nomi che nelle frasi citate non ci sono (senza citazione: in tutte).
    static func fuoriFonte(_ t: String, _ citate: [Int], _ fonti: [String], domanda: String) -> [String] {
        let mie = citate.filter { fonti.indices.contains($0 - 1) }.map { fonti[$0 - 1] }
        return Grounding.verify(t, facts: (mie.isEmpty ? fonti : mie).enumerated().map { .init(title: "", text: $1, article: 0, index: $0, url: "") }, topic: domanda).filter { $0.hasPrefix("numero") || $0.hasPrefix("nome") }
    }

    static func difetti(_ F: [Riga], domanda: String, fonti: [String]) -> Difetti {
        var out: [String] = [], no: Set<Int> = []
        if !(5...9).contains(F.count) { out.append("le frasi sono \(F.count), devono essere 6-8") }
        for (k, r) in F.enumerated() {
            let f = r.testo, n = parole(f), p = fuoriFonte(f, r.fonti, fonti, domanda: domanda)
            if !p.isEmpty { out.append("\(p.joined(separator: ", ")) non sta nella frase della fonte citata: \"\(f)\""); no.insert(k) }
            if n > (k == 0 ? 14 : 20) { out.append("frase troppo lunga (\(n) parole): \"\(f)\"") }
            if k > 0, n < 6 { out.append("frase telegrafica, falla intera e naturale: \"\(f)\"") }
            if Grounding.isInvite(f) { out.append("niente inviti: \"\(f)\""); no.insert(k) }
            if k > 1, (1..<k).contains(where: { stessa(f, F[$0].testo) }) { out.append("ripete un'idea già detta: \"\(f)\""); no.insert(k) }
        }
        if F.count > 3, Double(F.reduce(0) { $0 + parole($1.testo) }) / Double(F.count) < 7.5 { out.append("il testo sembra una lista di appunti: scrivi frasi parlate, legate fra loro") }
        return (out, no)
    }

    /// Il tentativo con meno difetti, senza le frasi bocciate e mai riempito. nil = restano meno di quattro frasi buone.
    static func scelta(_ tentativi: [(righe: [Riga], difetti: Difetti)]) -> [Riga]? {
        func voto(_ t: (righe: [Riga], difetti: Difetti)) -> (Int, Int) { (t.difetti.cattive.count + (t.righe.count < 5 ? 9 : 0), t.difetti.detti.count) }
        guard var m = tentativi.first else { return nil }
        for t in tentativi.dropFirst() where voto(t) < voto(m) { m = t }
        var out: [Riga] = [], tagliata = false
        for (i, r) in m.righe.enumerated() {
            if m.difetti.cattive.contains(i) { tagliata = true; continue }
            out.append(tagliata && !out.isEmpty ? Riga(testo: sciolta(r.testo), fonti: r.fonti) : r); tagliata = false
        }
        return out.count >= 4 ? out : nil
    }

    // MARK: controlli in piu' (dopo la prova P1b: i difetti che restavano)

    /// Una frase tolta porta via la causa: "Per questo il latte caglia" diventerebbe falso. Resta il fatto, senza il legame.
    static func sciolta(_ t: String) -> String {
        guard let r = t.range(of: #"^(?:Così|Allora|Quindi|Perciò|Pertanto|Per questo(?: motivo)?|Di conseguenza|Ma|Però|Infatti|Inoltre|E|Ecco perché)\b,?\s+"#, options: .regularExpression) else { return t }
        let x = t[r.upperBound...]
        return parole(String(x)) < 3 ? t : x.prefix(1).uppercased() + x.dropFirst()
    }
    /// Parla del testo e non della cosa ("Questa osservazione..."), rimanda a una frase tolta, o finisce a meta'.
    static func senzaSenso(_ t: String, prima: String?, dopoTaglio: Bool = false) -> Bool {
        let f = ScriptParser.fold(t).trimmingCharacters(in: CharacterSet(charactersIn: " .!?…\""))
        if f.range(of: #"\b(?:il|lo|la|gli|i|un|uno|una|di|del|della|dei|a|al|alla|da|dal|in|nel|nella|con|su|per|tra|fra|che|e|o|ma|se|quando|perche)$"#, options: .regularExpression) != nil { return true }
        // "Poiche' su questa i processi di erosione...": il nome e' rimasto nella pagina copiata
        if f.range(of: #"\b(?:su|in|di|da|a|per|con) (?:quest|quell)[aoie] (?:il|lo|la|i|gli|le|l|un|una|non|si|e|sono)\b"#, options: .regularExpression) != nil { return true }
        // "man mano che la clorofilla inizia": che cosa? Un verbo che vuole altro non chiude una frase
        if f.range(of: #"\b(?:inizia(?:no)?|comincia(?:no)?|produc(?:e|ono)|rend(?:e|ono)|provoca(?:no)?|permett(?:e|ono)|consent(?:e|ono)|contien(?:e|gono)|divent(?:a|ano)|fornisc(?:e|ono)|impedisc(?:e|ono)|riguarda(?:no)?)$"#, options: .regularExpression) != nil { return true }
        // "La loro struttura...", "Il suo colore...": di chi, se prima non c'e' nessuno? "Loro" vuole anche piu' di uno
        if let m = f.range(of: #"^(?:il|la|i|gli|le) (?:loro|suo|sua|suoi|sue)\b"#, options: .regularExpression) {
            if prima == nil || dopoTaglio { return true }
            if f[m].hasSuffix("loro"), prima?.hasSuffix("?") == true, !ScriptParser.words(prima ?? "").contains(where: { ["i", "gli", "le", "dei", "degli", "delle", "ai", "agli", "alle", "nei", "negli", "nelle"].contains($0) }) { return true }
        }
        guard let r = f.range(of: #"^(?:quest[oaie]?|quell[oaie]?|quel|quei|tal[ei]|tutto quest[oa])\b['’ ]*"#, options: .regularExpression) else {
            return (prima == nil || dopoTaglio) && f.range(of: #"^(?:ess[oaie]|egli|ella)\b"#, options: .regularExpression) != nil
        }
        guard let nome = ScriptParser.words(String(f[r.upperBound...])).first, let prima else { return true }
        let detto = ScriptParser.words(prima).contains { ScriptParser.sameWord($0, nome) }
        let delTesto = nome.range(of: #"^(?:osservazion[ei]|stud[io]+|ricerc\w+|teori[ae]|scopert[ae]|definizion[ei]|voce|voci|articol[oi]|test[oi]|fras[ei]|figur[ae]|immagin[ei]|tabell[ae]|sezion[ei]|elenc\w+|notizi[ae]|affermazion[ei]|informazion[ei]|spiegazion[ei]|esperiment[oi]|ipotesi|dat[oi]|citazion[ei]|ultim[oaie])$"#, options: .regularExpression) != nil
        // "Tale forza..." subito dopo la domanda: quale?
        return !detto && (delTesto || dopoTaglio || prima.hasSuffix("?"))
    }
    /// Parole che non spiegano: complimenti all'argomento, promesse, o solo la domanda detta di nuovo.
    static func riempitivo(_ t: String, domanda: String) -> Bool {
        let f = ScriptParser.fold(t)
        if f.hasSuffix("?") { return false }
        let vuote = #"\b(?:incredibil\w*|affascinant\w*|straordinari\w*|sorprendent\w*|meravigli\w*|stupefacent\w*|magi[ae]|magic\w*|scopriamo\w*|vediamo\w*|andiamo a|non finisce qui|non e tutto|al caso|come (?:abbiamo visto|sai|sapete|vedi|vedete)|e (?:importante|interessante|bello|curioso) (?:capire|sapere|notare|ricordare|vedere)|la risposta e (?:semplice|chiara)|c'e un (?:motivo|segreto|trucco)|ecco (?:il segreto|la risposta|svelato)|tutto (?:qui|chiaro))\b"#
        if f.range(of: vuote, options: .regularExpression) != nil, ScriptParser.content(t).count < 9 { return true }
        let q = ScriptParser.content(domanda), w = ScriptParser.content(t)
        return w.count < 6 && !w.isEmpty && w.allSatisfy { x in q.contains { ScriptParser.sameWord($0, x) } }
    }
    /// Dice la risposta dello Spiegatore (almeno un terzo delle sue parole, senza quelle della domanda), o torna sulla domanda dicendo un motivo.
    static func risponde(_ frase: String, domanda: String, risposta: String) -> Bool {
        guard !frase.hasSuffix("?") else { return false }
        let w = ScriptParser.content(frase), q = Set(Grounding.keywords(domanda)), dq = ScriptParser.content(domanda)
        func quante(_ t: Set<String>) -> Int { t.filter { k in w.contains { ScriptParser.sameWord(k, $0) } }.count }
        let sue = Set(ScriptParser.content(risposta)).filter { k in !dq.contains { ScriptParser.sameWord(k, $0) } }
        if !sue.isEmpty, quante(sue) * 3 >= sue.count { return true }
        return quante(q) * 2 >= max(1, q.count) && ScriptParser.fold(frase).range(of: #"\b(?:perche|per questo|per (?:quest[aeio]|via|effetto|colpa)|cosi|ecco|quindi|grazie (?:a|al|allo|alla|ai|agli|alle)|serve|servono|a causa|causat\w+|provoc\w+|dovut\w+|insomma|permett\w+|dipend\w+)\b"#, options: .regularExpression) != nil
    }
    /// Le parole da cercare nel vocabolario: minuscole, senza cifre e che nella fonte non ci sono.
    static func daCercare(_ t: String, fonte: String) -> [String] {
        let note = ScriptParser.words(fonte), pezzi = t.split(whereSeparator: { !$0.isLetter }).map(String.init)
        return pezzi.enumerated().filter { i, p in p.count >= 4 && (i == 0 || p.first?.isLowercase == true) }.map { $1.lowercased() }.filter { p in !note.contains { ScriptParser.fold(p) == $0 || ScriptParser.sameWord(ScriptParser.fold(p), $0) } }
    }

    /// Gli stessi controlli su tutto il testo, nella forma che torna all'Autore. `ignote`: le parole che il vocabolario non conosce.
    static func difettiInPiu(_ F: [Riga], domanda: String, risposta: String, ignote: Set<String>) -> Difetti {
        var out: [String] = [], no: Set<Int> = []
        for (k, r) in F.enumerated() {
            let f = r.testo
            if let p = f.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).first(where: ignote.contains) { out.append("la parola \"\(p)\" non esiste in italiano: \"\(f)\""); no.insert(k) }
            if senzaSenso(f, prima: k > 0 ? F[k - 1].testo : nil) { out.append("frase che da sola non si capisce, di' la cosa col suo nome: \"\(f)\""); no.insert(k) }
            if k > 0, riempitivo(f, domanda: domanda) { out.append("frase che non spiega niente: \"\(f)\""); no.insert(k) }
        }
        // cinque frasi corte passano il conto ma non fanno un video
        if (5...7).contains(F.count), TempiScena.stima(F.map(\.testo)) < ControlloScena.durate.lowerBound { out.append("le frasi sono troppo poche e corte: aggiungi altre cose della fonte che servono a capire") }
        if let u = F.last?.testo, F.count > 1, !risponde(u, domanda: domanda, risposta: risposta) { out.append("l'ultima frase non risponde alla domanda: \"\(u)\"") }
        return (out, no)
    }
}

/// La spiegazione dello Spiegatore: la risposta e i passi, ognuno col numero della frase che lo dice.
extension Spiegazione {
    static func leggi(_ raw: String, fonti: Int) -> Spiegazione {
        var s = Spiegazione(risposta: "", mostra: [], anelli: [])
        for r in LettoreFatti.righe(raw) {
            let numeri = r.components(separatedBy: "[").dropFirst().flatMap { $0.prefix { $0 != "]" }.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) } }.filter { (1...max(1, fonti)).contains($0) }
            let t = Grounding.accents(r.replacingOccurrences(of: #"\s*\[[\d\s,e]*\]"#, with: "", options: .regularExpression))
            if let m = t.range(of: #"^RISPOSTA\s*:\s*"#, options: [.regularExpression, .caseInsensitive]) { s.risposta = String(t[m.upperBound...]) }
            else if let m = t.range(of: #"^\d\s*[.):]\s*"#, options: .regularExpression), t[m.upperBound...].count > 8 { s.anelli.append(.init(testo: String(t[m.upperBound...]), fatti: numeri.map { "S\($0)" })) }
            // a volte la risposta arriva senza la parola RISPOSTA: e' la frase prima dei passi
            else if s.risposta.isEmpty, s.anelli.isEmpty, t.split(separator: " ").count > 5 { s.risposta = t }
        }
        return s
    }
}
