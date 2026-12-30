import Foundation

/// Il prompt completo, incollato in un messaggio solo: canale, argomento, protagonista e, frase per frase, la voce e "si vede: ...".
/// Qui si legge soltanto, senza AI: quello che c'e' scritto resta un dato e non diventa mai un comando. Le scene le monta Agents/Giro/RegiaScritta.swift.
/// Regge elenchi numerati, grassetti, tabelle, righe vuote, maiuscole, apostrofi curvi e pezzi mancanti: si capisce il possibile, e `manca` dice il resto.
struct CopioneScene: Codable, Hashable, Sendable {
    /// Una cosa da disegnare, com'e' scritta.
    struct Cosa: Codable, Hashable, Sendable {
        var nome: String, aspetto = "", colore = "", pezzi: [String] = []
        var descritta: Bool { !aspetto.isEmpty || !colore.isEmpty }
    }
    /// `libero`: quello che sta dopo "si vede:" senza una chiave sua.
    struct Frase: Codable, Hashable, Sendable {
        var voce = "", cosa = "", dove = "", cambia = "", etichetta = "", libero = ""
        var haScena: Bool { !(cosa + dove + cambia + etichetta + libero).isEmpty }
        var vuota: Bool { voce.isEmpty && !haScena }
    }
    var canale: String? = nil, argomento = "", dove = ""
    var protagonista: Cosa? = nil, altre: [Cosa] = [], frasi: [Frase] = []
    /// Quello che sta sopra le scene senza una chiave sua: "Fai uno short per il canale X".
    var richiesta = ""
    /// Che cosa non c'era o non ho capito, da dire alla persona.
    var manca: [String] = []

    var testo: String { frasi.map(\.voce).joined(separator: "\n") }

    // MARK: le chiavi

