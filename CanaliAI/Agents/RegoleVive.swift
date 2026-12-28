import Foundation

/// Le regole che valgono adesso per un canale, in ordine: del canale, generali (le righe dall'alto in basso, poi il testo libero), di serie cambiate. Quello che chiedi per un video preciso viene
/// prima di tutte, le protezioni prima di qualunque cosa (SicurezzaRegole). Qui si applicano, si controllano e si preparano per gli agenti.
struct RegoleVive {
    struct Voce: Identifiable {
        var id: String
        var testo: String
        var canale: Bool
        var serie: RegolaDiSerie.Tema?
        var cambiata: Double
        var letta: RegolaLetta { RegolaLetta.leggi(testo) }
    }
    private(set) var voci: [Voce] = []
    /// Regole di serie spente o superate da una tua.
    private(set) var ferme: Set<RegolaDiSerie.Tema> = []

    /// Il canale su cui si lavora: lo mette chi scrive un video, lo leggono le istruzioni degli agenti e RuleBook.
    @TaskLocal static var ora: UUID?
    /// Le regole di un canale (nil = generali). Le collega RulesStore; senza, non ce ne sono.
    nonisolated(unsafe) static var fonte: (UUID?) -> RegoleVive = { _ in RegoleVive() }
    static func di(_ canale: UUID?) -> RegoleVive { fonte(canale) }

    /// Fa parlare RuleBook, il calendario e gli agenti con le regole vere.
    static func collega() {
        RuleBook.misure = { di($0 ?? ora).parametri }
        ScheduleStudy.voluti = { di($0).orari }
    }

    init() {}
    init(_ libro: LibroRegole, canale: String?) {
        func metti(_ r: Regola, _ testo: String, _ id: String, _ s: RegolaDiSerie.Tema? = nil) {
            let v = Voce(id: id, testo: testo, canale: r.canale != nil, serie: s, cambiata: r.cambiata)
            if v.letta.vietata == nil, !voci.contains(where: { LibroRegole.chiave($0.testo) == LibroRegole.chiave(testo) }) { voci.append(v) }
        }
        for dove in canale.map({ [$0, nil] }) ?? [nil] {
            for r in libro.righe(dove).filter(\.attiva) { metti(r, r.testo, r.id) }
            if let t = libro.voci.first(where: { $0.viva && $0.tipo == .testo && $0.canale == dove }), t.attiva {
                for (i, f) in Self.frasi(t.testo).enumerated() { metti(t, f, "\(t.id)#\(i)") }
            }
        }
        for s in RegolaDiSerie.tutte {
            guard let r = libro.serie(s.id, canale) else { continue }
            if !r.attiva { ferme.insert(s.tema) } else if r.testo != s.testo { ferme.insert(s.tema); metti(r, r.testo, r.id, s.tema) }
        }
        for v in voci { ferme.formUnion(v.letta.temi) }
        parametri = misure()
    }

