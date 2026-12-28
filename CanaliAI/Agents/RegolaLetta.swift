import Foundation

/// Cosa puo' fare rispettare l'app da sola. Il resto lo legge l'AI.
enum Controllo: Hashable {
    enum Dove: String { case inizio, fine, dentro, descrizione, titolo }
    /// Le parole precise ("non dire mai fantastico"): nemmeno al plurale.
    case parole([String])
    /// Gli argomenti ("non parlare di politica"): la frase che li nomina si toglie.
    case temi([String])
    case nonIniziare([String])
    case frase(String, Dove)
    /// Secondi. `lungo` nil = tutti i video.
    case durata(minimo: Int?, massimo: Int?, lungo: Bool?)
    case parolePerFrase(Int), paroleGancio(Int, lungo: Int?), paroleCartello(Int), caratteriTitolo(Int)
    /// `esatti`: proprio quelli ("5 hashtag"), se no al massimo.
    case hashtag(Int, esatti: Bool), senzaTagShorts, senzaEmoji, senzaMaiuscole, senzaEsclamativi
    case numero, domanda(Dove)
    case tu, voi
    case musica(Bool), atmosfera(VideoMood)
    case look(VideoLook), senzaLook([VideoLook]), colori(si: [Colore], no: [Colore])
    case ore(Set<Int>), senzaGiorni(Set<Int>), aSettimana(Int), alGiorno(Int)
    case lingua(String)
    case chiediPrima
    /// Solo video lunghi (true) o solo Short (false).
    case formato(lunghi: Bool)

    /// Due controlli dello stesso genere sulla stessa cosa: ne vale uno solo.
    var genere: String {
        switch self {
        case .parole, .temi, .nonIniziare, .senzaLook, .senzaGiorni, .numero, .senzaTagShorts, .senzaEmoji, .senzaMaiuscole, .senzaEsclamativi, .chiediPrima: return ""     // si sommano
        case .frase(_, .dentro), .frase(_, .descrizione), .frase(_, .titolo): return ""
        case .frase(_, let d), .domanda(let d): return d.rawValue
        case .durata(_, _, let l): return "durata" + (l.map { $0 ? "L" : "S" } ?? "")
        case .parolePerFrase: return "frase"
        case .paroleGancio: return "gancio"
        case .paroleCartello: return "cartello"
        case .caratteriTitolo: return "titolo"
        case .hashtag: return "hashtag"
        case .tu, .voi: return "persona"
        case .musica: return "musica"
        case .atmosfera: return "atmosfera"
        case .look: return "look"
        case .colori(let si, _): return si.isEmpty ? "" : "colori"
        case .ore: return "ore"
        case .aSettimana, .alGiorno: return "quanti"
        case .lingua: return "lingua"
        case .formato: return "formato"
        }
    }
    /// Si guarda sul video finito (gli altri si vedono dal calendario, dalla musica, dalla lingua).
    var tema: RegolaDiSerie.Tema? {
        switch self {
        case .durata(_, _, let l): return l == true ? .lunghi : .durata
        case .parolePerFrase: return .frasi
        case .paroleGancio, .nonIniziare, .frase(_, .inizio), .domanda(.inizio): return .gancio
        case .frase(_, .fine), .domanda(.fine): return .risposta
        case .paroleCartello: return .cartelli
        case .caratteriTitolo: return .titolo
        case .hashtag: return .hashtag
        case .senzaTagShorts: return .shorts
        case .colori: return .scena
        case .look(let l): return l == .neon || l == .synthwave ? .neon : .scena
        default: return nil
        }
    }
}

