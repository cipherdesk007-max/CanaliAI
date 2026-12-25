import Foundation

/// Un giorno detto a voce: "domani", "venerdi' alle 18", "il 12 marzo".
struct Quando: Equatable, Codable {
    enum Giorno: Equatable, Codable { case fra(Int), settimana(Int), data(Int, Int) }   // settimana: 1 = domenica
    var giorno: Giorno
    var ora: Int? = nil
    var minuto = 0

    static let settimana = ["domenica", "lunedi", "martedi", "mercoledi", "giovedi", "venerdi", "sabato"]
    static let mesi = ["gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio", "agosto", "settembre", "ottobre", "novembre", "dicembre"]

    /// L'inizio del giorno. Un giorno della settimana e' sempre il prossimo (mai oggi).
    func data(da adesso: Date = Date(), _ cal: Calendar = .current) -> Date? {
        let oggi = cal.startOfDay(for: adesso)
        switch giorno {
        case .fra(let n): return cal.date(byAdding: .day, value: n, to: oggi)
        case .settimana(let g): return cal.nextDate(after: adesso, matching: DateComponents(weekday: g), matchingPolicy: .nextTime).map { cal.startOfDay(for: $0) }
        case .data(let g, let m):
            guard let d = cal.nextDate(after: oggi.addingTimeInterval(-1), matching: DateComponents(month: m, day: g), matchingPolicy: .strict) else { return nil }
            return cal.startOfDay(for: d)
        }
    }

