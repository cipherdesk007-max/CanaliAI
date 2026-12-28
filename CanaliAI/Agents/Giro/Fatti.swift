import Foundation

/// Una scheda del fatto: l'unica origine di un numero. Senza `valore` e' un fatto a parole (regge una causa, ma non va in scena.json).
struct SchedaFatto: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var soggetto: String, proprieta: String
    var valore: Double? = nil
    var decimali = 0, unita = "", condizione = ""
    /// La frase della fonte, copiata dal codice: esiste per forza. `fonte` = posizione fra le frasi lette.
    var citazione = "", sito = "", titolo = ""
    var fonte: Int? = nil
    var conto: String? = nil
    var da: [String]? = nil
    /// "en": la citazione e' in inglese (vedi `Inglese`).
    var lingua: String? = nil
    /// La citazione come la legge il codice: numeri e unita' scritti all'italiana.
    var perIlCodice: String { lingua == "en" ? Inglese.numeri(citazione) : citazione }

    var scritto: String { valore.map { NumeriIt.conUnita($0, decimali, unita) } ?? "" }
    /// Una riga per i prompt.
    var riga: String { "\(id) | \(soggetto) | \(proprieta)" + (valore == nil ? "" : " | \(scritto)") + (condizione.isEmpty ? "" : " | \(condizione)") }
    /// Per lo Spiegatore e l'Autore: un fatto a parole e' la frase intera della fonte, non il riassunto in due parole che perde il motivo.
    var perChiScrive: String { valore == nil && !citazione.isEmpty ? "\(id) | \(citazione)" : riga }
    var perLaScena: Scena.Fatto? {
        guard let valore else { return nil }
        let s = String(soggetto.prefix(80)), p = String(proprieta.prefix(80)), u = String(unita.prefix(24))
        if let conto { return .init(id: id, origine: "calcolo", soggetto: s, proprieta: p, valore: valore, unita: u, decimali: decimali, conto: conto, da: da) }
        return .init(id: id, origine: "fonte", soggetto: s, proprieta: p, valore: valore, unita: u, decimali: decimali, condizione: String(condizione.prefix(160)),
                     citazione: String(citazione.prefix(400)), sito: Self.corto(sito), verifica: citazione.isEmpty || !sito.hasPrefix("https://") ? "da_riaprire" : "letta")
    }
    /// La pagina prende indirizzi fino a 300 lettere: si toglie la coda dopo "?", poi resta il nome del sito. Quello intero rimane nei crediti.
    static func corto(_ u: String) -> String {
        guard u.unicodeScalars.count > 300 else { return u }
        let s = String(u.prefix { $0 != "?" })
        return s.unicodeScalars.count <= 300 ? s : "https://" + (URL(string: u)?.host ?? "sito")
    }
    /// Come lo vede Grounding: titolo e testo, per la regola contro i numeri scambiati.
    var fatto: Grounding.Fact { .init(title: "", text: "\(soggetto) \(proprieta) \(scritto) \(condizione). " + (valore == nil ? citazione : ""), article: 0, index: 0, url: sito) }
}

