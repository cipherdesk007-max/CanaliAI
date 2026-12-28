import Foundation

/// A video pronto: quando pubblicarlo. Propone un'ora sola con il suo perche', e capisce la risposta detta a parole.
/// Chi decide se si puo' caricare e' Regia; questo dice solo QUANDO. Vedi Store/UscitaChat.swift.
enum SceltaUscita {
    struct Proposta: Codable, Hashable {
        var video: UUID
        var quando: Date
        var perche: String
    }
    enum Risposta: Equatable {
        case adesso, consigliato, altro, tieni
        case programma(Date, nota: String?)
        /// Un'ora capita ma che non si puo' usare.
        case no(String)
    }
    /// YouTube vuole un'ora futura, e il caricamento ci mette un po'.
    static let anticipo: Double = 20 * 60

    static func proponi(_ p: VideoProject, canale: Channel, tutti: [VideoProject], adesso: Date = Date(), calendario: Calendar = .current) -> Proposta {
        let altri = tutti.filter { $0.id != p.id }
        let q = ScheduleStudy.nextSlot(channel: canale, long: p.isLong, all: altri, now: adesso, calendar: calendario)
        let ora = calendario.component(.hour, from: q), miei = altri.filter { $0.channelId == canale.id && $0.isLong == p.isLong && $0.status == .uploaded && $0.views != nil }
        let qui = miei.filter { calendario.component(.hour, from: $0.publishAt ?? $0.createdAt) == ora }
        func media(_ v: [VideoProject]) -> Int { v.isEmpty ? 0 : v.compactMap(\.views).reduce(0, +) / v.count }
        let tipo = p.isLong ? "video lunghi" : "Short"
        let perche: String
        if ScheduleStudy.scelte(canale) != nil { perche = "e' fra le ore che hai scelto tu per questo canale" }
        else if qui.count >= 3, media(qui) >= media(miei) { perche = "alle \(ora) i tuoi \(tipo) fanno in media \(media(qui)) visualizzazioni (\(qui.count) video), contro \(media(miei)) del canale" }
        else if miei.count >= 3 { perche = "e' una delle ore migliori fra quelle provate, ma \(qui.isEmpty ? "a quest'ora non hai ancora pubblicato" : "a quest'ora hai solo \(qui.count) video"): lo capiremo dai prossimi" }
        else { perche = "e' un orario di partenza: su questo canale non ho ancora abbastanza dati (\(miei.count) \(tipo) con le visualizzazioni)" }
        return Proposta(video: p.id, quando: q, perche: perche)
    }

