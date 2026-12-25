import Foundation

/// Titolo, descrizione, hashtag, tag e capitoli: limiti di YouTube e coerenza col copione, controllati dall'app e non dal modello.
/// Limiti dal documento ufficiale "youtube v3" (rev. 20261204): titolo 100, descrizione 5.000, niente < e >;
/// tag 500 in tutto contando le virgole e due virgolette per quelli con spazi. Capitoli: almeno 3, il primo a 0:00, 10 s l'uno.
enum TestiYouTube {
    static let massimoTitolo = 100, massimoDescrizione = 5_000, massimoTag = 500, hashtag = 5

    static func lunghezzaTag(_ t: [String]) -> Int { t.reduce(0) { $0 + $1.utf16.count + ($1.contains(" ") ? 2 : 0) } + max(0, t.count - 1) }

    /// Promesse che un video non puo' mantenere. Valgono solo se il copione non ne parla.
    static let promesse = #"\bgarantit\w*|\bal 100\s?%|\bsoldi facili\b|\bguadagn\w+\s+(?:subito|sicur\w*|senza)|\bdivent\w+ ricc\w+|\bgratis\b|\bsenza rischi\w*|\bmiracol\w+|\bcura definitiva\b|\bnon crederai\b|\bprima che (?:lo |la )?cancell\w+|\bnon vogliono (?:che|farti)|\bscioccant\w+|\biscritti (?:gratis|veri)"#
    static func promette(_ s: String, copione: String) -> String? {
        guard let r = ScriptParser.find(promesse, in: s.lowercased()) else { return nil }
        let x = String(s.lowercased()[r])
        return copione.lowercased().contains(x) ? nil : x
    }

    private static func senzaAngoli(_ s: String) -> String { s.replacingOccurrences(of: "<", with: "").replacingOccurrences(of: ">", with: "") }
    static func accorcia(_ s: String, _ n: Int) -> String {
        guard s.utf16.count > n else { return s }
        var t = s
        while t.utf16.count > n, let i = t.lastIndex(of: " ") { t = String(t[..<i]) }
        while t.utf16.count > n { t.removeLast() }
        return t.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-"))
    }
    private static func parla(_ s: String, di fonte: [String]) -> Bool {
        let c = ScriptParser.content(s)
        // un hashtag puo' essere fatto di piu' parole attaccate: #bucheneri
        let unito = String(ScriptParser.fold(s).filter { $0.isLetter || $0.isNumber })
        return (!c.isEmpty && c.allSatisfy { x in fonte.contains { ScriptParser.sameWord(x, $0) } })
            || fonte.contains { $0.count >= 4 && unito.contains($0) }
    }
    private static let generici: Set<String> = ["shorts", "short"]

    static func hashtagBuoni(_ testo: String, fonte: [String]) -> [String] {
        var visti: [String] = []
        for w in testo.split(whereSeparator: { $0.isWhitespace }) where w.hasPrefix("#") {
            let x = String(w.dropFirst().prefix { $0.isLetter || $0.isNumber || $0 == "_" }), k = ScriptParser.fold(x)
            if x.isEmpty || x.allSatisfy(\.isNumber) || visti.contains(where: { ScriptParser.fold($0) == k }) { continue }
            if generici.contains(k) || parla(x, di: fonte) { visti.append(x) }
        }
        return Array(visti.prefix(hashtag))
    }

    static func tagBuoni(_ t: [String], fonte: [String]) -> [String] {
        var out: [String] = []
        for g in t {
            let x = senzaAngoli(g).replacingOccurrences(of: "\"", with: "").replacingOccurrences(of: ",", with: " ").trimmingCharacters(in: CharacterSet(charactersIn: " #"))
            guard x.count > 1, x.count <= 100, parla(x, di: fonte), !out.contains(where: { ScriptParser.fold($0) == ScriptParser.fold(x) }) else { continue }
            if lunghezzaTag(out + [x]) > massimoTag { break }
            out.append(x)
        }
        return out
    }

    private static func fonte(_ p: VideoProject, _ c: Channel) -> [String] {
        ScriptParser.content(([p.topic, c.niche, c.title] + p.shots.map(\.narration) + (p.chapters ?? [])).joined(separator: " "))
    }

