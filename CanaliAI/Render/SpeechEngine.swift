import Foundation

// Contratto tra il montaggio audio e chi "parla". Oggi: le voci di Apple (AVSpeechEngine).
// Una voce neurale si aggiunge scrivendo un'altra classe SpeechEngine: mixer, sottotitoli e tagli non cambiano.

struct SpeechOptions: Hashable {
    /// Identificatore della voce (di chi sintetizza); vuoto = la migliore disponibile.
    var voiceId: String = ""
    var language: String = "it-IT"
    /// Velocita' voluta in parole al minuto; ogni motore la traduce nel proprio parametro.
    var wordsPerMinute: Double = 160
    /// 1 = altezza naturale della voce.
    var pitch: Double = 1
}

/// Inizio di una parola nell'audio prodotto. `utf16Offset` = posizione della parola nel testo passato a `synthesize`.
struct SpeechWordMark: Hashable {
    var utf16Offset: Int
    var seconds: Double
}

struct SpeechAudio {
    /// Mono, -1...1.
    var samples: [Float]
    var sampleRate: Double
    /// Tempi veri delle parole; vuoto se il motore non li conosce (allora si stimano dall'audio).
    var marks: [SpeechWordMark] = []
}

protocol SpeechEngine: AnyObject {
    /// Nome per il registro ("Voci Apple", "Supertonic 3"...).
    var name: String { get }
    /// true = il testo viene diviso in frasi e le pause le mette il montaggio; false = riceve l'intera battuta.
    var splitsSentences: Bool { get }
    /// Avviso in italiano per l'utente (per esempio: installata solo la voce di base), nil se va tutto bene.
    func notice(options: SpeechOptions) -> String?
    /// Prepara la voce: caricamento del modello, taratura della velocita'.
    func prepare(options: SpeechOptions) async throws
    /// Il testo e' gia' "da leggere": numeri in lettere, niente emoji.
    func synthesize(_ text: String, options: SpeechOptions) async throws -> SpeechAudio
    /// Libera la memoria prima del rendering 3D.
    func finish()
}

extension SpeechEngine {
    var splitsSentences: Bool { true }
    func notice(options: SpeechOptions) -> String? { nil }
    func prepare(options: SpeechOptions) async throws {}
    func finish() {}
}

enum SpeechError: LocalizedError {
    case noAudio(String)
    var errorDescription: String? {
        switch self {
        case .noAudio(let v): "La voce \(v) non ha prodotto audio. Scegli un'altra voce nelle impostazioni del canale."
        }
    }
}

// MARK: - Dal testo dei sottotitoli al testo da leggere

/// Una parola del sottotitolo e come va pronunciata (vuoto = non si legge, per esempio un'emoji).
struct SpokenToken: Hashable {
    var caption: String
    var spoken: String
}

/// Un pezzo di battuta da sintetizzare in una volta sola, e la pausa da lasciare dopo.
struct SpeechSegment {
    var text: String
    /// Indice della parola nella battuta e posizione (UTF-16) nel testo del pezzo.
    var words: [(token: Int, offset: Int)]
    var endMark: Character?
}

enum SpeechText {
    /// Stesse parole dei sottotitoli (divise dagli spazi, come in main.js): l'indice resta allineato.
    static func tokens(_ caption: String, language: String) -> [SpokenToken] {
        let it = language.lowercased().hasPrefix("it")
        return caption.split(whereSeparator: \.isWhitespace).map { SpokenToken(caption: String($0), spoken: speak(String($0), italian: it)) }
    }

    /// Divide dopo . ! ? : ; e trattini lunghi. Con `whole` resta un pezzo unico.
    static func segments(_ t: [SpokenToken], whole: Bool = false) -> [SpeechSegment] {
        var out: [SpeechSegment] = []
        var cur = SpeechSegment(text: "", words: [], endMark: nil)
        for (i, w) in t.enumerated() {
            if w.spoken.contains(where: { $0.isLetter || $0.isNumber }) {
                if !cur.text.isEmpty { cur.text += " " }
                cur.words.append((i, cur.text.utf16.count))
                cur.text += w.spoken
            }
            let end = w.caption.last { !"\"'»”’)".contains($0) }
            if !whole, let end, ".!?:;—…".contains(end), !cur.words.isEmpty {
                cur.endMark = end
                out.append(cur)
                cur = SpeechSegment(text: "", words: [], endMark: nil)
            }
        }
        if !cur.words.isEmpty { cur.endMark = cur.text.last; out.append(cur) }
        return out
    }

