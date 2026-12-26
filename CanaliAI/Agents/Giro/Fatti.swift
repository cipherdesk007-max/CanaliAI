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
                     citazione: String(citazione.prefix(400)), sito: sito, verifica: citazione.isEmpty || !sito.hasPrefix("https://") ? "da_riaprire" : "letta")
    }
    /// Come lo vede Grounding: titolo e testo, per la regola contro i numeri scambiati.
    var fatto: Grounding.Fact { .init(title: "", text: "\(soggetto) \(proprieta) \(scritto) \(condizione). " + (valore == nil ? citazione : ""), article: 0, index: 0, url: sito) }
}

/// Una riga del modello che non va: si richiede solo quella.
struct RigaRotta: Hashable, Sendable {
    var testo: String, motivo: String
}

/// Il lettore delle righe del Notaio. Il modello indica la frase col numero e scrive soggetto, proprieta' e valore;
/// la citazione la mette il codice, e il valore passa solo se in quella frase c'e' davvero, con la sua unita' e per quella cosa.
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
    static func campi(_ r: String) -> [String] { r.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) } }

    private static let conti: Set<String> = ["somma", "differenza", "prodotto", "rapporto", "complemento", "aumento", "converti"]
    private static let vuoti: Set<String> = ["", "-", "–", "—", "nessuno", "nessuna", "n/a", "/", "no"]

    /// "S3 | soggetto | proprieta' | valore | unita' | condizione | [n]". `gia`: le schede buone scritte sopra (servono ai conti).
    static func scheda(_ riga: String, fonti: [Grounding.Fact], gia: [SchedaFatto]) -> Result<SchedaFatto, Problema> {
        var c = campi(pulita(riga))
        guard let id = c.first?.uppercased(), id.range(of: #"^S\d{1,2}$"#, options: .regularExpression) != nil else { return .failure(.init("comincia con S1, S2...")) }
        if gia.contains(where: { $0.id == id }) { return .failure(.init("\(id) c'e' gia'")) }
        // il numero della frase e' l'ultimo [n] della riga, ovunque l'abbia messo
        var n: Int?
        if let i = c.lastIndex(where: { $0.range(of: #"\[\s*\d{1,2}\s*\]"#, options: .regularExpression) != nil }), let r = c[i].range(of: #"\d{1,2}(?=\s*\])"#, options: .regularExpression) {
            n = Int(c[i][r])
            c[i] = c[i].replacingOccurrences(of: #"\[\s*\d{1,2}\s*\]"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            if c[i].isEmpty || i == c.count - 1 { c.remove(at: i) }
        }
        guard c.count >= 3, ScriptParser.words(c[1]).count > 0, ScriptParser.words(c[2]).count > 0 else { return .failure(.init("servono soggetto, proprieta', valore, unita', condizione e [numero della frase]")) }
        while c.count < 6 { c.append("") }
        var s = SchedaFatto(id: id, soggetto: Grounding.accents(c[1]), proprieta: Grounding.accents(c[2]))
        s.condizione = vuoti.contains(c[5].lowercased()) ? "" : c[5]
        var valore = c[3], unita = vuoti.contains(c[4].lowercased()) ? "" : c[4]

        // un conto fra schede: = rapporto S3 S2
        if valore.hasPrefix("=") {
            let p = valore.dropFirst().split(whereSeparator: { " (),".contains($0) }).map(String.init)
            guard let k = p.first?.lowercased(), conti.contains(k) else { return .failure(.init("conto sconosciuto; ammessi: " + conti.sorted().joined(separator: ", "))) }
            let da = p.dropFirst().map { $0.uppercased() }, usate = da.compactMap { d in gia.first { $0.id == d && $0.valore != nil } }
            guard !da.isEmpty, usate.count == da.count else { return .failure(.init("il conto usa schede senza numero o che non ci sono sopra")) }
            // mai sommare o confrontare cose con unita' diverse
            if ["somma", "differenza", "rapporto", "aumento"].contains(k), Set(usate.map(\.unita)).count > 1 { return .failure(.init("le schede del conto hanno unita' diverse")) }
            if ["somma", "differenza"].contains(k), unita != usate[0].unita { return .failure(.init("l'unita' del risultato deve essere \(usate[0].unita)")) }
            s.conto = k; s.da = Array(da); s.unita = unita; s.valore = 0
            let F = Dictionary(uniqueKeysWithValues: gia.compactMap(\.perLaScena).map { ($0.id, $0) })
            guard let f = s.perLaScena, let v = ControlloScena.calcola(f, F) else { return .failure(.init("il conto non si puo' fare")) }
            s.valore = v; s.decimali = v == v.rounded() ? 0 : abs(v) < 10 ? 2 : abs(v) < 100 ? 1 : 0
            s.citazione = usate.map(\.scritto).joined(separator: ", "); s.sito = usate[0].sito; s.titolo = usate[0].titolo
            return .success(s)
        }
        // parole nel posto del numero ("proteggere | dai graffi"): e' un fatto a parole, scritto un campo piu' in la'
        if !vuoti.contains(valore.lowercased()), !valore.contains(where: \.isNumber), NumeriIt.leggi(valore) == nil, Grounding.numbers(valore).isEmpty {
            s.proprieta += " " + Grounding.accents([valore, unita, s.condizione].filter { !$0.isEmpty }.joined(separator: " "))
            valore = "-"; unita = ""; s.condizione = ""
        }
        guard let n, fonti.indices.contains(n - 1) else { return .failure(.init("manca il numero della frase usata, per esempio [2]")) }
        let f = fonti[n - 1]
        s.fonte = n - 1; s.citazione = f.text; s.sito = f.url.replacingOccurrences(of: "http://", with: "https://"); s.titolo = f.title
        if vuoti.contains(valore.lowercased()) {
            // fatto a parole: quello che dice deve stare nella frase
            let sost = Grounding.support(s.soggetto + " " + s.proprieta, f.title + " " + f.text)
            return sost >= 0.5 ? .success(s) : .failure(.init("la frase [\(n)] non dice questo"))
        }
        // "3 lastre" nel campo del valore: l'unita' e' li'
        if NumeriIt.leggi(valore) == nil, let r = valore.range(of: #"^-?[\d.,]*\d"#, options: .regularExpression) {
            if unita.isEmpty { unita = String(valore[r.upperBound...]).trimmingCharacters(in: .whitespaces) }
            valore = String(valore[r])
        }
        var v = NumeriIt.leggi(valore)
        if v == nil, case .value(let x)? = Grounding.numbers(valore).first?.what { v = x }
        guard let v else { return .failure(.init("il valore deve essere un numero, oppure - se il fatto e' a parole")) }
        s.valore = v; s.decimali = NumeriIt.decimali(valore); s.unita = Unita.sigla(unita)
        if let no = valoreNellaFrase(s, f.text) { return .failure(.init(no)) }
        return .success(s)
    }

    /// nil = la frase contiene quel valore, con quell'unita', detto di quella cosa.
    static func valoreNellaFrase(_ s: SchedaFatto, _ frase: String) -> String? {
        guard let v = s.valore else { return nil }
        func ha(_ t: String) -> Bool { Grounding.numbers(t).contains { if case .value(let x) = $0.what { return abs(x - abs(v)) <= abs(v) * 1e-9 }; return false } }
        guard ha(frase) else { return "il valore \(NumeriIt.scrivi(v, s.decimali)) non e' scritto in quella frase" }
        if !s.unita.isEmpty, !Unita.nel(frase, s.unita) { return "l'unita' \"\(s.unita)\" non e' scritta in quella frase" }
        // piu' numeri nella stessa frase: il pezzo col valore deve parlare di questa cosa almeno quanto gli altri pezzi coi numeri
        let pezzi = frase.replacingOccurrences(of: #"(?:[,;:]\s+|\s+(?:e|ma|mentre|contro|invece|oppure)\s+)"#, with: "\u{1}", options: .regularExpression).split(separator: "\u{1}").map(String.init)
        let miei = pezzi.filter(ha), altri = pezzi.filter { !ha($0) && Grounding.numbers($0).contains { if case .value(let x) = $0.what { return x > 3 }; return false } }
        let chi = ScriptParser.content(s.soggetto + " " + s.proprieta + " " + s.condizione)
        func lega(_ p: String) -> Int { let w = ScriptParser.content(p); return chi.filter { k in w.contains { ScriptParser.sameWord(k, $0) } }.count }
        if let a = altri.map(lega).max(), a > miei.map(lega).max() ?? 0 { return "in quella frase \(NumeriIt.scrivi(v, s.decimali)) e' il numero di un'altra cosa" }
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
