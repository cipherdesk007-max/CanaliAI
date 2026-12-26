import Foundation

/// La spiegazione prima delle frasi: risposta, cosa si vede, catena dei perche'. Ogni anello cita una scheda.
struct Spiegazione: Codable, Hashable, Sendable {
    struct Anello: Codable, Hashable, Sendable { var testo: String, fatti: [String] }
    var risposta: String, mostra: [String], anelli: [Anello]

    struct Letta { var spiegazione: Spiegazione, rotte: [(posto: Int, riga: RigaRotta)], manca: String? }
    /// R risposta / M la cosa che si vede / 1 perche' | S2 / MANCA: ...
    static func leggi(_ raw: String, schede: [SchedaFatto], controlla: (String, [String]) -> Prova) -> Letta {
        var s = Spiegazione(risposta: "", mostra: [], anelli: []), rotte: [(Int, RigaRotta)] = [], manca: String?
        for r in LettoreFatti.righe(raw) {
            func dopo(_ p: String) -> String? { r.range(of: p, options: [.regularExpression, .caseInsensitive]).map { String(r[$0.upperBound...]).trimmingCharacters(in: .whitespaces) } }
            if let x = dopo(#"^MANCA(?:NO)?\s*[:|]\s*"#) { manca = x }
            else if let x = dopo(#"^(?:R|RISPOSTA)\s*[:|.]\s*|^R\s+"#) { s.risposta = Grounding.accents(testoSolo(x, schede)) }
            else if let x = dopo(#"^(?:M|MOSTRA)\s*[:|.]\s*|^M\s+"#) { s.mostra = x.split(whereSeparator: { ",;/|".contains($0) }).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .\"")) }.filter { !$0.isEmpty } }
            else if let x = dopo(#"^\d\s*[).:|-]?\s*"#), !x.isEmpty {
                let c = LettoreFatti.campi(x), dette = citate(x, schede), t = Grounding.accents(testoSolo(c[0], schede))
                // scheda dimenticata, o tutte per stare sul sicuro: quella giusta la cerca il codice
                let p = controlla(t, dette.count > 3 ? [] : dette), ids = p.schede.isEmpty ? dette : p.schede
                let motivo = ScriptParser.words(t).count < 4 ? "troppo corto" : p.problema ?? (ids.isEmpty ? "manca la scheda che lo dice, per esempio | S2" : nil)
                if let motivo { rotte.append((s.anelli.count, RigaRotta(testo: x, motivo: motivo))) }
                s.anelli.append(.init(testo: t, fatti: ids))
            }
        }
        return Letta(spiegazione: s, rotte: rotte, manca: manca)
    }
    /// Le schede nominate nella riga, solo se esistono.
    static func citate(_ r: String, _ schede: [SchedaFatto]) -> [String] {
        var out: [String] = []
        var resto = Substring(r)
        while let m = resto.range(of: #"\bS\d{1,2}\b"#, options: .regularExpression) {
            let i = String(resto[m]); resto = resto[m.upperBound...]
            if schede.contains(where: { $0.id == i }), !out.contains(i) { out.append(i) }
        }
        return out
    }
    /// {S3} diventa valore e unita'; i rimandi [S3] e (S3) si tolgono.
    static func testoSolo(_ t: String, _ schede: [SchedaFatto]) -> String {
        var out = t
        for s in schede where s.valore != nil { out = out.replacingOccurrences(of: "{\(s.id)}", with: s.scritto) }
        out = out.replacingOccurrences(of: #"\s*[\[(]\s*S\d{1,2}(?:\s*,\s*S\d{1,2})*\s*[\])]"#, with: "", options: .regularExpression)
        return out.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " \""))
    }
}

/// Una riga del copione dell'Autore. Una riga rotta resta al suo posto: le altre valgono, e si richiede solo quella.
struct RigaCopione: Hashable, Sendable {
    struct Atto: Hashable, Sendable {
        var causa: String, soggetti: [(nome: String, costruttore: String?, parametri: [String: String])]
        var daCapo = false
        static func == (a: Atto, b: Atto) -> Bool { a.causa == b.causa && a.soggetti.map(\.nome) == b.soggetti.map(\.nome) && a.daCapo == b.daCapo }
        func hash(into h: inout Hasher) { h.combine(causa) }
    }
    struct Immagine: Hashable, Sendable { var parola: String, parte: String, evento: String, argomenti: [String: String], prima: String, dopo: String, vista: [String] }
    enum Tipo: Hashable, Sendable { case atto(Atto), frase(testo: String, fatti: [String]), immagine(Immagine), rotta(String) }
    var testo: String
    var tipo: Tipo

    static let formaImmagine = "parola | parte | evento | prima: ... | dopo: ... | piano"

    /// nil = riga da saltare (vuota, titoli, commenti senza barre).
    static func leggi(_ grezza: String) -> RigaCopione? {
        let r = LettoreFatti.pulita(grezza)
        guard !r.isEmpty, r.contains(where: { $0.isLetter }) else { return nil }
        if let m = r.range(of: #"^A\d\b\s*[:|.)-]?\s*"#, options: .regularExpression) { return RigaCopione(testo: r, tipo: atto(String(r[m.upperBound...]))) }
        if let m = r.range(of: #"^F\d{1,2}\b\s*[:|.)-]?\s*"#, options: .regularExpression) {
            var t = String(r[m.upperBound...]), ids: [String] = []
            let c = LettoreFatti.campi(t)
            if c.count > 1 { t = c[0]; ids = trova(c.dropFirst().joined(separator: " ")) }
            for i in trova(t) where !ids.contains(i) { ids.append(i) }
            return RigaCopione(testo: r, tipo: ScriptParser.words(t).isEmpty ? .rotta("frase vuota") : .frase(testo: t, fatti: ids))
        }
        guard r.contains("|") else { return nil }
        if r.range(of: #"^(?:[SDRTM]\d*)\s*[|:]"#, options: .regularExpression) != nil { return nil }     // schede ricopiate o intestazioni
        return RigaCopione(testo: r, tipo: immagine(r))
    }
    private static func trova(_ s: String) -> [String] {
        var out: [String] = [], resto = Substring(s)
        while let m = resto.range(of: #"\bS\d{1,2}\b"#, options: .regularExpression) { let i = String(resto[m]); if !out.contains(i) { out.append(i) }; resto = resto[m.upperBound...] }
        return out
    }
    static func nome(_ s: String) -> String {
        let f = ScriptParser.fold(s).map { $0.isLetter || $0.isNumber ? $0 : "_" }
        return String(f).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }
    private static func coppie(_ s: String) -> [String: String] {
        var out: [String: String] = [:]
        let t = s.replacingOccurrences(of: #"\s*=\s*"#, with: "=", options: .regularExpression)
        for w in t.replacingOccurrences(of: #",(?!\d)|(?<!\d),"#, with: " ", options: .regularExpression).split(whereSeparator: { " ;()".contains($0) }) { if let i = w.firstIndex(of: "=") { out[nome(String(w[..<i]))] = String(w[w.index(after: i)...]) } }
        return out
    }
    private static func atto(_ r: String) -> Tipo {
        let c = r.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        var causa = "", scena: String?, daCapo = false
        for x in c {
            if let m = x.range(of: #"^scena\s*:?\s*"#, options: [.regularExpression, .caseInsensitive]) { scena = String(x[m.upperBound...]) }
            else if x.lowercased() == "da capo" { daCapo = true }
            else if causa.isEmpty { causa = x.replacingOccurrences(of: #"^causa\s*:?\s*"#, with: "", options: [.regularExpression, .caseInsensitive]) }
        }
        guard causa.count >= 4 else { return .rotta("manca la causa: A1 causa: ... | scena: ...") }
        guard let scena, !scena.isEmpty else { return .atto(.init(causa: String(Grounding.accents(causa).prefix(160)), soggetti: [], daCapo: daCapo)) }     // la scena la mette il codice
        var sog: [(String, String?, [String: String])] = []
        for p in scena.split(separator: ";") {
            let q = p.trimmingCharacters(in: .whitespaces)
            if let m = q.range(of: #"^[\p{L}\d_ ]+?\s*=\s*[\p{L}\d_]+(?=\s|$)"#, options: .regularExpression) {
                let d = q[m].split(separator: "=").map { nome(String($0).trimmingCharacters(in: .whitespaces)) }
                sog.append((d[0], d[1], coppie(String(q[m.upperBound...]))))
            } else if let m = q.range(of: #"^[\p{L}\d_]+"#, options: .regularExpression) { sog.append((nome(String(q[m])), nil, coppie(String(q[m.upperBound...])))) }
        }
        return .atto(.init(causa: String(Grounding.accents(causa).prefix(160)), soggetti: sog, daCapo: daCapo))
    }
    private static func immagine(_ r: String) -> Tipo {
        var c = LettoreFatti.campi(r)
        if let p = c.first, p.range(of: #"^I\d{1,2}$"#, options: .regularExpression) != nil { c.removeFirst() }
        guard c.count >= 5 else { return .rotta("servono: \(formaImmagine)") }
        func senza(_ s: String, _ p: String) -> String { s.replacingOccurrences(of: "^\(p)\\s*[:=]\\s*", with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces) }
        let ev = c[2].replacingOccurrences(of: #"^(?:si|evento:)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
        let primo = String(ev.prefix { $0.isLetter || $0 == "_" || $0.isNumber })
        // il resto della vista e' in fondo; gli argomenti possono essere finiti in un campo loro
        var arg = coppie(String(ev.dropFirst(primo.count))), resto = Array(c.dropFirst(3))
        while let x = resto.first, x.contains("="), x.range(of: #"^(?:prima|dopo)"#, options: [.regularExpression, .caseInsensitive]) == nil { arg.merge(coppie(x)) { a, _ in a }; resto.removeFirst() }
        guard resto.count >= 2, !primo.isEmpty else { return .rotta("servono: \(formaImmagine)") }
        let prima = senza(resto[0], "prima"), dopo = senza(resto[1], "dopo")
        guard prima.count >= 2, dopo.count >= 2 else { return .rotta("scrivi che cosa si vede prima e che cosa si vede dopo") }
        if ScriptParser.fold(prima) == ScriptParser.fold(dopo) { return .rotta("prima e dopo sono uguali: deve cambiare qualcosa") }
        let parte = c[1].split(separator: ".").map { nome(String($0)) }.filter { !$0.isEmpty }.joined(separator: ".")
        let vista = resto.dropFirst(2).joined(separator: " ").split(whereSeparator: { " ,".contains($0) }).map { nome(String($0).replacingOccurrences(of: "piano:", with: "")) }.filter { !$0.isEmpty }
        let parola = c[0].trimmingCharacters(in: CharacterSet(charactersIn: " \"'«».,:;?!"))
        if parola.isEmpty { return .rotta("manca la parola della frase su cui parte l'evento") }
        return .immagine(.init(parola: parola, parte: parte, evento: nome(primo), argomenti: arg, prima: String(Grounding.accents(prima).prefix(80)), dopo: String(Grounding.accents(dopo).prefix(80)), vista: vista))
    }
    /// Un atto per ogni frase fa troppi atti: oltre sei si uniscono, due o tre frasi l'uno, tenendo la causa del primo.
    static func raggruppa(_ righe: [RigaCopione]) -> [RigaCopione] {
        func atto(_ r: RigaCopione) -> Bool { if case .atto = r.tipo { true } else { false } }
        func frase(_ r: RigaCopione) -> Bool { if case .frase = r.tipo { true } else { false } }
        guard righe.filter(atto).count > 6 else { return righe }
        let per = max(2, Int((Double(righe.filter(frase).count) / 6).rounded(.up)))
        var out: [RigaCopione] = [], n = per
        for r in righe {
            if atto(r) { if n < per { continue }; n = 0 }
            if frase(r) { n += 1 }
            out.append(r)
        }
        return out
    }
    static func copione(_ raw: String) -> [RigaCopione] {
        let righe = grezzo(raw)
        guard !righe.contains(where: { if case .frase = $0.tipo { true } else { false } }) else { return righe }
        // ha scritto le frasi al posto delle cause: "A3 causa: la luce viene rifratta" e subito l'immagine. La frase e' quella; la scheda la cerca il controllo
        var out: [RigaCopione] = [], n = 0
        for r in righe {
            out.append(r)
            guard case .atto(let a) = r.tipo, a.causa.split(separator: " ").count >= 4 else { continue }
            n += 1
            let t = a.causa.replacingOccurrences(of: #"^\p{L}+\s*:\s*"#, with: "", options: .regularExpression)
            if let f = leggi("F\(n) " + t.prefix(1).uppercased() + t.dropFirst() + (t.hasSuffix("?") || t.hasSuffix(".") ? "" : ".")) { out.append(f) }
        }
        return out
    }
    private static func grezzo(_ raw: String) -> [RigaCopione] {
        ScriptParser.stripNoise(raw).split(whereSeparator: \.isNewline).flatMap { g -> [RigaCopione] in
            let r = LettoreFatti.pulita(String(g)), c = LettoreFatti.campi(r)
            // frase e immagine sulla stessa riga: "F2 Frase. | S3 | lastra.mezzo | accende | prima: ... | dopo: ... | macro"
            guard r.range(of: #"^F\d{1,2}\b"#, options: .regularExpression) != nil, let p = c.firstIndex(where: { $0.lowercased().hasPrefix("prima") }), p >= 2 else { return leggi(r).map { [$0] } ?? [] }
            let schede = c[1..<p].filter { $0.range(of: #"^\W*S\d{1,2}(?:\W+S\d{1,2})*\W*$"#, options: .regularExpression) != nil }
            var m = c[1..<p].filter { x in !schede.contains(x) }
            if m.count == 1 { m.append("avvicina") }
            if m.count == 2 { m.insert("qui", at: 0) }
            var out = leggi(c[0] + (schede.isEmpty ? "" : " | " + schede.joined(separator: " "))).map { [$0] } ?? []
            if m.count >= 3, let i = leggi((m + c[p...]).joined(separator: " | ")) { out.append(i) }
            return out
        }
    }
}