enum Colore: String, CaseIterable {
    case rosso, arancione, giallo, verde, azzurro, blu, viola, rosa, bianco, nero, marrone, caldi, freddi, chiari, scuri
    static func leggi(_ s: String) -> Colore? {
        let w = ScriptParser.fold(s)
        let r: [(String, Colore)] = [("ross", .rosso), ("aranc", .arancione), ("giall", .giallo), ("oro", .giallo), ("dorat", .giallo), ("verd", .verde), ("azzurr", .azzurro), ("celest", .azzurro), ("turches", .azzurro), ("blu", .blu),
            ("viola", .viola), ("lilla", .viola), ("rosa", .rosa), ("fucsia", .rosa), ("bianc", .bianco), ("ner", .nero), ("marron", .marrone), ("cald", .caldi), ("fredd", .freddi), ("chiar", .chiari), ("luminos", .chiari), ("scur", .scuri)]
        return r.first { w.hasPrefix($0.0) }?.1
    }
    /// Tinta 0-360, saturazione e luminosita' 0-1.
    static func hsl(_ hex: String) -> (h: Double, s: Double, l: Double) {
        let n = Int(hex.dropFirst(), radix: 16) ?? 0
        let r = Double(n >> 16 & 255) / 255, g = Double(n >> 8 & 255) / 255, b = Double(n & 255) / 255
        let a = max(r, g, b), z = min(r, g, b), d = a - z, l = (a + z) / 2
        guard d > 0.001 else { return (0, 0, l) }
        let s = d / (1 - abs(2 * l - 1))
        let h = a == r ? ((g - b) / d).truncatingRemainder(dividingBy: 6) : a == g ? (b - r) / d + 2 : (r - g) / d + 4
        return ((h * 60 + 360).truncatingRemainder(dividingBy: 360), s, l)
    }
    private func tinta(_ hex: String) -> Bool {
        let c = Self.hsl(hex)
        guard c.s > 0.3, (0.12...0.93).contains(c.l) else { return false }
        func fra(_ a: Double, _ b: Double) -> Bool { a <= b ? c.h >= a && c.h < b : c.h >= a || c.h < b }
        switch self {
        case .rosso: return fra(345, 15)
        case .arancione: return fra(15, 42) && c.l > 0.4
        case .marrone: return fra(10, 45) && c.l <= 0.4
        case .giallo: return fra(38, 68)
        case .verde: return fra(75, 170)
        case .azzurro: return fra(165, 212)
        case .blu: return fra(200, 250)
        case .viola: return fra(250, 295)
        case .rosa: return fra(295, 350)
        case .caldi: return fra(325, 75)
        case .freddi: return fra(75, 325)
        default: return false
        }
    }
    /// Si vede nella tavolozza (sfondo e i due accenti)?
    func si(_ p: Palette) -> Bool {
        let sfondo = Self.hsl(p.bg).l
        switch self {
        case .bianco: return sfondo > 0.8 || [p.a, p.b].contains { Self.hsl($0).l > 0.9 }
        case .nero: return sfondo < 0.1
        case .chiari: return sfondo > 0.55
        case .scuri: return sfondo < 0.35
        case .caldi, .freddi: return [p.a, p.b].allSatisfy { tinta($0) || Self.hsl($0).s < 0.35 } && (tinta(p.bg) || Self.hsl(p.bg).s < 0.5 || sfondo < 0.15)
        default: return [p.bg, p.a, p.b].contains(where: tinta)
        }
    }
    func manca(_ p: Palette) -> Bool {
        switch self { case .caldi, .freddi: return ![p.a, p.b].contains(where: tinta); default: return !si(p) }
    }
}

/// Una frase dell'utente letta dall'app: cosa sa controllare da sola e cosa resta all'AI.
struct RegolaLetta: Hashable {
    var controlli: [Controllo] = []
    /// Una parte (o tutto) la puo' seguire solo l'AI.
    var anchAI = false
    /// Perche' non vale: vedi SicurezzaRegole.
    var vietata: String? = nil
    var temi: Set<RegolaDiSerie.Tema> = []

    enum Chi { case app, ai, insieme, nessuno }
    var chi: Chi { vietata != nil ? .nessuno : controlli.isEmpty ? .ai : anchAI ? .insieme : .app }

    private static let numeri: [String: Int] = ["un": 1, "uno": 1, "una": 1, "mezzo": 30, "due": 2, "tre": 3, "quattro": 4, "cinque": 5, "sei": 6, "sette": 7, "otto": 8, "nove": 9, "dieci": 10, "undici": 11, "dodici": 12, "tredici": 13,
        "quattordici": 14, "quindici": 15, "sedici": 16, "diciotto": 18, "venti": 20, "venticinque": 25, "trenta": 30, "trentacinque": 35, "quaranta": 40, "quarantacinque": 45, "cinquanta": 50, "sessanta": 60, "settanta": 70, "ottanta": 80, "novanta": 90, "cento": 100]
    private static func n(_ s: String) -> Int? { Int(s) ?? numeri[s.lowercased()] }

    private static let cache = Memoria<String, RegolaLetta>()
    static func leggi(_ testo: String) -> RegolaLetta {
        if let r = cache[testo] { return r }
        let r = davvero(testo)
        cache[testo] = r
        return r
    }

