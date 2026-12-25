import Foundation

/// Un giorno detto a voce: "domani", "venerdi' alle 18", "il 12 marzo".
struct Quando: Equatable {
    enum Giorno: Equatable { case fra(Int), settimana(Int), data(Int, Int) }   // settimana: 1 = domenica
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
}

/// Quello che si puo' dire al piano con parole normali. I comandi semplici si capiscono qui, senza modello.
/// Le parole devono tornare TUTTE: una frase piu' complicata non si indovina, la legge il modello.
enum ComandoPiano: Equatable {
    struct Dettato: Equatable { var testo: String; var quando: Quando?; var lungo: Bool?; var indicazioni: Indicazioni }
    case scegli(si: [Int], no: [Int], altre: Bool?)      // altre: true = approva tutte le altre, false = scartale
    case questa(Bool)
    case sposta(Int, Quando), prima(Int, di: Int?), cambia(Int, String)
    case detta([Dettato])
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
    private static let n = #"(?:la |il |l')?(?:idea |numero |n\.? ?)?(\d{1,2}|ultima|prima|seconda|terza|quarta|quinta|sesta|settima|ottava|nona|decima)"#

    static func leggi(_ messaggio: String) -> ComandoPiano? {
        let s = messaggio.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{2019}", with: "'")
        let t = ScriptParser.fold(s).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        guard !t.isEmpty, s.count <= 400 else { return nil }
        func e(_ p: String) -> Bool { gruppi("^(?:\(p))$", t) != nil }

        if e(#"(?:si|ok|okay|va bene|perfetto|confermo|d'accordo|certo|procedi|si,? (?:grazie|va bene|procedi|confermo|fallo|pubblica(?:lo)?|mettil[oa]))"#) { return .si }
        if e(#"(?:no|no,? grazie|annulla|lascia stare|lascia perdere|non farlo|non pubblicarlo|niente)"#) { return .no }
        if e(#"(?:decido io|voglio decidere io|scelgo io)(?: (?:gli argomenti|tutto|i video))?(?: (?:su|per|nel canale) .{2,40})?"#) { return .decide(.io) }
        if e(#"(?:decidiamo insieme|scegliamo insieme|facciamo insieme|insieme)(?: (?:su|per|nel canale) .{2,40})?"#) { return .decide(.insieme) }
        if e(#"(?:fai tutto tu|decidi tu(?: tutto)?|fa(?:i)? tutto (?:da sol[oa]|lui)|pensaci tu)(?: (?:su|per|nel canale) .{2,40})?"#) { return .decide(.lui) }
        if e(#"(?:fammi vedere |mostrami |mostra |vediamo |qual e' |com'e' )?(?:il piano|le idee|il programma)(?: (?:di|del|per) .{2,40})?|(?:che cosa|cosa|che) (?:c'e' in programma|abbiamo in programma|esce questa settimana|hai in programma)|che idee (?:hai|ci sono)"#) { return .mostra }
        if e(#"(?:cosa devo fare(?: oggi)?|cosa (?:aspetta|aspetti da) me|cosa c'e' da fare|che si fa oggi|oggi|cosa esce(?: oggi| domani)?|c'e' qualcosa (?:per me|da approvare))"#) { return .oggi }
        if let g = gruppi(#"^(?:proponi(?:mi)?|dammi|suggeriscimi|trova(?:mi)?|cerca(?:mi)?)\s+(?:(\d{1,2}|qualche|delle|altre|due|tre|quattro|cinque|sei)\s+)?(?:altre\s+)?(?:idee|proposte|argomenti)(?: (?:nuov[ei]|per|su) ?.{0,40})?$"#, t) { return .proponi(numero(g[1])) }
        if e(#"(?:controlla|sistema|guarda|migliora) (?:il |tutto il )?(?:canale|profilo)(?: .{2,40})?|cosa manca (?:al|sul|nel) (?:canale|profilo)(?: .{2,40})?"#) { return .controlla }
        if e(#"(?:leggi|mostrami|mostra|fammi vedere|guarda|rispondi ai|vediamo) ?(?:i |gli ultimi )?commenti(?: .{2,40})?|(?:cosa dicono|ci sono) (?:nei |i )?commenti(?: .{2,20})?"#) { return .commenti }
        if e(#"(?:quanta quota (?:ho|resta|c'e')|quota(?: (?:youtube|di oggi))?|quanti video posso (?:ancora )?caricare(?: oggi)?)(?: .{2,20})?"#) { return .quota }
        if e(#"(?:crea|fai|prepara|proponi(?:mi)?) (?:le|una|delle) playlist(?: .{2,40})?"#) { return .playlist }
        if e(#"(?:questa|quella|quest'idea)(?: qui)? (?:no|non mi piace)|(?:no,? )?(?:questa|quella) no|scarta(?:la)?|non mi piace|non mi convince"#) { return .questa(false) }
        if e(#"(?:questa|quella) (?:si|va bene|mi piace)|(?:ok|si) questa|mi piace|approvata?|falla"#) { return .questa(true) }

        // originale (con maiuscole) per i testi, piegato per i comandi
        if let g = gruppi(#"^(?:cambia|modifica|metti) il titolo (?:dell'ultimo(?: video)?|del video|dell'ultimo short) (?:in|con|a)[:\s]+(.{3,120})$"#, s) { return .titolo(g[1].trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{201C}\u{201D}«»"))) }
        if let g = gruppi("^(?:sposta(?:la)?|metti|fai uscire|fai|pubblica)\\s+\(n)\\s+(?:a |per |al |di )?(\(Quando.parola))$", s), let x = numero(ScriptParser.fold(g[1])), let q = Quando.leggi(g[2]) { return .sposta(x, q) }
        if let g = gruppi("^\(n)\\s+(?:falla|spostala|mettila|facciamola|la voglio|deve uscire|esce)\\s+(?:a |per |al |di )?(\(Quando.parola))$", s), let x = numero(ScriptParser.fold(g[1])), let q = Quando.leggi(g[2]) { return .sposta(x, q) }
        if let g = gruppi("^(?:sposta|metti|fai)\\s+\(n)\\s+(?:prima (?:della|di)|davanti alla)\\s+\(n)$", t), let a = numero(g[1]), let b = numero(g[2]) { return .prima(a, di: b) }
        if let g = gruppi("^(?:metti|fai|sposta|voglio)?\\s*\(n)\\s+(?:per prima|in cima|come prima|subito)$", t), let a = numero(g[1]) { return .prima(a, di: nil) }
        if let g = gruppi("^(?:cambia|modifica)\\s+\(n)(?:\\s+(?:in|con)\\s+|\\s*:\\s*)(.{4,200})$", s), let x = numero(ScriptParser.fold(g[1])) { return .cambia(x, bello(g[2])) }
        if let g = gruppi("^\(n)\\s+(?:cambiala|falla diventare|diventa)\\s*(?:in\\b)?\\s*:?\\s*(.{4,200})$", s), let x = numero(ScriptParser.fold(g[1])) { return .cambia(x, bello(g[2])) }
        if let r = scelte(t) { return r }

        if let g = gruppi(#"^(?:facciamo|fai|crea|voglio|iniziamo|inizia|apriamo)\s+una\s+(?:nuova\s+)?serie\s+(?:di (\d{1,2}|due|tre|quattro|cinque|sei|sette|otto|dieci) (?:puntate|episodi|video|shorts?|video lunghi)\s+)?(?:di video lunghi\s+)?(sull'|sullo |sulla |sulle |sugli |sui |sul |su |di |dedicata a )(.{3,120}?)(?:,? (?:in|di|da) (\d{1,2}|due|tre|quattro|cinque|sei|sette|otto|dieci) (?:puntate|episodi|video))?$"#, s) {
            return .serie(bello((g[2].lowercased() == "sull'" ? "L'" : "") + g[3]), puntate: numero(g[1].lowercased()) ?? numero(g[4].lowercased()), lungo: t.contains("lungh"))
        }
        if let g = gruppi(#"^(?:(?:facciamo|fai|voglio|crea|metti)\s+)?ogni\s+(luned[iì]'?|marted[iì]'?|mercoled[iì]'?|gioved[iì]'?|venerd[iì]'?|sabato|domenica)[:,]?\s+(?:(?:facciamo|fai|voglio|esce|metti)\s+)?(?:(?:uno|un|una)\s+)?(?:(?:shorts?|video|video lungo|rubrica|puntata)\s+)?(?:(?:di|su|sui|sul|sulla|sulle|sugli|dedicat[ao] a)\s+)?(.{3,120})$"#, s),
           case .settimana(let d)? = Quando.leggi(g[1])?.giorno { return .rubrica(bello(g[2]), giorno: d, lungo: t.contains("video lungo")) }
        return dettatura(s)
    }

    private static func bello(_ x: String) -> String {
        let y = x.trimmingCharacters(in: CharacterSet(charactersIn: " .,;:!\"\u{201C}\u{201D}«»"))
        return y.prefix(1).uppercased() + y.dropFirst()
    }

    /// "ok la 1 e la 3", "no la 2", "tutte tranne la 2", "la 1 si, la 2 no", "solo la 2".
    private static func scelte(_ t: String) -> ComandoPiano? {
        let w = t.replacingOccurrences(of: "l'ultima", with: "ultima").replacingOccurrences(of: "va bene", with: "ok").replacingOccurrences(of: "vanno bene", with: "ok").replacingOccurrences(of: "mi piace", with: "ok").replacingOccurrences(of: "mi piacciono", with: "ok")
            .split(whereSeparator: { " ,.;:!".contains($0) }).map(String.init)
        let bene: Set = ["ok", "si", "approva", "approvo", "approvate", "approvata", "fai", "facciamo", "prendi", "tieni", "teniamo", "procedi", "voglio"]
        let male: Set = ["no", "non", "scarta", "scartala", "togli", "elimina", "cancella", "via", "salta", "tranne", "eccetto", "meno", "senza"]
        let neutre: Set = ["la", "le", "l'", "il", "e", "ed", "anche", "ma", "quella", "quelle", "idea", "idee", "numero", "n", "pero", "per", "me", "invece", "benissimo", "perfetto", "poi", "tutte", "nessuna", "solo", "soltanto", "altre", "a"]
        guard w.allSatisfy({ bene.contains($0) || male.contains($0) || neutre.contains($0) || numero($0) != nil && $0 != "una" }) else { return nil }
        if w == ["nessuna"] || w == ["no", "nessuna"] || w == ["scarta", "tutte"] || w == ["togli", "tutte"] || w == ["elimina", "tutte"] { return .scegli(si: [], no: [], altre: false) }
        var si: [Int] = [], no: [Int] = [], tutte = false
        // "la 1 si, la 2 no": il verdetto viene dopo il numero
        let primoNumero = w.firstIndex { numero($0) != nil }
        if let a = primoNumero, !w[..<a].contains(where: { bene.contains($0) || male.contains($0) || $0 == "tutte" || $0 == "solo" }), let z = w.last, z == "si" || z == "no" || z == "ok" {
            var attesa: [Int] = []
            for x in w {
                if let k = numero(x) { attesa.append(k) }
                else if bene.contains(x) { si += attesa; attesa = [] } else if male.contains(x) { no += attesa; attesa = [] }
            }
        } else {
            var ok = true
            for x in w {
                if x == "tutte" { if !ok { return nil }; tutte = true }
                else if male.contains(x) { ok = false } else if bene.contains(x) { ok = true }
                else if let k = numero(x) { if ok { si.append(k) } else { no.append(k) } }
            }
        }
        if tutte { return .scegli(si: [], no: no, altre: true) }
        guard !(si.isEmpty && no.isEmpty) else { return nil }
        return .scegli(si: si, no: no.filter { !si.contains($0) }, altre: w.contains("solo") || w.contains("soltanto") ? false : nil)
    }

    /// "domani fai un video su X e venerdi' uno su Y". Serve un giorno (o "aggiungi al piano"): senza, e' un ordine da fare subito.
    private static func dettatura(_ s: String) -> ComandoPiano? {
        let taglio = "(?:\\s*[,;.]\\s*(?:e\\s+|poi\\s+)?|\\s+(?:e|poi|e poi)\\s+)(?=\(Quando.parola)\\s+(?:fai|fammi|facciamo|uno|un|una|voglio|prepara|su|sui|sul|sulla))"
        var parti: [String] = [], resto = s
        while let r = resto.range(of: taglio, options: [.regularExpression, .caseInsensitive]), parti.count < 7 { parti.append(String(resto[..<r.lowerBound])); resto = String(resto[r.upperBound...]) }
        parti.append(resto)
        var out: [Dettato] = []
        for p in parti { guard let d = uno(p) else { return nil }; out.append(d) }
        return .detta(out)
    }
    private static let verbo = #"(?:fai|fammi|facciamo|prepara(?:mi)?|voglio|vorrei|metti|programma|crea|realizza|deve uscire|esce)"#
    private static func uno(_ s: String) -> Dettato? {
        let (ind, testo) = Indicazioni.leggi(s)
        var t = testo, q: Quando?, piano = false
        let oggetto = #"(?:(?:un|uno|una|il|lo)\s+)?(?:(?:nuovo\s+)?(?:video lungo|video|shorts?|puntata|lungo|corto|idea)\s*)?(?:nel piano |in programma )?"#
        if let g = gruppi("^(?:(?:ok|allora|poi|per)[ ,]+)?(\(Quando.parola))[ :,]+(?:\(verbo)\\s+)?(\(oggetto))(.{3,})$", t) {
            q = Quando.leggi(g[1]); t = g[2] + g[3]
            // "domani e' il compleanno di Marco" non e' un ordine: serve un verbo o la parola video
            if gruppi("^(?:(?:ok|allora|poi|per)[ ,]+)?(?:\(Quando.parola))[ :,]+\(verbo)\\s", testo) == nil && gruppi(#"^(?:un|uno|una)\s"#, t) == nil { return nil }
        } else if let g = gruppi("^\(verbo)\\s+(?:per\\s+)?(\(Quando.parola))\\s+(.{3,})$", t) { q = Quando.leggi(g[1]); t = g[2]
        } else if let g = gruppi("^\(verbo)\\s+(\(oggetto))(?:per\\s+)?(\(Quando.parola))\\s+(.{3,})$", t) { q = Quando.leggi(g[2]); t = g[1] + g[3]
        } else if let g = gruppi("^\(verbo)\\s+(.{3,}?)(?:,\\s*|\\s+(?:per|entro)\\s+)(\(Quando.parola))$", t) { q = Quando.leggi(g[2]); t = g[1]
        } else if let g = gruppi(#"^(?:aggiungi|metti|segna|scrivi)\s+(?:al|nel|in|sul)\s+(?:piano|programma|calendario)[ :,]+(.{3,})$"#, t) ?? gruppi(#"^(?:aggiungi|metti|segna)\s+(.{3,}?)\s+(?:al|nel|in|sul)\s+(?:piano|programma|calendario)$"#, t) { t = g[1]; piano = true
        } else { return nil }
        guard q != nil || piano else { return nil }
        let f = ScriptParser.fold(t)
        // "domani fai il calendario": e' un altro comando, non un argomento
        if !f.contains("video") && !f.contains("short") && !f.contains("puntata"),
           gruppi(#"^(?:il |la |le |l')?(?:calendario|copertina|piano|autopilota|descrizione|backup|playlist)\b"#, f) != nil { return nil }
        let lungo: Bool? = f.range(of: #"\b(?:video lungo|lungo)\b"#, options: .regularExpression) != nil || (ind.secondi ?? 0) >= 150 ? true : (f.range(of: #"\bshorts?\b|\bcorto\b"#, options: .regularExpression) != nil ? false : nil)
        var a = Indicazioni.argomento(t) ?? ScriptParser.replace("^\(oggetto)(?:su |sui |sul |sulla |sulle |sugli |di )?", in: t, with: "")
        a = ScriptParser.replace("(?:,\\s*|\\s+(?:per|entro)\\s+)\(Quando.parola)$", in: a, with: "")
        a = bello(a)
        guard a.count >= 3, !ScriptParser.content(a).isEmpty else { return nil }
        var i = ind; i.argomento = a
        return Dettato(testo: a, quando: q, lungo: lungo, indicazioni: i)
    }
}