    private static let say: [String: String] = [
        "ai": "ei ai", "ia": "i a", "gpu": "gi pi u", "cpu": "ci pi u", "llm": "elle elle emme", "chatgpt": "ciat gi pi ti", "gpt": "gi pi ti",
        "openai": "open ei ai", "youtube": "iutùb", "usb": "u esse bi", "wi-fi": "uai fai", "wifi": "uai fai", "dna": "di enne a", "pc": "pi ci",
        "tv": "ti vù", "ue": "u e", "usa": "usa", "nasa": "nasa", "vs": "contro", "ecc": "eccetera", "km/h": "chilometri orari",
    ]
    private static let units: [String: String] = [
        "km": "chilometri", "kg": "chili", "cm": "centimetri", "mm": "millimetri", "gb": "giga", "mb": "mega", "tb": "tera", "h": "ore",
    ]

    private static func speak(_ raw: String, italian: Bool) -> String {
        // via emoji, cancelletti, asterischi e virgolette; la punteggiatura che guida la voce resta
        var s = String(raw.unicodeScalars.filter { u in
            if "#*_\"«»“”()[]".unicodeScalars.contains(u) { return false }
            return !(u.properties.isEmojiPresentation || u.value == 0xFE0F || u.value == 0x200D || (0x1F000...0x1FAFF).contains(u.value) || (0x2600...0x27BF).contains(u.value))
        }.map(Character.init))
        guard italian, !s.isEmpty else { return s }
        s = s.replacingOccurrences(of: "’", with: "'")
        var tail = ""
        while let c = s.last, ".,;:!?…".contains(c) { tail = String(c) + tail; s.removeLast() }
        // articolo o preposizione con apostrofo: "l'AI", "dell'80%"
        var head = ""
        if let q = s.firstIndex(of: "'"), s.index(after: q) < s.endIndex { head = String(s[...q]); s = String(s[s.index(after: q)...]) }
        switch s {
        case "E'": return "È" + tail
        case "e'": return "è" + tail
        case "&": return "e"
        case "=": return "uguale"
        case "+": return "più"
        case "%": return "per cento" + tail
        case "€": return "euro" + tail
        default: break
        }
        // da qui passa anche il testo per il Mac
        if let v = ItalianTextNormalizer.nome(s) { return head + v + tail }
        let low = s.lowercased()
        // "ai" minuscolo e' la preposizione ("ai canali"); la sigla e' tutta maiuscola
        if low != "ai" && low != "ia" && low != "usa" || s == s.uppercased(), let v = say[low] { return head + v + tail }
        if s.contains(where: \.isNumber), let v = number(s) { return head + v + tail }
        // "GPT-4", "COVID-19"
        if let q = s.firstIndex(of: "-"), let n = Int(s[s.index(after: q)...]).flatMap(cardinal) {
            return head + speak(String(s[..<q]), italian: true) + " " + n + tail
        }
        // sigle senza vocali: lettera per lettera
        if s.count >= 2, s.count <= 5, s == s.uppercased(), s.allSatisfy(\.isLetter), !s.contains(where: { "AEIOUÀÈÉÌÒÙ".contains($0) }) {
            return head + s.compactMap { letters[$0] }.joined(separator: " ") + tail
        }
        // le parole tutte maiuscole non vanno scandite
        if s.count > 3, s == s.uppercased(), s.contains(where: \.isLetter) { return head + low + tail }
        return head + s + tail
    }

    private static let letters: [Character: String] = [
        "B": "bi", "C": "ci", "D": "di", "F": "effe", "G": "gi", "H": "acca", "J": "gei", "K": "cappa", "L": "elle", "M": "emme", "N": "enne",
        "P": "pi", "Q": "cu", "R": "erre", "S": "esse", "T": "ti", "V": "vu", "W": "vu doppia", "X": "ics", "Y": "ipsilon", "Z": "zeta",
    ]