    private static func davvero(_ testo: String) -> RegolaLetta {
        var r = RegolaLetta()
        if let v = SicurezzaRegole.vieta(testo) { r.vietata = v; return r }
        // stesse posizioni nell'originale (con maiuscole e accenti) e nel testo piegato, dove si cerca
        var orig = Array(testo.replacingOccurrences(of: "\u{2019}", with: "'").precomposedStringWithCanonicalMapping.map { "\u{201C}\u{201D}«»".contains($0) ? Character("\"") : $0.isNewline ? " " : $0 })
        var t = ScriptParser.foldSame(String(orig))
        func prendi(_ m: String) -> [String]? {
            guard let re = Regex_.di(m), let x = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), let tutto = Range(x.range, in: t) else { return nil }
            func pos(_ i: String.Index) -> Int { t.distance(from: t.startIndex, to: i) }
            let g = (0..<x.numberOfRanges).map { k in Range(x.range(at: k), in: t).map { String(orig[pos($0.lowerBound)..<pos($0.upperBound)]) } ?? "" }
            let a = pos(tutto.lowerBound), b = pos(tutto.upperBound)
            orig.replaceSubrange(a..<b, with: [" ", "~", " "])
            t = ScriptParser.foldSame(String(orig))
            return g
        }
        func c(_ m: String) -> Bool { Regex_.di(m)?.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil }
        func pulita(_ s: String) -> String { s.trimmingCharacters(in: CharacterSet(charactersIn: " \"\t:.,;")) }
        func citate(_ s: String) -> [String] { s.components(separatedBy: "\"").enumerated().filter { $0.offset % 2 == 1 }.map { pulita($0.element) }.filter { !$0.isEmpty } }
        func voci(_ s: String) -> [String] {
            s.contains("\"") ? citate(s) : s.replacingOccurrences(of: #"\s+(?:e|o|ne'?|oppure)\s+|\s*[,/]\s*"#, with: "|", options: .regularExpression).components(separatedBy: "|")
                .map { Indicazioni.divieto($0).replacingOccurrences(of: #"^(?:mai |il |lo |la |i |gli |le |l'|di |del |della |dei |degli |delle |dell')+"#, with: "", options: [.regularExpression, .caseInsensitive]) }.map(pulita).filter { !$0.isEmpty }
        }

        // un'eccezione o una condizione la capisce solo chi legge il video: applicarla sempre sarebbe disobbedire
        let fuori = t.replacingOccurrences(of: #""[^"]*""#, with: "\"\"", options: .regularExpression)
        if fuori.range(of: #"\b(?:se|quando|qualora|tranne|eccetto|salvo|a meno|possibilmente|preferibilmente|ogni tanto|a volte|qualche volta|di solito|cerca di|prova a|a parte)\b|\b(?:nei|per i|negli|sui|degli) (?:video|short|shorts)(?: lunghi| corti| brevi)? (?:su|sul|sulla|sui|sulle|sugli|di|che|dove)\b"#, options: .regularExpression) != nil {
            r.anchAI = true
            r.temi = temiAI(t)
            return r
        }

        let lungo: Bool? = c(#"\b(?:lungh[ioe]|lungo)\b"#) && !c(#"\bshorts?\b|\b(?:corti|brevi|corto)\b"#) ? true : c(#"\bshorts?\b|\bvideo (?:corti|brevi)\b"#) && !c(#"\blungh[ioe]\b"#) ? false : nil
        let no = #"\b(?:non|mai|niente|nessun[ao]?|senza|evita(?:re)?(?: di)?|vietat[oaie]|basta|smetti(?:la)? di|togli|elimina|no)\s+(?:(?:mai|piu'?|assolutamente|si deve|devi|deve|devono|voglio|vorrei|ci|mi|di|il|lo|la|i|gli|le|l'|un|una|luci|colori|colore|al|parola|metter[ei]|metti|usar[ei]|usa|far[ei]|fare|dire|scriver[ei]|scrivi|aggiunger[ei]|con|stile|look)\s*)*"#
        let numero = #"(\d{1,4}|"# + numeri.keys.sorted { $0.count > $1.count }.joined(separator: "|") + ")"

        // cosa fare prima di pubblicare
        if prendi(#"(?:\bnon (?:\w+ ){0,3}(?:pubblic|caric|metter)\w*[^.;]{0,40}\bsenza\b[^.;,]*)|(?:\b(?:chied\w+|fammi (?:vedere|leggere)|mostra\w*|avvis\w+|aspett\w+|domanda\w*|voglio (?:vedere|approvare|controllare|leggere)|fatti approvare)\b[^.;,]{0,60}\b(?:prima di (?:ogni )?(?:pubblic|caric|metter|fare|mandar|uscir)\w*(?: online| su youtube| un video| i video)?|il mio (?:ok|si'?|permesso)|(?:la )?mia (?:conferma|approvazione)))|(?:\bprima di (?:pubblic|caric|metter)\w*[^.;]{0,25}\b(?:chied\w+|fammi (?:vedere|leggere)|mostra\w*|aspett\w+|avvis\w+)[^.;,]*)"#) != nil {
            r.controlli.append(.chiediPrima)
        }
        // frasi fisse
        let v = #"("[^"]{1,300}"(?:\s*(?:,|e|o|oppure|ne'?)\s*"[^"]{1,300}")*)"#
        if let g = prendi(no + #"(?:inizi|cominci|apr|part)\w*[^"~.;]{0,30}"# + v) { r.controlli.append(.nonIniziare(citate(g[1]))) }
        if let g = prendi(no + #"(?:inizi|cominci|apr|part)\w* (?:\w+ ){0,3}?(?:con|dicendo) (?:la parola |le parole |il )?([\p{L}']{2,20})(?=\s*(?:[.,;!~]|$))"#), !["domanda", "saluto", "saluti", "musica"].contains(ScriptParser.fold(g[1])) { r.controlli.append(.nonIniziare([pulita(g[1])])) }
        if let g = prendi(no + #"(?:(?!\b(?:chiudi|finisci|termina|concludi|inizia|comincia|apri|metti|di')\b)[^"~.;,]){0,45}?"# + v) { r.controlli.append(.parole(citate(g[1]))) }
        let sempre = #"(?:\w+ ){0,5}?"#
        let desc = #"\b(?:nell[ae]|in|alla fine della|in fondo alla|sotto la|alla|le) (?:descrizion[ei])\b"#
        if c(desc), let g = prendi(#"[^"~.;]{0,70}"# + v + #"(?:[^"~.;]{0,30}descrizion[ei])?"#) { r.controlli += citate(g[1]).map { .frase($0, .descrizione) } }
        if c(#"\btitol[oi]\b"#), !c(#"schermo"#), let g = prendi(#"[^"~.;]{0,70}"# + v + #"(?:[^"~.;]{0,20}titol[oi])?"#) { r.controlli += citate(g[1]).map { .frase($0, .titolo) } }
        if let g = prendi(#"\b(?:inizi|cominc|apr|la prima frase|all'inizio)\w*[^"~.;]{0,40}"([^"]{2,300})""#) { r.controlli.append(.frase(pulita(g[1]), .inizio)) }
        if let g = prendi(#"\b(?:finisc|chiud|termin|conclud|finire|l'ultima frase|ultima frase|alla fine|in fondo|saluta)\w*[^"~.;]{0,40}"([^"]{2,300})""#) { r.controlli.append(.frase(pulita(g[1]), .fine)) }
        while let g = prendi(#"\b(?:di'|di|dici|dire|metti|mettere|inserisci|includi|usa|ripeti|scrivi|con la frase)\b[^"~.;]{0,40}"([^"]{2,300})""#) { r.controlli.append(.frase(pulita(g[1]), .dentro)) }
        if let g = prendi(#"\b(?:finisci|chiudi|termina|concludi|finire|chiudere)\w* "# + sempre + #"(?:con la frase|con le parole|dicendo|con)\s*:\s*(.{3,200}?)\s*$"#) ?? prendi(#"\b(?:finisci|chiudi|termina|concludi|finire|chiudere)\w* "# + sempre + #"(?:con la frase|con le parole|dicendo(?: che)?):?\s+([^:"~]{3,200}?)\s*$"#) { r.controlli.append(.frase(maiuscola(pulita(g[1])), .fine)) }
        if let g = prendi(#"\b(?:inizia|comincia|apri|iniziare)\w* "# + sempre + #"(?:con la frase|con le parole|dicendo|con)\s*:\s*(.{3,200}?)\s*$"#) ?? prendi(#"\b(?:inizia|comincia|apri|iniziare)\w* "# + sempre + #"(?:con la frase|con le parole|dicendo):?\s+([^:"~]{3,200}?)\s*$"#) { r.controlli.append(.frase(maiuscola(pulita(g[1])), .inizio)) }
        if prendi(#"\b(?:finisc|chiud|termin|conclud|finire|alla fine|l'ultima frase)\w*(?:(?!rispo)[^.;,~"]){0,35}\b(?:con )?(?:una |fai una )?domanda\b"#) != nil { r.controlli.append(.domanda(.fine)) }
        if prendi(#"\b(?:inizi|cominc|apr|la prima frase|il gancio)\w*[^.;,~"]{0,35}\b(?:con )?una domanda\b"#) != nil { r.controlli.append(.domanda(.inizio)) }

        // aspetto e musica (prima dei divieti di parole: "non usare la musica" non e' una parola vietata)
        if prendi(no + #"neon\b"#) != nil { r.controlli.append(.senzaLook([.neon, .synthwave])) }
        let looks: [(String, VideoLook)] = [("documentari\\w*", .documentary), ("cinema(?:tografic\\w+)?|filmic\\w+", .cinematic), ("progetto tecnico|tecnico|blueprint", .blueprint), ("natura(?:le)?", .nature), ("lusso|lussuos\\w+", .luxury), ("pastello", .pastel), ("anni 80|synthwave", .synthwave), ("neon", .neon)]
        for (m, l) in looks {
            if prendi(no + "(?:in )?(?:stile |look |aspetto |colori )?(?:\(m))\\b") != nil { r.controlli.append(.senzaLook([l])) }
            else if prendi(#"\b(?:stile|look|aspetto|grafica|luci|colori|scene)(?: \w+)?(?: al)? (?:"# + m + #")\b(?: in tutti i video| sempre)?"#) != nil || (c(#"\b(?:usa|voglio|fai)\b"#) && prendi(#"\b(?:usa|voglio|fai)(?: sempre| solo| tutto)* (?:il |le luci al )(?:"# + m + #")\b(?=\s*(?:$|[.,;~]|sempre|in tutti))"#) != nil) { r.controlli.append(.look(l)) }
        }
        let colore = #"(?:ross|aranci|giall|dorat|verd|azzurr|celest|turches|blu|viola|lilla|rosa|fucsia|bianc|ner|marron|cald|fredd|chiar|luminos|scur)\w*"#
        if let g = prendi(no + #"(?:(?:troppo |tinte |toni |sfond[oi] |il colore |lo sfondo )*)("# + colore + #"(?:\s*(?:,|e|o|ne'?)\s*(?:il |lo )?"# + colore + #")*)\b(?=\s*(?:$|[.,;~]|nei|negli|in |come|sullo))"#) {
            let l = g[1].components(separatedBy: CharacterSet.letters.inverted).compactMap(Colore.leggi)
            if !l.isEmpty { r.controlli.append(.colori(si: [], no: l)) }
        }
        if let g = prendi(#"\b(?:colori|colore|tinte|toni|sfond[oi]|tonalita'?|tavolozza)\b[^.;~]{0,20}?\b("# + colore + #"(?:\s*(?:,|e)\s*(?:il |lo )?"# + colore + #")*)\b"#) {
            let l = g[1].components(separatedBy: CharacterSet.letters.inverted).compactMap(Colore.leggi)
            if !l.isEmpty { r.controlli.append(.colori(si: l, no: [])) }
        }
        if prendi(no + #"musica(?: di sottofondo| in sottofondo)?\b(?=\s*(?:$|[.,;!~]|e\b|nei\b|negli\b|in\b|sotto\b|mai\b))"#) != nil { r.controlli.append(.musica(false)) }
        let umori: [(String, VideoMood)] = [("energic|allegr|veloc|ritmat|movimentat", .energetic), ("tes[aeio]\\b|suspense|tension", .tense), ("calm|rilassa|tranquill|dolc|lent|delicat", .calm), ("epic", .epic), ("nostalgic|commovent|calda|calde", .warm), ("misterios", .mysterious)]
        for (m, u) in umori where !c(no + "(?:musica|atmosfera|sottofondo)") {
            if prendi(#"\b(?:musica|atmosfera|sottofondo|melodia)(?: \w+){0,2}? (?:"# + m + #")\w*(?: in sottofondo)?"#) != nil { r.controlli.append(.atmosfera(u)); break }
        }
        if !r.controlli.contains(.musica(false)), !c(no + "musica"), prendi(#"\b(?:metti|usa|voglio|ci vuole|serve|con)\b(?: sempre| la| una| un po' di| della)* musica(?: di sottofondo| in sottofondo)?(?=\s*(?:$|[.,;!~]|in tutti|sempre|nei|sotto))"#) != nil { r.controlli.append(.musica(true)) }

        // segni e testi di YouTube
        if prendi(no + #"(?:le )?(?:emoji\w*|faccin[ae]|emoticon\w*)\b(?:[^.;,~]{0,30}(?:titol[oi]|descrizion[ei]))?"#) != nil { r.controlli.append(.senzaEmoji) }
        if prendi(no + #"#shorts?\b(?:[^.;,~]{0,20}titol[oi])?|"# + no + #"(?:l')?hashtag shorts?\b(?:[^.;,~]{0,20}titol[oi])?"#) != nil { r.controlli.append(.senzaTagShorts) }
        if prendi(no + #"(?:gli )?hashtag\b(?:[^.;,~]{0,25}descrizion[ei])?"#) != nil { r.controlli.append(.hashtag(0, esatti: false)) }
        else if let g = prendi(#"\b(?:(?:massimo|max|al massimo|solo|sempre|non piu'? di|usa|metti) )*"# + numero + #" hashtag\b(?:[^.;,~]{0,25}descrizion[ei])?"#), let k = n(g[1]) { r.controlli.append(.hashtag(k, esatti: g[0].range(of: #"(?i)massimo|max|piu|più"#, options: .regularExpression) == nil)) }
        if prendi(no + #"(?:\w+ ){0,2}?(?:(?:tutt[oaie] |in |parole |titoli |lettere )*maiuscol\w+)"#) != nil { r.controlli.append(.senzaMaiuscole) }
        if prendi(no + #"(?:i )?punt[oi] esclamativ[oi]\b|"# + no + #"(?:i )?!+"#) != nil { r.controlli.append(.senzaEsclamativi) }

        // misure
        let massimo = #"(?:(?:massimo|max|al massimo|non (?:piu'?|oltre)(?: di)?|mai (?:piu'?|oltre)(?: di)?|non superare|non (?:devono |deve )?superare|meno di|sotto|entro|fino a|non super\w+)\s+(?:i |ai |le |di )?)"#
        let minimo = #"(?:(?:almeno|minimo|al minimo|non meno di|mai meno di|piu'? di|sopra|oltre)\s+(?:i |ai |le |di )?)"#
        if c(#"\b(?:prima frase|gancio)\b"#), let g = prendi(#"[^.;~]{0,60}"# + massimo + numero + #" parole(?:\s*\("# + numero + #" (?:nei|per i) (?:video )?lunghi\))?"#), let k = n(g[1]), k >= 3 { r.controlli.append(.paroleGancio(k, lungo: n(g[2]))) }
        if c(#"\b(?:schermo|scritt[ae]|cartell[oi])\b"#), let g = prendi(#"[^.;~]{0,60}"# + massimo + numero + #" parole"#), let k = n(g[1]), k >= 1 { r.controlli.append(.paroleCartello(k)) }
        if c(#"\btitol[oi]\b"#), let g = prendi(#"[^.;~]{0,40}"# + massimo + numero + #" (?:caratteri|lettere)"#), let k = n(g[1]), k >= 15 { r.controlli.append(.caratteriTitolo(k)) }
        if c(#"\bfras[ei]\b"#), !c(#"\btitol[oi]\b"#), let g = prendi(#"(?:[^.;~]{0,60}\b)?fras[ei]\b[^.;~]{0,45}?"# + massimo + "?" + numero + #" parole(?: per frase| ciascuna| l'una)?|"# + massimo + numero + #" parole (?:per|a|in ogni|ogni) frase"#), let k = n(g[1].isEmpty ? g[2] : g[1]), k >= 4 { r.controlli.append(.parolePerFrase(k)) }
        let unita = #"\s*(secondi|sec|s|minuti|minuto|min)\b"#
        if !c(#"\b(?:scen[ae]|paus[ae]|gancio|musica|intro|copertina|prim[io]|anteprima|domani|fra|ogni)\b[^.;]{0,25}(?:second|minut)|(?:second|minut)\w+ (?:prima|dopo|di (?:pausa|musica|intro|silenzio))"#) {
            func sec(_ s: String, _ u: String) -> Int? { ScriptParser.fold(u).hasPrefix("m") ? (s.lowercased() == "mezzo" ? 30 : n(s).map { $0 * 60 }) : n(s) }
            func ambito(_ s: Int) -> Bool? { lungo ?? (s <= 180 ? false : true) }
            func bene(_ s: Int) -> Bool { (8...1800).contains(s) }
            let coda = #"(?: in tutto| ciascuno| l'uno)?"#
            let testa = #"(?:[^.;,~]{0,45}\b(?:video|shorts?|lunghi|dur\w+|lung\w+)\b[^.;,~\d]{0,25}?)?"#
            if let g = prendi(testa + #"\b(?:tra|fra|da|dai|dagli|tra i|fra i)\s+(?:i )?"# + numero + #"(?:\s*(?:secondi|minuti))?\s+(?:e|a|ai|agli|e i)\s+"# + numero + unita + coda), let a = sec(g[1], g[3]), let b = sec(g[2], g[3]), a < b, bene(a), bene(b) { r.controlli.append(.durata(minimo: a, massimo: b, lungo: ambito(b))) }
            else if let g = prendi(testa + massimo + numero + unita + coda), let b = sec(g[1], g[2]), bene(b) { r.controlli.append(.durata(minimo: nil, massimo: b, lungo: ambito(b))) }
            else if let g = prendi(testa + minimo + numero + unita + coda), let a = sec(g[1], g[2]), bene(a) { r.controlli.append(.durata(minimo: a, massimo: nil, lungo: ambito(a))) }
            else if c(#"\b(?:video|shorts?|dur\w+|lunghi)\b"#), let g = prendi(testa + #"\b(?:di|circa|durino|durano|durare|sui|da|dura)?\s*(?:circa |sempre |esattamente |sui )?"# + numero + unita + coda), let a = sec(g[1], g[2]), bene(a) { r.controlli.append(.durata(minimo: a * 8 / 10, massimo: a * 12 / 10, lungo: ambito(a))) }
        }

        // che video fare
        if prendi(no + #"(?:i |dei )?video lunghi\b(?=\s*(?:$|[.,;~]))|\bsolo (?:gli |degli )?(?:shorts?|video (?:corti|brevi))\b(?=\s*(?:$|[.,;~]))"#) != nil { r.controlli.append(.formato(lunghi: false)) }
        else if prendi(no + #"(?:gli |degli )?shorts?\b(?=\s*(?:$|[.,;~]))|\bsolo (?:i |dei )?video lunghi\b(?=\s*(?:$|[.,;~]))"#) != nil { r.controlli.append(.formato(lunghi: true)) }

        // calendario
        let quotidiano = #"(?:\b(?:fai|fanne|pubblica|voglio|carica|solo|massimo|sempre|metti|esca|fare)\b\s*(?:solo |massimo |sempre |al massimo )*)?"#
        if let g = prendi(quotidiano + numero + #" (?:video|shorts?|volt[ae]|uscit[ae]|pubblicazion[ei])(?: nuov[oi])? (?:a|alla|per|ogni|in una) settimana\b"#), let k = n(g[1]), k > 0 { r.controlli.append(.aSettimana(k)) }
        else if let g = prendi(quotidiano + numero + #" (?:video|shorts?|volt[ae]|uscit[ae])(?: nuov[oi])? (?:al|per|ogni) giorno\b"#), let k = n(g[1]), k > 0 { r.controlli.append(.alGiorno(k)) }
        if c(#"\b(?:pubblic|usci|esc|caric|programm|online)\w*"#), !r.controlli.contains(.chiediPrima) {
            let ora = #"(\d{1,2})(?:[:.]\d{2})?"#
            func giorni(_ s: String) -> Set<Int> {
                let w = ScriptParser.fold(s)
                var out = Set<Int>()
                for (k, g) in ["domenic", "luned", "marted", "mercoled", "gioved", "venerd", "sabat"].enumerated() where w.contains(g) { out.insert(k + 1) }
                if w.contains("weekend") || w.contains("week-end") || w.contains("fine settimana") { out.formUnion([1, 7]) }
                if w.contains("ferial") || w.contains("lavorativ") { out.formUnion([2, 3, 4, 5, 6]) }
                return out
            }
            let g1 = #"(?:domenic\w|luned\w'?|marted\w'?|mercoled\w'?|gioved\w'?|venerd\w'?|sabat\w|week-?end|fine settimana|giorni feriali|giorni lavorativi)"#, elenco = "((?:il |la |di |nel |nei |i |le |ogni )?" + g1 + #"(?:\s*(?:,|e|o|ne'?)\s*(?:il |la |di |nel |i |le )?"# + g1 + ")*)"
            if let g = prendi(#"(?:\b(?:non|mai|niente|nessun|evita)\b[^.;~]{0,40}?)"# + elenco) { r.controlli.append(.senzaGiorni(giorni(g[1]))) }
            else if let g = prendi(#"(?:\b(?:pubblic|usci|esc|caric|programm)\w*[^.;~\d]{0,30}?|\bsolo )"# + elenco) { let s = giorni(g[1]); if !s.isEmpty { r.controlli.append(.senzaGiorni(Set(1...7).subtracting(s))) } }
            let nega = c(#"\b(?:non|mai|evita|niente)\b"#)     // "non pubblicare prima delle 17": sono le ore che restano
            var ore: Set<Int>?
            func valida(_ a: String) -> Int? { Int(a).flatMap { (0...23).contains($0) ? $0 : nil } }
            if let g = prendi(#"[^.;~\d]{0,30}\b(?:tra|fra|dalle|tra le|fra le)\s+(?:le )?"# + ora + #"\s+(?:e|alle|a|e le)\s+(?:le )?"# + ora), let a = valida(g[1]), let b = valida(g[2]), a != b { ore = a < b ? Set(a..<b) : Set(a...23).union(0..<b) }
            else if let g = prendi(#"[^.;~\d]{0,30}\b(?:dopo le|dalle|oltre le)\s+"# + ora + #"(?: in poi)?"#), let a = valida(g[1]) { ore = Set(a...23) }
            else if let g = prendi(#"[^.;~\d]{0,30}\b(?:prima delle|entro le)\s+"# + ora), let a = valida(g[1]), a > 0 { ore = Set(0..<a) }
            else if let g = prendi(#"[^.;~\d]{0,30}\b(?:alle|all'|per le|le)\s*(?:ore )?(\d{1,2}(?:[:.]\d{2})?(?:\s*(?:,|e|o)\s*(?:alle |le )?\d{1,2}(?:[:.]\d{2})?)*)\b"#) {
                let l = g[1].components(separatedBy: CharacterSet(charactersIn: ", eo")).compactMap { valida($0.components(separatedBy: CharacterSet(charactersIn: ":.")).first ?? "") }
                if !l.isEmpty { ore = Set(l) }
            } else if let g = prendi(#"[^.;~\d]{0,30}\b(?:di |la |al |il |nel )(mattin\w|pomeriggio|sera|notte)\b"#) {
                switch ScriptParser.fold(g[1]).prefix(3) { case "mat": ore = Set(7...11); case "pom": ore = Set(13...17); case "ser": ore = Set(18...22); default: ore = Set([22, 23, 0, 1]) }
            }
            if var o = ore, !o.isEmpty {
                if nega, !r.controlli.contains(where: { if case .senzaGiorni = $0 { return true }; return false }) { o = Set(0...23).subtracting(o) }
                if o.count > 8 { o = o.subtracting(0...6) }     // "prima delle 12" non vuol dire alle tre di notte
                if !o.isEmpty { r.controlli.append(.ore(o)) }
            }
        }

        // parole e argomenti vietati
        let genericI = #"(?!(?:troppo|difficil|complicat|ingles|stranier|tecnic|lungh|offensiv|volgar|brutt|ripet|inutil|che|molto|important|sempre|compless|dialett|gergal|vecchi|nuov)\w*)"#
        while let g = prendi(no + #"(?:come )?(?:(?:parol[ae]|termin[ei]|espression[ei]|nom[ei])(?: come)?\s*:?\s+)?"# + #"(?:(?:parol[ae]|termin[ei]|espression[ei]|nom[ei])(?: come)?\s*:?\s+)"# + genericI + #"([^.;:~"]{2,120}?)\s*(?:[.;~]|$)"#) ?? prendi(#"\b(?:evita|vieta|vietat[ei]|non usare|non dire|non scrivere|mai|niente)(?: mai| piu'?| le| la| il| i)*\s+(?:parol[ae]|termin[ei])(?: come)?\s*:?\s+"# + genericI + #"([^.;:~"]{2,120}?)\s*(?:[.;~]|$)"#) { r.controlli.append(.parole(voci(g[1]))) }
        while let g = prendi(#"\b(?:non|mai|evita(?:re)? di|smetti(?:la)? di|basta|senza)\s+(?:(?:mai|piu'?|voglio|devi|si deve|deve)\s+)*(?:parlar\w*|nomin\w+|cit(?:are|ar|a)\b|menzion\w+|trattar\w*|toccar\w*)(?:\s+(?:mai|piu'?))*\s+(?:di |del |dell'|dello |della |dei |degli |delle |il |lo |la |i |gli |le |l'|temi di |argomenti di )*([^.;:~"]{2,120}?)\s*(?:[.;~]|$)"#) {
            let l = voci(g[1]).filter { !ScriptParser.content($0).isEmpty && ScriptParser.content($0).count <= 4 && !["male", "troppo", "cosa", "cose"].contains(ScriptParser.fold($0.components(separatedBy: " ")[0])) }
            if l.isEmpty { r.anchAI = true } else { r.controlli.append(.temi(l)); r.anchAI = true }     // le parole le guarda l'app, i giri di parole l'AI
        }
        while let g = prendi(#"\b(?:non|mai|evita(?:re)? di|smetti(?:la)? di|basta)\s+(?:(?:mai|piu'?|voglio|devi|si deve)\s+)*(?:dir\w*|usar\w*|scriver\w*)(?:\s+(?:mai|piu'?))*\s+(?!che\b|cos|bugi|parol|fras|musica|tono|volgar|falsi|sempre\b|la\b|le\b|il\b|i\b|gli\b|un\b|una\b|troppo|toni|metafor|esempi|numeri|termini)([\p{L}']+(?:\s*(?:,|e|o)\s*[\p{L}']+)*)\s*(?:[.;~]|$)"#) {
            r.controlli.append(.parole(voci(g[1])))
        }

        // tono, persona, lingua
        if prendi(#"\b(?:dai|dare|dagli|usa|parla|rivolgiti)\b[^.;,~]{0,20}\b(?:del tu|il tu|dando del tu|in seconda persona)\b(?: a chi guarda| al pubblico| agli spettatori)?"#) != nil, !ScriptParser.fold(testo).contains("non dar") { r.controlli.append(.tu) }
        if prendi(#"\b(?:dai|dare|usa|parla|rivolgiti)\b[^.;,~]{0,20}\b(?:del voi|il voi|dando del voi)\b(?: a chi guarda| al pubblico| agli spettatori)?"#) != nil, !ScriptParser.fold(testo).contains("non dar") { r.controlli.append(.voi) }
        if !c(#"\b(?:non|mai|niente|parole|sottotitoli|titoli|traduc\w+|termini|anche)\b"#), let g = prendi(#"\b(?:parla|scrivi|voglio|video|testi|copioni|fai|tutto|narra|voce|racconta)\b[^.;,~]{0,30}\bin (italiano|inglese|spagnolo|francese|tedesco|portoghese)\b"#) {
            r.controlli.append(.lingua(["italiano": "it-IT", "inglese": "en-US", "spagnolo": "es-ES", "francese": "fr-FR", "tedesco": "de-DE", "portoghese": "pt-BR"][ScriptParser.fold(g[1])]!))
        }
        if prendi(#"\b(?:almeno|sempre|metti|inserisci|usa|cita)\b[^.;,~]{0,20}\bun (?:numero|dato|cifra)(?: vero| preciso| concreto)?\b(?: in ogni video| in tutti i video| per video)?"#) != nil { r.controlli.append(.numero) }

        r.controlli = r.controlli.filter { if case .parole(let l) = $0 { return !l.isEmpty }; return true }
        let resto = ScriptParser.content(t.replacingOccurrences(of: "~", with: " ")).filter { !Self.vuote.contains($0) }
        if r.controlli.isEmpty || resto.count >= 2 || resto.contains(where: { $0.count > 5 }) { r.anchAI = true }
        if r.controlli.contains(where: { switch $0 { case .numero, .domanda, .tu, .voi: return true; default: return false } }) { r.anchAI = true }     // l'app se ne accorge, la frase giusta la scrive l'AI
        r.temi = Set(r.controlli.compactMap(\.tema)).union(r.anchAI ? temiAI(t) : [])
        return r
    }
    private static func maiuscola(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
    /// Parole che non aggiungono niente a un controllo gia' letto.
    private static let vuote: Set<String> = ["video", "videos", "short", "shorts", "sempre", "mai", "canale", "canali", "titolo", "titoli", "descrizione", "descrizioni", "devono", "deve", "devi", "voglio", "vorrei", "usa", "usare", "metti", "mettere", "fai", "fare",
        "regola", "parole", "parola", "frase", "frasi", "testo", "testi", "musica", "colori", "colore", "adesso", "lunghi", "lungo", "corti", "brevi", "favore", "assolutamente", "pubblica", "pubblicare", "nuovo", "nuovi", "durare", "durata", "ore", "giorno", "settimana", "ogni", "volta", "online", "tutti", "inizio", "fine", "iniziare", "finire", "copioni", "sfondo", "scene", "scritte", "schermo", "massimo", "esattamente", "proprio"]
    /// Di cosa parla una regola che segue l'AI: serve a far tacere quella di serie contraria.
    private static func temiAI(_ t: String) -> Set<RegolaDiSerie.Tema> {
        func c(_ m: String) -> Bool { t.range(of: m, options: .regularExpression) != nil }
        var s = Set<RegolaDiSerie.Tema>()
        let nega = c(#"\b(?:non|mai|niente|senza|evita)\b"#)
        if !nega, c(#"\b(?:salut|iscriv|benvenut|campanell)\w*"#) { s.insert(.saluti) }
        if !nega, c(#"\b(?:finisc|chiud|termin|conclud|alla fine|ultima frase)\w*"#) { s.insert(.risposta) }
        if !nega, c(#"\bsaluta\w*|\bfrasi (?:lunghe|piu'? lunghe)"#) { s.insert(c("frasi") ? .frasi : .gancio) }
        return s
    }
}

/// Le espressioni regolari si compilano una volta sola.
enum Regex_ {
    private static let fatte = Memoria<String, NSRegularExpression>()
    static func di(_ m: String) -> NSRegularExpression? {
        if let r = fatte[m] { return r }
        guard let r = try? NSRegularExpression(pattern: m, options: [.caseInsensitive]) else { assertionFailure("espressione sbagliata: \(m)"); return nil }
        fatte[m] = r
        return r
    }
}
/// Un dizionario usabile da piu' fili; quando e' pieno ricomincia.
final class Memoria<K: Hashable, V>: @unchecked Sendable {
    private var d: [K: V] = [:]
    private let l = NSLock()
    subscript(k: K) -> V? {
        get { l.lock(); defer { l.unlock() }; return d[k] }
        set { l.lock(); defer { l.unlock() }; if d.count > 800 { d = [:] }; d[k] = newValue }
    }
    func svuota() { l.lock(); d = [:]; l.unlock() }
}