    /// Sistema i testi in modo che rispettino i limiti e parlino di quello che dice il video. Restituisce cosa ha cambiato.
    @discardableResult static func sistema(_ p: inout VideoProject, canale c: Channel) -> [String] {
        guard !p.shots.isEmpty else { return [] }
        var fatto: [String] = []
        let copione = ([p.topic] + p.shots.map(\.narration)).joined(separator: " "), f = fonte(p, c)
        let corto = p.format == .vertical && p.youtubeTitle.lowercased().contains("#shorts")
        var t = ScriptParser.replace(#"\s*#shorts\b"#, in: senzaAngoli(p.youtubeTitle), with: "").trimmingCharacters(in: .whitespaces)
        if let x = promette(t, copione: copione) {
            t = ScriptParser.youtubeTitle("", lines: p.shots.map(\.narration), topic: p.topic)
            fatto.append("titolo rifatto: prometteva \"\(x)\"")
        }
        t = accorcia(t, massimoTitolo - (corto ? 8 : 0)) + (corto ? " #Shorts" : "")
        if t != p.youtubeTitle { if fatto.isEmpty { fatto.append("titolo sistemato") }; p.youtubeTitle = t }

        let pezzi = p.description.components(separatedBy: VideoProject.chaptersMarker)
        let buoni = hashtagBuoni(pezzi[0], fonte: f)
        var righe = senzaAngoli(pezzi[0]).components(separatedBy: "\n").map { r -> String in
            var s = ScriptParser.replace(#"(?:\s*#[\p{L}\p{N}_]+)+\s*$"#, in: r, with: "")     // quelli in fondo si riscrivono sotto
            s = ScriptParser.replace(#"#(?=[\p{L}\p{N}])"#, in: s, with: "")
            return promette(s, copione: copione) == nil ? s : ScriptParser.splitSentences(s).filter { promette($0, copione: copione) == nil }.joined(separator: " ")
        }
        while righe.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { righe.removeLast() }
        var d = righe.joined(separator: "\n")
        if !buoni.isEmpty { d += "\n\n" + buoni.map { "#" + $0 }.joined(separator: " ") }
        let coda = pezzi.count > 1 ? VideoProject.chaptersMarker + pezzi[1] : ""
        // posto per i capitoli e per la dichiarazione sulla voce, aggiunta al momento del caricamento
        let posto = massimoDescrizione - coda.utf8.count - spazioVoce
        while d.utf8.count > posto { d.removeLast() }
        if d + coda != p.description { fatto.append("descrizione sistemata"); p.description = d + coda }
        let tag = tagBuoni(p.tags, fonte: f), nuovi = tag.isEmpty ? tagBuoni(ScriptParser.content(p.topic), fonte: f) : tag
        if nuovi != p.tags { fatto.append("tag: tenuti \(nuovi.count) su \(p.tags.count)"); p.tags = nuovi }
        return fatto
    }
    static let spazioVoce = 120

    /// Controllo di testi gia' scritti (anche a mano o gia' su YouTube). `copione` nil = video non fatto con l'app: solo limiti.
    static func problemi(titolo: String, descrizione: String, tag: [String], copione: String? = nil, durata: Double? = nil) -> [String] {
        var out: [String] = []
        if titolo.trimmingCharacters(in: .whitespaces).isEmpty { out.append("manca il titolo") }
        if titolo.utf16.count > massimoTitolo { out.append("titolo di \(titolo.utf16.count) caratteri: massimo 100") }
        if descrizione.utf8.count > massimoDescrizione { out.append("descrizione troppo lunga: massimo 5.000") }
        if (titolo + descrizione).contains(where: { "<>".contains($0) }) { out.append("i segni < e > non sono ammessi") }
        if lunghezzaTag(tag) > massimoTag { out.append("tag troppo lunghi: \(lunghezzaTag(tag)) su 500") }
        if let copione {
            if let x = promette(titolo + " " + descrizione, copione: copione) { out.append("promette \"\(x)\", ma il video non ne parla") }
            let src = ScriptParser.content(copione), c = ScriptParser.content(titolo.replacingOccurrences(of: "#Shorts", with: ""))
            if !c.isEmpty, c.filter({ w in src.contains { ScriptParser.sameWord(w, $0) } }).count * 2 < c.count { out.append("il titolo non parla di quello che dice il video") }
        }
        out += capitoli(descrizione, durata: durata)
        return out
    }

    /// Se nella descrizione ci sono dei tempi, devono essere capitoli validi (altrimenti YouTube li ignora tutti).
    static func capitoli(_ d: String, durata: Double? = nil) -> [String] {
        let re = try! NSRegularExpression(pattern: #"^\s*(?:(\d{1,2}):)?(\d{1,2}):(\d{2})\s+\S"#, options: [.anchorsMatchLines])
        let t: [Int] = re.matches(in: d, range: NSRange(d.startIndex..., in: d)).map { m in
            func n(_ i: Int) -> Int { Range(m.range(at: i), in: d).flatMap { Int(d[$0]) } ?? 0 }
            return n(1) * 3600 + n(2) * 60 + n(3)
        }
        guard t.count >= 2 else { return [] }
        if t.count < 3 { return ["i capitoli devono essere almeno 3"] }
        if t[0] != 0 { return ["il primo capitolo deve partire da 0:00"] }
        for (a, b) in zip(t, t.dropFirst()) where b - a < 10 { return [b <= a ? "i capitoli non sono in ordine" : "ogni capitolo deve durare almeno 10 secondi"] }
        if let durata, durata - Double(t.last!) < 10 { return ["l'ultimo capitolo deve durare almeno 10 secondi"] }
        return []
    }
}