    /// "3,5" "1.000" "80%" "20€" "€20" "10:30" "5km" "2-3" "3D" "1°"; nil se non lo riconosce (resta com'e').
    private static func number(_ raw: String) -> String? {
        var s = raw, post = ""
        if s.hasPrefix("€") { s.removeFirst(); post = " euro" }
        if s.hasPrefix("$") { s.removeFirst(); post = " dollari" }
        if s.hasPrefix("+") { s.removeFirst(); return number(s).map { "più " + $0 + post } }
        if s.hasPrefix("-") { s.removeFirst(); return number(s).map { "meno " + $0 + post } }
        if s.lowercased() == "3d" { return "tre di" }
        if s.lowercased() == "2d" { return "due di" }
        if s.hasSuffix("%") { s.removeLast(); post = " per cento" }
        else if s.hasSuffix("€") { s.removeLast(); post = " euro" }
        else if s.hasSuffix("$") { s.removeLast(); post = " dollari" }
        else if s.hasSuffix("°") || s.hasSuffix("º") {
            s.removeLast()
            return Int(s).flatMap { (1...10).contains($0) ? ["primo", "secondo", "terzo", "quarto", "quinto", "sesto", "settimo", "ottavo", "nono", "decimo"][$0 - 1] : cardinal($0).map { $0 + " gradi" } }
        }
        if let i = s.firstIndex(where: \.isLetter), i > s.startIndex {
            guard let u = units[String(s[i...]).lowercased()] else { return nil }
            s = String(s[..<i]); post = " " + u + post
        }
        for (sep, word) in [("-", " "), (":", " e "), ("/", " su "), ("x", " per ")] {
            let p = s.split(separator: Character(sep), omittingEmptySubsequences: false).map(String.init)
            if p.count == 2, let a = Int(p[0]).flatMap(cardinal), let b = Int(p[1]).flatMap(cardinal) { return a + (sep == ":" && p[1] == "00" ? "" : word + b) + post }
        }
        // migliaia col punto, decimali con la virgola (o con un punto che non separa migliaia)
        let dots = s.split(separator: ".", omittingEmptySubsequences: false)
        if dots.count > 1, dots.dropFirst().allSatisfy({ $0.prefix { $0.isNumber }.count == 3 }) { s = s.replacingOccurrences(of: ".", with: "") }
        s = s.replacingOccurrences(of: ".", with: ",")
        let p = s.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        guard let n = Int(p[0]), let a = cardinal(n) else { return nil }
        if p.count == 1 {
            if n == 1, post == " euro" { return "un euro" }
            if n >= 1_000_000, n % 1_000_000 == 0, !post.isEmpty, post != " per cento" { return a + " di" + post }
            return a + post
        }
        guard p.count == 2, let d = Int(p[1]), let b = cardinal(d) else { return nil }
        let zeros = p[1].prefix { $0 == "0" }.count
        return a + " virgola " + String(repeating: "zero ", count: d == 0 ? 0 : zeros) + b + post
    }

    /// Numeri italiani in lettere, fino ai miliardi.
    static func cardinal(_ n: Int) -> String? {
        guard n >= 0, n < 1_000_000_000_000 else { return nil }
        let u = ["zero", "uno", "due", "tre", "quattro", "cinque", "sei", "sette", "otto", "nove", "dieci", "undici", "dodici", "tredici",
                 "quattordici", "quindici", "sedici", "diciassette", "diciotto", "diciannove"]
        let d = ["", "", "venti", "trenta", "quaranta", "cinquanta", "sessanta", "settanta", "ottanta", "novanta"]
        if n < 20 { return u[n] }
        if n < 100 {
            let t = d[n / 10], r = n % 10
            if r == 0 { return t }
            return (r == 1 || r == 8 ? String(t.dropLast()) : t) + (r == 3 ? "tré" : u[r])
        }
        if n < 1_000 {
            let h = n / 100, r = n % 100
            let c = (h == 1 ? "" : u[h]) + "cento"
            return r == 0 ? c : (r / 10 == 8 || r == 8 ? String(c.dropLast()) : c) + (cardinal(r) ?? "")
        }
        if n < 1_000_000 {
            let k = n / 1_000, r = n % 1_000
            let m = k == 1 ? "mille" : (cardinal(k) ?? "") + "mila"
            return r == 0 ? m : m + (cardinal(r) ?? "")
        }
        let (div, one, many) = n < 1_000_000_000 ? (1_000_000, "un milione", "milioni") : (1_000_000_000, "un miliardo", "miliardi")
        let k = n / div, r = n % div
        let m = k == 1 ? one : (cardinal(k) ?? "") + " " + many
        return r == 0 ? m : m + " e " + (cardinal(r) ?? "")
    }
}

// MARK: - Tempi delle parole

enum WordTiming {
    /// Inizio (s) di ogni parola di un pezzo, dentro l'audio gia' ripulito dai silenzi ai bordi.
    /// Con i segni del motore si usano quelli; altrimenti si distribuiscono le sillabe solo dove si sente la voce
    /// e si agganciano le pause vere alla punteggiatura.
    static func times(_ seg: SpeechSegment, samples: [Float], marks: [SpeechWordMark]) -> [Double] {
        let guess = estimate(seg, samples: samples)
        guard let real = fromMarks(seg, marks: marks, length: Double(samples.count) / AudioClock.rate, guess: guess) else { return guess }
        return real
    }