/// Le schede le fa il codice: una per ogni frase letta, uguale alla fonte, e una per ogni numero detto nel video.
enum LettoreFatti {
    static func righe(_ raw: String) -> [String] {
        ScriptParser.stripNoise(raw).split(whereSeparator: \.isNewline).map { pulita(String($0)) }.filter { !$0.isEmpty }
    }
    static func pulita(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "").trimmingCharacters(in: .whitespaces)
        t = t.replacingOccurrences(of: #"^(?:[-•*]\s+|\|\s*)"#, with: "", options: .regularExpression)
        return t.hasSuffix("|") ? String(t.dropLast()).trimmingCharacters(in: .whitespaces) : t
    }
    /// La frase della fonte presa cosi' com'e'.
    static func aParole(_ id: String, _ f: Grounding.Fact) -> SchedaFatto {
        .init(id: id, soggetto: Grounding.keywords(f.text).first ?? f.title, proprieta: "dalla fonte", citazione: f.text, sito: f.url, titolo: f.title)
    }
    /// I numeri della frase, ognuno con la frase della fonte da cui viene: in scena.json una cifra senza scheda non passa.
    static func numeri(_ frase: String, citate: [String], schede: [SchedaFatto], domanda: String) -> [SchedaFatto] {
        var out: [SchedaFatto] = []
        for n in Grounding.numbers(frase) {
            guard case .value(let detto) = n.what, detto > 3 || frase.contains(where: { $0.wholeNumberValue == Int(detto) }) else { continue }
            // il valore della scheda e' quello scritto nella fonte: "circa 100" puo' stare su un 97, mai il contrario
            func quale(_ t: String) -> Double? {
                let x = Grounding.numbers(t).compactMap { if case .value(let y) = $0.what { return y } else { return Double?.none } }
                return x.first { abs($0 - detto) <= abs($0) * 1e-9 } ?? (n.about ? x.first { abs($0 - detto) <= abs($0) * 0.08 } : nil)
            }
            let tutte = schede + out, parole = schede.filter { $0.valore == nil }
            guard let s = parole.first(where: { citate.contains($0.id) && quale($0.perIlCodice) != nil }) ?? parole.first(where: { quale($0.perIlCodice) != nil }), let v = quale(s.perIlCodice),
                  !tutte.contains(where: { $0.valore == v && ($0.da ?? []).contains(s.id) }),
                  let id = (1...99).map({ "S\($0)" }).first(where: { i in !tutte.contains { $0.id == i } }) else { continue }
            var x = s
            x.id = id; x.proprieta = "numero detto nella frase"; x.valore = v; x.decimali = v == v.rounded() ? 0 : NumeriIt.decimali(NumeriIt.corto(v)); x.da = [s.id]
            // l'unita' e' la parola dopo il numero, se la fonte la scrive accanto a quello
            let dopo = frase.range(of: #"\d[\d.,]*\d|\d"#, options: .regularExpression).map { frase[$0.upperBound...].split(whereSeparator: { " .,;:?!".contains($0) }).prefix(1).joined() } ?? ""
            if !dopo.isEmpty, frase.components(separatedBy: CharacterSet.decimalDigits.inverted).filter({ !$0.isEmpty }).count <= 3, Grounding.numbers(frase).count == 1, Unita.sigla(dopo) != dopo || dopo.hasPrefix("°") || dopo == "%", Unita.nel(s.perIlCodice, Unita.sigla(dopo)) { x.unita = Unita.sigla(dopo) }
            out.append(x)
        }
        return out
    }
    static func campi(_ r: String) -> [String] { r.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) } }
}

/// Una fonte in inglese e una frase in italiano: le parole non si somigliano, quindi il codice guarda solo numeri, nomi, negazioni e ipotesi. Tutto il resto lo deve
/// confermare il Controllore, una frase alla volta; se non conferma, la frase resta segnalata.
enum Inglese {
    private static let parole: [(String, String)] = [("two", "due"), ("three", "tre"), ("four", "quattro"), ("five", "cinque"), ("six", "6"), ("seven", "sette"), ("eight", "otto"), ("nine", "nove"), ("ten", "dieci"), ("twelve", "dodici"), ("twenty", "venti"), ("fifty", "cinquanta"),
        ("a hundred|one hundred", "cento"), ("a thousand|one thousand", "mille"), ("million", "milioni"), ("billion", "miliardi"), ("percent|per cent", "%"), ("degrees", "gradi"), ("meters|metres", "metri"), ("kilometers|kilometres", "chilometri"), ("miles", "miglia"), ("feet", "piedi"), ("seconds", "secondi"), ("hours", "ore"), ("days", "giorni"), ("years", "anni")]
    /// "1,500 and 3.5" -> "1.500 and 3,5": letti all'italiana sarebbero altri numeri.
    static func numeri(_ t: String) -> String {
        var out = "", c = Array(t)
        for i in c.indices where i > 0 && i + 1 < c.count && c[i - 1].isNumber && c[i + 1].isNumber { if c[i] == "," { c[i] = "." } else if c[i] == "." { c[i] = "," } }
        out = String(c)
        for (p, r) in parole { out = out.replacingOccurrences(of: "\\b(?:\(p))\\b", with: r, options: [.regularExpression, .caseInsensitive]) }
        return out
    }
    /// nil = numeri, nomi e negazioni tornano.
    static func problema(_ frase: String, _ schede: [SchedaFatto], domanda: String) -> String? {
        guard !schede.isEmpty else { return "non dice da quale frase della fonte viene" }
        let fonte = schede.map(\.citazione).joined(separator: " ")
        if let p = Frasi.fuoriFonte(frase, [], [schede.map(\.perIlCodice).joined(separator: " ")], domanda: domanda).first { return p + " che non e' nella fonte" }
        let a = ScriptParser.fold(frase), b = fonte.lowercased()
        func ha(_ t: String, _ r: String) -> String? { t.range(of: "\\b(?:\(r))\\b", options: .regularExpression).map { String(t[$0]) } }
        if let w = ha(a, "non|mai|nessun\\w*|senza|niente|nulla|nemmeno"), ha(b, "not|no|never|none|without|neither|nor|cannot|less|few|only|lack\\w*|prevent\\w*|avoid\\w*|absen\\w+|unable|fail\\w*|lose\\w*|loss|stop\\w*") == nil, !b.contains("n't") { return "dice \"\(w)\" ma la fonte non lo dice" }
        if ha(b, "not|never|cannot") != nil || b.contains("n't"), ha(a, "non|mai|nessun\\w*|senza|niente|nulla|nemmeno|imped\\w+|evit\\w+|manca\\w*|assen\\w+") == nil { return "la fonte nega qualcosa (\"not\"), la frase no" }
        if let w = ha(a, "sempre|tutt[ie]|unic[oaie]|soltanto"), ha(b, "always|all|every|each|any|only|sole\\w*|entire\\w*|constant\\w*") == nil { return "dice \"\(w)\" ma la fonte non lo dice" }
        if ha(b, "may|might|could|possibly|probably|perhaps|hypothes\\w+|suggest\\w*|thought to|believed to|theor(?:y|ies|ized)|likely") != nil, ha(a, "forse|probabil\\w*|potrebb\\w*|puo|possono|ipotes\\w*|si pensa|si ritiene|sembr\\w*") == nil { return "la fonte lo dice come ipotesi: aggiungi \"probabilmente\"" }
        return nil
    }
}