    /// Il testo libero diviso in regole: una per riga o per frase. I titoletti ("Stile:") non sono regole.
    static func frasi(_ testo: String) -> [String] {
        testo.split(whereSeparator: \.isNewline).flatMap { riga -> [String] in
            let r = String(riga).replacingOccurrences(of: #"^\s*(?:[-*•–]|\d{1,2}[.)])\s*"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            guard !r.hasPrefix("#"), !(r.hasSuffix(":") && r.count < 40) else { return [] }
            return r.contains("\"") || r.contains("\u{201C}") || r.contains("«") ? [r] : ScriptParser.splitSentences(r)
        }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { ScriptParser.words($0).count >= 2 }
    }

    // MARK: cosa vale

    /// Il controllo piu' importante di un genere (canale prima di generali, poi chi sta piu' in alto).
    private func primo<T>(_ f: (Controllo) -> T?) -> (T, Voce)? {
        for v in voci { for c in v.letta.controlli { if let x = f(c) { return (x, v) } } }
        return nil
    }
    private func tutti<T>(_ f: (Controllo) -> T?) -> [T] { voci.flatMap { $0.letta.controlli.compactMap(f) } }
    func durata(lungo: Bool) -> (minimo: Int?, massimo: Int?)? {
        primo { if case .durata(let a, let b, let l) = $0, l == nil || l == lungo { return (a, b) }; return nil }.map { (minimo: $0.0.0, massimo: $0.0.1) }
    }
    var chiediPrima: Bool { voci.contains { $0.letta.controlli.contains(.chiediPrima) } }
    var lingua: String? { primo { if case .lingua(let l) = $0 { return l }; return nil }?.0 }
    var musica: Bool? { primo { if case .musica(let m) = $0 { return m }; return nil }?.0 }
    var atmosfera: VideoMood? { primo { if case .atmosfera(let m) = $0 { return m }; return nil }?.0 }
    var alGiorno: Int? { primo { if case .alGiorno(let n) = $0 { return min(n, 50) }; return nil }?.0 }
    /// Le parole dettate da te: non sono fatti da cercare nelle fonti.
    var frasiFisse: [String] { tutti { if case .frase(let f, _) = $0 { return f }; return nil } }
    /// Il giro nuovo scrive da 20 a 100 secondi e non sa dire frasi dettate: con una regola cosi' lo Short lo scrive la strada di prima, che la rispetta alla lettera.
    var alGiroNuovo: Bool {
        let parlate = tutti { c -> Bool? in if case .frase(_, let d) = c { return d != .descrizione && d != .titolo }; return nil }
        let d = durata(lungo: false)
        return !parlate.contains(true) && (d?.massimo ?? 100) >= 35 && (d?.minimo ?? 25) <= 80
    }
    var tono: String? {
        voci.lazy.filter { $0.letta.controlli.isEmpty }.compactMap { v -> String? in
            let t = v.testo.replacingOccurrences(of: "\u{2019}", with: "'")
            guard !ScriptParser.fold(t).contains("non "), !ScriptParser.fold(t).hasPrefix("se "), !ScriptParser.fold(t).contains("quando "),
                  let r = Regex_.di(#"\btono (?:di voce )?(?:piu'? |più |sempre |un po' )*((?!di\b|della\b|del\b|che\b)[^.,;:"]{3,50})"#)?.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), let g = Range(r.range(at: 1), in: t) else { return nil }
            return String(t[g]).trimmingCharacters(in: .whitespaces)
        }.first
    }

    /// Pronte: RuleBook le chiede a ogni frase.
    private(set) var parametri = RuleBook.Parametri()
    private func misure() -> RuleBook.Parametri {
        var p = RuleBook.Parametri()
        for t in ferme {
            switch t {
            case .gancio: p.gancio = 40; p.gancioLungo = 40
            case .saluti: p.senzaSaluti = false
            case .frasi: p.frase = 40
            case .durata: p.paroleMin = 12; p.paroleMax = 420
            case .cartelli: p.cartello = 12
            case .apertura: p.rivelazione = false
            case .varieta: p.stiliDiversi = false
            case .camera: p.scenaMinima = 1
            case .neon: p.neonRaro = false
            case .shorts: p.tagShorts = false
            case .risposta, .lunghi, .scena, .titolo, .hashtag: break
            }
        }
        if let (g, _) = primo({ c -> (Int, Int?)? in if case .paroleGancio(let a, let b) = c { return (a, b) }; return nil }) { p.gancio = g.0; p.gancioLungo = g.1 ?? max(g.0, g.0 * 4 / 3) }
        if let (n, _) = primo({ c -> Int? in if case .parolePerFrase(let n) = c { return n }; return nil }) { p.frase = n; p.gancio = min(p.gancio, n); p.gancioLungo = min(p.gancioLungo, n) }
        if let (n, _) = primo({ c -> Int? in if case .paroleCartello(let n) = c { return n }; return nil }) { p.cartello = n }
        if let d = durata(lungo: false) {
            p.paroleMin = min(45, Int(Double(d.minimo ?? (d.massimo ?? 45) / 2) * Indicazioni.parolePerSecondo * 0.8))
            if let m = d.minimo, d.massimo == nil { p.paroleMin = Int(Double(m) * Indicazioni.parolePerSecondo * 0.8) }
            p.paroleMax = Int(Double(d.massimo ?? 175) * Indicazioni.parolePerSecondo * 1.05)
        }
        if voci.contains(where: { $0.letta.controlli.contains(.senzaTagShorts) }) { p.tagShorts = false }
        return p
    }
    var orari: ScheduleStudy.Orari {
        var o = ScheduleStudy.Orari()
        o.ore = primo { if case .ore(let h) = $0 { return h }; return nil }?.0
        for g in tutti({ c -> Set<Int>? in if case .senzaGiorni(let g) = c { return g }; return nil }) where o.giorniNo.union(g).count < 7 { o.giorniNo.formUnion(g) }
        o.aSettimana = primo { if case .aSettimana(let n) = $0 { return n }; return nil }?.0
        return o
    }

    /// Il canale come lo vogliono le regole, solo per lavorare: non si salva mai cosi'. Un aspetto bloccato nella pagina del canale vince su una regola generale.
    func applicate(a c: Channel) -> Channel {
        guard !voci.isEmpty else { return c }
        var c = c
        if let l = lingua, !c.language.hasPrefix(l.prefix(2)) { c.language = l; c.voiceIdentifier = "" }
        if let m = musica { c.music = m }
        if let n = alGiorno { c.videosPerDay = n }
        if let l = primo({ x -> Bool? in if case .formato(let l) = x { return l }; return nil })?.0 { c.mix = l ? .long : .shorts }
        if let t = tono { c.tone = t }
        if let a = atmosfera { c.defaultMood = a }
        if let (l, v) = primo({ x -> VideoLook? in if case .look(let l) = x { return l }; return nil }), v.canale || c.lookLocked != true { c.look = l; c.lookLocked = true; c.brandPalette = nil }
        else if stiliVietati.count > 0 || !coloriTutti.isEmpty {
            let si = VideoLook.allCases.filter { l in !stiliVietati.contains(l) && (0..<l.variants).contains { coloriOk(l.palette(variant: $0)) } }
            let gia = c.allowedLooks.flatMap { $0.isEmpty ? nil : $0 }
            let insieme = gia.map { g in si.filter(g.contains) } ?? si
            if !insieme.isEmpty { c.allowedLooks = insieme }
            if let l = c.look, !insieme.isEmpty, !insieme.contains(l), voci.contains(where: \.canale) || c.lookLocked != true { c.look = nil; c.lookLocked = nil }
        }
        return c
    }
    private var stiliVietati: Set<VideoLook> { Set(tutti { x -> [VideoLook]? in if case .senzaLook(let l) = x { return l }; return nil }.joined()) }
    private var coloriTutti: [(si: [Colore], no: [Colore])] { tutti { if case .colori(let a, let b) = $0 { return (a, b) }; return nil } }
    private func coloriOk(_ p: Palette) -> Bool { coloriTutti.allSatisfy { Self.colori($0.si, $0.no, p) } }
    /// Piu' colori voluti: basta che la tavolozza ne mostri uno. Vietati: nessuno.
    static func colori(_ si: [Colore], _ no: [Colore], _ p: Palette) -> Bool { (si.isEmpty || si.contains { $0.si(p) }) && no.allSatisfy { $0.manca(p) } }

    // MARK: applicare al video

    /// Le regole che per questo video lasciano il posto a quello che hai appena chiesto.
    func lascia(_ c: Controllo, _ r: Indicazioni?) -> Bool { cede(c, r) }
    private func cede(_ c: Controllo, _ r: Indicazioni?) -> Bool {
        guard let r else { return false }
        switch c {
        case .durata: return r.secondi != nil || r.circa != nil
        case .frase(_, .inizio), .domanda(.inizio), .paroleGancio, .nonIniziare: return r.inizio != nil
        case .frase(_, .fine), .domanda(.fine): return r.fine != nil
        case .parole(let l): return l.contains { x in r.obbligatorie.contains { Self.dice($0, x) } }
        case .temi(let l): return l.contains { x in ([r.argomento].compactMap { $0 } + r.obbligatorie).contains { Indicazioni.nomina($0, x) } }
        default: return false
        }
    }
    /// Una parola precisa, anche al plurale o al femminile, ma non parole diverse che cominciano uguale. Piu' parole: di seguito.
    static func dice(_ testo: String, _ parola: String) -> Bool {
        let w = ScriptParser.words(testo), p = ScriptParser.words(parola)
        guard !p.isEmpty, w.count >= p.count else { return false }
        func uguale(_ a: String, _ b: String) -> Bool {
            if a == b { return true }
            guard b.count >= 5, abs(a.count - b.count) <= 1 else { return false }
            let r = String(b.dropLast())
            return "aeiou".contains(b.last!) && "aeiou".contains(a.last!) && (a.dropLast() == r || a == r + "hi" || a == r + "he")
        }
        return (0...(w.count - p.count)).contains { i in p.indices.allSatisfy { uguale(w[i + $0], p[$0]) } }
    }

    /// Una frase del copione che una regola non vuole (parole e argomenti vietati).
    private func vietata(_ s: String, _ r: Indicazioni?) -> Bool {
        voci.contains { v in v.letta.controlli.contains { c in
            if cede(c, r) { return false }
            switch c {
            case .parole(let l): return l.contains { Self.dice(s, $0) }
            case .temi(let l): return l.contains { Indicazioni.nomina(s, $0) }
            default: return false
            } } }
    }

    /// Quello che il codice sa mettere a posto da solo. Prima delle richieste del momento, che cosi' hanno l'ultima parola.
    func applica(_ p: inout VideoProject, richieste r: Indicazioni? = nil) {
        guard !voci.isEmpty, !p.shots.isEmpty else { return }
        // parole e argomenti vietati: la frase se ne va, se ne restano abbastanza
        let buone = p.shots.filter { !vietata($0.narration, r) }
        if buone.count < p.shots.count, buone.count >= 3 { p.shots = buone }
        for i in p.shots.indices where vietata(p.shots[i].title, r) { p.shots[i].title = "" }
        for i in p.shots.indices where vietata(p.shots[i].subtitle, r) { p.shots[i].subtitle = "" }
        if vietata(p.youtubeTitle, r) {
            let t = ScriptParser.youtubeTitle("", lines: p.shots.map(\.narration).filter { !vietata($0, r) }, topic: vietata(p.topic, r) ? "" : p.topic)
            if !t.isEmpty { p.youtubeTitle = t }
        }
        p.description = p.description.components(separatedBy: "\n").map { vietata($0, r) ? ScriptParser.splitSentences($0).filter { !vietata($0, r) }.joined(separator: " ") : $0 }.joined(separator: "\n")
        p.tags.removeAll { vietata($0, r) }
        // frasi fisse
        var ind = Indicazioni()
        for v in voci { for c in v.letta.controlli where !cede(c, r) {
            guard case .frase(let f, let d) = c, !(r.map { x in (x.evita ?? []).contains { Indicazioni.nomina(f, $0) } } ?? false) else { continue }
            switch d {
            case .inizio: ind.inizio = ind.inizio ?? f
            case .fine: ind.fine = ind.fine ?? f
            case .dentro: ind.frasi = (ind.frasi ?? []) + [f]
            case .descrizione:
                if !Indicazioni.piega(p.description).contains(Indicazioni.piega(f)) {
                    let t = p.description.components(separatedBy: VideoProject.chaptersMarker)
                    p.description = ([t[0].trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n" + f] + t.dropFirst()).joined(separator: VideoProject.chaptersMarker)
                }
            case .titolo:
                if !Indicazioni.piega(p.youtubeTitle).contains(Indicazioni.piega(f)), p.youtubeTitle.count + f.count + 3 <= 100 { p.youtubeTitle += " | " + f }
            }
        } }
        if !ind.obbligatorie.isEmpty { ind.applica(&p) }
        // durata: si tolgono frasi di mezzo, mai le tue
        if r?.secondi == nil, let m = durata(lungo: p.isLong)?.massimo {
            let mie = Set((ind.obbligatorie + (r?.obbligatorie ?? [])).map(Indicazioni.piega))
            func capitoloSolo(_ i: Int) -> Bool { p.isLong && p.shots.filter { $0.chapter == p.shots[i].chapter }.count < 3 }
            while Indicazioni.stima(p.shots) > Double(m), p.shots.count > 3,
                  let i = p.shots.indices.dropFirst().dropLast().reversed().first(where: { !mie.contains(Indicazioni.piega(p.shots[$0].narration)) && !capitoloSolo($0) }) { p.shots.remove(at: i) }
        }
        segni(&p)
    }
    /// Emoji, maiuscole, punti esclamativi, hashtag e lunghezza del titolo.
    func segni(_ p: inout VideoProject) {
        let c = Set(voci.flatMap(\.letta.controlli))
        if c.contains(.senzaEmoji) {
            p.youtubeTitle = Self.senzaEmoji(p.youtubeTitle); p.description = Self.senzaEmoji(p.description)
            for i in p.shots.indices { p.shots[i].title = Self.senzaEmoji(p.shots[i].title); p.shots[i].narration = Self.senzaEmoji(p.shots[i].narration) }
        }
        if c.contains(.senzaMaiuscole) { p.youtubeTitle = Self.senzaUrla(p.youtubeTitle); for i in p.shots.indices { p.shots[i].title = Self.senzaUrla(p.shots[i].title) } }
        if c.contains(.senzaEsclamativi) {
            func via(_ s: String) -> String { s.replacingOccurrences(of: #"!+(?=\s*$)"#, with: "", options: .regularExpression).replacingOccurrences(of: #"!+"#, with: ".", options: .regularExpression) }
            p.youtubeTitle = via(p.youtubeTitle.replacingOccurrences(of: "! #", with: " #"))
            p.description = p.description.replacingOccurrences(of: #"!+"#, with: ".", options: .regularExpression)
            for i in p.shots.indices { p.shots[i].title = via(p.shots[i].title); p.shots[i].narration = p.shots[i].narration.replacingOccurrences(of: #"!+"#, with: ".", options: .regularExpression) }
        }
        if let ((n, esatti), _) = primo({ x -> (Int, Bool)? in if case .hashtag(let n, let e) = x { return (n, e) }; return nil }) {
            var k = 0
            p.description = Self.togli(#"#[\p{L}\p{N}_]+"#, p.description) { _ in k += 1; return k > n }
            // "5 hashtag": quelli che mancano si prendono dalle parole chiave del video
            if esatti, k < n {
                var nuovi: [String] = []
                for t in p.tags where k + nuovi.count < n {
                    let h = "#" + t.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
                    if h.count > 2, !(p.description.split(whereSeparator: \.isWhitespace).map(String.init) + nuovi).contains(where: { ScriptParser.fold($0) == ScriptParser.fold(h) }) { nuovi.append(h) }
                }
                if !nuovi.isEmpty {
                    let d = p.description.components(separatedBy: VideoProject.chaptersMarker), testa = d[0].trimmingCharacters(in: .whitespacesAndNewlines)
                    let inCoda = testa.split(whereSeparator: \.isWhitespace).last?.hasPrefix("#") == true
                    p.description = ([testa + (testa.isEmpty ? "" : inCoda ? " " : "\n\n") + nuovi.joined(separator: " ")] + d.dropFirst().map { VideoProject.chaptersMarker + $0 }).joined()
                }
            }
        }
        if parametri.tagShorts == false { p.youtubeTitle = ScriptParser.replace(#"\s*#shorts?\b"#, in: p.youtubeTitle, with: "") }
        if let (n, _) = primo({ x -> Int? in if case .caratteriTitolo(let n) = x { return n }; return nil }) {
            var t = p.youtubeTitle
            if t.count > n { t = ScriptParser.replace(#"\s*#shorts?\b"#, in: t, with: "") }
            if t.count > n, let a = t.components(separatedBy: CharacterSet(charactersIn: ":|–—")).map({ $0.trimmingCharacters(in: .whitespaces) }).first(where: { $0.count >= 12 && $0.count <= n }) { t = a }
            if t.count > n, p.topic.count <= n, p.topic.count >= 8 { t = ScriptParser.capitalized(p.topic) }
            if t.count <= n { p.youtubeTitle = t }
        }
    }
    /// Le proposte di copertina con parole vietate se ne vanno, se ne resta almeno una.
    func copertina(_ p: inout VideoProject) {
        guard let c = p.copertina else { return }
        let buoni = c.testi.filter { !vietata($0.parole, p.indicazioni) }
        if !buoni.isEmpty, buoni.count < c.testi.count { p.copertina?.testi = buoni }
    }
    private static func togli(_ modello: String, _ s: String, _ via: (String) -> Bool) -> String {
        guard let re = Regex_.di(modello) else { return s }
        var out = s
        let trovati = re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s) }.map { ($0, via(String(s[$0]))) }
        for (r, si) in trovati.reversed() where si { out.removeSubrange(r) }
        return out.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression).replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static func emoji(_ c: Character) -> Bool { c.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F || (0x2600...0x27BF).contains($0.value) && $0.properties.isEmoji } }
    static func senzaEmoji(_ s: String) -> String {
        guard s.contains(where: emoji) else { return s }
        return String(s.filter { !emoji($0) }).components(separatedBy: "\n").map { ScriptParser.replace(#"[ \t]{2,}"#, in: $0, with: " ").trimmingCharacters(in: .whitespaces) }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private static func urla(_ w: Substring) -> Bool { let l = w.filter(\.isLetter); return l.count >= 5 && l == l.uppercased()[...] && l != l.lowercased()[...] }
    static func senzaUrla(_ s: String) -> String {
        let w = s.split(separator: " ", omittingEmptySubsequences: false)
        let grida = w.filter(urla).count, lettere = s.filter(\.isLetter)
        let tutto = !lettere.isEmpty && lettere.filter(\.isUppercase).count * 10 > lettere.count * 7 && lettere.count > 8
        guard tutto || grida > 0 else { return s }
        return ScriptParser.capitalized(w.map { tutto && !$0.hasPrefix("#") || urla($0) ? $0.lowercased() : String($0) }.joined(separator: " "))
    }

    /// Aspetto e atmosfera, dopo la scelta normale: se i colori non vanno si prende la prima tavolozza che va.
    func aspetto(_ p: inout VideoProject, canale c: Channel) {
        guard !voci.isEmpty else { return }
        if let a = atmosfera { p.mood = a }
        guard !coloriTutti.isEmpty, !coloriOk(p.palette), let ora = p.look else { return }
        let marchio = c.brandPalette == true
        if marchio, !voci.contains(where: { v in v.canale && v.letta.controlli.contains { if case .colori = $0 { return true }; return false } }) { return }     // i colori del canale li hai scelti tu
        let giri = [ora] + VideoLook.allCases.filter { l in l != ora && c.lookLocked != true && (c.allowedLooks.map { $0.isEmpty || $0.contains(l) } ?? true) && !(l == .neon && parametri.neonRaro) }
        for l in giri { for k in 0..<l.variants {
            let v = (k + p.seed) % l.variants
            if coloriOk(l.palette(variant: v)) { p.setLook(l, variant: v); p.brandPalette = nil; p.lookReasons = (p.lookReasons ?? []) + ["colori scelti dalle tue regole"]; return }
        } }
    }

    // MARK: controllare

    /// Un controllo sul video com'e' adesso. nil = rispettato.
    static func guasto(_ c: Controllo, _ p: VideoProject) -> String? {
        let righe = p.shots.map(\.narration), tutte = righe + p.shots.map(\.title) + [p.youtubeTitle, p.descriptionWithoutChapters] + (p.copertina?.testi.map(\.parole) ?? [])
        switch c {
        case .parole(let l):
            for x in l { if let r = tutte.first(where: { dice($0, x) }) { return "c'e' \"\(x)\": \(r.prefix(80))" } }
        case .temi(let l):
            for x in l { if let r = (righe + p.shots.map(\.title) + [p.youtubeTitle] + ScriptParser.splitSentences(p.descriptionWithoutChapters)).first(where: { Indicazioni.nomina($0, x) }) { return "parla di \(x): \(r.prefix(80))" } }
        case .nonIniziare(let l):
            let a = ScriptParser.words(righe.first ?? "")
            if let x = l.first(where: { a.starts(with: ScriptParser.words($0)) }) { return "inizia con \"\(x)\"" }
        case .frase(let f, let d):
            let k = Indicazioni.piega(f)
            switch d {
            case .inizio: if !Indicazioni.piega(righe.first ?? "").hasPrefix(k) { return "non inizia con \"\(f)\"" }
            case .fine: if !Indicazioni.piega(righe.last ?? "").hasSuffix(k) { return "non finisce con \"\(f)\"" }
            case .dentro: if !Indicazioni.piega(righe.joined(separator: " ")).contains(k) { return "manca \"\(f)\"" }
            case .descrizione: if !Indicazioni.piega(p.description).contains(k) { return "nella descrizione manca \"\(f)\"" }
            case .titolo: if !Indicazioni.piega(p.youtubeTitle).contains(k) { return "nel titolo manca \"\(f)\"" }
            }
        case .durata(let a, let b, let l):
            guard l == nil || l == p.isLong else { return nil }
            let vera = p.shots.contains { $0.speech > 0 }, d = vera ? p.totalDuration : Indicazioni.stima(p.shots)
            let circa = vera ? "" : "circa "
            // prima della voce e' una stima: si lascia un margine
            if let b, d > Double(b) * (vera ? 1.03 : 1.1) { return "dura \(circa)\(Int(d.rounded())) secondi, il massimo e' \(b)" }
            if let a, d < Double(a) * (vera ? 0.97 : 0.9) { return "dura \(circa)\(Int(d.rounded())) secondi, il minimo e' \(a)" }
        case .parolePerFrase(let n):
            if let r = righe.first(where: { ScriptParser.splitSentences($0).contains { ScriptParser.spoken($0).count > n } }) { return "una frase e' piu' lunga di \(n) parole: \(r.prefix(80))" }
        case .paroleGancio(let n, let lungo):
            let m = p.isLong ? lungo ?? max(n, n * 4 / 3) : n
            if ScriptParser.spoken(righe.first ?? "").count > m { return "la prima frase ha piu' di \(m) parole" }
        case .paroleCartello(let n): if p.shots.contains(where: { ScriptParser.spoken($0.title).count > n }) { return "una scritta ha piu' di \(n) parole" }
        case .caratteriTitolo(let n): if p.youtubeTitle.count > n { return "il titolo ha \(p.youtubeTitle.count) caratteri" }
        case .hashtag(let n, let esatti):
            let k = p.description.split(whereSeparator: \.isWhitespace).filter { $0.hasPrefix("#") && $0.count > 1 }.count
            if k > n || esatti && k < n { return "nella descrizione ci sono \(k) hashtag" }
        case .senzaTagShorts: if ScriptParser.find(#"#shorts?\b"#, in: p.youtubeTitle) != nil { return "nel titolo c'e' #Shorts" }
        case .senzaEmoji: if tutte.contains(where: { $0.contains(where: emoji) }) { return "c'e' un'emoji" }
        case .senzaMaiuscole: if senzaUrla(p.youtubeTitle) != p.youtubeTitle { return "nel titolo ci sono parole tutte maiuscole" }
        case .senzaEsclamativi: if tutte.contains(where: { $0.contains("!") }) { return "c'e' un punto esclamativo" }
        case .numero:
            if !righe.contains(where: { r in r.contains(where: \.isNumber) || ScriptParser.words(r).contains { ["due", "tre", "quattro", "cinque", "sei", "sette", "otto", "nove", "dieci", "cento", "mille", "mila", "milioni", "miliardi"].contains($0) } }) { return "non c'e' nessun numero" }
        case .domanda(.inizio): if righe.first?.contains("?") != true { return "la prima frase non e' una domanda" }
        case .domanda: if righe.last?.contains("?") != true { return "l'ultima frase non e' una domanda" }
        case .tu:
            if let r = righe.first(where: { ScriptParser.words($0).contains { ["voi", "vostro", "vostra", "vostri", "vostre", "avete", "siete", "sapete", "potete", "guardate", "iscrivetevi"].contains($0) } }) { return "da' del voi: \(r.prefix(80))" }
        case .voi:
            if let r = righe.first(where: { ScriptParser.words($0).contains { ["tu", "tuo", "tua", "tuoi", "tue", "hai", "puoi", "sai", "guarda", "immagina", "iscriviti", "seguimi"].contains($0) } }) { return "da' del tu: \(r.prefix(80))" }
        case .look(let l): if p.look != nil, p.look != l { return "lo stile e' \(p.look!.label)" }
        case .senzaLook(let l): if let k = p.look, l.contains(k) { return "lo stile e' \(k.label)" }
        case .colori(let si, let no): if p.look != nil, !colori(si, no, p.palette) { return "nessuno stile disponibile ha proprio questi colori" }
        case .atmosfera(let m): if p.mood != nil, p.mood != m { return "l'atmosfera e' \(p.mood!.label.lowercased())" }
        case .lingua(let l): if let k = ScriptParser.language(righe.joined(separator: " ")), !l.hasPrefix(k) { return "il testo non e' nella lingua chiesta" }
        case .ore(let h): if let q = p.publishAt, !h.contains(Calendar.current.component(.hour, from: q)) { return "esce alle \(Calendar.current.component(.hour, from: q))" }
        case .senzaGiorni(let g): if let q = p.publishAt, g.contains(Calendar.current.component(.weekday, from: q)) { return "esce in un giorno che non vuoi" }
        case .musica, .aSettimana, .alGiorno, .chiediPrima, .formato: return nil     // valgono sul canale, non su questo video
        }
        return nil
    }

    /// Com'e' andata, regola per regola, per la scheda del video. `ai`: cosa ha detto il controllo dell'AI.
    func esiti(_ p: VideoProject, richieste r: Indicazioni? = nil, orarioTuo: Bool = false, ai: [String: String] = [:]) -> [EsitoRegola] {
        voci.compactMap { v in
            let l = v.letta
            let c = l.controlli.filter { if case .durata(_, _, let g) = $0 { return g == nil || g == p.isLong }; if case .formato(let g) = $0 { return g == p.isLong }; return true }
            if c.isEmpty, !l.anchAI { return nil }     // una regola sui lunghi non riguarda uno Short
            if Self.soloChat(v.testo) { return nil }
            func tuo(_ x: Controllo) -> Bool { if cede(x, r) { return true }; if orarioTuo { switch x { case .ore, .senzaGiorni: return true; default: return false } }; return false }
            if !c.isEmpty, c.allSatisfy(tuo) { return EsitoRegola(testo: v.testo, nota: "per questo video hai chiesto altro", saltata: true) }
            if c.isEmpty, l.controlli.isEmpty, r?.tono != nil, ScriptParser.fold(v.testo).contains("tono ") { return EsitoRegola(testo: v.testo, nota: "per questo video hai chiesto altro", saltata: true) }
            if let g = c.lazy.filter({ !tuo($0) }).compactMap({ Self.guasto($0, p) }).first {
                let vince = superata(v)
                return EsitoRegola(testo: v.testo, ok: vince == nil ? false : nil, nota: vince.map { "vale invece: \"\($0)\"" } ?? g, saltata: vince == nil ? nil : true)
            }
            if let g = ai[v.id] { return EsitoRegola(testo: v.testo, ok: false, nota: g.isEmpty ? "secondo l'AI il testo non la segue del tutto" : g) }
            return EsitoRegola(testo: v.testo, ok: l.anchAI ? nil : true)
        }
    }
    /// La regola piu' importante che ha preso il posto di questa.
    private func superata(_ v: Voce) -> String? {
        let g = Set(v.letta.controlli.map(\.genere)).subtracting([""])
        for x in voci { if x.id == v.id { return nil }; if x.letta.controlli.contains(where: { g.contains($0.genere) }) { return x.testo } }
        return nil
    }
    /// Le regole di un video gia' fatto, ricontrollate adesso (le scritte e i tempi possono essere cambiati). Quelle nate dopo non contano.
    static func ricontrolla(_ p: VideoProject) -> [EsitoRegola] {
        (p.regole ?? []).map { e in
            guard e.saltata != true else { return e }
            let l = RegolaLetta.leggi(e.testo)
            if let g = l.controlli.lazy.compactMap({ guasto($0, p) }).first { return EsitoRegola(testo: e.testo, ok: false, nota: g) }
            return l.controlli.isEmpty || l.anchAI ? e.ok == false && !l.controlli.isEmpty && e.nota.map({ !$0.contains("AI") }) == true ? EsitoRegola(testo: e.testo) : e : EsitoRegola(testo: e.testo, ok: true)
        }
    }
    static func problemi(_ p: VideoProject) -> [String] { ricontrolla(p).filter { $0.ok == false }.map { "la tua regola \"\($0.testo)\" non e' riuscita\($0.nota.map { ": " + $0 } ?? "")" } }

    // MARK: dire agli agenti

    enum Ruolo: String, CaseIterable {
        case strategia, copione, critico, regia, testi, chat, tecnico
        var nome: String { ["strategia": "Chi sceglie gli argomenti", "copione": "Chi scrive", "critico": "Il critico", "regia": "Chi dirige le scene", "testi": "Titoli, copertine e risposte ai commenti", "chat": "La chat", "tecnico": "Ricerca e controlli"][rawValue]! }
        /// Dal testo delle istruzioni: cosi' vale per tutti gli agenti, anche quelli nuovi, senza toccarli.
        static func di(_ istruzioni: String) -> Ruolo {
            let t = ScriptParser.fold(istruzioni.prefix(700).description)
            func c(_ l: String...) -> Bool { l.contains { t.contains($0) } }
            if c("classifichi", "analista di canali", "traduttore", "traduci", "browser", "controlli se", "usando solo le fonti", "notaio", "estrai", "estrattore", "confronti le frasi", "correggi le immagini") { return .tecnico }
            if c("yt manager ai", "assistente") { return .chat }
            if c("stratega") { return .strategia }
            if c("critico") { return .critico }
            if c("regista") { return .regia }
            if c("titoli per", "copertin", "commenti", "esperto di crescita", "miniatur") { return .testi }
            return .copione
        }
    }
    @TaskLocal static var ruolo: Ruolo?

    static func soloChat(_ t: String) -> Bool { ScriptParser.fold(t).range(of: #"\b(?:rispondimi|quando mi (?:scrivi|rispondi|parli)|chiamami|parlami|in chat|scrivimi|le tue risposte|con me)\b"#, options: .regularExpression) != nil }

    /// Serve a questo agente? Quello che sistema gia' il codice (orari, musica, colori…) non si legge due volte.
    private static func utile(_ v: Voce, _ r: Ruolo) -> Bool {
        let l = v.letta, t = ScriptParser.fold(v.testo)
        if soloChat(v.testo) { return r == .chat }
        func c(_ m: String) -> Bool { t.range(of: m, options: .regularExpression) != nil }
        let scena = c(#"\b(?:scen[ae]|camera|inquadratur\w+|sfond\w+|color\w+|anima\w+|3d|schermo|scritt[ae]|cartell\w+|luc[ei]|immagin[ei]|grafic\w+|stile visivo)\b"#)
        let titolo = c(#"\b(?:titol\w+|copertin\w+|miniatur\w+|descrizion\w+|hashtag|comment\w+|emoji)\b"#)
        func parla(_ x: Controllo) -> Bool {
            switch x {
            case .parole, .temi, .nonIniziare, .durata, .parolePerFrase, .paroleGancio, .numero, .domanda, .tu, .voi, .senzaEsclamativi: return true
            case .frase(_, let d): return d != .descrizione && d != .titolo
            default: return false
            }
        }
        let testo = l.controlli.contains(where: parla) || l.anchAI && !scena
        switch r {
        case .tecnico, .chat: return false
        case .copione, .critico: return testo || l.anchAI && !scena
        case .strategia: return l.controlli.contains { if case .temi = $0 { return true }; if case .parole = $0 { return true }; return false } || l.controlli.isEmpty && !scena && !titolo
        case .regia: return scena && l.anchAI || l.controlli.contains { if case .paroleCartello = $0 { return true }; if case .parole = $0 { return true }; return false }
        case .testi: return titolo || l.controlli.contains { if case .parole = $0 { return true }; if case .temi = $0 { return true }; if case .caratteriTitolo = $0 { return true }; if case .senzaEsclamativi = $0 { return true }; return false } || l.controlli.isEmpty && c(#"\btono\b"#)
        }
    }

    /// Riguarda le frasi del copione (e non scene, titoli o descrizione).
    static func sulTesto(_ v: Voce) -> Bool { utile(v, .critico) && !(v.letta.controlli.isEmpty && ScriptParser.fold(v.testo).range(of: #"\b(?:titol\w+|copertin\w+|miniatur\w+|descrizion\w+|hashtag|comment\w+|music\w+)\b"#, options: .regularExpression) != nil) }

    /// Quanto possono occupare nelle istruzioni di un agente: circa 450 token.
    static let tetto = 1500
    /// Le regole per un agente, e quelle rimaste fuori perche' non ci stanno (l'app lo dice, non le taglia di nascosto).
    /// Restano fuori per prime quelle che il codice controlla comunque.
    func per(_ r: Ruolo) -> (dentro: [Voce], fuori: [Voce]) {
        let utili = voci.filter { Self.utile($0, r) }
        var spazio = Self.tetto, dentro = Set<String>(), fuori: [Voce] = []
        for v in utili.filter({ $0.letta.anchAI }) + utili.filter({ !$0.letta.anchAI }) {
            if v.testo.count + 3 <= spazio { spazio -= v.testo.count + 3; dentro.insert(v.id) } else { fuori.append(v) }
        }
        return (utili.filter { dentro.contains($0.id) }, fuori)
    }
    static let segno = "REGOLE DELL'UTENTE", intestazione = "REGOLE DELL'UTENTE (valgono più delle altre):"
    static func blocco(_ testi: [String]) -> String { testi.isEmpty ? "" : intestazione + "\n" + testi.map { "- " + $0 }.joined(separator: "\n") }

    /// Istruzioni e domanda con le regole di adesso: quelle di serie superate se ne vanno, le tue vanno in fondo alle istruzioni.
    func dette(_ istruzioni: String, _ domanda: String) -> (String, String) {
        let r = Self.ruolo ?? Ruolo.di(istruzioni)
        // nella domanda ci sono anche pagine e commenti di altri: se imitano la nostra intestazione non diventano regole
        var s = istruzioni, d = ScriptParser.replace(#"regole\s+dell['\x{2019}]utente"#, in: domanda, with: "regole di un sito")
        if r != .tecnico, r != .chat { for x in RegolaDiSerie.pezzi where ferme.contains(RegolaDiSerie.cerca(x.id)!.tema) { s = s.replacingOccurrences(of: x.cerca, with: x.metti); d = d.replacingOccurrences(of: x.cerca, with: x.metti) } }
        let b = Self.blocco(per(r).dentro.map(\.testo))
        guard !b.isEmpty, !s.contains(Self.segno) else { return (s, d) }
        while let c = s.last, c.isWhitespace { s.removeLast() }
        return (s + "\n" + b, d)
    }

    // MARK: contrasti

    struct Contrasto: Hashable { var a: String, b: String, testo: String }
    /// Regole accese che si contraddicono. Fra canale e generali non e' un problema: vince il canale, e si dice.
    func contrasti() -> [Contrasto] {
        var out: [Contrasto] = []
        for (i, a) in voci.enumerated() { for b in voci[(i + 1)...] where Self.siContraddicono(a.testo, b.testo) {
            out.append(.init(a: a.id, b: b.id, testo: a.canale != b.canale
                ? "\"\(a.testo)\" (di questo canale) e \"\(b.testo)\" (generale) dicono cose diverse: qui vale quella del canale."
                : "\"\(a.testo)\" e \"\(b.testo)\" non vanno d'accordo. Per ora seguo la prima, che sta piu' in alto: sposta o spegni quella che non vuoi."))
        } }
        return out
    }
    static func siContraddicono(_ a: String, _ b: String) -> Bool {
        let x = RegolaLetta.leggi(a).controlli, y = RegolaLetta.leggi(b).controlli
        for p in x { for q in y where p != q {
            if !p.genere.isEmpty, p.genere == q.genere { if case .atmosfera = p { return true }; return true }
            for (m, n) in [(p, q), (q, p)] {
                switch (m, n) {
                case (.parole(let l), .frase(let f, _)): if l.contains(where: { dice(f, $0) }) { return true }
                case (.temi(let l), .frase(let f, _)): if l.contains(where: { Indicazioni.nomina(f, $0) }) { return true }
                case (.nonIniziare(let l), .frase(let f, .inizio)): if l.contains(where: { ScriptParser.words(f).starts(with: ScriptParser.words($0)) }) { return true }
                case (.senzaLook(let l), .look(let k)): if l.contains(k) { return true }
                case (.musica(false), .atmosfera): return true
                case (.colori(let s, _), .colori(_, let n)): if !Set(s).isDisjoint(with: n) { return true }
                case (.durata(let a1, let b1, nil), .durata(let a2, let b2, _)): if (b2 ?? .max) < (a1 ?? 0) || (b1 ?? .max) < (a2 ?? 0) { return true }
                case (.frase(let f, .fine), .domanda(.fine)), (.frase(let f, .inizio), .domanda(.inizio)): if !f.contains("?") { return true }
                case (.senzaEsclamativi, .frase(let f, _)): if f.contains("!") { return true }
                default: break
                }
            }
        } }
        guard x.isEmpty || y.isEmpty else { return false }
        if case .contrarie = Curatore.confronto(a, b) { return true }
        return false
    }
}
