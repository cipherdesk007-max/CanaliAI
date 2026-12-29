import Foundation

/// Dal testo scritto al testo da leggere: numeri, date, orari, valute, percentuali, unita', abbreviazioni, sigle,
/// parole inglesi. Ogni parola scritta (divisa dagli spazi, come nei sottotitoli) resta una voce a se': cosi' i tempi
/// tornano sulle parole originali. Un testo gia' "da leggere" passa senza cambiare.
/// Copia in Python, con le prove: tools/voce/normalizzatore.py e test_voce.py. Se cambi una, cambia anche l'altra.
enum ItalianTextNormalizer {
    struct Token: Hashable {
        /// Posizione della parola nel testo di partenza, in unita' UTF-16.
        var utf16Offset: Int
        var raw: String
        /// Come si legge, con la punteggiatura che guida la voce; vuoto = non si legge (emoji, trattino, "€" gia' detto con la cifra).
        var spoken: String = ""
    }

    static func tokens(_ text: String) -> [Token] {
        var toks = split(text)
        let clean = toks.map { cleaned($0.raw) }
        var skip = Set<Int>()

        // virgola sulla parola letta prima (per incisi e trattini)
        func comma(before i: Int) {
            guard let k = toks[..<i].lastIndex(where: { !$0.spoken.isEmpty }), let c = toks[k].spoken.last, !end.contains(c) else { return }
            toks[k].spoken += ","
        }

        for i in toks.indices where !skip.contains(i) {
            let s = clean[i]
            let prev = i > 0 ? clean[i - 1] : ""
            let nxt = i + 1 < toks.count ? clean[i + 1] : ""
            if s.isEmpty { continue }
            if ["<breath>", "<laugh>", "<sigh>"].contains(s.lowercased()) { toks[i].spoken = s.lowercased(); continue }
            if s.allSatisfy({ "-–—".contains($0) }) { comma(before: i); continue }

            // punteggiatura ai lati
            let ch = Array(s)
            var a = 0, b = ch.count, closed = false
            var tail = ""
            while a < b, open.contains(ch[a]) { a += 1 }
            while b > a, end.contains(ch[b - 1]) || close.contains(ch[b - 1]) {
                let c = ch[b - 1]
                if c == "'", accents[String(ch[a..<b]).lowercased()] != nil || (b - a > 1 && ch[b - 2].isLetter) { break }
                if end.contains(c) { tail = String(c) + tail } else if ")]}".contains(c) { closed = true }
                b -= 1
            }
            var body = String(ch[a..<b])
            if !body.contains(where: { $0.isLetter || $0.isNumber }), symbols[body] == nil, !isCurrency(body), body != "%", body != "‰" {
                // punteggiatura staccata: "ciao !"
                if let t = tail.last, let k = toks[..<i].lastIndex(where: { !$0.spoken.isEmpty }) {
                    toks[k].spoken = trimEnd(toks[k].spoken, end) + String(t)
                }
                continue
            }
            if "([{".contains(ch[0]) { comma(before: i) }
            if body.contains("—"), body.first != "—" { body = body.replacingOccurrences(of: "—", with: ", ") }
            else { body = body.trimmingCharacters(in: CharacterSet(charactersIn: "—")) }

            var spoken: String?
            let key = body.lowercased()
            let nextWord = String(nxt.drop { open.contains($0) })
            let nextDigit = nextWord.first.map(isDigit) ?? false

            // abbreviazioni col punto
            if (tail.hasPrefix(".") && !tail.hasPrefix("..") && abbreviations[key] != nil) || abbreviationsNoDot.contains(key) || (key == "max" && nextDigit) {
                var ok = true
                if abbreviationsBeforeNumber.contains(key), !nextDigit { ok = false }
                if monthAbbreviations.contains(key), !isNumeric(prev) { ok = false }
                if key == "min", isNumeric(prev) { ok = false }
                if ok, let v = abbreviations[key] {
                    spoken = v
                    // il punto dell'abbreviazione chiude la frase solo se dopo c'e' una maiuscola (o niente)
                    if tail == ".", !nxt.isEmpty, titles.contains(key) || !(nextWord.first.map(isUpper) ?? false) { tail = "" }
                }
            }
            // "4,99 euro", "€ 20", "XX secolo"
            if spoken == nil {
                let nb = trimEnd(nxt, end + close)
                let nt = nxt.dropFirst(nb.count).filter { end.contains($0) }
                let cur: String? = ["euro": "€", "dollari": "$", "sterline": "£"][nb.lowercased()] ?? (isCurrency(nb) ? nb : nil)
                if let x = parse(body), let cur, tail.isEmpty, (x.dec.count == 2 && x.mark == ",") || isCurrency(nb) {
                    spoken = money(x, cur); tail = String(nt); skip.insert(i + 1)
                } else if isCurrency(body), tail.isEmpty, let x = parse(nb) {
                    spoken = money(x, body); tail = String(nt); skip.insert(i + 1)
                } else if match("[IVXLC]+", body) != nil, ["secolo", "sec"].contains(nb.lowercased()) {
                    spoken = ordinal(roman(body))
                }
            }
            var out = spoken ?? core(body, prev, nxt)
            if out.isEmpty { continue }
            // "alle 1:00" -> "all' una"
            if i > 0, body.contains(":"), out.hasPrefix("una"), ["alle", "dalle", "delle", "le"].contains(toks[i - 1].spoken.lowercased()) {
                toks[i - 1].spoken = String(toks[i - 1].spoken.dropLast()) + "'"
            }
            if closed, tail.isEmpty { tail = "," }
            if tail.count > 1, let l = tail.last { tail = tail.contains("?") ? "?" : ("….,".contains(l) ? "…" : String(l)) }
            out += tail
            toks[i].spoken = out
        }
        return toks
    }