struct Problema: Error, Hashable { var testo: String; init(_ t: String) { testo = t } }

enum Unita {
    private static let nomi: [(sigla: String, detta: String, uno: String)] = [
        ("km", "chilometri", "chilometro"), ("kg", "chili", "chilo"), ("cm", "centimetri", "centimetro"), ("mm", "millimetri", "millimetro"), ("nm", "nanometri", "nanometro"), ("m", "metri", "metro"),
        ("km/h", "chilometri all'ora", "chilometro all'ora"), ("°C", "gradi", "grado"), ("Pa", "pascal", "pascal"), ("kPa", "chilopascal", "chilopascal"), ("%", "per cento", "per cento"), ("g", "grammi", "grammo"),
        ("m²", "metri quadrati", "metro quadrato"), ("cm²", "centimetri quadrati", "centimetro quadrato"), ("l", "litri", "litro"), ("h", "ore", "ora"), ("min", "minuti", "minuto"), ("s", "secondi", "secondo"), ("t", "tonnellate", "tonnellata"),
    ]
    private static let altri = ["chilogrammi": "kg", "chilogrammo": "kg", "gradi celsius": "°C", "gradi centigradi": "°C", "percento": "%", "chilometri orari": "km/h", "hpa": "hPa", "m2": "m²", "cm2": "cm²", "°c": "°C"]
    /// "metri" -> "m"; quello che non si conosce resta com'e' ("lastre").
    static func sigla(_ u: String) -> String {
        let t = u.trimmingCharacters(in: .whitespaces), k = t.lowercased()
        return altri[k] ?? nomi.first { $0.sigla == t || $0.detta == k || $0.uno == k }?.sigla ?? t
    }
    /// L'unita' c'e' nella frase, con la sigla o per esteso.
    static func nel(_ frase: String, _ u: String) -> Bool {
        var forme = [u] + altri.filter { $0.value == u }.map(\.key)
        if let n = nomi.first(where: { $0.sigla == u }) { forme += [n.detta, n.uno] }
        let basso = " " + frase.lowercased() + " "
        for f in forme {
            let e = NSRegularExpression.escapedPattern(for: f.lowercased())
            if basso.range(of: "(?<![a-zà-ù])" + e + "(?![a-zà-ù²2])", options: .regularExpression) != nil { return true }
        }
        let w = ScriptParser.content(frase), k = ScriptParser.content(u)
        return !k.isEmpty && u.count > 3 && k.allSatisfy { x in w.contains { ScriptParser.sameWord(x, $0) } }
    }
    /// Come si legge ad alta voce: "0,54 kg" -> "0,54 chili". Il resto lo fa SpeechText.
    static func detto(_ testo: String) -> String {
        var out = testo
        for n in nomi.sorted(by: { $0.sigla.count > $1.sigla.count }) where n.sigla != "%" {
            let e = NSRegularExpression.escapedPattern(for: n.sigla)
            out = out.replacingOccurrences(of: "(?<=\\d) ?" + e + "(?=$|[\\s.,;:!?])", with: " " + n.detta, options: .regularExpression)
        }
        return out
    }
}