    static let parola = #"(?:oggi|stasera|domani|dopodomani|(?:luned|marted|mercoled|gioved|venerd)(?:ì|i'|i\u2019|i)|sabato|domenica|(?:il )?\d{1,2} (?:gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre))(?![\p{L}\p{N}])(?: prossim[oa])?(?: (?:sera|mattina|pomeriggio))?(?:\s*(?:alle|ore|verso le)(?: ore)?\s*\d{1,2}(?:[:.]\d{2})?)?"#
    static func leggi(_ s: String) -> Quando? {
        let t = ScriptParser.fold(s).replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "\u{2019}", with: "")
        var q: Quando?
        if t.contains("dopodomani") { q = Quando(giorno: .fra(2)) } else if t.contains("domani") { q = Quando(giorno: .fra(1)) }
        else if t.contains("oggi") || t.contains("stasera") { q = Quando(giorno: .fra(0)) }
        else if let i = settimana.firstIndex(where: { t.contains($0) }) { q = Quando(giorno: .settimana(i + 1)) }
        else if let m = mesi.firstIndex(where: { t.contains($0) }), let g = t.split(whereSeparator: { !$0.isNumber }).first.flatMap({ Int($0) }), (1...31).contains(g) { q = Quando(giorno: .data(g, m + 1)) }
        guard var r = q else { return nil }
        if let h = ScriptParser.find(#"(?:alle|ore|verso le)(?: ore)?\s*\d{1,2}(?:[:.]\d{2})?"#, in: t) {
            let n = t[h].split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            if let o = n.first, o < 24 { r.ora = o; r.minuto = n.count > 1 && n[1] < 60 ? n[1] : 0 }
        } else if t.contains("sera") { r.ora = 20 } else if t.contains("mattina") { r.ora = 9 } else if t.contains("pomeriggio") { r.ora = 17 }
        return r
    }
    /// Quando deve uscire un video: serve un giorno detto davvero ("maggio" in un titolo non basta) o almeno un'ora, che vale per
    /// oggi o, se e' gia' passata, per domani.
    static func uscita(_ s: String, da adesso: Date = Date(), _ cal: Calendar = .current) -> Quando? {
        let t = ScriptParser.fold(s).replacingOccurrences(of: "\u{2019}", with: "'")
        if ScriptParser.find(#"(?<![\p{L}\p{N}])"# + parola, in: t) != nil { return leggi(s) }
        guard let r = ScriptParser.find(#"\b(?:alle|per le|verso le|ore)(?: ore)?\s*\d{1,2}(?:[:.]\d{2})?\b"#, in: t) else { return nil }
        let n = t[r].split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard let o = n.first, o < 24 else { return nil }
        let m = n.count > 1 && n[1] < 60 ? n[1] : 0
        return Quando(giorno: .fra(cal.date(bySettingHour: o, minute: m, second: 0, of: adesso).map { $0 > adesso } == true ? 0 : 1), ora: o, minuto: m)
    }
}

/// Quello che si puo' dire al piano con parole normali. I comandi semplici si capiscono qui, senza modello.
/// Le parole devono tornare TUTTE: una frase piu' complicata non si indovina, la legge il modello.
enum ComandoPiano: Equatable {
    /// `soloPiano`: "aggiungi al piano…", si segna e basta.
    struct Dettato: Equatable, Codable { var testo: String; var quando: Quando?; var lungo: Bool?; var indicazioni: Indicazioni; var soloPiano: Bool? = nil }
    case scegli(si: [Int], no: [Int], altre: Bool?)      // altre: true = approva tutte le altre, false = scartale
    case nonChiaro                                       // numeri si', ma il verdetto e' ambiguo: si chiede
    case fissa([Int], Quando)                            // "domani fai la 2 e la 3": spostate E approvate
    case questa(Bool)
    case sposta(Int, Quando), prima(Int, di: Int?), cambia(Int, String)
    case detta([Dettato])
    case forse([Dettato])                                 // sembra un argomento ma non ha detto "video": si chiede
    case quanti(Int, String)                              // "due video sui lupi": servono gli argomenti
    case serie(String, puntate: Int?, lungo: Bool), rubrica(String, giorno: Int, lungo: Bool)
    case proponi(Int?), mostra, oggi, decide(ChiDecide), si, no, controlla, commenti, quota, playlist
    case titolo(String)                                   // "cambia il titolo dell'ultimo video in …"

    private static let ordinali = ["prima", "seconda", "terza", "quarta", "quinta", "sesta", "settima", "ottava", "nona", "decima"]
    private static func numero(_ w: String) -> Int? {
        if let n = Int(w), (1...40).contains(n) { return n }
        if w == "ultima" { return -1 }
        if let i = ordinali.firstIndex(of: w) { return i + 1 }
        return ["una": 1, "due": 2, "tre": 3, "quattro": 4, "cinque": 5, "sei": 6, "sette": 7, "otto": 8, "nove": 9, "dieci": 10][w]
    }
    private static func gruppi(_ modello: String, _ s: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: modello, options: [.caseInsensitive]), let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
    }
    /// Con l'articolo: "fai la 2", mai "fai 2".
    private static let nArt = #"(?:la |l')(?:idea |numero |n\.? ?)?(?:\d{1,2}|ultima|prima|seconda|terza|quarta|quinta|sesta|settima|ottava|nona|decima)"#
    private static let n = #"(?:la |il |l')?(?:idea |numero |n\.? ?)?(\d{1,2}|ultima|prima|seconda|terza|quarta|quinta|sesta|settima|ottava|nona|decima)"#

    static func leggi(_ messaggio: String) -> ComandoPiano? {
        let s = messaggio.trimmingCharacters(in: CharacterSet(charactersIn: " .!\n\t")).replacingOccurrences(of: "\u{2019}", with: "'")
        let t = ScriptParser.fold(s).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
            .replacingOccurrences(of: #"^si'(?=[ ,]|$)"#, with: "si", options: .regularExpression)      // come lo scrive l'app: "si'"
        guard !t.isEmpty, s.count <= 400 else { return nil }
        func e(_ p: String) -> Bool { gruppi("^(?:\(p))$", t) != nil }

        if e(#"(?:si|ok|okay|va bene|perfetto|confermo|d'accordo|certo|procedi|si,? (?:grazie|va bene|procedi|confermo|fallo|pubblica(?:lo)?|mettil[oa]))"#) { return .si }
        if e(#"(?:no|no,? grazie|annulla|lascia stare|lascia perdere|non farlo|non pubblicarlo|niente)"#) { return .no }
        if e(#"(?:decido io|voglio decidere io|scelgo io)(?: (?:gli argomenti|tutto|i video))?(?: (?:su|per|nel canale) .{2,40})?"#) { return .decide(.io) }
        if e(#"(?:decidiamo insieme|scegliamo insieme|facciamo insieme|insieme)(?: (?:su|per|nel canale) .{2,40})?"#) { return .decide(.insieme) }
        if e(#"(?:fai tutto tu|decidi tu(?: tutto)?|fa(?:i)? tutto (?:da sol[oa]|lui)|pensaci tu)(?: (?:su|per|nel canale) .{2,40})?"#) { return .decide(.lui) }
        if e(#"(?:fammi vedere |mostrami |mostra |vediamo |qual e' |com'e' )?(?:il piano|le idee|il programma)(?: (?:di|del|per) .{2,40})?|(?:che cosa|cosa|che) (?:c'e' in programma|abbiamo in programma|esce questa settimana|hai in programma)|che idee (?:hai|ci sono)"#) { return .mostra }
        if e(#"(?:cosa devo fare(?: oggi)?|cosa (?:aspetta|aspetti da) me|cosa c'e' da fare|che si fa oggi|oggi|cosa esce(?: oggi| domani)?|c'e' qualcosa (?:per me|da approvare))"#) { return .oggi }
        if let g = gruppi(#"^(?:(?:ok|allora),? )?(?:(?:proponi(?:mi)?|dammi|suggeriscimi|trova(?:mi)?|cerca(?:mi)?)\s+(?:(?=idee|proposte|argomenti|altre))?|(?:fammi|voglio|vorrei|mi servono|preparami)\s+(?!idee))?(?:(?:altre )?(\d{1,2}|delle|altre|due|tre|quattro|cinque|sei)\s+|(?<=\s)(?=idee|proposte|argomenti))(?:altre\s+)?(?:idee|proposte|argomenti)(?: (?:nuov[ei]|per|su) ?.{0,40})?$"#, t) { return .proponi(numero(g[1])) }
        if e(#"(?:(?:proponi(?:mi)?|dammi|suggeriscimi|trova(?:mi)?|voglio|vorrei) )(?:un'(?:altra )?idea|una proposta|un argomento)"#) { return .proponi(1) }
        if e(#"(?:controlla|sistema|guarda|migliora) (?:il |tutto il )?(?:canale|profilo)(?: .{2,40})?|cosa manca (?:al|sul|nel) (?:canale|profilo)(?: .{2,40})?"#) { return .controlla }
        if e(#"(?:leggi|mostrami|mostra|fammi vedere|guarda|rispondi ai|vediamo) ?(?:i |gli ultimi )?commenti(?: .{2,40})?|(?:cosa dicono|ci sono) (?:nei |i )?commenti(?: .{2,20})?"#) { return .commenti }
        if e(#"(?:quanta quota (?:ho|resta|c'e')|quota(?: (?:youtube|di oggi))?|quanti video posso (?:ancora )?caricare(?: oggi)?)(?: .{2,20})?"#) { return .quota }
        if e(#"(?:crea|fai|prepara|proponi(?:mi)?) (?:le|una|delle) playlist(?: .{2,40})?"#) { return .playlist }
        if e(#"(?:questa|quella|quest'idea)(?: qui)? (?:no|non mi piace)|(?:no,? )?(?:questa|quella) no|scarta(?:la)?|non mi piace|non mi convince"#) { return .questa(false) }
        if e(#"(?:questa|quella) (?:si|va bene|mi piace)|(?:ok|si) questa|mi piace|approvata?|falla"#) { return .questa(true) }

        // originale (con maiuscole) per i testi, piegato per i comandi
        if let g = gruppi(#"^(?:cambia|modifica|metti) il titolo (?:dell'ultimo(?: video)?|del video|dell'ultimo short) (?:in|con|a)[:\s]+(.{3,120})$"#, s) { return .titolo(g[1].trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{201C}\u{201D}«»"))) }
        let elenco = "(\(nArt)(?:(?:\\s*,\\s*|\\s+e\\s+)\(nArt))*)", fallo = "(?:fai uscire|fai|facciamo|prepara|pubblica|voglio)"
        func numeri(_ x: String) -> [Int] { ScriptParser.words(x).compactMap(numero) }
        if let g = gruppi("^(\(Quando.parola))[ :,]+(?:\(fallo)|esce|escono)\\s+\(elenco)$", s), let q = Quando.leggi(g[1]) { return .fissa(numeri(g[2]), q) }
        if let g = gruppi("^\(fallo)\\s+\(elenco)\\s+(?:a |per |al |di )?(\(Quando.parola))$", s), let q = Quando.leggi(g[2]) { return .fissa(numeri(g[1]), q) }
        if let g = gruppi("^\(elenco)\\s+(?:falla|falle|facciamola|facciamole|la voglio|le voglio)\\s+(?:a |per |al |di )?(\(Quando.parola))$", s), let q = Quando.leggi(g[2]) { return .fissa(numeri(g[1]), q) }
        if let g = gruppi("^(?:sposta(?:la)?|metti)\\s+\(n)\\s+(?:a |per |al |di )?(\(Quando.parola))$", s), let x = numero(ScriptParser.fold(g[1])), let q = Quando.leggi(g[2]) { return .sposta(x, q) }
        if let g = gruppi("^\(n)\\s+(?:spostala|mettila|deve uscire|esce)\\s+(?:a |per |al |di )?(\(Quando.parola))$", s), let x = numero(ScriptParser.fold(g[1])), let q = Quando.leggi(g[2]) { return .sposta(x, q) }
        if let g = gruppi("^(?:sposta|metti|fai)\\s+\(n)\\s+(?:prima (?:della|di)|davanti alla)\\s+\(n)$", t), let a = numero(g[1]), let b = numero(g[2]) { return .prima(a, di: b) }
        if let g = gruppi("^(?:metti|fai|sposta|voglio)?\\s*\(n)\\s+(?:per prima|in cima|come prima|subito)$", t), let a = numero(g[1]) { return .prima(a, di: nil) }
        if let g = gruppi("^(?:cambia|modifica)\\s+\(n)(?:\\s+(?:in|con)\\s+|\\s*:\\s*)(.{4,200})$", s), let x = numero(ScriptParser.fold(g[1])) { return .cambia(x, bello(g[2])) }
        if let g = gruppi("^\(n)\\s+(?:cambiala|falla diventare|diventa)\\s*(?:in\\b)?\\s*:?\\s*(.{4,200})$", s), let x = numero(ScriptParser.fold(g[1])) { return .cambia(x, bello(g[2])) }
        if !s.hasSuffix("?"), let r = scelte(t) { return r }

        if let g = gruppi(#"^(?:facciamo|fai|crea|voglio|iniziamo|inizia|apriamo)\s+una\s+(?:nuova\s+)?serie\s+(?:di (\d{1,2}|due|tre|quattro|cinque|sei|sette|otto|dieci) (?:puntate|episodi|video|shorts?|video lunghi)\s+)?(?:di video lunghi\s+)?(sull'|sullo |sulla |sulle |sugli |sui |sul |su |di |dedicata a )(.{3,120}?)(?:,? (?:in|di|da) (\d{1,2}|due|tre|quattro|cinque|sei|sette|otto|dieci) (?:puntate|episodi|video))?$"#, s) {
            return .serie(bello((g[2].lowercased() == "sull'" ? "L'" : "") + g[3]), puntate: numero(g[1].lowercased()) ?? numero(g[4].lowercased()), lungo: t.contains("lungh"))
        }
        if let g = gruppi(#"^(?:(?:facciamo|fai|voglio|crea|metti)\s+)?ogni\s+(luned[iì]'?|marted[iì]'?|mercoled[iì]'?|gioved[iì]'?|venerd[iì]'?|sabato|domenica)[:,]?\s+(?:(?:facciamo|fai|voglio|esce|metti)\s+)?(?:(?:uno|un|una)\s+)?(?:(?:shorts?|video|video lungo|rubrica|puntata)\s+)?(?:(?:di|su|sui|sul|sulla|sulle|sugli|dedicat[ao] a)\s+)?(.{3,120})$"#, s),
           case .settimana(let d)? = Quando.leggi(g[1])?.giorno,
           // "ogni domenica vado al mare" non e' una rubrica: serve la parola video (o uno/una su), o un genere
           gruppi(#"^.*?ogni\s+\S+\s+(?:(?:facciamo|fai|voglio|esce|metti)\s+)?(?:(?:(?:uno|un|una)\s+)?(?:shorts?|video|rubrica|puntata)\b|(?:uno|una)\s+su|(?:le |delle |una |un )?(?:curiosita|notizie|novita|storie|storia|ricett|consigli|trucchi|classific|misteri|mistero|quiz|domande|leggende|biografie|esperiment))"#, t) != nil { return .rubrica(bello(g[2]), giorno: d, lungo: t.contains("video lungo")) }
        return dettatura(s)
    }

    private static func bello(_ x: String) -> String {
        let y = x.trimmingCharacters(in: CharacterSet(charactersIn: " .,;:!\"\u{201C}\u{201D}«»"))
        return y.prefix(1).uppercased() + y.dropFirst()
    }

    /// Nomina un'idea (la 2, l'idea 3, la numero 1) E dice cosa farne: vale anche senza la domanda aperta. Un numero da solo no.
    static func sceltaEsplicita(_ messaggio: String) -> Bool {
        let t = " " + ScriptParser.fold(messaggio).replacingOccurrences(of: "\u{2019}", with: "'") + " "
        let nomina = t.range(of: #"[ '](?:la|l'|idea|idee|numero) ?(?:idea |numero )?(?:\d{1,2}|ultima|prima|seconda|terza|quarta|quinta|sesta|settima|ottava|nona|decima)[ ,.!]|(?:tutte le|le altre|nessuna) (?:idee|idea|proposte)"#, options: .regularExpression) != nil
        return nomina && ScriptParser.words(t).contains { bene.contains($0) || male.contains($0) }
    }
    private static let bene: Set = ["ok", "si", "approva", "approvo", "approvate", "approvata", "approvala", "approvale", "fai", "falla", "falle", "facciamo", "facciamola", "facciamole", "prendi", "prendila", "tieni", "tienila", "tienile", "teniamo", "procedi", "voglio"]
    private static let male: Set = ["no", "non", "scarta", "scartala", "scartale", "togli", "toglila", "toglile", "elimina", "eliminala", "eliminale", "cancella", "cancellala", "cancellale", "butta", "buttala", "buttale", "leva", "levala", "levale", "via", "salta", "saltala", "saltale"]

    /// "ok la 1 e la 3", "la 2 scartala", "tutte tranne la 2", "la 1 si, la 2 no", "solo la 2", "tutte no".
    /// Si divide in pezzi (virgola, "ma", "invece"...): in ognuno il verdetto sta prima o dopo i numeri. Una negazione vince sempre
    /// sulle parole positive attaccate ("non la voglio"). Se resta un dubbio: `.nonChiaro`, mai un si' indovinato.
    private static func scelte(_ t: String) -> ComandoPiano? {
        enum P: Equatable { case si, no, num([Int]), tutte, altre, nessuna, tranne, solo }
        let fuori: Set = ["tranne", "eccetto", "meno", "senza"]
        let neutre: Set = ["la", "le", "l", "il", "e", "ed", "anche", "quella", "quelle", "idea", "idee", "numero", "n", "per", "me", "benissimo", "perfetto", "grazie", "a", "parte"]
        let lettere: Set = ["una", "due", "tre", "quattro", "cinque", "sei", "sette", "otto", "nove", "dieci"]
        var x = t.replacingOccurrences(of: "l'", with: "la ").replacingOccurrences(of: "a parte", with: "tranne")
        for f in ["va bene", "vanno bene", "mi piace", "mi piacciono", "mi convince", "mi convincono", "mi interessa"] { x = x.replacingOccurrences(of: f, with: "ok") }
        x = ScriptParser.replace(#"\s*[,;.:!]\s*|\s+(?:ma|pero|invece|mentre|poi)\s+"#, in: x, with: " | ")
        let w = x.split(separator: " ").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "'")) }.filter { !$0.isEmpty }
        let speciali: Set = ["tutte", "altre", "nessuna", "solo", "soltanto", "|"]
        guard w.allSatisfy({ bene.contains($0) || male.contains($0) || fuori.contains($0) || neutre.contains($0) || speciali.contains($0) || numero($0) != nil }),
              w.contains(where: { numero($0) != nil || ["tutte", "altre", "nessuna"].contains($0) }) else { return nil }
        // "facciamo due", "3 idee", "le due": quantita', non numeri d'ordine
        for (i, y) in w.enumerated() where numero(y) != nil {
            let prima = i > 0 ? w[i - 1] : "", dopo = i + 1 < w.count ? w[i + 1] : ""
            if ["idee", "idea"].contains(dopo) { return nil }
            if lettere.contains(y) && !["la", "idea", "numero"].contains(prima) { return .nonChiaro }
        }
        var pezzi: [[P]] = []
        for c in w.split(separator: "|") {
            var p: [P] = []
            for y in c {
                if let k = numero(y) { if case .num(let a)? = p.last { p[p.count - 1] = .num(a + [k]) } else { p.append(.num([k])) } }
                else if male.contains(y) { if p.last == .si || p.last == .no { p[p.count - 1] = .no } else { p.append(.no) } }
                else if bene.contains(y) { if p.last != .si && p.last != .no { p.append(.si) } }        // "non la voglio" resta un no
                else if y == "tutte" { p.append(.tutte) } else if y == "altre" { p.append(.altre) } else if y == "nessuna" { p.append(.nessuna) }
                else if fuori.contains(y) { p.append(.tranne) } else if y == "solo" || y == "soltanto" { p.append(.solo) }
            }
            if !p.isEmpty { pezzi.append(p) }
        }
        var si: [Int] = [], no: [Int] = [], altre: Bool?, dubbio = false
        func segna(_ cosa: P, _ v: Bool) {
            switch cosa {
            case .num(let k): if v { si += k } else { no += k }
            default: if let altre, altre != v { dubbio = true }; altre = v
            }
        }
        func eCosa(_ p: P) -> Bool { if case .num = p { return true }; return p == .tutte || p == .altre }
        var sospesi: [P] = [], ultimo: Bool?, dopo = false                       // pezzi di soli numeri; verdetto di prima e dove stava
        for p in pezzi {
            if p == [.nessuna] || p == [.no, .nessuna] { segna(.tutte, false); continue }
            if p.contains(.nessuna) { dubbio = true; continue }
            // tutte [verdetto] tranne N
            if let i = p.firstIndex(of: .tranne) {
                let testa = Array(p[..<i]), coda = Array(p[(i + 1)...])
                guard testa.contains(.tutte) || (testa.isEmpty && altre != nil), coda.count == 1, case .num = coda[0] else { dubbio = true; continue }
                let v = testa.contains(.no) ? false : testa.isEmpty ? altre! : true
                segna(.tutte, v); segna(coda[0], !v); continue
            }
            if let i = p.firstIndex(of: .solo) {
                let r = p.filter { $0 != .solo && $0 != .si }
                guard !p[..<i].contains(.no), r.count == 1, case .num = r[0] else { dubbio = true; continue }
                segna(r[0], true); segna(.tutte, false); continue
            }
            let cose = p.filter(eCosa)
            if cose.isEmpty { if pezzi.count == 1 { return nil }; ultimo = p.contains(.si); dopo = false; if p.contains(.no) { ultimo = nil }; continue }   // "ok, la 1": vale per dopo
            if cose.count == p.count {
                // solo numeri: seguono un si' detto prima; dopo un no, o dopo "la 1 no", non si indovina
                if ultimo == true && !dopo { cose.forEach { segna($0, true) } } else if ultimo == nil && !dopo { sospesi += cose } else { dubbio = true }
                continue
            }
            // verdetti e numeri devono alternarsi: V N V N oppure N V N V
            guard p.count % 2 == 0, zip(p, p.dropFirst()).allSatisfy({ eCosa($0) != eCosa($1) }) else { dubbio = true; continue }
            dopo = eCosa(p[0])
            for i in stride(from: 0, to: p.count, by: 2) {
                let v = (dopo ? p[i + 1] : p[i]) == .si
                segna(dopo ? p[i] : p[i + 1], v); ultimo = v
            }
        }
        // numeri senza verdetto: da soli sono un si', accanto ad altri verdetti sono un dubbio
        if !sospesi.isEmpty { if si.isEmpty && no.isEmpty && altre == nil && ultimo == nil && sospesi.count == pezzi.count { sospesi.forEach { segna($0, true) } } else { dubbio = true } }
        if dubbio || !Set(si).isDisjoint(with: no) { return .nonChiaro }
        guard !(si.isEmpty && no.isEmpty && altre == nil) else { return .nonChiaro }
        return .scegli(si: si, no: no, altre: altre)
    }

    // MARK: video dettati

    private static let verbo = #"(?:fai|fammi|facciamo|prepara(?:mi)?|voglio|vorrei|metti|programma|crea|realizza)"#
    private static let tipo = #"(?:video lungo|video corto|video breve|video|shorts?|puntata)"#
    private static let di = #"(?:sull'|sullo |sulla |sulle |sugli |sui |sul |su |dell'|dello |della |delle |degli |dei |del |di |riguardo |che parla |che spiega |che racconta |dedicat[oa] a |per spiegare |intitolat[oa] |: ?)"#
    /// Un video chiesto davvero: "un video su", "lo short sui", "una puntata di".
    private static let oggetto = "(?:(?:un|uno|una|il|lo|la)\\s+)?(?:(?:altro|altra|nuovo|nuova|bel)\\s+)?\(tipo)(?:\\s+(?:nuovo|nuova))?\\s*\(di)"
    private static let sapere = #"(?:il |la |le |lo |l'|i |un |una |uno )?(?:calendario|copertina|piano|autopilota|descrizione|backup|playlist|voce|musica|titolo|titoli|canale|impostazioni|pausa|riposo|niente|nulla|foto|commenti|video|short|solito|resto|punto|conto)\b"#

    /// "domani fai un video su X e venerdi' uno su Y". Serve un giorno (o "aggiungi al piano"): senza, e' un ordine da fare subito.
    /// Senza la parola video non si indovina: o si chiede (`forse`), o la frase va al modello.
    private static func dettatura(_ intera: String) -> ComandoPiano? {
        // "domani fai due short: uno sui lupi e uno sulle volpi"
        let s = ScriptParser.replace(#"\b(?:due|tre|quattro|cinque|\d) (video|short)s?( lunghi)?\s*[:,]\s*uno\b"#, in: intera, with: "uno $1")
        if let g = gruppi("^(?:(?:\(Quando.parola))[ :,]+)?\(verbo)\\s+(?:(?:per\\s+)?(?:\(Quando.parola))\\s+)?(\\d{1,2}|due|tre|quattro|cinque|sei)\\s+(?:video|shorts?|puntate)(?:\\s+lunghi)?\\s+(?:su |sui |sul |sulla |sulle |sugli |sull'|di |sullo )(.{3,}?)(?:,?\\s+(?:per|entro)?\\s*(?:\(Quando.parola)))?$", s), let n = numero(ScriptParser.fold(g[1])), n > 1,
           s.range(of: #" (?:e|,) ?uno su"#, options: .regularExpression) == nil { return .quanti(n, bello(g[2])) }
        let uno1 = "(?:uno|un|una)\\s+(?:(?:altro|altra)\\s+)?(?:\(tipo)\\s+)?(?:sull'|sullo |sulla |sulle |sugli |sui |sul |su )"
        let taglio = "(?:\\s*[,;.]\\s*(?:e\\s+|poi\\s+)?|\\s+(?:e|poi|e poi)\\s+)(?:(?=\(Quando.parola)\\s+(?:fai|fammi|facciamo|uno|un|una|voglio|prepara|su|sui|sul|sulla))|(?=\(uno1)))"
        var parti: [String] = [], resto = s
        while let r = resto.range(of: taglio, options: [.regularExpression, .caseInsensitive]), parti.count < 7 { parti.append(String(resto[..<r.lowerBound])); resto = String(resto[r.upperBound...]) }
        parti.append(resto)
        var out: [Dettato] = [], certo = true
        for p in parti {
            guard let (d, c) = uno(p, dopo: out.last) else { return nil }
            out.append(d); certo = certo && c
        }
        return certo ? .detta(out) : (out.count == 1 ? .forse(out) : nil)
    }
    /// `dopo`: il video dettato subito prima nella stessa frase, da cui si prendono giorno e tipo se non li ridici.
    private static func uno(_ s: String, dopo: Dettato?) -> (Dettato, certo: Bool)? {
        let (ind, t) = Indicazioni.leggi(s)
        let inizio = "^(?:(?:ok|allora|poi|per)[ ,]+)?", ogg = dopo == nil ? oggetto : "(?:\(oggetto)|(?:un|uno|una)\\s+(?:altr[oa]\\s+)?(?:sull'|sullo |sulla |sulle |sugli |sui |sul |su ))"
        var q: Quando?, piano = false, o = "", a = "", certo = true
        if let g = gruppi("\(inizio)(\(Quando.parola))[ :,]+(?:\(verbo)\\s+)?(\(ogg))(.{3,})$", t) { q = Quando.leggi(g[1]); o = g[2]; a = g[3]
        } else if let g = gruppi("\(inizio)\(verbo)\\s+(?:per\\s+)?(\(Quando.parola))\\s+(\(ogg))(.{3,})$", t) { q = Quando.leggi(g[1]); o = g[2]; a = g[3]
        } else if let g = gruppi("\(inizio)\(verbo)\\s+(\(ogg))(.{3,}?)(?:,\\s*|\\s+(?:per|entro)\\s+)(\(Quando.parola))$", t) { q = Quando.leggi(g[3]); o = g[1]; a = g[2]
        } else if dopo != nil, let g = gruppi("^(?:\(verbo)\\s+)?(\(ogg))(.{3,})$", t) { o = g[1]; a = g[2]
        } else if let g = gruppi(#"^(?:aggiungi|metti|segna|scrivi)\s+(?:al|nel|in|sul)\s+(?:piano|programma|calendario)[ :,]+(.{3,})$"#, t) ?? gruppi(#"^(?:aggiungi|metti|segna)\s+(.{3,}?)\s+(?:al|nel|in|sul)\s+(?:piano|programma|calendario)$"#, t) {
            piano = true; a = g[1]
            if let h = gruppi("^.{3,}?(?:,\\s*|\\s+(?:per|entro)\\s+)(\(Quando.parola))$", a) { q = Quando.leggi(h[1]) }
            if let h = gruppi("^(\(oggetto))(.{3,})$", a) { o = h[1]; a = h[2] }
        } else if let g = gruppi("^(\(Quando.parola))[ :,]+(?:fai|facciamo|prepara)\\s+((?:i|gli|le|la|il|lo|l')\\s*(?!\(sapere)).{3,60})$", t), gruppi("^\(sapere)", ScriptParser.fold(g[2])) == nil,
                  gruppi(#".*\b(?:che|mi|ti|non|ho|hai)\b.*"#, g[2]) == nil { q = Quando.leggi(g[1]); a = g[2]; certo = false
        } else { return nil }
        guard q != nil || piano || dopo != nil else { return nil }
        let f = ScriptParser.fold(o)
        if f.hasSuffix("sull'") || f.hasSuffix("dell'") { a = "L'" + a }
        let detto: Bool? = f.contains("lungo") || (ind.secondi ?? 0) >= 150 ? true : f.contains("short") || f.contains("corto") || f.contains("breve") ? false : nil
        a = bello(ScriptParser.replace("(?:,\\s*|\\s+(?:per|entro)\\s+)\(Quando.parola)$", in: a, with: ""))
        // "un video di prova", "la 2 e la 3", "domani": non sono argomenti
        let parole = ScriptParser.content(a).filter { w in numero(w) == nil && Int(w) == nil && !["prova", "test", "ieri", "oggi", "domani", "prima", "uno", "due", "tre"].contains(w) }
        guard a.count >= 3, !parole.isEmpty else { return nil }
        var i = ind; i.argomento = a
        return (Dettato(testo: a, quando: q ?? dopo?.quando, lungo: detto ?? (dopo != nil && !f.contains("video") ? dopo?.lungo : nil), indicazioni: i, soloPiano: piano ? true : nil), certo)
    }

    /// Le parole dell'utente ordinano proprio questo video? (il modello puo' aver capito male)
    static func ordina(_ detto: String, _ argomento: String) -> Bool {
        let t = ScriptParser.fold(detto), w = ScriptParser.content(detto), a = ScriptParser.content(argomento)
        let ordine = t.range(of: #"\b(?:fai|fammi|facciamo|crea|prepara|preparami|voglio|vorrei|realizza|aggiungi|metti|segna)\b.{0,40}\b(?:video|shorts?|puntata|piano|programma)\b"#, options: .regularExpression) != nil
        return ordine && t.range(of: #"\bnon\b|\?|\bse\b"#, options: .regularExpression) == nil && !a.isEmpty && a.allSatisfy { x in w.contains { ScriptParser.sameWord($0, x) } }
    }
}
