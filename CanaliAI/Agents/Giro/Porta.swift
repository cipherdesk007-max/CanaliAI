import Foundation

/// La domanda da' per vera una cosa vera? Tutto quello che riguarda questa porta sta qui, dietro `controlla`: quando ce ne sara' una migliore si cambia questo file.
/// Non e' definitiva (blocca anche domande buone): per questo non dice mai "no" da sola, chiede alla persona, che puo' andare avanti lo stesso.
enum Porta {
    enum Esito: Hashable, Sendable {
        case passa
        /// Nelle fonti non c'e' una conferma. `frase`: quella che ci va piu' vicino, da far leggere.
        case nonConferma(affermazione: String, frase: String?, sito: String?)
    }

    static func controlla(_ domanda: String, _ fonti: [Grounding.Fact], chiedi: Giro.Chiedi) async throws -> Esito {
        guard let p = premessa(domanda), !fonti.isEmpty else { return .passa }
        if let f = smentita(p, fonti) { return .nonConferma(affermazione: p, frase: f.text, sito: f.url) }
        if esiste(p, fonti) || scontata(p, fonti) { return .passa }
        let testi = fonti.map(\.text), raw = try await chiedi("Porta", MetodoFrasi.portaSystem, MetodoFrasi.portaCerca(p, testi), MetodoFrasi.porta)
        let k = raw.range(of: #"\d+"#, options: .regularExpression).flatMap { Int(raw[$0]) } ?? 0
        /// Il secondo parere, su quello che si sa gia': puo' solo fermare. Serve a tutte le strade in piu', non a quella di prima.
        func saputa() async throws -> Bool { try await chiedi("Porta", MetodoFrasi.portaSystem, MetodoFrasi.portaSaputa(p), MetodoFrasi.porta).trimmingCharacters(in: .whitespacesAndNewlines).uppercased().hasPrefix("VER") }
        // il modello sceglie una frase sola fra tante, e a volte sbaglia o non la vede: quelle che nominano tutta la premessa si guardano comunque, una alla volta
        func altra(_ gia: Int?) async throws -> Bool {
            for f in candidate(p, fonti.indices.filter { $0 != gia }.map { fonti[$0] }, pagina: fonti) where si(try await chiedi("Porta", MetodoFrasi.portaSystem, MetodoFrasi.portaConferma(p, colSoggetto(p, f, fonti)), MetodoFrasi.porta)) { return try await saputa() }
            return false
        }
        /// Nessuna frase la dice da sola: la dicono tutte insieme? Servono due si' diversi, uno sui fatti e uno su quello che si sa gia'.
        func insieme() async throws -> Bool {
            guard si(try await chiedi("Porta", MetodoFrasi.portaSystem, MetodoFrasi.portaInsieme(p, testi), MetodoFrasi.porta)) else { return false }
            return try await saputa()
        }
        guard fonti.indices.contains(k - 1) else {
            if try await altra(nil) { return .passa }
            if try await insieme() { return .passa }
            // nessuna frase scelta: si fa leggere quella che somiglia di piu', se ce n'e' una
            let f = fonti.max { Grounding.support(p, $0.text) < Grounding.support(p, $1.text) }.flatMap { Grounding.support(p, $0.text) > 0 ? $0 : nil }
            return .nonConferma(affermazione: p, frase: f?.text, sito: f?.url)
        }
        let r = try await chiedi("Porta", MetodoFrasi.portaSystem, MetodoFrasi.portaConferma(p, testi[k - 1]), MetodoFrasi.porta)
        if si(r) { return .passa }
        if try await altra(k - 1) { return .passa }
        return try await insieme() ? .passa : .nonConferma(affermazione: p, frase: testi[k - 1], sito: fonti[k - 1].url)
    }
    private static func si(_ r: String) -> Bool { r.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().hasPrefix("S") }
    /// Quante frasi in piu' si fanno guardare, al massimo.
    static let guardate = 3

    // MARK: le frasi che parlano proprio della premessa

    /// Le cose che la premessa mette insieme: "gli orsi vanno in letargo" -> orsi, letargo.
    static func cose(_ premessa: String) -> [Concetto] { Concetto.di(premessa).filter { !["davvero", "riusci", "riuscirono", "vanno", "volte"].contains($0.parola) } }
    /// La frase le nomina tutte; una sola la puo' dire il titolo della voce ("Ibernazione", "Cane") o, se e' la prima cosa della premessa, un'altra frase della stessa pagina: "Durante l'inverno, cade in letargo" nella voce che comincia con "L'orso bruno".
    static func dice(_ premessa: String, _ f: Grounding.Fact, pagina: [Grounding.Fact] = []) -> Bool {
        let c = cose(premessa), w = ScriptParser.content(f.text), mancano = c.filter { !$0.dentro(w) }
        guard !c.isEmpty, !mancano.isEmpty else { return !c.isEmpty }
        return mancano.count == 1 && c.count >= 2 && (mancano[0].dentro(ScriptParser.content(f.title)) || mancano[0].parola == c[0].parola && pagina.contains { $0.url == f.url && mancano[0].dentro(ScriptParser.content($0.text)) })
    }
    private static func nega(_ t: String) -> Bool { ScriptParser.words(t).contains { ["non", "mai", "nessun", "nessuno", "nessuna"].contains($0) } }
    /// Le frasi da far guardare una per una, le piu' complete prima. Con tre cose o piu' ne puo' mancare una: poi decide il modello.
    static func candidate(_ premessa: String, _ fonti: [Grounding.Fact], pagina: [Grounding.Fact]) -> [Grounding.Fact] {
        let c = cose(premessa)
        func voto(_ f: Grounding.Fact) -> Int {
            if dice(premessa, f) { return nega(f.text) ? 3 : 4 }
            if dice(premessa, f, pagina: pagina) { return nega(f.text) ? 1 : 3 }
            let w = ScriptParser.content(f.text)
            return c.count >= 3 && c.filter { !$0.dentro(w) }.count == 1 ? 1 : 0
        }
        return Array(fonti.enumerated().map { ($0.offset, voto($0.element), $0.element) }.filter { $0.1 > 0 }.sorted { ($0.1, -$0.0) > ($1.1, -$1.0) }.map(\.2).prefix(guardate))
    }
    /// "Durante l'inverno, cade in letargo" da sola non dice chi: davanti ci va la frase della stessa pagina che lo nomina.
    static func colSoggetto(_ premessa: String, _ f: Grounding.Fact, _ pagina: [Grounding.Fact]) -> String {
        soggetto(premessa, f, pagina).map { $0.text + " " + f.text } ?? f.text
    }
    private static func soggetto(_ premessa: String, _ f: Grounding.Fact, _ pagina: [Grounding.Fact]) -> Grounding.Fact? {
        let w = ScriptParser.content(f.text + " " + f.title)
        guard let m = cose(premessa).first, !m.dentro(w) else { return nil }
        return pagina.first { $0.url == f.url && $0.text != f.text && m.dentro(ScriptParser.content($0.text)) }
    }
    private static let mito = #"\b(?:leggend\w+|credenz[ae]|mit[oi]|bufal\w+|luog(?:o|hi) comun[ei]|erroneament\w+|(?:e|sono) (?:del tutto |completamente )?fals[oaie]|non e (?:affatto |assolutamente )?vero|contrariamente a|si (?:crede|credeva|riteneva) (?:erroneamente |comunemente |spesso )?che|convinzion[ei] (?:popolar[ei]|errat[ae]|diffus[ae]|sbagliat[ae])|pseudoscien\w+|infondat[oaie]|smentit[oaie])\b"#
    /// Una fonte che nomina tutta la premessa e la chiama leggenda.
    static func smentita(_ premessa: String, _ fonti: [Grounding.Fact]) -> Grounding.Fact? {
        fonti.first { dice(premessa, $0) && ScriptParser.fold($0.text).replacingOccurrences(of: "è", with: "e").range(of: mito, options: .regularExpression) != nil }
    }
    /// Le frasi da mettere davanti a chi controlla quando quelle scelte non parlano della premessa: prima chi la smentisce, poi chi la dice. Vuoto = nessuna.
    static func perLaPremessa(_ domanda: String, fra tutte: [Grounding.Fact]) -> [Grounding.Fact] {
        guard let p = premessa(domanda) else { return [] }
        if let no = smentita(p, tutte) { return [no] }
        // corte per prime: una frase lunga nomina tante cose senza metterle insieme. Quella che nega ("non è un vero e proprio letargo") si legge lo stesso, ma dopo
        let corte = tutte.filter { $0.text.count < 330 }
        // "nel Kalahari di notte e' freddo", e in cima alla pagina "è una regione desertica": vanno portate tutte e due
        if !corte.contains(where: { dice(p, $0) && !nega($0.text) }), let f = corte.first(where: { !nega($0.text) && !dice(p, $0) && dice(p, $0, pagina: corte) }), let s = soggetto(p, f, corte) { return [s, f] }
        return Array(corte.filter { dice(p, $0) }.sorted { (nega($0.text) ? 1 : 0, $0.text.count) < (nega($1.text) ? 1 : 0, $1.text.count) }.prefix(2))
    }

    /// "Perche' sudiamo?", "Perche' si formano le maree?" danno per vera una cosa sola, che esiste: basta che ci sia la sua voce. "Sudiamo" e "Sudorazione" sono la stessa cosa.
    static func esiste(_ premessa: String, _ fonti: [Grounding.Fact]) -> Bool {
        let w = ScriptParser.content(premessa).filter { $0.range(of: #"^(?:form(?:a|ano)|esist(?:e|ono)|nasc(?:e|ono)|succed(?:e|ono)|avvien(?:e|gono)|abbiamo)$"#, options: .regularExpression) == nil }
        // "il sangue riesce a coagulare": c'e' la voce "Coagulazione del sangue", che nomina tutto. Non vale se il titolo dice che e' una leggenda
        let v = w.filter { !["riesce", "riescono", "riusci", "riuscirono", "davvero"].contains($0) }
        guard v.count == 1 || v.count == 2 && v.count < w.count, premessa.range(of: #"\b(?:non|mai|senza|solo|tutt[ie])\b"#, options: .regularExpression) == nil else { return false }
        return fonti.contains { f in
            let t = ScriptParser.content(f.title)
            return !t.contains { $0.hasPrefix("mit") || $0.hasPrefix("leggend") || $0.hasPrefix("bufal") || $0.hasPrefix("falso") } && v.allSatisfy { x in t.contains { ScriptParser.sameWord($0, x) } }
        }
    }

    /// La fonte lo da' gia' per scontato, parola per parola: "la Terra ha un campo magnetico" se parla "del campo magnetico della Terra", "le foglie sono verdi" se dice "foglie verdi".
    /// Solo queste due forme brevi, e mai da una frase che nega o racconta una leggenda: tutto il resto lo guarda il modello.
    static func scontata(_ premessa: String, _ fonti: [Grounding.Fact]) -> Bool {
        let p = ScriptParser.words(premessa), articoli: Set<String> = ["il", "lo", "la", "l", "i", "gli", "le", "un", "uno", "una"], di: Set<String> = ["di", "del", "dello", "della", "dell", "dei", "degli", "delle", "d"]
        guard let v = p.firstIndex(where: { ["ha", "hanno", "e", "sono"].contains($0) }), v > 0 else { return false }
        let a = p[..<v].filter { !articoli.contains($0) }, b = p[(v + 1)...].filter { !articoli.contains($0) }, possiede = p[v].hasPrefix("ha")
        guard (1...2).contains(a.count), (1...(possiede ? 2 : 1)).contains(b.count), (a + b).allSatisfy({ $0.count >= 4 }), !b.contains(where: { $0.hasPrefix("tant") || $0.hasPrefix("molt") || $0.hasPrefix("poch") }) else { return false }
        func comincia(_ w: ArraySlice<String>, _ q: [String]) -> Bool { w.count >= q.count && zip(w, q).allSatisfy { ScriptParser.sameWord($0, $1) } }
        return fonti.contains { f in
            let w = ScriptParser.words(f.text)
            if w.contains(where: { ["falso", "falsa", "privo", "priva", "assenza", "mancanza", "traccia", "tracce"].contains($0) || $0.hasPrefix("leggend") || $0.hasPrefix("credenz") || $0.hasPrefix("esist") || $0.hasPrefix("presunt") }) { return false }
            let nega = w.contains { ["non", "nessun", "nessuna", "senza", "mai"].contains($0) }
            return w.indices.contains { i in
                if !possiede { return !nega && comincia(w[i...], a + b) }
                // "i meridiani non sono paralleli alle linee del campo magnetico della Terra": nega altro, il campo c'e'
                if nega, i == 0 || !di.union(["il", "lo", "la", "nel", "nella", "al", "alla", "dal", "dalla", "sul", "sulla"]).contains(w[i - 1]) || w.prefix(i).suffix(6).contains("non") { return false }
                let j = i + b.count
                return comincia(w[i...], b) && j < w.count && di.contains(w[j]) && comincia(w[(j + 1)...].drop { articoli.contains($0) }, a)
            }
        }
    }

    /// Quello che la domanda da' per vero, in forma affermativa. nil = niente oltre al soggetto ("Come funziona...").
    static func premessa(_ domanda: String) -> String? {
        let q = domanda.trimmingCharacters(in: CharacterSet(charactersIn: " ?")).replacingOccurrences(of: "Perche' ", with: "Perché ")
        func gruppi(_ p: String) -> [String]? {
            guard let r = try? NSRegularExpression(pattern: "^(?:" + p + ")"), let m = r.firstMatch(in: q, range: NSRange(q.startIndex..., in: q)) else { return nil }
            return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: q).map { String(q[$0]) } ?? "" }
        }
        if let m = gruppi(#"Perché\s+(.+)"#) { return m[0] }
        if gruppi(#"Come (?:funziona|funzionano|è fatt|sono fatt)"#) != nil { return nil }
        if let m = gruppi(#"Come (fa|fanno|fece|fecero|faceva|facevano)\s+(.+?)\s+(?:a|ad)\s+(.+)"#) {
            let v = ["fece": "riuscì", "fecero": "riuscirono", "fanno": "riescono", "facevano": "riescono"][m[0]] ?? "riesce"
            return "\(m[1]) \(v) davvero a \(m[2])"
        }
        return q.replacingOccurrences(of: #"^Come\s+(?:mai\s+)?"#, with: "", options: .regularExpression)
    }
}