    /// Il primo segno che cade dentro ogni parola. nil se ne mancano troppi o se sono incoerenti con l'audio.
    static func fromMarks(_ seg: SpeechSegment, marks: [SpeechWordMark], length: Double, guess: [Double]) -> [Double]? {
        guard !marks.isEmpty, !seg.words.isEmpty else { return nil }
        let m = marks.sorted { $0.utf16Offset < $1.utf16Offset }
        let end = seg.text.utf16.count
        var found: [Double?] = []
        for (i, w) in seg.words.enumerated() {
            let stop = i + 1 < seg.words.count ? seg.words[i + 1].offset : end + 1
            found.append(m.first { $0.utf16Offset >= w.offset && $0.utf16Offset < stop }?.seconds)
        }
        guard Double(found.compactMap { $0 }.count) >= Double(found.count) * 0.7 else { return nil }
        // buchi: spostamento medio della stima accanto alla parola trovata piu' vicina
        var out = guess
        var shift = 0.0
        for i in out.indices { if let f = found[i] { shift = f - guess[i]; out[i] = f } else { out[i] = guess[i] + shift } }
        for i in out.indices { out[i] = min(max(0, out[i]), length); if i > 0 { out[i] = max(out[i], out[i - 1]) } }
        return meanGap(out, guess) < max(0.35, length * 0.12) ? out : nil
    }

    static func meanGap(_ a: [Double], _ b: [Double]) -> Double {
        a.isEmpty ? 0 : zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } / Double(a.count)
    }

    /// Sillabe circa = gruppi di vocali; le consonanti allungano un poco.
    static func weight(_ w: Substring) -> Double {
        var groups = 0.0, cons = 0.0, inVowel = false
        for c in w.lowercased() {
            if "aeiouàèéìíòóùúy".contains(c) { if !inVowel { groups += 1 } else { groups += 0.25 }; inVowel = true } else {
                inVowel = false
                if c.isLetter { cons += 1 }
            }
        }
        return 0.35 + groups + 0.28 * cons
    }

    static func estimate(_ seg: SpeechSegment, samples: [Float]) -> [Double] {
        let n = seg.words.count
        guard n > 0 else { return [] }
        let text = Array(seg.text.utf16)
        var weights: [Double] = [], pauses: [Bool] = []
        for i in 0..<n {
            let a = seg.words[i].offset, b = i + 1 < n ? seg.words[i + 1].offset : text.count
            let s = String(decoding: text[a..<b], as: UTF16.self).trimmingCharacters(in: .whitespaces)
            weights.append(max(0.5, s.split(separator: " ").reduce(0) { $0 + weight($1) }))
            pauses.append(s.last.map { ",.;:!?…".contains($0) } ?? false)
        }
        // dove si sente la voce, a passi di 10 ms
        let win = AudioClock.sampleRate / 100
        let lv = VoiceChain.rmsWindows(samples, win)
        let gate = (lv.max() ?? 0) * 0.02
        let on = lv.map { $0 > gate }
        guard on.contains(true) else { return (0..<n).map { Double($0) * 0.01 } }
        // pause vere: almeno 90 ms sotto soglia, non ai bordi
        var gaps: [(a: Int, b: Int)] = []
        var s0 = -1
        for i in on.indices {
            if !on[i] { if s0 < 0 { s0 = i } } else { if s0 > 0, i - s0 >= 9 { gaps.append((s0, i)) }; s0 = -1 }
        }
        // tratti ancorati: [parola iniziale, primo istante] -> si stima dentro ogni tratto
        var anchors: [(word: Int, end: Int, start: Int)] = []   // la parola comincia a `start`, la precedente finisce a `end`
        func spread(_ from: (Int, Int), _ to: (Int, Int)) -> [Double] {
            let act = (from.1..<max(from.1 + 1, min(to.1, on.count))).filter { $0 < on.count && on[$0] }
            let sum = weights[from.0..<to.0].reduce(0, +)
            var acc = 0.0
            return (from.0..<to.0).map { w in
                let k = act.isEmpty ? 0 : min(act.count - 1, Int(acc / sum * Double(act.count)))
                acc += weights[w]
                return Double(act.isEmpty ? from.1 : act[k]) / 100
            }
        }
        let first = spread((0, 0), (n, on.count))
        var used = 0
        for i in 1..<max(1, n) where pauses[i - 1] {
            var best = -1, bd = 0.7
            for g in used..<gaps.count { let d = abs(Double(gaps[g].b) / 100 - first[i]); if d < bd { bd = d; best = g } }
            if best >= 0 { anchors.append((i, gaps[best].a, gaps[best].b)); used = best + 1 }
        }
        var out: [Double] = []
        var from = (0, 0)
        for a in anchors { out += spread(from, (a.word, a.end)); from = (a.word, a.start) }
        out += spread(from, (n, on.count))
        return out
    }
}
