import Foundation

/// Legge le risposte di un modello piccolo anche quando sono scritte male, e controlla che siano testo vero.
/// Regola: da qui esce solo testo scritto dal modello, oppure nil. Mai frasi di riserva.
/// La stessa logica e' in tools/tests/script_ref.py (provata con risposte rotte): se cambi una, cambia l'altra.
enum ScriptParser {

    // MARK: - JSON tollerante

    indirect enum Loose {
        case text(String)
        case list([Loose])
        case object([(String, Loose)])

        func get(_ names: [String]) -> Loose? {
            guard case .object(let pairs) = self else { return nil }
            for n in names { if let p = pairs.first(where: { $0.0 == n }) { return p.1 } }
            return nil
        }
        var string: String? { if case .text(let s) = self { return s }; return nil }
        /// Lista di testi da qualunque forma: array, array di oggetti, oggetto numerato, testo unico.
        var strings: [String] {
            switch self {
            case .text(let s): return [s]
            case .list(let xs): return xs.flatMap { $0.inner?.strings ?? [] }
            case .object(let pairs): return inner?.strings ?? pairs.compactMap { $0.1.string }
            }
        }
        /// Il testo dentro un oggetto ({"text": …} o {"1": …, "2": …}); nil se l'oggetto contiene altro (es. titolo e tag).
        private var inner: Loose? {
            guard case .object(let pairs) = self else { return self }
            if let t = get(ScriptParser.textKeys) { return t }
            return pairs.allSatisfy { $0.0.first?.isNumber ?? false } ? .list(pairs.map { $0.1 }) : nil
        }
        /// Per JSONSerialization (solo i tipi che servono agli agenti: testi, liste, oggetti).
        var foundation: Any {
            switch self {
            case .text(let s): return s
            case .list(let xs): return xs.map { $0.foundation }
            case .object(let pairs): return Dictionary(pairs.map { ($0.0, $0.1.foundation) }, uniquingKeysWith: { a, _ in a })
            }
        }
    }

    static let textKeys = ["text", "testo", "line", "riga", "frase", "narration", "narrazione", "voce", "content"]
    static let lineKeys = ["lines", "line", "righe", "frasi", "copione", "script", "narration", "narrazione", "testo", "text", "scenes", "scene", "sentences"]
    static let titleKeys = ["youtubetitle", "title", "titolo", "titoloyoutube", "videotitle"]
    static let descriptionKeys = ["description", "descrizione", "desc"]
    static let tagKeys = ["tags", "tag", "keywords", "parolechiave", "hashtags"]
    static let chapterKeys = ["chapters", "capitoli", "chapter", "scaletta", "outline"]

    /// Accetta virgolette interne, a capo nelle stringhe, virgole mancanti o di troppo, parentesi mancanti, testo troncato.
    private struct Reader {
        let s: [Character]
        var i = 0
        var truncated = false
        var depth = 0
        init(_ text: String) { s = Array(text) }

        static func opens(_ c: Character) -> Bool { c == "\"" || c == "\u{201C}" || c == "\u{201D}" || c == "\u{201E}" }
        static func closes(_ c: Character) -> Bool { c == "\"" || c == "\u{201C}" || c == "\u{201D}" }

        func peek(_ from: Int) -> Int {
            var j = from
            while j < s.count && s[j].isWhitespace { j += 1 }
            return j
        }
        mutating func skip() { while i < s.count && (s[i].isWhitespace || s[i] == ",") { i += 1 } }

        /// Da j comincia "chiave": ?
        func quotedKey(_ from: Int) -> Bool {
            let j = peek(from)
            guard j < s.count, Self.opens(s[j]) else { return false }
            var k = j + 1
            while k < s.count && k - j < 30 && (s[k].isLetter || s[k].isNumber || s[k] == "_" || s[k] == "-" || s[k] == " ") { k += 1 }
            guard k < s.count, Self.closes(s[k]), k > j + 1 else { return false }
            k = peek(k + 1)
            return k < s.count && s[k] == ":"
        }
        /// chiave: scritta senza virgolette
        func bareKey(_ from: Int) -> Bool {
            var k = from
            while k < s.count && k - from < 20 && (s[k].isLetter || s[k].isNumber || s[k] == "_") { k += 1 }
            return k > from && k < s.count && s[k] == ":"
        }

        mutating func string(isKey: Bool) -> String {
            i += 1
            var out = ""
            while i < s.count {
                let c = s[i]
                if c == "\\" && i + 1 < s.count {
                    let n = s[i + 1]
                    i += 2
                    if n == "n" { out.append("\n") } else if n == "t" || n == "r" { out.append(" ") }
                    else if n == "u", i + 4 <= s.count, let v = UInt32(String(s[i..<(i + 4)]), radix: 16) {
                        i += 4
                        if let u = Unicode.Scalar(v) { out.unicodeScalars.append(u) }
                    } else { out.append(n) }
                    continue
                }
                if Self.closes(c) {
                    let j = peek(i + 1)
                    if j >= s.count { i += 1; return out }
                    let n = s[j]
                    let end: Bool
                    if isKey || n == "]" || n == "}" { end = true }
                    else if n == "," {
                        let k = peek(j + 1)
                        end = k >= s.count || Self.opens(s[k]) || "{[]},".contains(s[k]) || s[k].isNumber || bareKey(k)
                    } else if Self.opens(n) { end = j > i + 1 }  // virgola dimenticata tra due testi
                    else { end = false }
                    if end { i += 1; return out }
                }
                out.append(c.isWhitespace ? " " : c)
                i += 1
            }
            truncated = true
            return out
        }

        mutating func value() -> Loose? {
            skip()
            guard i < s.count else { truncated = true; return nil }
            depth += 1
            defer { depth -= 1 }
            if depth > 12 { i = s.count; return nil }
            let c = s[i]
            if c == "{" { return object() }
            if c == "[" { return array() }
            if Self.opens(c) { return .text(string(isKey: false)) }
            let start = i
            while i < s.count && s[i] != "," && s[i] != "]" && s[i] != "}" && !s[i].isNewline { i += 1 }
            if i == start { i += 1 }
            let w = String(s[start..<i]).trimmingCharacters(in: .whitespacesAndNewlines)
            return w.isEmpty || w == "null" ? nil : .text(w)
        }

        mutating func object() -> Loose {
            i += 1
            var out: [(String, Loose)] = []
            while true {
                skip()
                guard i < s.count else { truncated = true; return .object(out) }
                let c = s[i]
                if c == "}" { i += 1; return .object(out) }
                if c == "]" { return .object(out) }  // manca la }
                let key: String
                if Self.opens(c) { key = string(isKey: true) }
                else {
                    let start = i
                    while i < s.count && !":,}]\"".contains(s[i]) && !s[i].isNewline { i += 1 }
                    if i == start { i += 1; continue }
                    key = String(s[start..<i])
                }
                skip()
                guard i < s.count, s[i] == ":" else { continue }
                i += 1
                if let v = value() { out.append((ScriptParser.normalKey(key), v)) }
            }
        }

        mutating func array() -> Loose {
            i += 1
            var out: [Loose] = []
            while true {
                skip()
                guard i < s.count else { truncated = true; return .list(out) }
                if s[i] == "]" { i += 1; return .list(out) }
                if s[i] == "}" || quotedKey(i) { return .list(out) }  // manca la ]
                if let v = value() { out.append(v) }
            }
        }
    }

    static func normalKey(_ k: String) -> String { String(fold(k).filter { $0.isLetter || $0.isNumber }) }