    // MARK: - Numeri

    /// Numeri in lettere fino a 999 miliardi; nil se fuori misura.
    static func cardinal(_ n: Int) -> String? {
        guard n >= 0, n < 1_000_000_000_000 else { return nil }
        var w: String
        if n < 1_000 {
            w = below1000(n)
        } else if n < 1_000_000 {
            let k = n / 1_000, r = n % 1_000
            w = k == 1 ? "mille" : cutUno(below1000(k)) + "mila"
            if r > 0 { w += below1000(r) }
        } else {
            let (div, one, many) = n < 1_000_000_000 ? (1_000_000, "un milione", "milioni") : (1_000_000_000, "un miliardo", "miliardi")
            let k = n / div, r = n % div
            w = k == 1 ? one : cutUno(cardinal(k) ?? "") + " " + many
            return r == 0 ? w : w + (r < 100 ? " e " : " ") + (cardinal(r) ?? "")
        }
        return n > 20 && w.hasSuffix("tre") ? String(w.dropLast()) + "é" : w
    }

    static func ordinal(_ n: Int, feminine: Bool = false) -> String? {
        guard n >= 1 else { return nil }
        var w: String
        if n <= 10 { w = ordinals[n] } else {
            guard let c = cardinal(n), !c.contains(" ") else { return nil }
            if c.hasSuffix("mila") { w = String(c.dropLast()) + "lesimo" }
            else if c.hasSuffix("mille") { w = c + "simo" }
            else if c.hasSuffix("tré") { w = String(c.dropLast()) + "eesimo" }
            else if c.hasSuffix("sei") { w = c + "esimo" }
            else { w = String(c.dropLast()) + "esimo" }
        }
        return feminine ? String(w.dropLast()) + "a" : w
    }

    private static func below1000(_ n: Int) -> String {
        if n < 20 { return units[n] }
        if n < 100 {
            let t = tens[n / 10], r = n % 10
            if r == 0 { return t }
            return (r == 1 || r == 8 ? String(t.dropLast()) : t) + units[r]
        }
        let h = n / 100, r = n % 100
        let c = (h == 1 ? "" : units[h]) + "cento"
        if r == 0 { return c }
        return (r == 8 || r / 10 == 8 ? String(c.dropLast()) : c) + below1000(r)
    }

    /// "ventuno" -> "ventun" (davanti a mila, milioni, euro).
    private static func cutUno(_ w: String) -> String {
        w.hasSuffix("uno") && w != "uno" ? String(w.dropLast()) : w.replacingOccurrences(of: "é", with: "e")
    }

    private struct Number { var n: Int; var dec: String; var mark: String }

    /// "1.234,5": il punto separa le migliaia solo se i gruppi sono di tre cifre, altrimenti e' un decimale.
    private static func parse(_ str: String) -> Number? {
        var s = str
        guard let f = s.first, let l = s.last, isDigit(f), isDigit(l), s.allSatisfy({ isDigit($0) || $0 == "." || $0 == "," }) else { return nil }
        var dec = "", mark = ""
        func parts(_ x: String, _ c: Character) -> [String] { x.split(separator: c, omittingEmptySubsequences: false).map(String.init) }
        if s.contains(",") {
            let a = parts(s, ",")
            if a.count != 2 {
                guard a.dropFirst().allSatisfy({ $0.count == 3 }), !s.contains("."), let n = Int(a.joined()) else { return nil }
                return Number(n: n, dec: "", mark: "")
            }
            s = a[0]; dec = a[1]; mark = ","
            if dec.contains(".") || dec.isEmpty { return nil }
        }
        let g = parts(s, ".")
        if g.count > 1 {
            if (1...3).contains(g[0].count), g[0] != "0", g.dropFirst().allSatisfy({ $0.count == 3 }) { s = g.joined() }
            else if g.count == 2, dec.isEmpty, !g[0].isEmpty, !g[1].isEmpty { s = g[0]; dec = g[1]; mark = "." }
            else { return nil }
        }
        guard s.count <= 12, let n = Int(s) else { return nil }
        return Number(n: n, dec: dec, mark: mark)
    }