    /// "domani alle 18:10", "venerdi' 1 gennaio alle 19:00".
    static func detta(_ d: Date, adesso: Date = Date(), calendario: Calendar = .current) -> String {
        let g = calendario.dateComponents([.day], from: calendario.startOfDay(for: adesso), to: calendario.startOfDay(for: d)).day ?? 0
        let c = calendario.dateComponents([.weekday, .day, .month, .year, .hour, .minute], from: d)
        let anno = c.year != calendario.component(.year, from: adesso) ? " \(c.year ?? 0)" : ""
        let giorno = g == 0 ? "oggi" : g == 1 ? "domani" : "\(settimana[(c.weekday ?? 1) - 1]) \(c.day ?? 1) \(mesi[(c.month ?? 1) - 1])\(anno)"
        return giorno + String(format: " alle %02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
    private static let settimana = ["domenica", "lunedi'", "martedi'", "mercoledi'", "giovedi'", "venerdi'", "sabato"]
    private static let mesi = ["gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio", "agosto", "settembre", "ottobre", "novembre", "dicembre"]

    static func messaggio(_ x: Proposta, privato: String?, adesso: Date = Date(), calendario: Calendar = .current) -> String {
        "Quando lo pubblico? Ti consiglio \(detta(x.quando, adesso: adesso, calendario: calendario)): \(x.perche).\nScegli qui sotto, oppure scrivimi il giorno e l'ora (\"domani alle 18\", \"venerdi' sera\")." + (privato.map { "\n" + $0 } ?? "")
    }

    /// Nella frase c'e' "adesso": vale piu' dell'ora segnata. ("a quell'ora", "per ora" e "tra un'ora" no.)
    static func subito(_ s: String) -> Bool {
        ScriptParser.fold(s).replacingOccurrences(of: "\u{2019}", with: "'").range(of: #"(?<!')(?<!\bper )\b(?:adesso|ora|subito)\b"#, options: .regularExpression) != nil
    }

    // MARK: - La risposta

    private static func gruppi(_ p: String, _ s: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: p), let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
    }

    /// `ore`: le ore migliori del canale, dalla migliore. nil = non parla di questo: la frase passa alla chat di sempre.
    static func leggi(_ s: String, proposta: Proposta, ore: [Int], adesso: Date = Date(), calendario cal: Calendar = .current) -> Risposta? {
        guard s.count <= 120, LinkReader.links(in: s).isEmpty else { return nil }
        var t = ScriptParser.fold(s).replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: #"(\d{1,2}),(\d{2})(?!\d)"#, with: "$1:$2", options: .regularExpression).replacingOccurrences(of: #"[,!?;\"]+|\.(?=\s|$)"#, with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(\w)i'(?=\s|$)"#, with: "$1i", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\bun'or(?=a\b)"#, with: "un or", options: .regularExpression)
        t = Self.cifre(" " + t.split(separator: " ").joined(separator: " ") + " ")
        func c(_ p: String) -> Bool { t.range(of: p, options: .regularExpression) != nil }
        // un'altra richiesta, non una risposta
        if c(#" (?:fai|fammi|crea|creami|cancella|elimina|rifai|cambia|modifica|perche|come|cosa|quanto|quale|ieri) "#) && !c(#" (?:cambia|altro) (?:ora|orario|giorno|data) "#) { return nil }
        if c(#" non (?:lo )?(?:pubblic\w+|caric\w+|programm\w+|metter\w+) "#) || c(#"^ (?:(?:ok|no|va bene|per ora|per adesso) )*(?:lo tengo|tienilo|tienimelo|lascialo|lascia stare|lascia perdere|non ora|non adesso|dopo|piu'? tardi|ci penso|decido (?:io|dopo)|aspetta|no|no grazie|niente)(?: (?:li|qui|cosi|per ora|per adesso|io|dopo|grazie|pubblico io))* $"#) { return .tieni }
        if c(#"^ (?:(?:ok|no|si) )*(?:adesso|ora|subito) no(?: grazie)? $"#) { return .tieni }
        if c(#"^ (?:(?:un )?(?:altro|un'altra|altra|diverso|cambia) (?:orario|ora|giorno|data|momento)|scelgo io(?: l'ora| quando)?|altro orario) $"#) { return .altro }
        let (ora, minuto, ambigua) = orario(t), g = giorno(t, adesso, cal), parte = fascia(t)
        let fra = gruppi(#" (?:tra|fra) (un|una|mezz'?|\d{1,3}) ?(or[ae]|minuti|giorn[oi]|settiman[ae])(?: e (mezz[ao]|un quarto|tre quarti|\d{1,2})(?: minuti)?)? "#, t)
        if g == nil, ora == nil, parte == nil, fra == nil {
            if c(#"^ (?:(?:si|ok|dai|va bene|perfetto) )*(?:pubblica(?:lo)?|carica(?:lo)?|metti(?:lo)? online|mandalo|fallo uscire|esce)(?: (?:adesso|ora|subito|pure|online|cosi))* $"#) || c(#"^ (?:(?:si|ok) )*(?:adesso|ora|subito)(?: (?:grazie|dai))? $"#) { return .adesso }
            if c(#"^ (?:(?:si|ok|okay|dai|vai|va bene|perfetto|certo) )+(?:cosi |grazie |confermo |procedi |all'ora che dici )?$"#) || c(#"^ (?:(?:si|ok|va bene) )*(?:programma(?:lo)?|confermo|come (?:dici|consigli) tu|quando (?:dici|consigli) tu|a quell'ora|all'ora consigliata)(?: (?:pure|cosi|tu))* $"#) { return .consigliato }
            return nil
        }
        // resta fuori quello che non parla solo di quando: "domani fai un video sui gatti"
        let resto = t.replacingOccurrences(of: #" (?:un|una|mezz'?|\d+) ?(?:or[ae]|minuti|giorn[oi]|settiman[ae])(?= )"#, with: " ", options: .regularExpression)
            .split(separator: " ").map(String.init).filter { w in
                !permesse.contains(w) && w.range(of: #"^\d{1,2}(?:[:.h]\d{2})?$|^20\d{2}$|^\d{1,2}/\d{1,2}(?:/\d{2,4})?$|^(?:luned|marted|mercoled|gioved|venerd)i$|^mezz'?ora$"#, options: .regularExpression) == nil && !mesi.contains(w)
            }
        // un no che viene dopo un momento lo rifiuta: "domani no", "stasera no grazie", "non domani". Mai un si'. Davanti va bene: "no, meglio domani alle 13"
        let corpo = t.replacingOccurrences(of: #"^ (?:(?:no|ok|si|va bene|ma|allora|meglio|guarda) )+"#, with: " ", options: .regularExpression)
        if corpo.contains(" no ") || t.contains(" non "), resto.allSatisfy({ $0 == "non" }) { return .altro }
        guard resto.isEmpty else { return nil }

        if let f = fra {
            let n = Int(f[1]) ?? 1, resta = ["mezza": 30, "mezzo": 30, "un quarto": 15, "tre quarti": 45][f[3]] ?? Int(f[3]) ?? 0
            if !f[3].isEmpty, !f[2].hasPrefix("or") { return .no("Non ho capito quanto: scrivimi per esempio \"tra 2 ore\" o \"domani alle 18\".") }
            let d: Date?
            if f[1].hasPrefix("mezz") { d = adesso.addingTimeInterval(1800) }
            else if f[2].hasPrefix("or") { d = adesso.addingTimeInterval(Double(n * 60 + resta) * 60) }
            else if f[2].hasPrefix("min") { d = adesso.addingTimeInterval(Double(n) * 60) }
            else {
                let giorni = f[2].hasPrefix("sett") ? n * 7 : n, base = cal.date(byAdding: .day, value: giorni, to: cal.startOfDay(for: adesso))
                d = base.flatMap { metti(ora ?? migliore(parte, ore), minuto, $0, cal) }
            }
            return d.map { controlla($0, adesso, nil, cal) } ?? .no("Non ho capito il giorno: scrivimi per esempio \"domani alle 18\".")
        }
        if t.contains(" mezz'ora ") || t.contains(" mezzora ") { return controlla(adesso.addingTimeInterval(1800), adesso, nil, cal) }
        if case .sbagliato? = g { return .no("Quel giorno non esiste: scrivimi per esempio \"il 3 gennaio alle 18\".") }

        var h = ora ?? migliore(parte, ore), nota: String?
        // "alle 6" di pomeriggio o sera; senza dirlo, "alle 6" nudo di solito e' sera: si sceglie e si dice
        if let o = ora, o >= 1, o <= 11 {
            if parte == "pomeriggio" || parte == "sera" && o > 3 || parte == "notte" && o > 7 { h = o + 12 } else if ambigua, parte == nil, o <= 7 { h = o + 12; nota = "ho inteso le \(h), non le \(o) di mattina" }
        }
        // mezzanotte e le ore piccole di "stanotte" o "domani sera" vengono DOPO quel giorno
        if ora == 12, ["sera", "notte"].contains(parte) { h = 0 }
        let piccole = t.contains(" mezzanotte ") || ora != nil && ["sera", "notte"].contains(parte) && h <= 7
        var base: Date
        switch g {
        case .giorno(let d)? where piccole:
            let ancora = cal.isDate(d, inSameDayAs: adesso) && (metti(h, minuto, d, cal) ?? adesso) >= adesso.addingTimeInterval(anticipo)   // detto all'una: "stanotte alle 3" e' fra poco
            base = ancora ? d : cal.date(byAdding: .day, value: 1, to: d) ?? d
        case nil where piccole:
            base = cal.startOfDay(for: adesso)
            if (metti(h, minuto, base, cal) ?? adesso) < adesso.addingTimeInterval(anticipo) { base = cal.date(byAdding: .day, value: 1, to: base) ?? base }
        case .giorno(let d)?: base = d
        default:
            base = cal.startOfDay(for: adesso)
            // solo l'ora: oggi se fa in tempo, se no domani
            if let d = metti(h, minuto, base, cal), d < adesso.addingTimeInterval(anticipo) { base = cal.date(byAdding: .day, value: 1, to: base) ?? base; nota = [nota, "oggi a quell'ora non si fa in tempo, quindi domani"].compactMap { $0 }.joined(separator: "; ") }
        }
        if piccole, let ieri = cal.date(byAdding: .day, value: -1, to: base) {
            func nome(_ x: Date) -> String { settimana[cal.component(.weekday, from: x) - 1] }
            nota = "intendo la notte fra \(nome(ieri)) e \(nome(base)) \(cal.component(.day, from: base)) \(mesi[cal.component(.month, from: base) - 1])"
        }
        guard let d = metti(h, minuto, base, cal) else { return .no("Non ho capito l'ora: scrivimi per esempio \"domani alle 18\".") }
        // la notte in cui cambia l'ora legale certe ore non ci sono
        if cal.component(.hour, from: d) != h { nota = [nota, String(format: "quella notte le %d:%02d non ci sono (cambia l'ora): ho messo la prima ora buona", h, minuto)].compactMap { $0 }.joined(separator: "; ") }
        if ora == nil, nota == nil { nota = "l'ora l'ho scelta io fra le migliori del canale" }
        return controlla(d, adesso, nota, cal)
    }
    private static let permesse: Set<String> = Set("si ok ma va bene dai perfetto allora no meglio facciamo fallo mettilo metti lo pubblicalo pubblica programmalo programma caricalo carica esce uscire falla per il la lo l' alle all' al a ore ora le verso circa di del della dell' e in sera stasera mattina mattino domattina stamattina pomeriggio pranzo notte stanotte mezzogiorno mezzanotte mezza mezzo un quarto tre quarti oggi domani dopodomani sabato domenica prossimo prossima questo questa sul tardi presto grazie favore pure giorno tra fra una unaora".split(separator: " ").map(String.init))

    private static let numeri = ["uno", "due", "tre", "quattro", "cinque", "sei", "sette", "otto", "nove", "dieci", "undici", "dodici", "tredici", "quattordici", "quindici", "sedici", "diciassette", "diciotto", "diciannove", "venti", "ventuno", "ventidue", "ventitre"]
    /// "alle otto e trenta" -> "alle 8 e 30", "tra dieci minuti" -> "tra 10 minuti". Solo dove ci va un'ora o una durata.
    private static func cifre(_ s: String) -> String {
        var t = s
        for (i, n) in (numeri.enumerated().map { ($0.offset + 1, $0.element) } + [(30, "trenta"), (40, "quaranta"), (45, "quarantacinque"), (50, "cinquanta")]) {
            t = t.replacingOccurrences(of: #"( (?:alle|ore|le|tra|fra) | \d{1,2} e | or[ae] e )\#(n)'?(?= )(?! quarti)"#, with: "$1\(i)", options: .regularExpression)
        }
        return t
    }

    private static func controlla(_ d: Date, _ adesso: Date, _ nota: String?, _ cal: Calendar) -> Risposta {
        if d < adesso.addingTimeInterval(anticipo - 1) { return .no(d <= adesso ? "Quell'ora e' gia' passata. Dimmi un'altra ora, oppure \"adesso\"." : "E' troppo vicino: fra caricamento e controlli servono almeno 20 minuti. Dimmi un'altra ora, oppure \"adesso\".") }
        if d > adesso.addingTimeInterval(365 * 86_400) { return .no("E' fra piu' di un anno: dimmi un giorno piu' vicino.") }
        return .programma(d, nota: nota)
    }
    private static func metti(_ h: Int, _ m: Int, _ g: Date, _ cal: Calendar) -> Date? { cal.date(bySettingHour: h, minute: m, second: 0, of: g, matchingPolicy: .nextTime) }
    private static func fascia(_ t: String) -> String? {
        func c(_ p: String) -> Bool { t.range(of: " (?:\(p)) ", options: .regularExpression) != nil }
        return c("sera|stasera") ? "sera" : c("pomeriggio") ? "pomeriggio" : c("pranzo") ? "pranzo" : c("mattina|mattino|domattina|stamattina") ? "mattina" : c("notte|stanotte") ? "notte" : nil
    }
    private static func migliore(_ parte: String?, _ ore: [Int]) -> Int {
        let r: (ClosedRange<Int>, Int) = switch parte { case "sera": (18...22, 20); case "pomeriggio": (14...18, 17); case "pranzo": (12...14, 13); case "mattina": (7...11, 9); case "notte": (22...23, 23); default: (0...23, 18) }
        return ore.first { r.0.contains($0) } ?? r.1
    }
    /// L'ora detta. `ambigua`: senza minuti ne' parte del giorno, "alle 6" puo' essere mattina o sera.
    private static func orario(_ t: String) -> (Int?, Int, Bool) {
        if t.contains(" mezzogiorno ") { return (12, t.contains(" e mezza ") || t.contains(" e mezzo ") ? 30 : 0, false) }
        if t.contains(" mezzanotte ") { return (0, t.contains(" e mezza ") || t.contains(" e mezzo ") ? 30 : 0, false) }
        // "le 3/1" e' una data, "il 18" un giorno: per l'ora serve "alle", "ore", "le" oppure 18:30
        guard let g = gruppi(#" (?:alle|ore|le|verso le|all')(?: ore)? ?(\d{1,2}|una)(?:[:.h](\d{2})| e (\d{2}|mezza|mezzo|un quarto|tre quarti))?(?=[ ])"#, t) ?? gruppi(#" (\d{1,2})[:h](\d{2})()(?=[ ])"#, t) else { return (nil, 0, false) }
        let h = g[1] == "una" ? 13 : Int(g[1]) ?? 99, m = Int(g[2]) ?? ["mezza": 30, "mezzo": 30, "un quarto": 15, "tre quarti": 45][g[3]] ?? Int(g[3]) ?? 0
        guard h < 24, m < 60 else { return (nil, 0, false) }
        return (h, m, g[2].isEmpty)
    }
    private enum Giorno { case giorno(Date), sbagliato }
    private static func giorno(_ t: String, _ adesso: Date, _ cal: Calendar) -> Giorno? {
        let oggi = cal.startOfDay(for: adesso)
        func fra(_ n: Int) -> Giorno? { cal.date(byAdding: .day, value: n, to: oggi).map { .giorno($0) } }
        if t.contains(" dopodomani ") { return fra(2) }
        if t.contains(" domani ") || t.contains(" domattina ") { return fra(1) }
        if t.range(of: #" (?:oggi|stasera|stamattina|stanotte|questa sera|questo pomeriggio) "#, options: .regularExpression) != nil { return fra(0) }
        var d: Int?, m: Int?, a: Int?
        if let g = gruppi(#" (\d{1,2})/(\d{1,2})(?:/(\d{2,4}))? "#, t) { d = Int(g[1]); m = Int(g[2]); a = Int(g[3]).map { $0 < 100 ? 2000 + $0 : $0 } }
        else if let g = gruppi(" (\\d{1,2})(?: di)? (\(mesi.joined(separator: "|")))(?: (20\\d{2}))? ", t) { d = Int(g[1]); m = mesi.firstIndex(of: g[2]).map { $0 + 1 }; a = Int(g[3]) }
        else if let g = gruppi(#" (?:il|del) (\d{1,2}) "#, t) { d = Int(g[1]) }
        if let d {
            guard (1...31).contains(d), m.map({ (1...12).contains($0) }) ?? true else { return .sbagliato }
            if let m, let a { return cal.date(from: DateComponents(year: a, month: m, day: d)).flatMap { cal.component(.day, from: $0) == d ? .giorno($0) : nil } ?? .sbagliato }
            let c = m.map { DateComponents(month: $0, day: d) } ?? DateComponents(day: d)
            return cal.nextDate(after: oggi.addingTimeInterval(-1), matching: c, matchingPolicy: .strict).map { .giorno(cal.startOfDay(for: $0)) } ?? .sbagliato
        }
        let nomi = ["domenica", "lunedi", "martedi", "mercoledi", "giovedi", "venerdi", "sabato"]
        if let i = nomi.firstIndex(where: { t.contains(" \($0) ") }) {
            // detto oggi stesso ("venerdi'" di venerdi') vuol dire il prossimo
            let n = (i + 1 - cal.component(.weekday, from: oggi) + 7) % 7
            return fra(n == 0 ? 7 : n)
        }
        return nil
    }

    /// Cosa e' successo davvero dopo il caricamento, con le parole di YouTube (videos.list, status).
    static func esito(link: String, visibilita: String?, esce: Date?, chiesto: Date?, adesso: Date = Date(), calendario: Calendar = .current) -> String {
        if let chiesto {
            if let esce { return "Programmato: esce \(detta(esce, adesso: adesso, calendario: calendario)). \(link)" }
            return visibilita == nil ? "Caricato e programmato per \(detta(chiesto, adesso: adesso, calendario: calendario)). Non sono riuscita a ricontrollare su YouTube che la data sia salvata. \(link)"
                : visibilita == "public" ? "Attenzione: e' gia' pubblico, YouTube non ha tenuto la data. \(link)" : "Caricato, ma YouTube non ha tenuto la data: e' rimasto privato. Mettila tu in YouTube Studio. \(link)"
        }
        switch visibilita {
        case "public": return "Pubblicato: \(link)"
        case "unlisted": return "Caricato: e' non in elenco, lo vede solo chi ha il link. \(link)"
        case "private": return "Caricato, ma su YouTube e' PRIVATO: lo vedi solo tu. Se il canale nell'app e' impostato su Pubblico, vuol dire che Google non ha ancora verificato il tuo progetto: rendilo pubblico tu in YouTube Studio. \(link)"
        default: return "Caricato: \(link)\nNon sono riuscita a controllare se si vede gia'."
        }
    }
}