    private enum Chiave: String, CaseIterable { case canale, argomento, protagonista, colore, aspetto, pezzi, altre, voce, vede, anima, cosa, dove, cambia, etichetta, salta }
    /// Tutte in minuscolo e senza accenti. Ogni chiave vuole i due punti (o "=" o un trattino staccato) dopo.
    private static let nomi: [(Chiave, String)] = [
        (.canale, "(?:nome del )?canale(?: youtube)?"), (.argomento, "argomento|tema|domanda|titolo(?: del video)?"),
        (.protagonista, "protagonista|soggetto(?: principale)?|personaggio principale|figura principale"),
        (.colore, "(?:il suo )?colore"), (.aspetto, "aspetto|com'?e' fatt[oa]|come e' fatt[oa]|descrizione(?: del protagonista)?"), (.pezzi, "(?:i suoi )?pezzi|(?:le sue )?parti"),
        (.altre, "(?:le )?altre (?:cose|figure)|altri oggetti|(?:le )?cose da disegnare|comparse"),
        (.voce, "(?:la )?voce(?: narrante| fuori campo| da leggere)?|si (?:dice|sente)|parlato|narrazione|narrator[ei]?|narratrice|speaker|voice ?-?over|v\\.?o\\.?|battuta|frase|testo(?: parlato| (?:della |per la )?voce| da leggere| narrato)?|audio"),
        (.vede, "(?:cosa |che cosa )?si vede|immagin[ei]|visiv[oi]|visual[ei]?s?|b-?roll|(?:in|a) video|video|inquadratura|(?:sullo|a) schermo|scena|(?:descrizione|testo) (?:della )?(?:scena|visiva)|grafica|shot"), (.anima, "animazione"),
        (.cosa, "(?:che )?cosa|figur[ae]"), (.dove, "dove|luogo|posto|ambiente|sfondo"),
        (.cambia, "(?:che cosa |cosa )?(?:cambia|succede)|cambiamento|azione|movimento|evento"), (.etichetta, "(?:eventuale )?etichett[ae]|scritta(?: a schermo)?|cartellino|testo (?:a|sullo|su) schermo|(?:testo in )?sovrimpressione"),
        (.salta, "durata|tempo|formato|stile|musica|suoni|tono|note?|regole|frasi|scene|copione|chiusura|hashtag|descrizione video|pubblico|obiettivo|lingua"),
    ]
    private static let tutte = nomi.map(\.1).joined(separator: "|")
    /// Dentro la voce solo "si vede:" apre un'altra cosa: "ecco che cosa cambia: ..." e' una frase da leggere.
    private static let dopoVoce = nomi.filter { [.vede, .anima].contains($0.0) }.map(\.1).joined(separator: "|")
    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    private static let inizio = re("^\\s*(\(tutte))\\s*(?::|=|\\s[-–—]\\s)\\s*"), dentroScena = re("(?:^|[.;,|(\\[/!?»\"\u{201D}]\\s*|\\s[-–—]\\s*)(\(tutte))\\s*[:=]\\s*"), dentroVoce = re("(?:^|[.;,|(\\[/!?»\"\u{201D}]\\s*|\\s[-–—]\\s*)(\(dopoVoce))\\s*[:=]\\s*")
    private static let punto = re(#"^\s*(?:[-•*>·]\s+|(?:frase|scena|blocco|punto|n\.?)\s*\d{1,2}\s*(?:\)|[.:]|[-–—]|$)\s*|\(?\d{1,2}\s*(?:[.)\]:]|[-–—]\s)\s*)"#), numero = re(#"^\s*[-•*>·]?\s*(?:(?:frase|scena|blocco|punto|n\.?)\s*\d|\(?\d{1,2}\s*(?:[.)\]:]|[-–—]\s))"#)

    /// Parole che stanno anche in una lista di preferenze ("Voce: piu' calma, Testo: piu' grande"): da sole non fanno un prompt.
    private static let deboli = "^(?:testo|audio|frase|video|immagin[ei]|sfondo|visiv[oi]|inquadratura|grafica|scena)$"
    private static let perVoce = nomi.first { $0.0 == .voce }!.1, perVista = nomi.first { $0.0 == .vede }!.1

    /// Le chiavi si cercano su una copia piegata, lunga uguale: cosi' gli stessi posti valgono nel testo vero.
    private static func piega(_ s: String) -> String {
        String(s.lowercased().map { c -> Character in
            switch c { case "\u{2019}", "\u{2018}", "`", "´": return "'"
            default: let f = String(c).folding(options: .diacriticInsensitive, locale: Locale(identifier: "it_IT")); return f.count == 1 ? f.first! : c }
        })
    }
    private static func chiave(_ s: String) -> Chiave? { let p = piega(s).trimmingCharacters(in: .whitespaces); return nomi.first { p.range(of: "^(?:\($0.1))$", options: .regularExpression) != nil }?.0 }
    private static func pezzo(_ s: String, _ r: NSRange) -> String { String(Array(s)[r.location..<min(s.count, r.location + r.length)]) }

    /// Grassetti, titoli, tabelle e apostrofi curvi: restano righe semplici.
    private static func righe(_ t: String) -> [String] {
        var out: [String] = [], testata: [String] = []
        // tutto su una riga: "... 2. Voce: ..." va a capo
        let t = sciolto(t).replacingOccurrences(of: #"(?i)[ \t]+(?=\(?\d{1,2}[ \t]*[.)\]:][ \t]*\**[ \t]*(?:la )?(?:voce(?: narrante)?|vo|narratore|si vede)\s*\**\s*:)"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"(?<=[\p{L}\d.!?;])(?<!\d[.)\]:])[ \t]+(?=(?:Canale|Argomento|Protagonista|Pezzi|Altre cose|CANALE|ARGOMENTO|PROTAGONISTA|PEZZI|ALTRE COSE)[ \t]*:)"#, with: "\n", options: .regularExpression)
        for g in t.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n") {
            var r = g.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "").replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: "\u{2018}", with: "'").replacingOccurrences(of: "\u{a0}", with: " ").replacingOccurrences(of: "\t", with: " ")
            r = r.replacingOccurrences(of: #"^\s*(?:#{1,6}\s+|```\w*)"#, with: "", options: .regularExpression).replacingOccurrences(of: #"(?<![\p{L}*])\*(?=\S)|(?<=\S)\*(?![\p{L}*])"#, with: "", options: .regularExpression)
            // "com’è fatto" e "com'e' fatto" sono la stessa chiave
            r = r.replacingOccurrences(of: #"(?i)^(\s*(?:[-•]\s*)?com'?)è(?= fatt)"#, with: "$1e'", options: .regularExpression).replacingOccurrences(of: #"(?i)\bcome è(?= fatt[oa]\s*:)"#, with: "come e'", options: .regularExpression)
            // faccine davanti, e titoletti coi tempi: "Scena 2 (4-10 sec) - Il gancio"
            r = r.replacingOccurrences(of: #"^\s*[\p{So}\p{Cs}\p{Sk}\x{FE0F}\x{200D}]+\s*"#, with: "", options: .regularExpression)
            if let m = r.range(of: #"(?i)^[#*\s]*(?:scena|frase|blocco|shot|clip|parte)\s*\d{1,2}\s*(?=[(\[]\s*\d|[-–—]\s*\d)[^:«"\x{201C}]{0,60}[:*]*\s*$"#, options: .regularExpression) { r = String(r[m].filter(\.isNumber).prefix(1)) + "."; out.append(r); continue }
            if r.range(of: #"^\s*[-–—_=]{3,}\s*$"#, options: .regularExpression) != nil { out.append(""); continue }
            // un titolo da solo: "### Protagonista", "VOCE". "Frasi" e "Scene" aprono solo l'elenco.
            let sola = r.trimmingCharacters(in: CharacterSet(charactersIn: " :"))
            if sola.count < 30, piega(sola).range(of: "^(?:(?:le )?(?:frasi|scene)|copione|testo e scene|frasi e scene)$", options: .regularExpression) != nil { testata = []; out.append(""); continue }
            if sola.count < 30, !r.contains(":"), chiave(sola) != nil { testata = []; out.append(sola + ":"); continue }
            guard r.trimmingCharacters(in: .whitespaces).hasPrefix("|") else { testata = []; out.append(r); continue }
            var c = r.trimmingCharacters(in: .whitespaces).dropFirst().components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            if c.last == "" { c.removeLast() }
            if c.allSatisfy({ $0.range(of: #"^:?-{2,}:?$"#, options: .regularExpression) != nil }) { continue }
            let K = c.map(chiave)
            if K.contains(.voce), K.contains(where: { [.vede, .cosa, .cambia].contains($0) }) { testata = zip(K, c).map { $0 == .salta ? $1 : $0.map(etichettaDi) ?? "note" }; out.append(""); continue }
            if testata.isEmpty { if c.count >= 2, K[0] != nil { out.append(c[0] + ": " + c.dropFirst().joined(separator: ", ")) } else { out.append(c.filter { !$0.isEmpty }.joined(separator: "; ")) }; continue }
            out.append("1.")
            for (k, x) in zip(testata, c) where !x.isEmpty && x.range(of: #"^[-–—]+$"#, options: .regularExpression) == nil { out.append(k + ": " + x) }
        }
        return out
    }
    /// Prima di tutto: un prompt scritto come dati (JSON), i numeri senza punto, e le righe senza i due punti ("1 voce il mare...", "si vede il mare").
    private static func sciolto(_ t: String) -> String {
        if let a = t.firstIndex(of: "{"), let b = t.lastIndex(of: "}"), a < b, let d = try? JSONSerialization.jsonObject(with: Data(t[a...b].utf8)) as? [String: Any] {
            func nome(_ k: String) -> String { k.replacingOccurrences(of: "_", with: " ") }
            func testo(_ x: Any) -> String? { (x as? String) ?? (x as? [String])?.joined(separator: ", ") ?? (x as? NSNumber).map { "\($0)" } }
            let liste = d.values.compactMap { $0 as? [[String: Any]] }.max { $0.count < $1.count } ?? [], quante = liste.count
            /// Prima la voce, poi quello che si vede: in un dizionario l'ordine non c'e'.
            func righe(_ o: [String: Any]) -> [String] {
                let K = o.keys.sorted { a, b in func p(_ k: String) -> Int { switch chiave(nome(k)) { case .canale: 0; case .argomento: 1; case .protagonista: 2; case .voce: 3; case .vede: 4; case nil: 9; default: 5 } }; return (p(a), a) < (p(b), b) }
                return K.flatMap { k -> [String] in
                    if let s = testo(o[k]!) { return ["\(nome(k)): \(s)"] }
                    if let d = o[k] as? [String: Any] { let r = righe(d); return chiave(nome(k)) == nil ? r : ["\(nome(k)): " + r.joined(separator: "; ")] }
                    // il resto non si usa, ma l'elenco dei no lo vede
                    return (o[k] as? [[String: Any]]) == nil || (o[k] as? [[String: Any]])!.count == quante ? [] : ["note: " + "\(o[k]!)".replacingOccurrences(of: "\n", with: " ")]
                }
            }
            if liste.count > 1 { return ([String(t[..<a]).replacingOccurrences(of: "```json", with: "")] + righe(d) + [""] + liste.enumerated().map { "\($0 + 1). " + righe($1).joined(separator: "\n   ") }).joined(separator: "\n") }
        }
        var L = t.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n")
        L = L.map { $0.replacingOccurrences(of: "(?i)^(\\s*\\d{1,2})\\s+(?=\\**(?:\(perVoce))\\**\\s*:)", with: "$1. ", options: .regularExpression) }
        let v = "(?i)^\\s*(?:(\\d{1,2})[.)]?\\s+)?(voce)\\s+(?=\\p{L})", s = "(?i)^\\s*(si vede)\\s+(?=\\p{L})"
        func quante(_ p: String) -> Int { L.filter { $0.range(of: p, options: .regularExpression) != nil }.count }
        if quante(v) >= 3, quante(s) >= 2, quante("(?i)^\\s*(?:\\d{1,2}[.)]?\\s*)?\\**voce\\**\\s*:") == 0 {
            L = L.map { r in
                if let m = r.range(of: v, options: .regularExpression) { let n = r[m].filter(\.isNumber); return (n.isEmpty ? "" : n + ". ") + "voce: " + r[m.upperBound...] }
                return r.replacingOccurrences(of: s, with: "si vede: ", options: .regularExpression).replacingOccurrences(of: "(?i)^\\s*(canale|argomento|protagonista|pezzi)\\s+(?=\\p{L})", with: "$1: ", options: .regularExpression)
            }
        }
        return L.joined(separator: "\n")
    }
    private static func etichettaDi(_ k: Chiave) -> String { k == .vede ? "si vede" : k == .altre ? "altre cose" : k.rawValue }

    // MARK: leggere

    /// Almeno tre frasi con la voce, dette allo stesso modo, e una scena: allora e' un prompt completo. Una lista di preferenze ("Voce: piu' calma / Immagini: meno ripetute") o due frasi da cambiare in un video no.
    /// nil = un messaggio come gli altri, e tutto resta com'era.
    static func leggi(_ messaggio: String) -> CopioneScene? {
        let messaggio = messaggio.contains("{") || messaggio.range(of: "(?i)\\bvoce [^:]*\\n", options: .regularExpression) != nil ? sciolto(messaggio) : messaggio
        guard piega(messaggio).range(of: "(?:\(tutte))\\s*(?:\\*\\*|\\*)?\\s*(?:[:=|]|[-–—])", options: .regularExpression) != nil else { return nil }
        var c = CopioneScene(), testa: [String] = [], ora = Frase(), campo: Chiave?, vista = false, saltate: [String] = [], attesa: String?
        // con che parola e' detta la voce di ogni frase, e se la scena ha una chiave che vale da sola
        var come = "numero", sicura = false, tipi: [(voce: String, vista: Bool)] = [], buttate: [String] = []
        var capo: [Chiave: String] = [:]
        let R = righe(messaggio), conVoce = R.contains { r in campi(senzaPunto(r).0, in: nil).first?.0 == .voce } || R.contains { r in campi(senzaPunto(r).0, in: .protagonista).contains { $0.0 == .voce } }
        func chiudi() { if !ora.vuota { c.frasi.append(ora); tipi.append((come, sicura)) }; ora = Frase(); come = "numero"; sicura = false }
        func metti(_ k: Chiave, _ x: String, ancora: Bool = false) {
            let x = x.trimmingCharacters(in: .whitespaces), dentro = !ora.vuota || !c.frasi.isEmpty
            func su(_ p: WritableKeyPath<Frase, String>, _ separa: String) { ora[keyPath: p] += (ora[keyPath: p].isEmpty || x.isEmpty ? "" : separa) + x }
            switch k {
            case .voce: if !ancora, !ora.voce.isEmpty { chiudi() }; su(\.voce, " ")
            case .vede: if !ancora, ora.haScena, !ora.voce.isEmpty { chiudi() }; su(\.libero, ", ")
            case .anima: if ora.haScena { su(\.cambia, ", ") } else { su(\.libero, ", ") }
            case .cosa where dentro || capo[.protagonista] != nil: if !ancora, !ora.cosa.isEmpty, !ora.voce.isEmpty { chiudi() }; su(\.cosa, " e ")
            case .dove where dentro: su(\.dove, ", ")
            case .cambia: su(\.cambia, ", ")
            case .etichetta: su(\.etichetta, " ")
            case .salta: break
            default: if !dentro || capo[k] == nil { capo[k] = capo[k].map { $0 + "\n" + x } ?? x }
            }
        }
        // una riga numerata senza "voce:" e' la voce di quella frase; se subito sotto c'e' "voce:" era solo un titoletto
        func dopo(_ n: Int) -> Chiave? { R[(n + 1)...].first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.flatMap { let (t, num) = senzaPunto($0); return num ? nil : campi(t, in: nil).first?.0 } }
        for (n, r) in R.enumerated() {
            guard !r.trimmingCharacters(in: .whitespaces).isEmpty else { campo = campo == .altre ? campo : nil; continue }
            let (s, numerata) = senzaPunto(r), F = campi(s, in: campo)
            // un numero nuovo apre una frase nuova; i trattini no: di solito sono i pezzi della stessa
            if numerata, vista, !ora.vuota, !ora.voce.isEmpty, campo != .altre || F.contains(where: { $0.0 == .voce }) { chiudi(); campo = nil }
            if s.isEmpty { continue }
            for (i, (k, x, detta)) in F.enumerated() {
                if let k {
                    if let a = attesa { if k == .vede || k == .cosa, ora.voce.isEmpty || ora.haScena { if !ora.vuota { chiudi() }; ora.voce = a } else { saltate.append(a) }; attesa = nil }
                    vista = vista || k != .salta; campo = k; metti(k, x)
                    if k == .voce { come = piega(detta) } else if [.vede, .anima, .cosa, .cambia].contains(k), detta.range(of: Self.deboli, options: [.regularExpression, .caseInsensitive]) == nil { sicura = true }
                    if k == .salta, !x.isEmpty, piega(detta).range(of: "^(?:frasi|scene|copione|frase)$", options: .regularExpression) == nil { buttate.append(detta.prefix(1).uppercased() + detta.dropFirst().lowercased()) }
                } else if i == 0, numerata, campo != .altre, F.dropFirst().contains(where: { $0.0 == .vede }) || vista && dopo(n) != .voce || !vista && [.vede, .cosa].contains(dopo(n)) { if let a = attesa { saltate.append(a); attesa = nil }; chiudi(); vista = true; ora.voce = x; campo = .voce }
                else if i == 0, !vista { testa.append(x) }
                else if i == 0, let k = campo, k != .salta, !(numerata && k != .altre) { metti(k, x, ancora: true) }
                else if campo == .salta { continue }
                else if numerata, !conVoce { chiudi(); ora.voce = x; campo = .voce }
                else { if let a = attesa { saltate.append(a) }; attesa = x }
            }
        }
        if let a = attesa { saltate.append(a) }
        chiudi()
        c.frasi = c.frasi.map { f in
            var f = f; f.voce = parlata(f.voce); for p in [\Frase.cosa, \.dove, \.cambia, \.etichetta, \.libero] { f[keyPath: p] = asciutta(f[keyPath: p]) }
            if ["nessuna", "nessuno", "niente", "no", "-"].contains(piega(f.etichetta)) { f.etichetta = "" }
            return f
        }
        let parlate = c.frasi.filter { !$0.voce.isEmpty }, T = zip(c.frasi, tipi).filter { !$0.0.voce.isEmpty }.map(\.1), scene = zip(parlate, T).filter { $0.0.haScena }
        func debole(_ v: String) -> Bool { v.range(of: Self.deboli, options: .regularExpression) != nil }
        let forti = T.filter { !debole($0.voce) }.count, uguali = Dictionary(grouping: T.map(\.voce).filter(debole)) { $0 }.values.map(\.count).max() ?? 0, detto = testa.joined(separator: " ")
        // due sole frasi valgono se sopra c'e' di che video si parla: cosi' si puo' dire che e' troppo corto
        guard forti >= 3 || uguali >= 3 || forti == 2 && parlate.count == 2 && scene.count == 2 && scene.allSatisfy(\.1.vista) && (capo[.argomento] != nil || capo[.protagonista] != nil),
              scene.contains(where: \.1.vista) || scene.count >= 2 else { return nil }
        // "Rifai l'ultimo video cosi': frase 2 ...": cambia un video che c'e' gia'
        if piega(detto).range(of: #"\b(?:rifai|rifa'|cambia|correggi|modifica|sostituisci)\b.{0,40}\b(?:ultimo video|ultimo short|frase \d|frasi \d|nel video|del video)\b"#, options: .regularExpression) != nil, parlate.reduce(0, { $0 + $1.voce.split(separator: " ").count }) < 45 { return nil }

        for (i, f) in c.frasi.enumerated() where f.voce.isEmpty { c.manca.append("la scena \(i + 1) non ha la voce: l'ho lasciata fuori") }
        c.frasi = parlate
        c.richiesta = detto
        c.testata(capo, detto)
        if !buttate.isEmpty { let b = buttate.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }; c.manca.append((b.count == 1 ? "la riga \(b[0]) non la uso" : "queste righe non le uso: \(b.joined(separator: ", "))") + " (seguo solo voce e scene)") }
        let senza = parlate.indices.filter { !parlate[$0].haScena }.map { "\($0 + 1)" }
        if !senza.isEmpty { c.manca.append((senza.count == 1 ? "la frase \(senza[0]) non dice" : "le frasi \(senza.joined(separator: ", ")) non dicono") + " che cosa si vede: resto sul protagonista") }
        if let x = saltate.first { c.manca.append("\(saltate.count == 1 ? "una riga non e'" : "\(saltate.count) righe non sono") ne' voce ne' scena e non \(saltate.count == 1 ? "la leggo" : "le leggo"): \"\(x.prefix(50))\"") }
        return c
    }
    /// La riga senza "1.", "- ", "Frase 3:". true = c'era un numero.
    private static func senzaPunto(_ r: String) -> (String, Bool) {
        let p = piega(r), n = numero.firstMatch(in: p, range: NSRange(location: 0, length: (p as NSString).length)) != nil
        var x = r
        for _ in 0..<2 { let q = piega(x) as NSString; if let m = punto.firstMatch(in: q as String, range: NSRange(location: 0, length: q.length)) { x = String((x as NSString).substring(from: m.range.length)) } }
        return (x.trimmingCharacters(in: .whitespaces), n)
    }
    /// I campi di una riga: "Voce: ... Si vede: ...; dove: ...". nil = testo senza chiave.
    private static func campi(_ r: String, in campo: Chiave?) -> [(Chiave?, String, String)] {
        let v = r as NSString, p = piega(r)
        guard (p as NSString).length == v.length else { return [(nil, r, "")] }
        var out: [(Chiave?, String, String)] = [], da = 0, ora = campo, aperta: Chiave?, detta = ""
        while da <= v.length {
            let resto = NSRange(location: da, length: v.length - da)
            let m = ((da == 0 && aperta == nil) || (aperta != nil && ora != .voce) ? inizio.firstMatch(in: p, options: [], range: resto) : nil) ?? (ora == .voce ? dentroVoce : dentroScena).firstMatch(in: p, options: [.withoutAnchoringBounds], range: resto)
            guard let m, let k = chiave((p as NSString).substring(with: m.range(at: 1))) else { let t = v.substring(from: da); if aperta != nil || !t.isEmpty { out.append((aperta, t, detta)) }; break }
            let prima = v.substring(with: NSRange(location: da, length: m.range(at: 1).location - da))
            if aperta != nil || !asciutta(prima).isEmpty { out.append((aperta, prima, detta)) }
            aperta = k; ora = k; detta = v.substring(with: m.range(at: 1)); da = m.range.location + m.range.length
        }
        return out.map { x in
            let t = x.1.trimmingCharacters(in: CharacterSet(charactersIn: " ;,|([-–—/"))
            return (x.0, t.hasSuffix("]") && !t.contains("[") ? String(t.dropLast()) : t, x.2)
        }
    }
    private static func asciutta(_ s: String) -> String { s.trimmingCharacters(in: CharacterSet(charactersIn: " \n\t.;,:|\"\u{201C}\u{201D}«»()[]-–—")) }
    private static func parlata(_ s: String) -> String {
        let t = s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        var x = t.trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{201C}\u{201D}«»;|"))
        if let z = x.last, !".!?…:,".contains(z), !x.isEmpty { x += "." }
        return x
    }

    // MARK: la testata

    private mutating func testata(_ k: [Chiave: String], _ testa: String) {
        let t = Self.piega(testa) as NSString, v = testa as NSString
        func trova(_ p: String) -> String? { Self.re(p).firstMatch(in: t as String, range: NSRange(location: 0, length: t.length)).flatMap { m in (1..<m.numberOfRanges).map { m.range(at: $0) }.first { $0.location != NSNotFound }.map { v.substring(with: $0) } } }
        // tra virgolette il nome finisce dove si chiudono; se no prima di quello che si chiede ("... sul motore a scoppio", "... fai uno short")
        let nomeCanale = #"\bcanale\s*:?\s*(?:["“«]([^"”»\n]{2,60})["”»]|([^"“«”».,;:!?\n]{2,60}?)\s*(?:[.,;:!?]|$|\s(?:con|usando|su|sul|sullo|sulla|sui|sugli|sulle|sull'\w*|fai|fammi|crea|prepara|dove|in cui|che|spiega|segui)\b))"#
        canale = k[.canale].map(Self.asciutta) ?? (v.length == t.length ? trova(nomeCanale).map(Self.asciutta) : nil)
        // il canale non fa parte dell'argomento
        let senza = v.length == t.length ? canale.flatMap { c in testa.range(of: #"(?i)(?:\b(?:per|su|sul|nel|del)\s+(?:il\s+)?)?\bcanale\s*:?\s*["“«]?\s*"# + NSRegularExpression.escapedPattern(for: c) + #"\s*["”»]?"#, options: .regularExpression).map { testa.replacingCharacters(in: $0, with: " ") } } ?? testa : testa
        argomento = k[.argomento].map(Self.asciutta) ?? Self.primo(#"\b(?:spieg(?:hi|a|ami|are|ando|o)|parla di|(?:sull')?argomento:?|(?:short|video|fammelo|fallo) \s*(?:verticale )?(?:su|sul|sullo|sulla|sui|sulle|sugli))\s+(.{3,80}?)(?= per il canale| sul canale|, segui|[.;:!?]|$)"#, senza).map(Self.asciutta) ?? Self.primo(#"\b(?:short|video|titolo)\s*[-–—:]\s*([^\n"“«]{8,80}?\?)"#, senza).map(Self.asciutta) ?? ""
        dove = k[.dove].map(Self.asciutta) ?? ""
        protagonista = k[.protagonista].flatMap(Self.cosa)
        if protagonista == nil, k[.aspetto] != nil || k[.colore] != nil { manca.append("c'e' com'e' fatto il protagonista ma non il suo nome (riga \"Protagonista: ...\")") }
        if let a = k[.aspetto].map(Self.asciutta), !a.isEmpty, var p = protagonista { p.aspetto = p.aspetto.isEmpty ? a : p.aspetto + ", " + a; if p.colore.isEmpty { p.colore = Self.colore(a) ?? "" }; protagonista = p }
        if let x = k[.colore].map(Self.asciutta), !x.isEmpty { protagonista?.colore = Self.colore(x) ?? x }
        if let p = k[.pezzi] { protagonista?.pezzi = Self.elenco(p) }
        altre = (k[.altre] ?? "").split(whereSeparator: { "\n;".contains($0) }).compactMap { Self.cosa(String($0)) }.filter { x in x.nome != protagonista?.nome }
        if [k[.protagonista], k[.aspetto]].contains(where: { ($0?.count ?? 0) > Self.massimo }) { manca.append("la descrizione del protagonista e' lunga: ne uso le prime \(Self.massimo) lettere") }
        if canale == nil { manca.append("manca il canale (riga \"Canale: ...\")") }
        if argomento.isEmpty { manca.append("manca l'argomento (riga \"Argomento: ...\"): uso la prima frase come titolo") }
        if protagonista == nil { manca.append("manca il protagonista (riga \"Protagonista: nome, com'e' fatto, colore\"): prendo la cosa che si vede di piu'") }
        else if protagonista?.colore.isEmpty == true { manca.append("non dici di che colore e' il protagonista: scelgo io") }
    }
    private static func primo(_ p: String, _ s: String) -> String? { let v = s as NSString; return re(p).firstMatch(in: s, range: NSRange(location: 0, length: v.length)).map { v.substring(with: $0.range(at: 1)) } }
    static func elenco(_ s: String) -> [String] {
        s.replacingOccurrences(of: #"\s+e\s+"#, with: ", ", options: .regularExpression).split(whereSeparator: { ",;\n".contains($0) }).map { nuda(String($0)) }.filter { (3...30).contains($0.count) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
    /// Senza articolo davanti e in minuscolo.
    static func nuda(_ s: String) -> String { asciutta(s).lowercased().replacingOccurrences(of: #"^(?:(?:il|lo|la|i|gli|le|un|uno|una|dei|degli|delle)\s+|l'\s*|un'\s*|dell'\s*)"#, with: "", options: .regularExpression) }

    /// "un sottomarino giallo, lungo e affusolato, con la torretta (pezzi: elica, timone)".
    static let massimo = 240
    static func cosa(_ s: String) -> Cosa? {
        var t = asciutta(s.replacingOccurrences(of: #"(?i)^\s*(?:[-•*]\s*|nome\s*:\s*)"#, with: "", options: .regularExpression)), x = Cosa(nome: "")
        if let r = t.range(of: #"(?i)[.;,(]?\s*(?:i suoi )?(?:pezzi|parti)\s*(?:da vedere)?\s*[:=]\s*"#, options: .regularExpression) { x.pezzi = elenco(String(t[r.upperBound...])); t = asciutta(String(t[..<r.lowerBound])) }
        t = t.replacingOccurrences(of: #"(?i)\bcom.?[eè].? fatt[oa]\s*[:=]\s*"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?i)[,;(]?\s*(?:il suo )?colore\s*[:=]\s*"#, with: ", ", options: .regularExpression)
        let fine = t.range(of: #"\s*(?:[,;:(=.]|\s[-–—]\s|\s(?:con|che|di colore|color|visto|vista|fatto|fatta|in)\s)"#, options: [.regularExpression, .caseInsensitive])
        var nome = nuda(fine.map { String(t[..<$0.lowerBound]) } ?? t), resto = fine.map { asciutta(String(t[$0.lowerBound...])) } ?? ""
        x.colore = colore(nome) ?? colore(resto) ?? ""
        // "sottomarino giallo": il nome e' sottomarino, il colore va con l'aspetto
        var w = nome.split(separator: " ").map(String.init)
        if let i = w.indices.dropFirst().first(where: { diColore(w[$0]) }) { let c = w[i...].joined(separator: " "); w = Array(w[..<i]); resto = resto.isEmpty ? c : c + ", " + resto }
        if w.count > 4 { resto = w[3...].joined(separator: " ") + (resto.isEmpty ? "" : ", " + resto); w = Array(w[..<3]) }
        nome = w.joined(separator: " ")
        guard nome.count >= 2, nome.contains(where: \.isLetter) else { return nil }
        x.nome = String(nome.prefix(40)); x.aspetto = String(resto.replacingOccurrences(of: "\n", with: ", ").prefix(massimo))
        return x
    }

    /// I colori che si dicono in italiano e il loro nome per chi disegna. Uno solo per cosa: con piu' colori il disegno veniva peggio (misurato, FiguraGenerata.descritta).
    static let colori: [(String, String)] = [("ross[oaie]", "red"), ("giall[oaie]", "yellow"), ("verd[ei]", "green"), ("blu", "blue"), ("azzurr[oaie]|celest[ei]", "light blue"), ("aranci(?:o|one|oni)|arancion[ei]", "orange"), ("viola", "purple"), ("rosa", "pink"),
        ("bianc(?:o|a|hi|he)", "white"), ("ner[oaie]", "black"), ("grig(?:io|ia|i|ie)", "gray"), ("marron[ei]", "brown"), ("beige", "beige"), ("sabbia", "sandy"), ("dorat[oaie]|oro", "golden"), ("argentat[oaie]|argento", "silver"), ("ramat[oaie]|rame", "copper"), ("turchese", "turquoise")]
    /// "grigio acciaio", "di un bel giallo" -> la parola del colore, con chiaro o scuro.
    static func colore(_ s: String) -> String? {
        let w = piega(s).split { !$0.isLetter }.map(String.init)
        for (i, x) in w.enumerated() where colori.contains(where: { x.range(of: "^(?:\($0.0))$", options: .regularExpression) != nil }) {
            return x + (i + 1 < w.count && w[i + 1].range(of: "^(?:chiar|scur)[oaie]$", options: .regularExpression) != nil ? " " + w[i + 1] : "")
        }
        return nil
    }
    static func diColore(_ w: String) -> Bool { colori.contains { piega(w).range(of: "^(?:\($0.0))$", options: .regularExpression) != nil } }
    static func coloreInglese(_ s: String) -> String {
        let w = piega(s).split(separator: " ").map(String.init)
        guard let x = w.first, let c = colori.first(where: { x.range(of: "^(?:\($0.0))$", options: .regularExpression) != nil })?.1 else { return "" }
        return (w.contains { $0.hasPrefix("scur") } ? "dark " : w.contains { $0.hasPrefix("chiar") } ? "light " : "") + c.replacingOccurrences(of: "light ", with: w.count > 1 ? "" : "light ")
    }

    // MARK: prima di fare

    /// Il prompt per l'elenco dei no, con tutto quello che c'e' scritto meno due cose che sono del formato e non richieste: la chiave "etichetta:" (quando il suo valore non parla di AI),
    /// e la frase fatta "usa il testo della voce parola per parola", che parla del testo scritto qui sotto e non di quello di un altro. nil = non e' un prompt con le scene.
    static func perControllo(_ messaggio: String) -> String? {
        guard leggi(messaggio) != nil else { return nil }
        let nome = nomi.first { $0.0 == .etichetta }!.1, ai = #"(?![^\n;|]*\b(?:ai|ia|a\.i\.|intelligenz\w*|artificial\w*|generat\w*|sintetic\w*|contenut\w*|disclos\w*)\b)"#
        let chiavi = "(?im)(^[\\s\\d.)*\\-•|]*|[;|(,]\\s*|\")\\**(?:\(nome))\\**\"?\\s*(?:\\**\\s*:|(?=\\|))" + ai
        return messaggio.replacingOccurrences(of: chiavi, with: "$1 ", options: .regularExpression).components(separatedBy: "\n").map { r in
            var out = "", ora = ""
            for c in r { ora.append(c); if ".!;".contains(c) { if !leggiCosi(ora) { out += ora }; ora = "" } }
            return leggiCosi(ora) ? out : out + ora
        }.joined(separator: "\n")
    }
    private static let parolePermesse = Set("usa leggi metti segui tieni mantieni riporta recita il lo la le i gli l un uno una del della delle dei e ed a in nel con per testo testi voce voci frase frasi narrazione parola parole cosi com come scritto scritta scritti scritte alla lettera tale quale esattamente solo qui sotto seguente seguenti immagine immagini descritta descritte scena scene indicata indicate senza cambiare cambiarlo cambiarla modificare niente nulla nessuna ogni tutto tutta tutte sempre ordine".split(separator: " ").map(String.init))
    /// Tutte le parole sono di quelle: basta un nome, un film o "questo video" e la frase va al controllo come prima.
    private static func leggiCosi(_ s: String) -> Bool {
        let w = piega(s).split { !$0.isLetter }.map(String.init)
        return w.count >= 4 && w.contains { ["voce", "voci", "testo", "frasi", "narrazione"].contains($0) } && w.allSatisfy(parolePermesse.contains)
    }

    /// Sembra un prompt con voce e scene ma non si legge: si dice, e non si inventa un altro video. Tre righe che parlano di immagini e tre di voce, o tre scene numerate.
    static func somiglia(_ messaggio: String) -> Bool {
        guard messaggio.split(whereSeparator: \.isWhitespace).count >= 40, leggi(messaggio) == nil else { return false }
        let L = piega(messaggio).replacingOccurrences(of: "*", with: "").components(separatedBy: "\n")
        func quante(_ p: String) -> Int { L.filter { $0.range(of: p, options: .regularExpression) != nil }.count }
        let davanti = #"^[^\p{L}\d]*(?:\d{1,2}\W+)?"#
        let vede = quante(davanti + "(?:\(perVista)|visual\\w*|screen|image|picture)\\b") + quante(#"[\[(]\s*(?:immagin\w*|scena|visual\w*|si vede|video|image)\b"#)
        let voce = quante(davanti + "(?:\(perVoce)|narrat\\w*|text|voice\\w*)\\b") + quante(#"^\W*\d{0,2}\W*["“«]"#), titoli = quante(#"^\W*(?:scena|scene|frase|shot|clip)\s*\d"#)
        return vede >= 3 && (voce >= 3 || titoli >= 3)
    }
    static let formato = "Sembra un prompt con la voce e le scene, ma cosi' non lo so leggere. Non ho fatto niente, per non inventare un altro video. Rimandamelo scritto cosi':\n\nCanale: il nome del canale\nArgomento: la domanda del video\nProtagonista: che cos'e', com'e' fatto, un colore\n\n1. Voce: la frase da leggere.\n   Si vede: che cosa, dove, che cosa cambia\n2. Voce: ...\n   Si vede: ..."

    /// Quello che si dice alla persona, corto.
    static func dice(_ m: [String]) -> String? {
        guard !m.isEmpty else { return nil }
        return m.prefix(8).map { "- " + $0 }.joined(separator: "\n") + (m.count > 8 ? "\n- e altre \(m.count - 8) cose piccole" : "")
    }
}