    private static func digits(_ s: String) -> String { s.compactMap { $0.wholeNumberValue }.map { units[$0] }.joined(separator: " ") }

    private static func decimal(_ n: Int, _ dec: String, _ word: String) -> String? {
        guard let a = cardinal(n) else { return nil }
        if dec.isEmpty { return a }
        let zeros = dec.prefix { $0 == "0" }.count
        if zeros == dec.count { return "\(a) \(word) zero" }
        let rest = String(dec.dropFirst(zeros))
        let d = rest.count <= 3 ? (Int(rest).flatMap(cardinal) ?? "") : digits(rest)
        return "\(a) \(word) " + String(repeating: "zero ", count: zeros) + d
    }

    private static func isCurrency(_ s: String) -> Bool { currency[s] != nil }

    private static func money(_ x: Number, _ cur: String) -> String? {
        guard let (one, many, cents) = currency[cur] else { return nil }
        if x.dec.count == 1 || x.dec.count == 2, let d = Int(x.dec), d > 0 {
            guard let c = cardinal(d * (x.dec.count == 1 ? 10 : 1)) else { return nil }
            if x.n == 0 { return "\(c) \(cents)" }
            if x.n >= 1_000 || x.dec.count == 2 { return money(Number(n: x.n, dec: "", mark: ""), cur).map { $0 + " e " + c } }
            return decimal(x.n, x.dec, "virgola").map { $0 + " " + many }
        }
        if x.n == 1 { return (cur == "£" ? "una " : "un ") + one }
        guard let c = cardinal(x.n) else { return nil }
        let w = x.n % 100 != 1 || x.n > 100 ? cutUno(c) : c
        return w + (x.n >= 1_000_000 && x.n % 1_000_000 == 0 ? " di " : " ") + many
    }

    private static func measure(_ x: Number, _ unit: String) -> String? {
        guard let (one, many) = measures[unit] else { return nil }
        if x.n == 1, x.dec.isEmpty, unit != "%", unit != "‰" {
            if feminineUnits.contains(unit) { return (one.first.map { "aeiou".contains($0) } ?? false ? "un'" : "una ") + one }
            return "un " + one
        }
        return decimal(x.n, x.dec, "virgola").map { $0 + " " + many }
    }

    /// "10k", "1,5M".
    private static func scaled(_ num: String, _ k: String, money: String?) -> String? {
        guard let x = parse(num) else { return nil }
        if k.lowercased() == "k" {
            let v = x.dec.isEmpty ? x.n * 1_000 : Int(((Double("\(x.n).\(x.dec)") ?? 0) * 1_000).rounded())
            return cardinal(v).map { $0 + (money.map { " " + $0 } ?? "") }
        }
        let (one, many) = k == "M" ? ("milione", "milioni") : ("miliardo", "miliardi")
        let w = x.n == 1 && x.dec.isEmpty ? "un " + one : decimal(x.n, x.dec, "virgola").map { $0 + " " + many }
        return w.map { $0 + (money.map { " di " + $0 } ?? "") }
    }

    private static func day(_ d: Int) -> String { d == 1 ? "primo" : (cardinal(d) ?? "") }

    private static func isNumeric(_ raw: String) -> Bool {
        parse(raw.trimmingCharacters(in: CharacterSet(charactersIn: open + close + end + "+-−"))) != nil
    }

    /// Nomi propri che la voce italiana sbaglia: "Cheope" usciva "Chiaope". Qui solo quelli sentiti sbagliati al riascolto e che scritti cosi' tornano giusti: l'accento dove cade, la k dove il ch da solo si ammorbidiva.
    /// Vale solo per il testo detto, mai per i sottotitoli. Chi l'accento lo ha gia' scritto lo tiene.
    private static let nomi: [String: String] = ["cheope": "Kéope", "chefren": "Kéfren", "eratostene": "Eratòstene", "euclide": "Euclìde"]
    static func nome(_ s: String) -> String? { nomi[s.lowercased()] }