    static func stripNoise(_ text: String) -> String {
        var s = text
        if let r = s.range(of: "</think>", options: .backwards) { s = String(s[r.upperBound...]) }
        return replace("```[a-zA-Z]*", in: s, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Prima { o [ in poi; nil se non c'e' niente che somigli a JSON.
    static func loose(_ text: String) -> (value: Loose, truncated: Bool)? {
        let s = stripNoise(text)
        guard let start = s.firstIndex(where: { $0 == "{" || $0 == "[" }) else { return nil }
        var r = Reader(String(s[start...]))
        guard let v = r.value() else { return nil }
        return (v, r.truncated)
    }

    /// Decodifica normale, poi tollerante (solo per strutture con chiavi minuscole e valori testo o lista di testi).
    static func decode<T: Decodable>(_ type: T.Type, _ text: String) -> T? {
        if let v = try? JSONExtract.object(type, from: text) { return v }
        guard let r = loose(text) else { return nil }
        let any = r.value.foundation
        guard JSONSerialization.isValidJSONObject(any), let d = try? JSONSerialization.data(withJSONObject: any) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }

    // MARK: - Parole

    static func fold(_ s: String) -> String {
        s.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
    }
    /// Minuscole senza accenti, con lo stesso numero di caratteri: le posizioni restano valide sull'originale.
    static func foldSame(_ s: String) -> String { String(s.map { fold(String($0)).first ?? $0 }) }

    static func replace(_ pattern: String, in s: String, with r: String) -> String {
        s.replacingOccurrences(of: pattern, with: r, options: [.regularExpression, .caseInsensitive])
    }
    static func find(_ pattern: String, in s: String) -> Range<String.Index>? {
        s.range(of: pattern, options: [.regularExpression, .caseInsensitive])
    }

    static func words(_ s: String) -> [String] {
        fold(s).split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "_") }).map(String.init)
    }
    static func spoken(_ s: String) -> [String] { s.split(whereSeparator: { $0.isWhitespace }).map(String.init) }

    static let stopWords: Set<String> = Set("""
    il lo la i gli le un uno una l d di a da in con su per tra fra del dello della dei degli delle al allo alla ai agli alle dal dallo dalla dai dagli dalle \
    nel nello nella nei negli nelle sul sullo sulla sui sugli sulle col e o ed od ma se che chi cui non piu ne ci si vi mi ti li io tu lui lei noi voi loro c ha hai ho hanno abbiamo \
    sono sei siamo siete era erano essere avere fa fare come cosa quando dove perche anche solo gia molto tutto tutti tutta tutte ogni questo questa questi queste quello quella quelli quelle \
    suo sua suoi sue tuo tua tuoi tue mio mia nostro nostra poi ora adesso ecco cosi quindi pero mentre senza qui qua the an of and or to on for is are it its this that you your we with as at by from \
    el los las y de que en es se por para der die das und ist von zu les des et est du
    """.split(whereSeparator: { $0.isWhitespace }).map(String.init))

    /// Le parole che portano significato ("ai" compresa: e' l'argomento di molti canali).
    static func content(_ s: String) -> [String] {
        words(s).filter { isContent($0) }
    }
    private static func isContent(_ w: String) -> Bool {
        if w == "ai" { return true }
        return !stopWords.contains(w) && (w.count >= 3 || w.allSatisfy { $0.isNumber })
    }
    /// Stessa parola anche al plurale o coniugata.
    static func sameWord(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        guard let x = a.first, let y = b.first, !x.isNumber, !y.isNumber else { return false }
        let n = zip(a, b).prefix(while: { $0.0 == $0.1 }).count
        let m = min(a.count, b.count)
        if n >= 3, n < 5, coniugata(a, b) || coniugata(b, a) { return true }
        return n >= 5 || (m >= 4 && n >= m - 1 && abs(a.count - b.count) <= 3)
    }
    /// "sudiamo" e "sudore", "dormiamo" e "dormire": la stessa radice, corta, con una desinenza che si conosce.
    private static func coniugata(_ v: String, _ w: String) -> Bool {
        guard v.hasSuffix("iamo"), v.count >= 7 else { return false }
        let r = v.dropLast(4)
        return w.hasPrefix(r) && ["o", "a", "i", "io", "are", "ere", "ire", "ando", "endo", "ato", "uto", "ito", "ata", "ano", "ono", "ore", "ori", "orazione", "azione", "orifere", "orifera", "oripare", "oripara"].contains(w.dropFirst(r.count))
    }
    static func allFrom(_ title: String, _ source: String) -> Bool {
        let src = content(source)
        return content(title).allSatisfy { w in src.contains { sameWord(w, $0) } }
    }
    static func overlap(_ a: String, _ b: String) -> Bool {
        let y = content(b)
        return content(a).contains { w in y.contains { sameWord(w, $0) } }
    }
    static func similar(_ a: String, _ b: String) -> Bool {
        let x = Set(words(a)), y = Set(words(b))
        guard !x.isEmpty, !y.isEmpty else { return false }
        return Double(x.intersection(y).count) / Double(x.union(y).count) >= 0.75
    }
    /// Lo stesso argomento detto con altre parole ("Perche' il mare e' salato", "Il segreto del mare salato"): contano solo le parole che dicono qualcosa.
    static func stessoArgomento(_ a: String, _ b: String) -> Bool {
        let x = content(a), y = content(b), uguali = x.filter { w in y.contains { sameWord(w, $0) } }.count
        return uguali >= 2 && Double(uguali) / Double(max(1, x.count + y.count - uguali)) >= 0.6 || similar(a, b)
    }
    private static let functionWords: [(code: String, words: Set<String>)] = [
        ("it", ["il", "lo", "gli", "di", "che", "sono", "della", "del", "nel", "perche", "non", "piu", "una", "un", "per", "come", "ogni", "e", "la", "si"]),
        ("en", ["the", "of", "and", "is", "are", "to", "in", "it", "that", "you", "how", "why", "what", "a"]),
        ("es", ["el", "los", "las", "que", "y", "es", "por", "una", "un", "como", "mas", "del", "en", "la", "se"]),
        ("fr", ["le", "les", "des", "et", "est", "une", "un", "que", "pourquoi", "dans", "pour", "du", "la"]),
        ("de", ["der", "die", "das", "und", "ist", "nicht", "wie", "warum", "ein", "eine", "den", "mit"]),
        ("pt", ["o", "os", "as", "que", "e", "em", "uma", "um", "por", "como", "nao", "mais", "do", "da"]),
    ]
    /// Lingua dedotta dalle parole piu' comuni; nil se non e' chiara.
    static func language(_ s: String) -> String? {
        let ws = words(s)
        let score = functionWords.map { l in (code: l.code, n: ws.filter { l.words.contains($0) }.count) }.sorted { $0.n > $1.n }
        return score[0].n > score[1].n ? score[0].code : nil
    }
    /// Cinese, arabo, cirillico...: il modello ha cambiato lingua.
    static func wrongScript(_ s: String) -> Bool {
        s.unicodeScalars.filter { $0.properties.isAlphabetic && $0.value > 0x24F }.count >= 2
    }

    // MARK: - Frasi

    static let maxWords = 24
    /// Le frasi fisse delle versioni vecchie: non devono piu' comparire (nemmeno imitate da un video vecchio).
    static let template = ["Ecco la cosa che quasi nessuno conosce.", "Guardala da vicino: cambia tutto.", "E adesso immagina le conseguenze.",
                           "Se ti e' piaciuto, iscriviti al canale.", "Ecco il punto che quasi nessuno spiega.", "Guardiamolo con un esempio concreto.",
                           "Se ti e' stato utile, iscriviti al canale.", "E adesso il passo successivo."]
    /// Gli esempi dentro ai prompt: un modello piccolo a volte li ricopia invece di scrivere.
    static let example = ["Su Venere un giorno dura piu' di un anno. Sembra impossibile?", "Su Venere un giorno dura piu' di un anno.",
                          "Venere impiega 243 giorni terrestri per ruotare su se stessa.", "Venere ruota cosi' lentamente che...", "Ma ne bastano 225 per girare intorno al Sole.",
                          "E ruota al contrario: li' il Sole sorge a ovest.", "Ecco perche' li' un anno finisce prima di un giorno.", "Segui il canale per altri segreti del sistema solare.",
                          "Quando scrivi a ChatGPT, lui non cerca la risposta in un archivio.",
                          "Indovina la parola successiva, una alla volta, come il completamento del telefono.",
                          "Solo che ha letto una quantita' enorme di testi.", "Cosi' ha imparato quali parole stanno bene insieme.",
                          "Ogni parola nuova dipende da tutte quelle prima.", "Ma come fa a scegliere proprio quella giusta?"]
    static func isTemplate(_ line: String) -> Bool { template.contains { similar(line, $0) } }
    static func isExample(_ line: String) -> Bool {
        example.contains { similar(line, $0) } || HookType.allCases.contains { similar(line, $0.example) }
    }
    /// Gli esempi divisi per argomento: se il video parla proprio di quello, le stesse parole vanno bene.
    static let exampleScripts: [(about: String, lines: [String])] = [
        ("Venere pianeti", Array(example.prefix(8))),
        ("ChatGPT chatbot intelligenza artificiale modelli linguistici reti neurali AI", Array(example.suffix(6))),
    ] + HookType.allCases.map { ($0.example, [$0.example]) }
    /// La frase dice la stessa cosa dell'esempio, anche con qualche parola cambiata.
    static func echoes(_ line: String, _ example: String) -> Bool {
        if similar(line, example) { return true }
        let e = content(example), l = content(line)
        let same = e.filter { w in l.contains { sameWord(w, $0) } }.count
        return same >= 3 && same * 10 >= e.count * 7
    }
    /// Il modello ha ricopiato un esempio del prompt al posto dell'argomento: nel titolo, nel gancio o in almeno due frasi.
    static func copiesExample(_ lines: [String], title: String, topic: String) -> Bool {
        exampleScripts.contains { g in
            if overlap(topic, g.about) { return false }
            func copied(_ s: String) -> Bool { g.lines.contains { echoes(s, $0) } }
            return copied(title) || lines.first.map(copied) == true || lines.filter(copied).count >= 2
        }
    }
    /// Copione quasi uguale a uno gia' fatto (il video migliore del canale, dato come esempio).
    static func repeats(_ lines: [String], _ old: [String]) -> Bool {
        lines.filter { l in old.contains { similar(l, $0) } }.count >= 3
    }
    /// Un video fatto con le frasi fisse delle versioni vecchie: non va usato come modello ne' per l'addestramento.
    static func isTemplateScript(_ lines: [String]) -> Bool { lines.filter { isTemplate($0) }.count >= 2 }

    private static let number = #"^\s*(?:\d{1,2}\s*[.)\]:]\s+|\d{1,2}\s*[\-–]\s+|[-*•–]\s+)"#
    private static let label = #"^\s*(?:(?:scena|frase|riga|scene|line|capitolo)\s*\d+|gancio|hook|sviluppo|chiusura|finale|cta|narratore|voce)\s*[.):\-–]\s*"#
    private static let trim = CharacterSet(charactersIn: " ,;\"\u{201C}\u{201D}\u{201E}«»*{}[]\\")

    static func clean(_ line: String) -> String {
        var s = replace(#"\s+"#, in: line, with: " ")
        for x in ["**", "__", "`"] { s = s.replacingOccurrences(of: x, with: "") }
        s = replace(#"[\[(][^\])]*\b(?:scena|musica|pausa|camera|inquadratura|voce|sfx|suono)\b[^\])]*[\])]"#, in: s, with: "")
        s = replace(#"(?:\s*#[\w]+)+\s*$"#, in: s, with: "")
        for _ in 0..<2 {
            s = replace(number, in: s, with: "")
            s = replace(label, in: s, with: "")
        }
        s = withoutSymbols(s).trimmingCharacters(in: trim)
        if s.count > 2, let a = s.first, let b = s.last, "'’".contains(a), "'’".contains(b) { s = String(s.dropFirst().dropLast()) }
        s = replace(#"\s+"#, in: s, with: " ")
        s = replace(#"\s+([.,!?;:])"#, in: s, with: "$1").trimmingCharacters(in: .whitespaces)
        if s.hasSuffix(":") { s = String(s.dropLast()) + "." }
        if let c = s.last, !".!?…".contains(c) { s += "." }
        return capitalized(s)
    }
    static func capitalized(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
    private static func withoutSymbols(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            let v = u.value
            let symbol = (0x1F000...0x1FAFF).contains(v) || (0x2600...0x27BF).contains(v) || v == 0xFE0F || v == 0x200D || v == 0xFFFD
            if !symbol { out.append(u) }
        }
        return String(out)
    }

    static func splitSentences(_ s: String) -> [String] {
        let c = Array(s)
        var out: [String] = [], cur = ""
        for i in c.indices {
            cur.append(c[i])
            if ".!?…".contains(c[i]), i + 1 >= c.count || c[i + 1].isWhitespace, words(cur).count >= 3 {
                out.append(cur.trimmingCharacters(in: .whitespaces))
                cur = ""
            }
        }
        cur = cur.trimmingCharacters(in: .whitespaces)
        if !cur.isEmpty {
            if !out.isEmpty && words(cur).count < 3 { out[out.count - 1] += " " + cur } else { out.append(cur) }
        }
        return out
    }

    private static func isPlaceholder(_ s: String) -> Bool {
        let f = fold(s)
        if find(#"<[^>]*>|\.\.\.\s*\.?$"#, in: s) != nil && words(s).count <= 3 { return true }
        return find(#"^(prima|seconda|terza|quarta|quinta|sesta|ultima|altra)? ?frase( \d+)?( qui)?\.?$"#, in: f) != nil || f.contains("testo della frase")
    }

    /// Frasi pronte per la voce: pulite, senza doppioni, senza frasi fatte, della lunghezza giusta.
    static func tidy(_ raw: [String], truncated: Bool, maximum: Int, minimum: Int) -> [String] {
        var parts: [String] = []
        for r in raw {
            // virgolette dimenticate: due frasi finite nello stesso testo
            var t = r.replacingOccurrences(of: #"\s*["”]\s*,\s*["“]?\s*(?=[A-ZÀ-Ú])"#, with: "\n", options: .regularExpression)
            t = t.replacingOccurrences(of: #"(?<=[.!?…]),\s*["“]\s*"#, with: "\n", options: .regularExpression)
            parts += t.split(whereSeparator: { $0.isNewline }).map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        }
        // risposta troncata: l'ultima frase e' a meta'
        if truncated, let last = parts.last, find(#"[.!?…]["”]?\s*$"#, in: last) == nil { parts.removeLast() }
        let few = parts.count < minimum
        var out: [String] = []
        for p in parts {
            let c = clean(p)
            for piece in (few || words(c).count > maxWords ? splitSentences(c) : [c]) {
                let q = capitalized(piece)
                if words(q).count < 2 || wrongScript(q) || isTemplate(q) || isPlaceholder(q) { continue }
                if out.contains(where: { similar($0, q) }) { continue }
                out.append(q)
            }
        }
        if out.count > maximum, let last = out.last { out = Array(out.prefix(maximum - 1)) + [last] }
        return out
    }

    // MARK: - Risposta a righe (TITOLO: … / 1. … / 2. …)

    private static func field(_ row: String, _ names: String) -> String? {
        guard let r = find(#"^[\s#*\-]*(?:"# + names + #")(?:\s+(?:youtube|del video))?\s*\**\s*[=:]\s*\**\s*"#, in: row) else { return nil }
        let v = row[r.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " *\"\u{201C}\u{201D}"))
        return v.isEmpty ? nil : v
    }
    static func splitTags(_ t: String) -> [String] {
        t.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "#" })
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " #\"\u{201C}\u{201D}.*[]")) }.filter { !$0.isEmpty }
    }
    struct Draft {
        var title = ""
        var description = ""
        var tags: [String] = []
        /// Frasi del copione oppure titoli dei capitoli.
        var lines: [String] = []
    }
    /// `onlyNumbered`: per la scaletta, dove le righe senza numero sono solo chiacchiere.
    private static func rows(_ text: String, onlyNumbered: Bool) -> Draft {
        var d = Draft()
        var numbered: [String] = [], plain: [String] = []
        for piece in stripNoise(text).split(whereSeparator: { $0.isNewline }) {
            let row = piece.trimmingCharacters(in: .whitespaces)
            if row.isEmpty || row.allSatisfy({ "-*_=#".contains($0) }) { continue }
            if find(#"^[\s#*]*(lines|frasi|righe|testo|copione|narrazione)\s*:?\**\s*:?$"#, in: row) != nil { numbered = []; plain = []; continue }
            if let t = field(row, "titolo|title|youtubetitle") { if d.title.isEmpty { d.title = t }; continue }
            if let t = field(row, "descrizione|description") { d.description = t; continue }
            if let t = field(row, "tag|tags|parole chiave") { d.tags = splitTags(t); continue }
            if find(number, in: row) != nil || find(label, in: row) != nil { numbered.append(row) }
            else if words(row).count >= 3 && !row.hasSuffix(":") { plain.append(row) }
        }
        d.lines = onlyNumbered || numbered.count >= 3 ? numbered : numbered + plain
        return d
    }

    // MARK: - Copione, scaletta, argomenti

    /// Copione (o capitolo) da JSON rotto o da righe. `lines` e' gia' pulito; puo' essere troppo corto: decide `accept`.
    static func script(_ text: String, maximum: Int = 8, minimum: Int = 4) -> Draft? {
        var best: Draft?
        if let r = loose(text) {
            var v = r.value
            if case .list(let xs) = v {
                if let f = xs.first, f.get(lineKeys) != nil, f.get(titleKeys) != nil || f.get(tagKeys) != nil || f.get(["lines"]) != nil { v = f }
                else { v = .object([("lines", v)]) }
            }
            if let inner = v.get(["script", "copione", "video", "risposta", "response"]), inner.get(lineKeys) != nil { v = inner }
            // a volte la stessa chiave compare due volte: vale quella con piu' frasi sue (non copiate dall'esempio)
            var raw: [String] = [], top = 0.0
            if case .object(let pairs) = v {
                for (k, x) in pairs where lineKeys.contains(k) {
                    let n = 0.5 + Double(tidy(x.strings, truncated: false, maximum: 99, minimum: minimum).filter { !isExample($0) }.count)
                    if n > top { raw = x.strings; top = n }
                }
            }
            if raw.isEmpty, case .object(let pairs) = v {
                raw = pairs.filter { find(#"^(line|riga|frase|scena|scene)?\d+$"#, in: $0.0) != nil }.compactMap { $0.1.string }
            }
            var d = metadata(v)
            d.lines = tidy(raw, truncated: r.truncated, maximum: maximum, minimum: minimum)
            if d.lines.count >= minimum { return d }
            // tutto il copione scritto dentro la descrizione ("Titolo: … Lines: …"): succede col modello addestrato
            if d.description.contains("\n") {
                let inside = rows(d.description, onlyNumbered: false)
                let ls = tidy(inside.lines, truncated: false, maximum: maximum, minimum: minimum)
                if ls.count > d.lines.count {
                    d.lines = ls
                    if d.title.isEmpty { d.title = inside.title }
                    if d.tags.isEmpty { d.tags = inside.tags }
                }
                if ls.count >= minimum { return d }
            }
            best = d
        }
        if !stripNoise(text).contains("{") {
            var d = rows(text, onlyNumbered: false)
            d.lines = tidy(d.lines, truncated: false, maximum: maximum, minimum: minimum)
            if d.lines.count > (best?.lines.count ?? -1) { best = d }
        }
        return best
    }
    private static func metadata(_ v: Loose) -> Draft {
        Draft(title: v.get(titleKeys)?.string ?? "", description: v.get(descriptionKeys)?.string ?? "",
              tags: (v.get(tagKeys)?.strings ?? []).flatMap { splitTags($0) }, lines: [])
    }

    /// Scaletta di un video lungo: `lines` = titoli dei capitoli (massimo 6, massimo 6 parole l'uno).
    static func chapters(_ text: String) -> Draft {
        var d = Draft()
        if let r = loose(text) {
            var v = r.value
            if case .list = v { v = .object([("chapters", v)]) }
            d = metadata(v)
            let items: [Loose]
            if let c = v.get(chapterKeys) { if case .list(let xs) = c { items = xs } else { items = [c] } } else { items = [] }
            d.lines = items.flatMap { x in (x.get(["title", "titolo", "name", "nome", "chapter", "capitolo"]) ?? .list([x])).strings }
        } else {
            d = rows(text, onlyNumbered: true)
        }
        var out: [String] = []
        for raw in d.lines {
            let c = clean(raw).trimmingCharacters(in: CharacterSet(charactersIn: "."))
            if c.count < 3 || wrongScript(c) || isPlaceholder(c) { continue }
            var ws = Array(c.split(separator: " ").map(String.init).prefix(6))
            while ws.count > 1, let w = ws.last, stopWords.contains(fold(w).trimmingCharacters(in: CharacterSet(charactersIn: "',"))) { ws.removeLast() }
            let t = ws.joined(separator: " ")
            if out.contains(where: { fold($0) == fold(t) }) { continue }
            out.append(t)
        }
        d.lines = Array(out.prefix(6))
        return d
    }

    /// Argomenti dello Stratega, da JSON o da righe numerate.
    static func topics(_ text: String) -> [String] {
        var raw: [String] = []
        if let r = loose(text) {
            if case .list = r.value { raw = r.value.strings }
            else { raw = (r.value.get(["topics", "argomenti", "topic", "ideas", "idee"]) ?? .list([])).strings }
        } else { raw = rows(text, onlyNumbered: true).lines }
        var out: [String] = []
        for x in raw {
            let t = clean(x).trimmingCharacters(in: CharacterSet(charactersIn: "."))
            if words(t).count < 2 || t.count > 140 || wrongScript(t) || isPlaceholder(t) || out.contains(where: { similar($0, t) }) { continue }
            out.append(t)
        }
        return out
    }

    // MARK: - Titoli

    static func cut(_ s: String, _ limit: Int) -> String {
        guard s.count > limit else { return s }
        let p = String(s.prefix(limit))
        guard let sp = p.lastIndex(of: " ") else { return p }
        return String(p[..<sp]).trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-"))
    }

    /// Titolo YouTube: deve parlare di quello che dice il video, altrimenti si ricava dall'argomento o dal gancio.
    static func youtubeTitle(_ raw: String, lines: [String], topic: String, limit: Int = 70) -> String {
        let row = raw.split(whereSeparator: { $0.isNewline }).first.map(String.init) ?? ""
        var s = replace(#"\s*#\w+"#, in: row, with: "")
        s = withoutSymbols(replace(#"\s+"#, in: s, with: " ")).trimmingCharacters(in: CharacterSet(charactersIn: " .\"\u{201C}\u{201D}*"))
        let c = content(s), src = content(topic + " " + lines.joined(separator: " "))
        let hits = c.filter { w in src.contains { sameWord(w, $0) } }.count
        let ok = !c.isEmpty && hits * 2 >= c.count && !wrongScript(s) && !(isExample(s) && !overlap(s, topic)) && words(s).count >= 2
        if !ok {
            if words(topic).count >= 4 && content(topic).count >= 2 && topic.count <= limit { s = topic }
            else {
                s = lines.first.flatMap { splitSentences($0).first } ?? topic
                while s.hasSuffix(".") { s.removeLast() }
            }
        }
        return cut(s, limit)
    }

    /// Un invito vero: il verbo all'imperativo e, quando il verbo e' comune (segui, follow), anche quello che si segue.
    /// "Se segui questa regola", "il seguito", "things like this" non sono inviti.
    static let callToAction = #"\biscriviti\b|\biscrivetevi\b"#
        + #"|(?<!\bse )(?<!\bche )(?<!\bnon )(?<!\btu )(?<!\bquando )(?<!\bmentre )\b(?:segui|seguici|seguimi|seguiteci)\b(?=\s+(?:il (?:nostro |mio )?canale|questo canale|la pagina|il profilo|per (?:altr|scopr|non perd|sapern|nuov|vedere|restare|rimanere|piu|più|ogni))|\s*[.!]|\s*$)"#
        + #"|\blascia un like\b|\bsubscribe\b|(?<!\byou )(?<!\bto )(?<!\bthat )\bfollow\b(?=\s+(?:us|me|the channel|this channel|for|along)\b|\s*[.!]|\s*$)"#
        + #"|\bsuscr[ií]b(?:ete|anse|ite)\b|\babonne-toi\b|\babonnez-vous\b|\babonniere?\b|\babonniert\b|\binscreva(?:-se|m-se)?\b"#
    private static let leading: Set<String> = ["e", "ed", "ma", "o", "ecco", "poi", "quindi", "cosi", "adesso", "ora", "pero", "che", "se"]

    /// Titolo a schermo: ogni parola importante deve venire dalla frase detta (o da `extra`), altrimenti si ricava dalla frase.
    static func screenTitle(_ raw: String, line: String, extra: String = "") -> String {
        var s = replace(#"\s+"#, in: raw, with: " ").trimmingCharacters(in: CharacterSet(charactersIn: " .,;:\"\u{201C}\u{201D}*#"))
        if s.isEmpty { return "" }
        var ws = s.split(separator: " ").map(String.init)
        while ws.count > 1, let w = ws.first, leading.contains(fold(w).trimmingCharacters(in: CharacterSet(charactersIn: "',"))) { ws.removeFirst() }
        s = ws.prefix(6).joined(separator: " ")
        if !content(s).isEmpty && !wrongScript(s) && allFrom(s, line + " " + extra) { return capitalized(s) }
        return keyPhrase(line)
    }

    private static let articles: Set<String> = ["il", "lo", "la", "i", "gli", "le", "un", "uno", "una", "the", "a", "an"]
    private static let links: Set<String> = ["di", "del", "della", "dei", "delle", "degli", "dello"]
    private static let apostrophes = CharacterSet(charactersIn: "'\u{2019}")

    /// La parte piu' significativa della frase: poche parole di fila, mai con parole vuote ai bordi. "" se non c'e' niente di buono.
    static func keyPhrase(_ line: String) -> String {
        var best = "", bestScore = 0.0
        for clause in line.split(whereSeparator: { ",.;:!?…()\"\u{201C}\u{201D}".contains($0) }) {
            let ws = spoken(String(clause))
            for a in ws.indices {
                for n in 1...4 where a + n <= ws.count {
                    let win = Array(ws[a..<(a + n)])
                    let f = win.map { fold($0).trimmingCharacters(in: apostrophes) }
                    if weak(f[0], first: true) || weak(f[n - 1], first: false) { continue }
                    let k = f.flatMap { content($0) }
                    if k.isEmpty { continue }
                    var score = Double(min(3, k.count)) - 0.3 * Double(n)
                    for w in k.prefix(3) { score += 0.05 * Double(min(w.count, 9)) }
                    if k.contains(where: { $0.allSatisfy { $0.isNumber } }) { score += 1.2 }
                    if f.dropFirst().dropLast().contains(where: { links.contains($0) }) { score += 0.6 }
                    if win.reduce(n, { $0 + $1.count }) > 28 { score -= 1.5 }
                    if score > bestScore + 1e-9 {
                        let article = a > 0 && articles.contains(fold(ws[a - 1]))
                        best = (article ? [ws[a - 1]] + win : win).joined(separator: " ")
                        bestScore = score
                    }
                }
            }
        }
        return bestScore >= 1 ? capitalized(best) : ""
    }
    private static func weak(_ w: String, first: Bool) -> Bool {
        if !content(w).isEmpty { return false }
        return !(first && (w.hasPrefix("l'") || w.hasPrefix("l\u{2019}") || w.hasPrefix("un'") || w.hasPrefix("dell'")))
    }

    // MARK: - Accettazione

    /// Solo i paragrafi veri: senza etichette, doppioni e pezzi dell'esempio.
    static func tidyDescription(_ raw: String, topic: String) -> String {
        var out: [String] = []
        for piece in raw.split(whereSeparator: { $0.isNewline }) {
            let p = replace(#"\s+"#, in: String(piece), with: " ").trimmingCharacters(in: .whitespaces)
            if p.isEmpty { continue }
            if find(#"^[\s#*]*(titolo|title|tags?|lines|frasi|righe|testo|copione)\s*:"#, in: p) != nil { break }
            let body = replace(#"(?:\s*#[\w]+)+\s*$"#, in: p, with: "")
            let copied = !overlap(p, topic) && splitSentences(body).contains { isExample($0) }
            if wrongScript(p) || copied || out.contains(where: { similar($0, p) }) { continue }
            out.append(p)
        }
        return out.prefix(4).joined(separator: " ")
    }

    /// Copione completo e controllato, oppure nil. `problems` = difetti non gravi (il Critico li corregge).
    static func accept(_ draft: Draft?, topic: String, minimum: Int = 4, long: Bool = false) -> (script: Draft, problems: [String])? {
        guard var d = draft, !copiesExample(d.lines, title: d.title, topic: topic) else { return nil }
        d.lines = d.lines.filter { overlap($0, topic) || !isExample($0) }
        guard !d.lines.isEmpty else { return nil }
        if !long { RuleBook.fixHook(&d.lines) }
        guard d.lines.count >= minimum else { return nil }
        d.title = youtubeTitle(d.title, lines: d.lines, topic: topic)
        var tags: [String] = []
        for t in d.tags + content(topic) {
            let x = t.trimmingCharacters(in: .whitespacesAndNewlines)
            if x.isEmpty || x.count > 40 || wrongScript(x) || tags.contains(where: { fold($0) == fold(x) }) { continue }
            tags.append(x)
        }
        d.tags = Array(tags.prefix(12))
        d.description = tidyDescription(d.description, topic: topic)
        if words(d.description).count < 4 {
            d.description = d.lines.prefix(2).joined(separator: " ") + d.tags.prefix(3).map { " #" + words($0).joined() }.joined()
        }
        return (d, RuleBook.hookProblems(lines: d.lines, title: d.title, topic: topic, long: long))
    }
}

/// Un messaggio che chiede un video, diviso in quello di cui il video parla e in come lo si vuole: "Fammi uno short su come vola un aereo. Fai vedere le ali, e parti con una domanda."
/// Sta qui perche' lo usano sia la chat senza modello (ChatBrain) sia chi legge le richieste (Indicazioni).
enum RichiestaDetta {
    struct Letta: Equatable {
        /// La frase che chiede il video, senza le istruzioni attaccate. Se non se ne riconosce nessuna e' il messaggio com'era.
        var ordine: String
        var argomento: String?
        /// Tutto il resto, con le parole di chi ha scritto.
        var richieste: [String]
        /// C'e' davvero una frase che ordina un video.
        var video = false
    }

    // MARK: frasi

    /// I tratti fra virgolette: li' dentro un punto o un "fermati" sono parole da dire, non istruzioni.
    private static func citati(_ s: String) -> [Range<String.Index>] {
        guard let re = try? NSRegularExpression(pattern: "\"[^\"\\n]{1,400}\"|\u{201C}[^\u{201D}\\n]{1,400}\u{201D}|«[^»\\n]{1,400}»") else { return [] }
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s) }
    }
    private static let sigle: Set<String> = Set("dr dott prof ing avv sig geom arch vs ecc etc es art n nr num ca cfr pag st ss jr sr mr mrs gen col cap on mons d.ssa dott.ssa sig.ra a.c d.c c.d s.p.a".split(separator: " ").map(String.init))
    /// Il messaggio frase per frase. "S. Pietro", "U.S.A.", "3.5" e "vs." non finiscono una frase, a meno che dopo cominci un'istruzione.
    static func frasi(_ s: String) -> [String] {
        let dentro = citati(s)
        var out: [String] = [], da = s.startIndex, i = s.startIndex
        func chiudi(_ fino: String.Index) { let f = s[da..<fino].trimmingCharacters(in: .whitespacesAndNewlines); if f.contains(where: { $0.isLetter || $0.isNumber }) { out.append(f) }; da = fino }
        while i < s.endIndex {
            let c = s[i], poi = s.index(after: i)
            if let q = dentro.first(where: { $0.contains(i) }) {
                i = q.upperBound
                // "... «ciao.» Fai vedere": il punto sta prima della virgoletta che chiude
                if i < s.endIndex, let u = s[q].dropLast().last, ".!?…".contains(u), istruzione(String(s[i...])) { chiudi(i) }
                continue
            }
            if c.isNewline { chiudi(i); i = poi; continue }
            guard ".!?…;".contains(c) else { i = poi; continue }
            // "?!" e "..." sono un segno solo
            if poi < s.endIndex, ".!?…;".contains(s[poi]) { i = poi; continue }
            let resto = s[poi...], spazio = resto.first.map(\.isWhitespace) ?? true
            var fine = spazio || "?!".contains(c)
            if c == ".", let p = s[da..<i].split(whereSeparator: \.isWhitespace).last {
                let w = ScriptParser.fold(String(p)).trimmingCharacters(in: CharacterSet(charactersIn: "(\"«\u{201C}'"))
                if w.count == 1 && w.first!.isLetter || sigle.contains(w) || w.contains(".") && w.split(separator: ".").allSatisfy({ $0.count == 1 }) { fine = false }
            }
            if !fine, c != ";", resto.first(where: { !$0.isWhitespace })?.isLetter == true, istruzione(String(resto)) { fine = true }
            if fine { chiudi(poi) }
            i = poi
        }
        chiudi(s.endIndex)
        return out
    }

    // MARK: istruzioni

    private static let spinta = #"(?:(?:e|ma|poi|infine|inoltre|anche|ok|allora|prima|dopo|alla fine|all'inizio|all'inizio di tutto|mi raccomando|per favore|per piacere|magari|possibilmente|se (?:puoi|riesci))[ ,:]+)*"#
    /// Come si comincia un'istruzione dove lo si puo' capire dalle parole: in testa a una frase o dopo una virgola.
    private static let comandi = [
        #"fai (?:vedere|capire|sentire|notare|parlare|in modo|attenzione|un esempio|degli esempi|una domanda|una pausa|delle pause)"#, #"(?:fammi|facci|fagli)"#, #"mostra(?:mi|ci|lo|la|li|le)?"#, #"si (?:deve|devono) vedere"#, #"(?:vorrei|voglio|mi piacerebbe|mi serve|mi raccomando)"#,
        #"(?:parti|inizia|comincia|apri|chiudi|finisci|termina|concludi) (?:con|da|dal|dalla|dai|dalle|dall'|col|subito|piano|dicendo|chiedendo|facendo|spiegando|mostrando|raccontando|il (?:discorso|video|racconto)|lo (?:short|spiegone)|la spiegazione|quando|senza|in)"#,
        #"spiega(?:mi|lo|la|li|le|melo|ci)?"#, #"racconta(?:mi|lo|la|li|le|melo|ci)?"#, #"usa (?!e\b|contro\b|vs\b)"#, #"utilizza"#, #"metti(?:ci|mi|lo|la)?"#, #"aggiungi(?:ci|mi)?"#, #"inserisci"#, #"includi"#, #"evita"#, #"tieni(?:lo|la|ti)?"#, #"mantieni"#, #"rendi(?:lo|la)?"#, #"(?:fallo|falla|falli|falle|fammelo|fammela)"#,
        #"dev'essere"#, #"(?:deve|devono|dovrebbe|puo'?|può) (?:durare|essere|finire|iniziare|partire|cominciare|vedersi|capirsi|sembrare)"#, #"(?:che )?(?:duri|dura) (?:\d|circa|un|mezzo|al|massimo|meno|piu)"#, #"(?:anche|pure) se (?:dura|viene|vien|e'?|ci (?:vuole|metti)|diventa|supera)"#, #"non importa"#, #"(?:va|andrebbe) bene (?:se|anche)"#, #"(?:chiedi|invita|ricorda) (?:(?:loro|gli|a|al|agli|chi) (?:\w+ ){0,3}?)?(?:di |a )?(?:iscriver\w+|lasciare|mettere|commentare|seguir\w+|scriver\w+)"#,
        #"(?:vai|procedi|segui)(?: \w+)? (?:con|per|un|piano|passo|calma|avanti|l'ordine)"#, #"ricorda(?:ti)? (?:di|che)"#, #"assicurati"#, #"cerca di"#, #"dimmi"#, #"di'"#, #"scrivi"#, #"ripeti"#, #"cita"#, #"concentrati"#, #"scegli"#, #"lascia (?:che|perdere|stare|parlare|un|una|spazio|qualche)"#, #"(?:disegna|illustra|inquadra|anima|evidenzia|sottolinea)(?:mi)?"#,
        #"non (?!\w+mente\b)(?:\w+(?:are|ere|ire|arti|erti|irti|arlo|arla|erlo|irlo)|voglio|vorrei|serve|importa)"#, #"senza (?:fretta|correre|saltare|tagliare|giri di|troppi?e?|usare|parlare|dire|fare|paroloni|annoiare|musica|voce)"#, #"niente (?:musica|voce|paroloni|introduzion\w+|preamboli|fretta|giri|saluti|sigla|politica|battute|parole|numeri|termini)"#,
        #"con (?:calma|ironia|parole|esempi|immagini|figure|disegni|animazioni|molt[ie]|tant[ie]|un (?:tono|finale|esempio|linguaggio|ritmo|inizio)|una (?:domanda|frase|battuta))"#, #"in modo (?:semplice|chiaro|che)"#, #"(?:un|una) (?:passaggio|passo|cosa) (?:alla|per) volta"#, #"passo (?:per|dopo) passo"#, #"(?:al )?massimo \d"#, #"pubblica(?:lo|la)?"#, #"carica(?:lo|la)"#, #"programma(?:lo|la)"#
    ].joined(separator: "|")
    /// Quelle che restano istruzioni anche senza una virgola davanti, o dentro un "se corri e finisci il fiato".
    private static let sicuri = #"fai (?:vedere|capire|sentire|notare)|fammi (?:vedere|capire|sentire)|facci (?:vedere|capire)|mostra(?:mi|ci)|mostra (?:bene|anche|come)|parti (?:con una|con un|con la|dalla|dal)|(?:spiega|racconta)(?:mi|lo|la|melo|ci)|spiega (?:bene|tutto|ogni|un pass\w+)|(?:fallo|falla|fammelo|rendilo|rendila)|mi raccomando|(?:anche|pure) se dura|voglio che|vorrei che|finisci (?:il discorso|con)|chiudi con|concludi con|inserisci|metti(?:ci|mi)|aggiungici|non saltare|pubblicalo|caricalo|(?:alla fine )?(?:chiedi|invita|ricorda) (?:(?:loro|gli|a|al|agli|chi) (?:\w+ ){0,3}?)?(?:di |a )?(?:iscriver\w+|lasciare un|mettere (?:un |mi )?(?:like|mi piace)|mettere mi piace|commentare|seguir(?:e|ci|mi))"#
    private static func piega(_ s: String) -> String { ScriptParser.fold(s.replacingOccurrences(of: "\u{2019}", with: "'")) }
    static func istruzione(_ frase: String) -> Bool { piega(String(frase.prefix(160))).range(of: #"^[\s"«(\[\-–—•*]*"# + spinta + "(?:" + comandi + #")(?![a-z0-9])"#, options: .regularExpression) != nil }

    /// "come vola un aereo, fai vedere le ali e parti con una domanda" -> l'argomento e il resto.
    static func stacca(_ s: String) -> (prima: String, dopo: String?) {
        let q = citati(s), t = ScriptParser.foldSame(s.replacingOccurrences(of: "\u{2019}", with: "'"))
        guard t.count == s.count else { return (s, nil) }
        // "cosa succede se corri, finisci il fiato e cadi": i verbi col tu sono suoi
        func trova(_ p: String) -> (String.Index, String.Index)? {
            guard let re = try? NSRegularExpression(pattern: p) else { return nil }
            for m in re.matches(in: t, range: NSRange(t.startIndex..., in: t)) {
                guard let r = Range(m.range, in: t) else { continue }
                let a = s.index(s.startIndex, offsetBy: t.distance(from: t.startIndex, to: r.lowerBound)), b = s.index(s.startIndex, offsetBy: t.distance(from: t.startIndex, to: r.upperBound))
                if !q.contains(where: { $0.contains(a) }), !ScriptParser.content(String(s[..<a])).isEmpty { return (a, b) }
            }
            return nil
        }
        let segno = #"(?:\s*[,;:(–—]\s*|\s+-\s+)"#, lega = #"\s+(?:e poi|e|ma|poi)\s+"#
        let conIlTu = t.range(of: #"\b(?:se|quando|mentre)\b"#, options: .regularExpression) != nil
        let a = trova(segno + spinta + "(?=(?:" + (conIlTu ? sicuri : comandi) + ")(?![a-z0-9]))"), b = trova("(?:" + lega + ")(?=(?:" + sicuri + ")(?![a-z0-9]))")
        guard let (x, y) = [a, b].compactMap({ $0 }).min(by: { $0.0 < $1.0 }) else { return (s, nil) }
        return (String(s[..<x]), String(s[y...]))
    }

    // MARK: ordine, argomento, richieste

    private static let cosa = #"(?:video|shorts?|puntata|filmato|clip|reel|corto)"#
    private static let fare = #"\b(?:fai|fare|fammi|fammene|facciamo|farmi|faresti|fate|faccia|crea|creami|creare|creiamo|prepara|preparami|preparare|prepariamo|genera|generami|generare|realizza|realizzami|realizzare|rifammi|voglio|vorrei|dammi|mi serve|ci serve|programma|metti|aggiungi)\b"#
    /// Chiede un video che non c'e' ancora: "fammi uno short", "vorrei un altro video", "un video su...". "Metti il video sui gatti su youtube" parla di uno che c'e' gia'.
    static func nuovo(_ f: String) -> Bool {
        let crea = #"\b(?:fai|fare|fammi|fammene|facciamo|farmi|faresti|fate|faccia|crea|creami|creare|creiamo|prepara|preparami|preparare|prepariamo|genera|generami|generare|realizza|realizzami|realizzare|rifammi|voglio|vorrei|dammi|mi serve|ci serve)\b"#, uno = #"(?:un|uno|una) (?:\w+ ){0,3}?"#
        return piega(f).range(of: crea + #"[^.?!\n]{0,30}?\b"# + uno + cosa + #"\b|^[\s"«(\-]*"# + spinta + "(?:" + uno + ")?" + cosa + #"\b|\bin un[oa]? (?:\w+ )?"# + cosa + #"\b"#, options: .regularExpression) != nil
    }
    /// "..., poi pubblicalo domani alle 18": non e' argomento e non e' per chi scrive. Il messaggio senza, e il quando ("" = non l'ha detto).
    static func senzaUscita(_ s: String) -> (resto: String, quando: String?) {
        let p = #"(?i)(?<!\bnon)(?<!\bmai)(?<!\bsenza)(?:[\s,;:.!]+(?:(?:e|ed|poi|dopo|infine|alla fine|(?:quando|appena) (?:e'|è) (?:pronto|finito|fatto))[\s,]+)*)\b(?:(?:pubblical|carical|programmal)[oa]|(?:mettil|mandal)[oa] (?:su youtube|online))\b(?![^.;!?\n]*\b(?:facebook|instagram|tiktok|twitter|telegram|whatsapp|blog)\b)([^;!?\n"]*?)(?=\s+(?:e|ma|con|senza)\s+(?!mezz|un quarto|tre quarti|\d|dieci|venti|trenta|quaranta|cinquanta)|[.,;!?\n"](?!\d)|$)"#
        guard let re = try? NSRegularExpression(pattern: p), let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range, in: s), let g = Range(m.range(at: 1), in: s), !citati(s).contains(where: { $0.contains(r.lowerBound) }) else { return (s, nil) }
        let q = ScriptParser.replace(#"(?i)^\s*(?:su youtube|online)\b|^\s*(?:per|quando (?:e'|è) (?:pronto|finito))\s"#, in: String(s[g]), with: "")
        return (String(s[..<r.lowerBound]) + String(s[r.upperBound...]), q.trimmingCharacters(in: .whitespaces))
    }
    /// "Finisci con una domanda per i commenti", "chiedi di iscriversi": sono frasi fisse dopo la risposta, le mette l'app come fa con le regole. "Una domanda sul loro carattere" no: quella la pensa chi scrive.
    enum Chiusura: CaseIterable { case domanda, commenti, like, iscriviti }
    static func chiusure(_ r: String) -> Set<Chiusura> {
        let t = piega(r)
        func c(_ p: String) -> Bool { t.range(of: p, options: .regularExpression) != nil }
        guard ScriptParser.words(t).count <= 16 else { return [] }
        let testa = #"^[\s"«(]*"# + spinta, commenti = #"(?:per i|nei|sotto i|ai|a|per far) comment\w+"#
        if c(testa + #"(?:finisci|chiudi|termina|concludi|fai|metti|aggiungi)\b(?: (?:il |lo )?(?:video|short|discorso))?(?: sempre)?(?: con)? una (?:bella )?domanda(?: finale| alla fine)?(?: (?:"# + commenti + #"|al pubblico|a chi guarda|agli spettatori|alla fine))*\W*$"#), c(#"\b(?:finisci|chiudi|termina|concludi|fine|finale|comment\w+)\b"#) { return c(#"\bcomment"#) ? [.commenti] : [.domanda] }
        guard c(testa + #"(?:chiedi|chiedere|invita|invitare|ricorda|ricordagli|di') (?!.*\?)"#) else { return [] }
        var v: Set<Chiusura> = []
        if c(#"\b(?:iscriv\w+|iscrizion\w+|segui(?:re|rci|rmi)?|seguan\w+)\b"#) { v.insert(.iscriviti) }
        if c(#"\blike\b|\bmi piace\b"#) { v.insert(.like) }
        if c(#"\b(?:commentare|commento|(?:nei|sotto i) commenti)\b"#) { v.insert(.commenti) }
        return v
    }
    /// La frase chiede un video, non dice com'e' fatto ("chiudi lo short con una frase sul mare").
    static func ordina(_ f: String) -> Bool {
        let t = piega(f)
        func c(_ p: String) -> Bool { t.range(of: p, options: .regularExpression) != nil }
        if c(#"^[\s"«(\-]*"# + spinta + #"(?:fai|fammi|facci) (?:vedere|capire|sentire)|^[\s"«(\-]*"# + spinta + #"(?:voglio|vorrei) che\b|\b(?:nel|nello|dentro (?:il|lo)|del|dello) "# + cosa + #"\b"#) { return false }
        return c(fare + #"[^.?!\n]{0,45}?\b"# + cosa + #"\b"#) || c(#"^[\s"«(\-]*"# + spinta + #"(?:(?:un|uno|una) )?(?:(?:altr|nuov|bel)\w* )?"# + cosa + #"\b(?! (?:deve|e'?|dura|finisce|inizia|parte))"#) || c(#"\bin un[oa]? (?:\w+ )?"# + cosa + #"\b"#)
    }
    private static let chiave = #"\b(?:video|shorts?|puntata|idea|lungo|corto|serie|rubrica|filmato|clip|reel)\b[^,;]{0,40}?\s(sull'|sullo |sulla |sulle |sugli |sui |sul |su |riguardo (?:a |al |alla )?|che (?:spieg|parl|raccont|mostr)(?:a|hi|i|asse|ino) (?:di |del |della |dei |delle |dell')?|(?:dove|in cui) (?:mi |ci )?spieghi |per (?:spiegare|capire|raccontare) |che risponda? (?:a |alla domanda )|di come |dedicat[oa] a )(.+)$"#
    private static let interroga = #"(?:come|perche'?|perché|cosa|che cosa|che succede|chi|quanto|quanta|quanti|quante|quando|dove|quale|quali|a cosa serve|è vero che|e' vero che)\b"#
    /// Dove sta l'argomento dentro la frase che chiede il video.
    private static func dentro(_ f: String) -> (chiave: String, testo: Range<String.Index>)? {
        for (p, k, g) in [(chiave, 1, 2), (#"\b(?:in|con)\s+un[oa]?\s+(?:\w+\s+)?(?:video|shorts?)(?:\s+\w+)?[,:]?\s+("# + interroga + #".+)$"#, 0, 1), (#"^(?!.*\b(?:testo|copione|cos[iì])\b[^:]*:)[^:]*\b(?:video|shorts?|puntata)\b[^:.,;]{0,30}:\s*(.+)$"#, 0, 1), (#"\b(?:video|shorts?)\s+("# + interroga + #"\s.{6,})$"#, 0, 1)] {
            guard let re = try? NSRegularExpression(pattern: p, options: [.caseInsensitive, .dotMatchesLineSeparators]), let m = re.firstMatch(in: f, range: NSRange(f.startIndex..., in: f)), let r = Range(m.range(at: g), in: f) else { continue }
            if k == 0, istruzione(String(f[r])) || String(f[r]).range(of: #"(?i)^come (?:quell|quest|il |la |lo |l'ultimo)[^?]*$"#, options: .regularExpression) != nil && !p.contains(":\\s*(.+)") { continue }
            return (k == 0 ? "" : Range(m.range(at: k), in: f).map { f[$0].lowercased() } ?? "", r)
        }
        return nil
    }
    private static let cortesia = #"^\W*(?:ok(?:ay)?|va bene|grazie(?: mille)?|per favore|per piacere|ciao|buon\w+|perfetto|d'accordo|(?:me lo |lo )?puoi(?: farlo| fare)?|ce la fai|ci riesci|si puo'?(?: fare)?|fammi sapere|dai|forza|hai capito|tutto chiaro)(?:\W+(?:grazie|per favore))?\W*$"#
    /// Una richiesta da tenere: senza il segno che la lega a quella di prima, corta quanto basta.
    static func ripulita(_ s: String) -> String? {
        var t = ScriptParser.replace(#"^(?:[\s,;:.\-–—•*(]|(?:e|ma|poi)\b\s)+|[\s,;:.\-–—(]+$"#, in: s.trimmingCharacters(in: .whitespacesAndNewlines), with: "")
        if t.hasSuffix(")"), !t.contains("(") { t.removeLast() }
        t = ScriptParser.replace(#"\s+"#, in: t, with: " ")
        guard t.count >= 5, ScriptParser.words(t).count >= 2, piega(t).range(of: cortesia, options: .regularExpression) == nil else { return nil }
        if t.count > 220 { t = t.prefix(220).split(separator: " ").dropLast().joined(separator: " ") }
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    /// "uno short sulla luna per favore", "... grazie mille": chi chiede con gentilezza non cambia l'argomento. Resta quando se ne parla ("perche' si dice grazie", "le Tre Grazie") o quando va detta ("chiudi con grazie").
    static func senzaCortesia(_ s: String) -> String {
        guard let re = try? NSRegularExpression(pattern: #"(?i)(?:[\s,;:.!]+(?:per ?favore|per piacere|per cortesia|grazie(?: (?:mille|tante|infinite|in anticipo))?))+[\s.,;!]*(\?*)\s*$"#),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range, in: s), let q = Range(m.range(at: 1), in: s) else { return s }
        let prima = String(s[..<r.lowerBound]), t = piega(prima)
        let parlaDiQuello = #"\b(?:dire|dir[ei]|dic\w+|detto|parol\w+|termin[ei]|espression\w+|formula|scriv\w+|signific\w+|chied\w+|rispond\w+|con|dicendo|tra|fra|e|o|di|del|dell[ae]|dei|a|al|all[ae]|nell[ae]|sull[ae]|su|il|la|le|un|una|i|tre|quest[ae]|molte|tante)\W*$|\b(?:chiudi|finisci|termina|concludi|apri|inizia|comincia)\s+(?:sempre\s+)?(?:con|dicendo)\b[^.?!\n]*$|\b(?:di'|la frase)\s[^.?!\n]*$"#
        guard !ScriptParser.content(prima).isEmpty, t.range(of: parlaDiQuello, options: .regularExpression) == nil else { return s }
        return prima + s[q]
    }

    static func dividi(_ messaggio: String) -> Letta {
        let messaggio = senzaCortesia(senzaUscita(senzaCortesia(messaggio)).resto)
        let F = frasi(messaggio.replacingOccurrences(of: "\u{2019}", with: "'")).map(senzaCortesia)
        func stacca(_ f: String) -> (String, String?) { let (a, b) = Self.stacca(f); return (senzaCortesia(a), b) }
        guard let primo = F.first else { return .init(ordine: messaggio, argomento: nil, richieste: []) }
        let ordini = F.indices.filter { ordina(F[$0]) }, k = ordini.first { dentro(F[$0]) != nil } ?? ordini.first ?? F.indices.first { dentro(F[$0]) != nil && !istruzione(F[$0]) }
        // nessun ordine: un argomento scritto e basta, con le sue istruzioni
        guard let k else {
            let i = F.firstIndex { !istruzione($0) } ?? 0, (a, b) = i == 0 && F.count == 1 && istruzione(primo) ? (primo, nil) : stacca(F[i])
            let altre = F.indices.filter { $0 != i }.map { F[$0] }
            return .init(ordine: altre.isEmpty && b == nil ? messaggio : a, argomento: nil, richieste: (([b].compactMap { $0 }) + altre).compactMap(ripulita))
        }
        var ordine = F[k], argomento: String?, preso: Int?, richieste: [String] = []
        if let d = dentro(ordine) {
            let (a, b) = stacca(String(ordine[d.testo]))
            if let b { richieste.append(b) }
            let testa = String(ordine[..<d.testo.lowerBound])
            argomento = (d.chiave.hasPrefix("di come") ? "Come " : d.chiave == "sull'" ? "L'" : "") + a
            ordine = testa + a
        } else {
            let (a, b) = stacca(ordine)
            if let b { richieste.append(b) }
            ordine = a
            // "Fammi uno short. Come fanno gli aerei a volare?": l'argomento sta nella frase accanto
            let accanto = Array(F.indices.dropFirst(k + 1)) + Array(F.indices.prefix(k).reversed())
            func domanda(_ f: String) -> Bool { f.range(of: "(?i)^(?:e |ma )?" + interroga, options: .regularExpression) != nil }
            preso = accanto.first { F[$0].range(of: #"(?i)^(?:l')?(?:argomento|tema|domanda|titolo)\s*(?:è|e')?\s*:?\s"#, options: .regularExpression) != nil } ?? accanto.first { domanda(F[$0]) && !istruzione(F[$0]) }
            if let p = preso {
                let (x, y) = stacca(ScriptParser.replace(#"^(?:l')?(?:argomento|tema|domanda|titolo)\s*(?:è|e')?\s*:?\s+"#, in: F[p], with: ""))
                argomento = x; if let y { richieste.append(y) }
            }
        }
        let prima = F.indices.filter { $0 < k && $0 != preso }.map { F[$0] }, dopo = F.indices.filter { $0 > k && $0 != preso }.map { F[$0] }
        richieste = (prima + richieste + dopo).compactMap(ripulita)
        argomento = argomento.map { $0.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,;:!\"\u{201C}\u{201D}«»"))) }.flatMap { $0.count >= 3 ? $0.prefix(1).uppercased() + $0.dropFirst() : nil }
        return .init(ordine: F.count == 1 && richieste.isEmpty ? messaggio : ordine, argomento: argomento, richieste: richieste, video: ordini.contains(k))
    }

    /// Un argomento gia' scelto (dal modello, dal piano, da un messaggio salvato) senza le istruzioni che gli sono rimaste attaccate.
    static func soloArgomento(_ s: String) -> String {
        let s = senzaCortesia(senzaUscita(s).resto)
        let F = frasi(s), buone = F.filter { !istruzione($0) }
        guard let ultima = buone.last else { return s }
        let (a, b) = stacca(ultima)
        guard b != nil || buone.count < F.count else { return s }
        return (buone.dropLast() + [a]).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " .,;:(\n"))
    }
}