    // MARK: - Una parola

    /// Come si legge il cuore di una parola, senza la punteggiatura ai lati.
    private static func core(_ s: String, _ prev: String, _ nxt: String) -> String {
        guard let first = s.first else { return "" }
        if let v = symbols[s] { return v }
        if let v = currency[s] { return v.1 }
        if s == "%" || s == "‰" { return measures[s]?.0 ?? "" }
        let low = s.lowercased()
        if let v = accents[low] { return low == "e'" && first == "E" ? "È" : v }
        if let v = nome(s) { return v }
        if let v = sayCaps[s] ?? say[low] ?? english[low] { return v }
        if first == "#", s.count > 1 {
            let w = String(s.dropFirst())
            guard w.allSatisfy(\.isLetter) else { return core(w, prev, nxt) }
            // "#FaiDaTe" -> "Fai Da Te"
            var t = "", p: Character = " "
            for c in w { if isUpper(c), p.isLetter, !isUpper(p) { t += " " }; t.append(c); p = c }
            return core(t, prev, nxt)
        }
        if first == "@", s.count > 1 { return s.dropFirst().replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: ".", with: " ") }
        if s.contains(" ") { return s.split(separator: " ").map { core(String($0), "", "") }.joined(separator: " ") }
        // articolo o preposizione con apostrofo: "l'80%", "dell'AI"
        if let q = s.firstIndex(of: "'"), q > s.startIndex, s.index(after: q) < s.endIndex {
            return String(s[...q]) + core(String(s[s.index(after: q)...]), "", nxt)
        }
        if let m = match("(?:https?://)?(?:www\\.)?((?:[\\w-]+\\.)+([a-z]{2,4}))(?:/\\S*)?", low), tld.contains(m[2]),
           m[1].prefix(while: { $0 != "." }).contains(where: \.isLetter) {
            return m[1].replacingOccurrences(of: "-", with: " ").split(separator: ".").joined(separator: " punto ")
        }
        if s.contains(where: isDigit), let v = number(s, prev, nxt) { return v }
        if !s.contains(where: \.isLetter) { return digits(String(s.filter(isDigit))) }
        if let u = measures[low], isNumeric(prev) {
            return prev.trimmingCharacters(in: CharacterSet(charactersIn: open + close)) == "1" ? u.0 : u.1
        }
        if low == "e/o" { return "e o" }
        for sep: Character in ["/", "-"] where s.contains(sep) {
            return s.split(separator: sep).map { core(String($0), "", "") }.joined(separator: " ")
        }
        // sigle senza vocali lettera per lettera; le altre parole tutte maiuscole si leggono normali
        if s.count > 1, s == s.uppercased(), s != low {
            if s.count <= 5, s.allSatisfy(\.isLetter), !s.contains(where: { "AEIOUÀÈÉÌÒÙ".contains($0) }) {
                return s.compactMap { letters[$0] }.joined(separator: " ")
            }
            return low
        }
        return s
    }

    private static func number(_ s: String, _ prev: String, _ nxt: String) -> String? {
        let side = CharacterSet(charactersIn: open + close + end)
        let p = prev.lowercased().trimmingCharacters(in: side), n = nxt.lowercased().trimmingCharacters(in: side)
        guard let first = s.first, let last = s.last else { return nil }
        let rest = String(s.dropFirst()), head = String(s.dropLast())
        if "+-−".contains(first), let c = rest.first, isDigit(c) || isCurrency(String(c)) {
            return number(rest, prev, nxt).map { (first == "+" ? "più " : "meno ") + $0 }
        }
        if let w = ["~": "circa", "<": "meno di", ">": "più di", "≥": "almeno", "≤": "al massimo"][String(first)], !rest.isEmpty {
            return number(rest, prev, nxt).map { w + " " + $0 }
        }
        if let m = match("(.+)/([a-z]+)", s), let per = pers[m[2]], let c = m[1].last, isDigit(c) || "€$£%".contains(c), let v = number(m[1], prev, "") {
            return v + " " + per
        }
        // valute attaccate
        for (cur, num) in [(String(first), rest), (String(last), head)] where isCurrency(cur) {
            if let x = parse(num) { return money(x, cur) }
            if let m = match("([\\d.,]+)([kKMB])", num) { return scaled(m[1], m[2], money: currency[cur]?.1) }
        }
        // date
        if let m = match("(\\d{1,2})[/.-](\\d{1,2})[/.-](\\d{4}|\\d{2})", s), let d = Int(m[1]), let mo = Int(m[2]), let y = Int(m[3]),
           (1...31).contains(d), (1...12).contains(mo) {
            return "\(day(d)) \(months[mo - 1]) \(cardinal(y + (m[3].count == 2 ? 2_000 : 0)) ?? "")"
        }
        if let m = match("(\\d{4})-(\\d{2})-(\\d{2})", s), let y = Int(m[1]), let mo = Int(m[2]), let d = Int(m[3]), (1...31).contains(d), (1...12).contains(mo) {
            return "\(day(d)) \(months[mo - 1]) \(cardinal(y) ?? "")"
        }
        // orari
        var clock = match("(\\d{1,2}):(\\d{2})(?::(\\d{2}))?", s)
        if clock == nil, ["ore", "alle", "dalle", "le", "delle"].contains(p) { clock = match("(\\d{1,2})\\.(\\d{2})()", s) }
        if let m = clock, let h = Int(m[1]), let mi = Int(m[2]), h <= 24, mi < 60 {
            var w = h == 1 ? "una" : (cardinal(h) ?? "")
            if mi > 0 { w += " e " + (cardinal(mi) ?? "") }
            if let sec = Int(m[3]), sec > 0 { w += " e " + (cardinal(sec) ?? "") + " secondi" }
            return w
        }
        // frazioni, "24 su 30", "il 3/5"
        if let m = match("(\\d{1,3})/(\\d{1,3})", s), let a = Int(m[1]), let b = Int(m[2]), let ca = cardinal(a), let cb = cardinal(b) {
            if ["il", "del", "al", "dal", "entro"].contains(p), (1...31).contains(a), (1...12).contains(b) { return "\(day(a)) \(months[b - 1])" }
            if a == 1, b == 2 { return n.hasSuffix("a") ? "mezza" : "mezzo" }
            if (3...10).contains(b), a > 0, a < b { return a == 1 ? "un " + ordinals[b] : ca + " " + ordinals[b].dropLast() + "i" }
            return ca + " su " + cb
        }
        // "10-15", "1920x1080", "10x", "x10"
        if let m = match("([\\d.,]+)[-–]([\\d.,]+)(\\D*)", s), let a = number(m[1], "", ""), let b = number(m[2] + m[3], "", m[3].isEmpty ? nxt : "") {
            return a + " " + b
        }
        if let m = match("(\\d+)[x×](\\d+)", s), let a = Int(m[1]).flatMap(cardinal), let b = Int(m[2]).flatMap(cardinal) { return a + " per " + b }
        if let m = match("([\\d.,]+)[x×]", s), let x = parse(m[1]) { return decimal(x.n, x.dec, "virgola").map { $0 + " volte" } }
        if let m = match("[x×](\\d+)", s), let a = Int(m[1]).flatMap(cardinal) { return "per " + a }
        // ordinali e gradi
        if let m = match("(\\d+)([°ºª])", s), let k = Int(m[1]) {
            if m[2] == "°", k > 31 || ["c", "gradi", "all'ombra"].contains(n) { return cardinal(k).map { $0 + (n == "gradi" ? "" : " gradi") } }
            return ordinal(k, feminine: m[2] == "ª")
        }
        if let m = match("(\\d+)(?:esimo|esima)", s), let k = Int(m[1]) { return ordinal(k, feminine: s.hasSuffix("a")) }
        // unita' attaccata
        if let m = match("([\\d.,]*\\d)([^\\d.,].*)", s), let x = parse(m[1]) {
            if ["k", "K", "M", "B"].contains(m[2]) { return scaled(m[1], m[2], money: nil) }
            if measures[m[2].lowercased()] != nil { return measure(x, m[2].lowercased()) }
        }
        if let x = parse(s) {
            if x.dec.isEmpty, s.count > 1, first == "0" { return digits(s) }
            if !x.dec.isEmpty {
                let quantity = isCurrency(n) || measures[n] != nil || ["per", "euro", "milioni", "miliardi", "gradi", "volte"].contains(n)
                return decimal(x.n, x.dec, x.mark == "," || quantity ? "virgola" : "punto")
            }
            if x.n == 1 {
                if months.contains(n) { return "primo" }
                if let c = n.first, c.isLetter, !beforePlainOne.contains(p) {
                    if measures[n] != nil { return feminineUnits.contains(n) ? "una" : "un" }
                    if ["euro", "milione", "miliardo", "dollaro"].contains(n) { return "un" }
                    if n.hasSuffix("a"), !["problema", "tema", "sistema", "programma"].contains(n) { return "una" }
                    let second = n.dropFirst().first
                    if c == "z" || (c == "s" && second.map { !"aeiouh".contains($0) } ?? false) { return "uno" }
                    return n.hasSuffix("o") || n.hasSuffix("e") || foreignMasculine.contains(n) ? "un" : "uno"
                }
            }
            return cardinal(x.n)
        }
        // lettere e cifre mescolate: "GPT-4", "iPhone15"
        let parts = pieces(s)
        return parts.count > 1 ? parts.map { core($0, "", "") }.filter { !$0.isEmpty }.joined(separator: " ") : nil
    }

    // MARK: - Attrezzi

    private static func split(_ text: String) -> [Token] {
        var out: [Token] = []
        var cur = "", start = 0, u = 0
        for c in text {
            if c.isWhitespace {
                if !cur.isEmpty { out.append(Token(utf16Offset: start, raw: cur)); cur = "" }
            } else {
                if cur.isEmpty { start = u }
                cur.append(c)
            }
            u += String(c).utf16.count
        }
        if !cur.isEmpty { out.append(Token(utf16Offset: start, raw: cur)) }
        return out
    }

    private static func cleaned(_ raw: String) -> String {
        var s = ""
        for u in raw.unicodeScalars where !isEmoji(u.value) {
            switch u { case "’", "‘", "`", "´": s.unicodeScalars.append("'"); default: s.unicodeScalars.append(u) }
        }
        return s.precomposedStringWithCanonicalMapping
    }

    private static func isEmoji(_ v: UInt32) -> Bool {
        v == 0xFE0F || v == 0x200D || v == 0x20E3 || (0x1F000...0x1FAFF).contains(v) || (0x2600...0x27BF).contains(v)
            || (0x2B00...0x2BFF).contains(v) || (0xE0000...0xE007F).contains(v)
    }

    private static func isDigit(_ c: Character) -> Bool { c >= "0" && c <= "9" }
    private static func isUpper(_ c: Character) -> Bool { c.isLetter && c.isUppercase }

    private static func trimEnd(_ s: String, _ set: String) -> String {
        var s = s
        while let c = s.last, set.contains(c) { s.removeLast() }
        return s
    }

    private static let cache = NSCache<NSString, NSRegularExpression>()

    private static func regex(_ p: String) -> NSRegularExpression? {
        if let r = cache.object(forKey: p as NSString) { return r }
        guard let r = try? NSRegularExpression(pattern: p) else { return nil }
        cache.setObject(r, forKey: p as NSString)
        return r
    }

    /// L'espressione deve coprire tutta la parola. [0] = tutto, poi i gruppi ("" se il gruppo manca).
    private static func match(_ p: String, _ s: String) -> [String]? {
        let ns = s as NSString
        guard let m = regex("^(?:" + p + ")$")?.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
    }

    private static func pieces(_ s: String) -> [String] {
        let ns = s as NSString
        return (regex("\\d+(?:[.,]\\d+)?|[^\\d\\-–/.,]+")?.matches(in: s, range: NSRange(location: 0, length: ns.length)) ?? []).map { ns.substring(with: $0.range) }
    }

    private static func roman(_ s: String) -> Int {
        let v: [Character: Int] = ["I": 1, "V": 5, "X": 10, "L": 50, "C": 100]
        let a = s.compactMap { v[$0] }
        return a.indices.reduce(0) { $0 + ($1 + 1 < a.count && a[$1] < a[$1 + 1] ? -a[$1] : a[$1]) }
    }

    // MARK: - Tabelle

    static let end = ".,;:!?…"
    private static let open = "\"«“”‘([{'*_~"
    private static let close = "\"»“”’)]}'*_~"
    private static let units = ["zero", "uno", "due", "tre", "quattro", "cinque", "sei", "sette", "otto", "nove", "dieci", "undici", "dodici", "tredici",
                                "quattordici", "quindici", "sedici", "diciassette", "diciotto", "diciannove"]
    private static let tens = ["", "", "venti", "trenta", "quaranta", "cinquanta", "sessanta", "settanta", "ottanta", "novanta"]
    private static let ordinals = ["", "primo", "secondo", "terzo", "quarto", "quinto", "sesto", "settimo", "ottavo", "nono", "decimo"]
    private static let months = ["gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio", "agosto", "settembre", "ottobre", "novembre", "dicembre"]
    private static let letters: [Character: String] = [
        "B": "bi", "C": "ci", "D": "di", "F": "effe", "G": "gi", "H": "acca", "J": "gei", "K": "cappa", "L": "elle", "M": "emme", "N": "enne", "P": "pi",
        "Q": "cu", "R": "erre", "S": "esse", "T": "ti", "V": "vu", "W": "vu doppia", "X": "ics", "Y": "ipsilon", "Z": "zeta",
    ]
    /// (singolare, plurale)
    private static let measures: [String: (String, String)] = [
        "km": ("chilometro", "chilometri"), "m": ("metro", "metri"), "cm": ("centimetro", "centimetri"), "mm": ("millimetro", "millimetri"),
        "kg": ("chilo", "chili"), "g": ("grammo", "grammi"), "gr": ("grammo", "grammi"), "mg": ("milligrammo", "milligrammi"),
        "l": ("litro", "litri"), "ml": ("millilitro", "millilitri"), "cl": ("centilitro", "centilitri"),
        "gb": ("giga", "giga"), "mb": ("mega", "mega"), "tb": ("tera", "tera"), "kb": ("cappa bi", "cappa bi"),
        "h": ("ora", "ore"), "min": ("minuto", "minuti"), "sec": ("secondo", "secondi"), "s": ("secondo", "secondi"), "ms": ("millisecondo", "millisecondi"),
        "km/h": ("chilometro orario", "chilometri orari"), "m/s": ("metro al secondo", "metri al secondo"),
        "°c": ("grado", "gradi"), "°f": ("grado fahrenheit", "gradi fahrenheit"), "w": ("watt", "watt"), "kw": ("chilowatt", "chilowatt"),
        "kwh": ("chilowattora", "chilowattora"), "v": ("volt", "volt"), "mah": ("milliampere", "milliampere"), "hz": ("hertz", "hertz"),
        "mhz": ("megahertz", "megahertz"), "ghz": ("gigahertz", "gigahertz"), "kcal": ("caloria", "calorie"),
        "mq": ("metro quadro", "metri quadri"), "m²": ("metro quadro", "metri quadri"), "m³": ("metro cubo", "metri cubi"),
        "fps": ("fotogramma al secondo", "fotogrammi al secondo"), "px": ("pixel", "pixel"), "mln": ("milione", "milioni"), "mld": ("miliardo", "miliardi"),
        "%": ("per cento", "per cento"), "‰": ("per mille", "per mille"),
    ]
    private static let feminineUnits: Set<String> = ["h", "kcal"]
    private static let currency: [String: (String, String, String)] = [
        "€": ("euro", "euro", "centesimi"), "$": ("dollaro", "dollari", "centesimi"), "£": ("sterlina", "sterline", "penny"),
    ]
    private static let pers = ["mese": "al mese", "anno": "all'anno", "giorno": "al giorno", "ora": "all'ora", "h": "all'ora", "settimana": "a settimana",
                               "persona": "a persona", "kg": "al chilo", "notte": "a notte"]
    private static let symbols = ["&": "e", "+": "più", "=": "uguale", "<": "minore di", ">": "maggiore di", "≥": "maggiore o uguale a", "≤": "minore o uguale a",
                                  "×": "per", "÷": "diviso", "→": "", "±": "più o meno", "≈": "circa"]
    private static let abbreviations = [
        "es": "esempio", "p.es": "per esempio", "ecc": "eccetera", "etc": "eccetera", "dott": "dottor", "dr": "dottor", "dott.ssa": "dottoressa",
        "dr.ssa": "dottoressa", "sig": "signor", "sig.ra": "signora", "sig.na": "signorina", "sigg": "signori", "prof": "professor", "prof.ssa": "professoressa",
        "ing": "ingegner", "avv": "avvocato", "arch": "architetto", "geom": "geometra", "rag": "ragionier", "on": "onorevole", "art": "articolo", "pag": "pagina",
        "pagg": "pagine", "cap": "capitolo", "fig": "figura", "vol": "volume", "n": "numero", "nr": "numero", "num": "numero", "tel": "telefono", "ca": "circa",
        "max": "massimo", "min": "minimo", "a.c": "avanti Cristo", "d.c": "dopo Cristo", "s.p.a": "esse pi a", "s.r.l": "esse erre elle", "u.s.a": "usa",
        "p.s": "post scriptum", "v": "vedi", "cit": "citato", "gen": "gennaio", "feb": "febbraio", "mar": "marzo", "apr": "aprile", "mag": "maggio",
        "giu": "giugno", "lug": "luglio", "ago": "agosto", "set": "settembre", "ott": "ottobre", "nov": "novembre", "dic": "dicembre",
    ]
    private static let abbreviationsNoDot: Set<String> = ["sig.ra", "sig.na", "dott.ssa", "prof.ssa", "dr.ssa", "ecc", "a.c", "d.c", "s.p.a", "s.r.l"]
    private static let monthAbbreviations: Set<String> = ["gen", "feb", "mar", "apr", "mag", "giu", "lug", "ago", "set", "ott", "nov", "dic"]
    private static let abbreviationsBeforeNumber: Set<String> = ["n", "art", "v", "on", "cap", "vol"]
    private static let titles: Set<String> = ["dott", "dr", "sig", "prof", "ing", "avv", "arch", "geom", "rag", "on", "sigg", "sig.ra", "dott.ssa", "prof.ssa", "dr.ssa", "sig.na"]
    /// Sigle e nomi con pronuncia propria. Le parole che il modello legge gia' bene (smartphone, marketing, YouTube...) non ci sono.
    private static let say = [
        "gpu": "gi pi u", "cpu": "ci pi u", "llm": "elle elle emme", "gpt": "gi pi ti", "chatgpt": "ciatt gi pi ti", "openai": "open ei ai", "usb": "u esse bi",
        "dna": "di enne a", "pc": "pi ci", "tv": "ti vu", "ue": "u e", "vs": "contro", "ceo": "ci i o", "seo": "seo", "iva": "iva", "spid": "spid", "inps": "imps",
        "suv": "suv", "ufo": "ufo", "ong": "o enne gi", "ok": "okei", "diy": "di ai uai", "faq": "faq", "url": "u erre elle", "app": "app", "led": "led",
        "gps": "gi pi esse", "pdf": "pi di effe", "html": "acca ti emme elle", "sms": "esse emme esse", "nba": "enne bi ei", "api": "api", "3d": "tre di",
        "2d": "due di", "4k": "quattro cappa", "8k": "otto cappa", "5g": "cinque gi", "4g": "quattro gi", "mp3": "emme pi tre", "mp4": "emme pi quattro",
        "b2b": "bi tu bi", "h24": "acca ventiquattro", "24/7": "ventiquattro ore su ventiquattro", "wifi": "uai fai", "wi-fi": "uai fai", "co2": "ci o due",
        "ps5": "pi esse cinque", "ps4": "pi esse quattro",
    ]
    /// Solo tutte maiuscole: minuscole sono parole normali ("ai canali").
    private static let sayCaps = ["AI": "ei ai", "IA": "i a", "IT": "ai ti", "PA": "pi a", "PM": "pi emme", "AR": "a erre", "VR": "vu erre", "UK": "u cappa",
                                  "EU": "e u", "TG": "ti gi", "PIL": "pil", "USA": "usa", "NASA": "nasa", "SI": "sì"]
    /// Parole inglesi che il modello, in italiano, storpia: provate una per una con un riconoscitore vocale.
    private static let english = ["iphone": "aifon", "google": "gugol", "bluetooth": "blutut", "chatbot": "ciatbot", "deepfake": "dipfeik", "update": "apdeit",
                                  "claude": "clod", "machine": "mascin", "learning": "lerning", "screen": "scrin", "tool": "tul", "tools": "tuls"]
    private static let accents = [
        "perche'": "perché", "poiche'": "poiché", "finche'": "finché", "affinche'": "affinché", "benche'": "benché", "anziche'": "anziché", "cosicche'": "cosicché",
        "ne'": "né", "se'": "sé", "piu'": "più", "giu'": "giù", "cosi'": "così", "puo'": "può", "gia'": "già", "cioe'": "cioè", "la'": "là", "li'": "lì", "si'": "sì",
        "e'": "è", "c'e'": "c'è", "dov'e'": "dov'è", "cos'e'": "cos'è", "com'e'": "com'è", "pero'": "però", "cio'": "ciò", "sara'": "sarà", "citta'": "città",
        "verita'": "verità", "novita'": "novità", "qualita'": "qualità", "meta'": "metà", "eta'": "età", "universita'": "università", "realta'": "realtà",
        "possibilita'": "possibilità", "fara'": "farà", "avra'": "avrà", "potra'": "potrà", "dovra'": "dovrà", "dara'": "darà", "andra'": "andrà", "caffe'": "caffè",
        "lunedi'": "lunedì", "martedi'": "martedì", "mercoledi'": "mercoledì", "giovedi'": "giovedì", "venerdi'": "venerdì",
    ]
    private static let tld: Set<String> = ["it", "com", "org", "net", "eu", "io", "ai", "app", "tv", "me", "info"]
    private static let beforePlainOne: Set<String> = ["numero", "n", "punto", "passo", "capitolo", "livello", "parte", "fase", "regola", "a", "e", "o", "il", "da"]
    private static let foreignMasculine: Set<String> = ["video", "bit", "giga", "clic", "click", "post", "like", "link"]
}
