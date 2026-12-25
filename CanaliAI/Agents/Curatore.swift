import Foundation

/// Da dove viene una lezione e com'e' andata. Il testo resta in `Channel.lessons`: qui c'e' solo la sua scheda.
struct SchedaLezione: Codable, Hashable {
    /// vecchia = salvata prima delle schede: non si sa chi l'ha scritta.
    enum Origine: String, Codable { case utente, stile, critico, regole, pubblico, vecchia }
    var origine: Origine
    var nata: Date
    /// Quante volte e' stata imparata di nuovo.
    var volte = 1
    /// Corretta o rimessa a mano: il curatore non la toglie.
    var fissata: Bool? = nil
    /// Il video che l'ha fatta nascere.
    var video: UUID? = nil
    /// Video andati bene e male fra quelli scritti con questa lezione nel prompt (ultimo conto).
    var bene: Int? = nil
    var male: Int? = nil
    /// Chiavi delle lezioni uguali unite in questa: i video vecchi citano ancora quelle.
    var altre: [String]? = nil

    var tua: Bool { origine == .utente || fissata == true }
}

/// Una lezione messa da parte dal curatore: si puo' rimettere.
struct LezioneTolta: Codable, Hashable, Identifiable {
    var testo: String
    var motivo: String
    var quando: Date
    var scheda: SchedaLezione
    var id: String { testo }
}

struct Quaderno: Codable, Hashable {
    var schede: [String: SchedaLezione] = [:]
    var tolte: [LezioneTolta] = []
    init() {}
    /// Una scheda illeggibile non deve far perdere il canale.
    init(from decoder: Decoder) throws {
        let c = try? decoder.container(keyedBy: CodingKeys.self)
        schede = (try? c?.decode([String: SchedaLezione].self, forKey: .schede)) ?? [:]
        tolte = (try? c?.decode([LezioneTolta].self, forKey: .tolte)) ?? []
    }
}

/// Com'e' andato un video e con quali lezioni era stato scritto. nil = non si sa ancora.
struct EsitoVideo {
    var id: UUID
    var bene: Bool?
    var bocciato = false
    var lezioni: [String] = []
}

/// Chi legge la lezione: ogni agente riceve solo quelle che lo riguardano.
enum RuoloLezione: String, CaseIterable { case copione, regia, strategia }

/// Tiene in ordine quello che ogni canale ha imparato, senza AI: stesse lezioni e stessi risultati = stessa scelta.
/// Unisce i doppioni, toglie le contraddette (l'ultima parola dell'utente vince), le vecchie mai confermate e quelle dei video
/// andati male; nel prompt mette solo le utili, entro un tetto. Idee riprese da ACE (conto di quante volte una lezione ha
/// aiutato o fatto danno) e da Generative Agents (recente + importante + pertinente); nessun codice copiato.
enum Curatore {
    static let massimoTesto = 240
    /// Lezioni tenute per canale (quelle dell'utente non si tolgono per far posto).
    static let massimoTenute = 40
    /// Tetto nel prompt di un agente: circa 200 token, il contesto del telefono e' piccolo.
    static let massimoPrompt = 8
    static let caratteriPrompt = 800
    static let massimoTolte = 30

    // MARK: imparare

    static func pulisci(_ s: String) -> String {
        let una = s.components(separatedBy: .newlines).joined(separator: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        guard una.count > massimoTesto else { return una }
        let t = una.prefix(massimoTesto - 1)
        return (t.lastIndex(of: " ").map { String(t[..<$0]) } ?? String(t)) + "…"
    }
    static func chiave(_ s: String) -> String { piega(pulisci(s)).filter { $0.isLetter || $0.isNumber } }

    static func impara(_ testo: String, da origine: SchedaLezione.Origine, video: UUID? = nil, lezioni: inout [String],
                       quaderno: inout Quaderno?, adesso: Date = Date()) {
        let t = pulisci(testo), k = chiave(t)
        guard t.count > 8, !k.isEmpty, origine == .utente || !haIndirizzo(t) else { return }
        var q = quaderno ?? Quaderno()
        // quello che l'utente ha cancellato o che e' andato male non rientra dalla finestra
        if origine != .utente, q.tolte.contains(where: { chiave($0.testo) == k && ($0.motivo == toltaDaTe || $0.motivo == andataMale) }) { return }
        var s = SchedaLezione(origine: origine, nata: adesso, video: video)
        if let i = lezioni.firstIndex(where: { chiave($0) == k }) {
            let prima = q.schede[k] ?? vecchia(lezioni[i], adesso)
            s = prima
            if origine == .utente { s.origine = .utente }
            s.nata = adesso
            s.volte = prima.volte + 1
            lezioni.remove(at: i)
        }
        lezioni.append(t)
        q.schede[k] = s
        q.tolte.removeAll { chiave($0.testo) == k }
        (lezioni, quaderno) = cura(lezioni, q, adesso: adesso)
    }

    /// Il consiglio del Critico vale per i prossimi video solo se non parla di questo argomento (nomi, numeri, fatti).
    static func generale(_ consiglio: String, argomento: String) -> Bool {
        !consiglio.contains(where: \.isNumber) && !haIndirizzo(consiglio)
            && consiglio.rangeOfCharacter(from: CharacterSet(charactersIn: "\"“”«»")) == nil
            && radici(consiglio).isDisjoint(with: radici(argomento))
    }

    /// "Impara" lo decide il modello, che puo' aver appena letto una pagina web: la lezione deve somigliare a quello che
    /// ha scritto l'utente. Se non gli somiglia si salvano le parole dell'utente; nil = erano solo un indirizzo o un "ok".
    static func dettata(_ lezione: String, detto: String) -> String? {
        let u = radici(detto)
        if !haIndirizzo(lezione), !u.isDisjoint(with: radici(lezione)) { return lezione }
        return haIndirizzo(detto) || u.count < 2 ? nil : detto
    }

    // MARK: curare

    static let toltaDaTe = "tolta da te"
    static let andataMale = "i video che la seguivano sono andati male"

    private struct Voce { var testo: String; var s: SchedaLezione }

    /// `esiti` nil = si usano gli ultimi conti salvati nelle schede.
    static func cura(_ lezioni: [String], _ quaderno: Quaderno?, esiti: [EsitoVideo]? = nil, adesso: Date = Date()) -> ([String], Quaderno?) {
        guard !lezioni.isEmpty || quaderno != nil else { return ([], nil) }
        var q = quaderno ?? Quaderno()
        var tenute: [Voce] = [], via: [LezioneTolta] = []
        func togli(_ v: Voce, _ perche: String) { via.append(LezioneTolta(testo: v.testo, motivo: perche, quando: adesso, scheda: v.s)) }

        // dalla piu' nuova: chi arriva dopo trova gia' le piu' recenti
        for l in lezioni.reversed() {
            let t = pulisci(l), k = chiave(t)
            var v = Voce(testo: t, s: q.schede[k] ?? vecchia(t, adesso))
            guard !k.isEmpty else { continue }
            if let esiti {
                let mie = Set([k] + (v.s.altre ?? []))
                let suoi = esiti.filter { !mie.isDisjoint(with: $0.lezioni) }
                v.s.bene = suoi.filter { $0.bene == true }.count
                v.s.male = suoi.filter { $0.bene == false }.count
                if !v.s.tua, v.s.origine == .critico, esiti.contains(where: { $0.id == v.s.video && $0.bocciato }) {
                    togli(v, "veniva da un video bocciato"); continue
                }
            }
            let bene = v.s.bene ?? 0, male = v.s.male ?? 0
            if !v.s.tua, male >= 3, male > 2 * bene { togli(v, andataMale); continue }
            if !v.s.tua, bene == 0, v.s.volte < 2, adesso.timeIntervalSince(v.s.nata) > durata(v.s.origine) {
                togli(v, "vecchia e mai confermata dai risultati"); continue
            }
            var dentro = true
            for i in tenute.indices {
                let c = confronto(v, tenute[i])
                if c == .niente { continue }
                // a pari forza resta la piu' recente, che e' gia' dentro
                let vince = v.s.fissata == true && tenute[i].s.fissata != true || (v.s.fissata == true) == (tenute[i].s.fissata == true) && forza(v.s) > forza(tenute[i].s)
                if c == .uguali {
                    var s = vince ? v.s : tenute[i].s
                    let altra = vince ? tenute[i] : v
                    s.volte += altra.s.volte
                    s.bene = max(s.bene ?? 0, altra.s.bene ?? 0)
                    s.male = max(s.male ?? 0, altra.s.male ?? 0)
                    if altra.s.tua, !s.tua { s.origine = .utente }
                    s.altre = Array(([chiave(altra.testo)] + (s.altre ?? []) + (altra.s.altre ?? [])).prefix(10))
                    tenute[i] = Voce(testo: vince ? v.testo : tenute[i].testo, s: s)
                    dentro = false
                } else if vince {
                    togli(tenute[i], "la smentisce: \(v.testo)"); tenute[i].testo = ""
                } else {
                    togli(v, "la smentisce: \(tenute[i].testo)"); dentro = false
                }
                if !dentro { break }
            }
            tenute.removeAll { $0.testo.isEmpty }
            if dentro { tenute.append(v) }
        }
        // di queste conta solo l'ultima (o le ultime): il resto e' superato
        for (o, quante) in [(SchedaLezione.Origine.pubblico, 1), (.stile, 3)] {
            let mie = tenute.filter { $0.s.origine == o && $0.s.fissata != true }
            for v in mie.dropFirst(quante) { togli(v, "ce n'e' una piu' recente"); tenute.removeAll { $0.testo == v.testo } }
        }
        while tenute.count > massimoTenute, let i = tenute.indices.filter({ !tenute[$0].s.tua }).min(by: { forza(tenute[$0].s) < forza(tenute[$1].s) }) {
            togli(tenute[i], "poco utile: fa posto alle altre"); tenute.remove(at: i)
        }
        tenute.reverse()   // di nuovo dalla piu' vecchia
        q.schede = Dictionary(tenute.map { (chiave($0.testo), $0.s) }, uniquingKeysWith: { a, _ in a })
        q.tolte = Array((via + q.tolte.filter { t in !via.contains { $0.testo == t.testo } }).prefix(massimoTolte))
        return (tenute.map(\.testo), q)
    }

    /// Cancellata dall'utente: resta fra quelle messe da parte, cosi' gli agenti non la imparano di nuovo.
    static func togli(_ testo: String, lezioni: inout [String], quaderno: inout Quaderno?, adesso: Date = Date()) {
        var q = quaderno ?? Quaderno()
        let k = chiave(testo)
        lezioni.removeAll { chiave($0) == k }
        q.tolte.removeAll { chiave($0.testo) == k }
        q.tolte.insert(LezioneTolta(testo: testo, motivo: toltaDaTe, quando: adesso, scheda: q.schede[k] ?? vecchia(testo, adesso)), at: 0)
        q.tolte = Array(q.tolte.prefix(massimoTolte))
        q.schede[k] = nil
        quaderno = q
    }

    /// Scritta di nuovo dall'utente (nuovo = "" per una lezione aggiunta a mano). Una frase troppo corta non cambia niente.
    static func correggi(_ vecchio: String, in nuovo: String, lezioni: inout [String], quaderno: inout Quaderno?, adesso: Date = Date()) {
        let t = pulisci(nuovo), k = chiave(t), kv = chiave(vecchio)
        guard t.count > 8, !k.isEmpty else { return }
        var q = quaderno ?? Quaderno()
        lezioni.removeAll { chiave($0) == kv || chiave($0) == k }
        q.schede[kv] = nil
        q.schede[k] = SchedaLezione(origine: .utente, nata: adesso, fissata: true)
        q.tolte.removeAll { chiave($0.testo) == k }
        lezioni.append(t)
        (lezioni, quaderno) = cura(lezioni, q, adesso: adesso)
    }

    private static let giorno: TimeInterval = 86_400
    private static func durata(_ o: SchedaLezione.Origine) -> TimeInterval {
        switch o {
        case .utente: .infinity
        case .stile: 180 * giorno
        case .vecchia: 120 * giorno
        case .regole, .pubblico: 90 * giorno
        case .critico: 45 * giorno
        }
    }

    static func forza(_ s: SchedaLezione) -> Int {
        let base: Int
        switch s.origine {
        case .utente: base = 200
        case .stile: base = 60
        case .regole: base = 50
        case .vecchia: base = 45
        case .pubblico: base = 40
        case .critico: base = 20
        }
        return base + (s.fissata == true ? 100 : 0) + min(5, s.bene ?? 0) * 8 - min(5, s.male ?? 0) * 8 + min(3, s.volte - 1) * 4
    }

    /// Le lezioni salvate prima delle schede: si riconoscono solo quelle scritte sempre con le stesse parole.
    private static func vecchia(_ t: String, _ adesso: Date) -> SchedaLezione {
        let o: SchedaLezione.Origine
        if t.hasPrefix("Stile da imitare") { o = .stile }
        else if t.hasPrefix("Il pubblico preferisce video come") { o = .pubblico }
        else if ["Testo a schermo: massimo", "Non usare lo stesso stile 3D", "La prima scena deve sempre", "Frasi di narrazione brevi: massimo", "Massimo "].contains(where: t.hasPrefix) { o = .regole }
        else { o = .vecchia }
        return SchedaLezione(origine: o, nata: adesso)
    }

    // MARK: scegliere per il prompt

    /// Solo le lezioni che servono a questo agente per questo argomento, dalla piu' vecchia, entro il tetto.
    static func scegli(_ lezioni: [String], _ quaderno: Quaderno?, ruolo: RuoloLezione, argomento: String = "", lungo: Bool = false,
                       adesso: Date = Date()) -> [String] {
        let tema = radici(argomento)
        var voti: [(i: Int, punti: Double, prova: Bool)] = []
        for (i, l) in lezioni.enumerated() {
            let a = Analisi(l)
            guard ruoli(l).contains(ruolo), a.lungo == nil || a.lungo == lungo else { continue }
            if let c = a.tema, c.isDisjoint(with: tema) { continue }   // "nei video sulla storia, ..."
            let s = quaderno?.schede[chiave(l)] ?? vecchia(l, adesso)
            let eta = max(0, adesso.timeIntervalSince(s.nata)) / giorno
            voti.append((i, Double(forza(s)) + 10 * pow(0.5, eta / 45) + (a.radici.isDisjoint(with: tema) ? 0 : 15),
                         s.origine == .critico && (s.bene ?? 0) == 0 && s.volte < 2))
        }
        var prese: [Int] = [], spazio = caratteriPrompt, prove = 0
        for v in voti.sorted(by: { ($0.punti, $0.i) > ($1.punti, $1.i) }) where prese.count < massimoPrompt {
            let n = lezioni[v.i].count + 3
            if n > spazio || v.prova && prove >= 2 { continue }   // al massimo due consigli ancora mai confermati
            prese.append(v.i)
            spazio -= n
            if v.prova { prove += 1 }
        }
        return prese.sorted().map { pulisci(lezioni[$0]) }
    }

    /// Chi la usa. Vuoto = nessun agente (voce e musica si regolano nelle impostazioni del canale).
    static func ruoli(_ lezione: String) -> Set<RuoloLezione> {
        let p = parole(lezione)
        func ha(_ inizi: String...) -> Bool { p.contains { w in inizi.contains { w.hasPrefix($0) } } }
        if lezione.hasPrefix("Stile da imitare") { return [.regia] }
        if lezione.hasPrefix("Il pubblico preferisce") { return [.strategia] }
        var r: Set<RuoloLezione> = []
        if ha("color", "luc", "inquadratur", "camer", "scen", "animazion", "sfond", "palett", "movimen", "schermo", "oggett", "regia", "3d", "stil") { r.insert(.regia) }
        if ha("argoment", "tema", "temi", "nicchi", "notizi", "attualit", "serie") { r.insert(.strategia) }
        if ha("ganc", "fras", "narrazion", "copion", "titol", "tono", "toni", "parol", "final", "chiusur", "spieg", "esemp", "domand", "raccont", "inizi", "test", "descrizion", "tag", "hashtag", "ritm") { r.insert(.copione) }
        if !r.isEmpty { return r }
        return ha("voc", "music", "volum", "effett", "audio") ? [] : [.copione, .strategia]
    }

    // MARK: parole

    enum Confronto { case niente, uguali, contrarie }

    private static func confronto(_ a: Voce, _ b: Voce) -> Confronto {
        func gruppo(_ o: SchedaLezione.Origine) -> Int { o == .stile ? 1 : o == .pubblico ? 2 : 0 }
        guard gruppo(a.s.origine) == gruppo(b.s.origine), gruppo(a.s.origine) != 2 else { return .niente }   // quelle del pubblico citano titoli
        let c = confronto(a.testo, b.testo)
        return gruppo(a.s.origine) == 1 && c == .contrarie ? .niente : c
    }

    /// Uguali, contrarie o su cose diverse. Nel dubbio: niente.
    static func confronto(_ a: String, _ b: String) -> Confronto {
        let x = Analisi(a), y = Analisi(b)
        guard x.lungo == y.lungo, x.tema == y.tema, !x.radici.isEmpty, !y.radici.isEmpty else { return .niente }
        // "frasi brevi e titoli lunghi": non si sa quale parola va con quale
        if contrari.contains(where: { x.verso.isSuperset(of: [$0.0, $0.1]) || y.verso.isSuperset(of: [$0.0, $0.1]) }) { return chiave(a) == chiave(b) ? .uguali : .niente }
        let opposte = contrari.contains { p in
            x.verso.contains(p.0) && !x.verso.contains(p.1) && y.verso.contains(p.1) && !y.verso.contains(p.0)
                || x.verso.contains(p.1) && !x.verso.contains(p.0) && y.verso.contains(p.0) && !y.verso.contains(p.1)
        }
        let negate = x.nega != y.nega
        let insieme = Double(x.radici.intersection(y.radici).count), tutte = Double(x.radici.union(y.radici).count)
        let simili = insieme / tutte
        if opposte != negate { return simili >= (opposte ? 0.5 : 0.8) ? .contrarie : .niente }
        if !x.numeri.isEmpty, !y.numeri.isEmpty, x.numeri != y.numeri { return simili >= 0.75 ? .contrarie : .niente }
        guard x.numeri == y.numeri || x.numeri.isEmpty || y.numeri.isEmpty else { return .niente }
        let sensoUguale = opposte || x.verso == y.verso
        guard sensoUguale else { return .niente }
        return simili >= 0.6 ? .uguali : .niente
    }

    private struct Analisi {
        var radici: Set<String> = [], verso: Set<String> = [], numeri: Set<String> = []
        var nega = false
        /// Vale solo per gli Shorts (false), solo per i lunghi (true), sempre (nil).
        var lungo: Bool?
        var tema: Set<String>?

        init(_ s: String) {
            var t = Curatore.piega(s)
            for (modello, l) in [(#"\b(?:negli |per gli |gli |nei )?shorts?\b"#, false), (#"\b(?:nei |per i |i )?video lung(?:hi|o)\b"#, true)] {
                if let r = t.range(of: modello, options: .regularExpression) { t.removeSubrange(r); lungo = lungo == nil ? l : nil }
            }
            // "nei video sulla storia, ...", "quando parli di calcio: ..."
            if let r = t.range(of: #"\b(?:nei video|per i video|quando parli|se parli|quando fai video) (?:su|di|del|dello|della|dei|degli|delle|sul|sullo|sulla|sui|sugli|sulle)\b[^,:;.]{2,40}[,:]"#, options: .regularExpression) {
                let c = Curatore.radici(String(t[r]))
                if !c.isEmpty { tema = c }
                t.removeSubrange(r)
            }
            for w in Curatore.parole(t) {
                if w.allSatisfy(\.isNumber) { numeri.insert(w); continue }
                if Curatore.negazioni.contains(w) { nega = true; continue }
                if let v = Curatore.versi.first(where: { v in v.inizi.contains { w.hasPrefix($0) } }) { verso.insert(v.nome); continue }
                if let r = Curatore.radice(w) { radici.insert(r) }
            }
        }
    }

    private static let negazioni: Set<String> = ["non", "mai", "niente", "senza", "evita", "evitare", "basta", "nessun", "nessuna", "troppo", "troppa", "troppi", "troppe", "togli", "smetti", "vietato"]
    /// Parole con un contrario (e i loro sinonimi).
    private static let versi: [(nome: String, inizi: [String])] = [
        ("breve", ["brev", "cort", "concis"]), ("lungo", ["lung"]), ("veloce", ["veloc", "rapid", "svelt"]), ("lento", ["lent"]),
        ("semplice", ["semplic", "facil"]), ("difficile", ["difficil", "compless", "complicat"]), ("serio", ["seri", "formal"]),
        ("allegro", ["ironic", "scherz", "simpatic", "divertent", "allegr"]), ("calmo", ["calm", "tranquill"]), ("energico", ["energic"]),
        ("luminoso", ["luminos"]), ("scuro", ["scur", "bui"]), ("piu", ["piu", "maggior", "tant", "molt"]), ("meno", ["meno", "minor", "poc"]),
    ]
    private static let contrari = [("breve", "lungo"), ("veloce", "lento"), ("semplice", "difficile"), ("serio", "allegro"), ("calmo", "energico"),
                                   ("luminoso", "scuro"), ("piu", "meno")]
    /// Parole che non dicono di cosa parla la lezione.
    private static let vuote: Set<String> = Set("""
        il lo la i gli le un uno una di a da in con su per tra fra del dello della dei degli delle al allo alla ai agli alle dal dalla dai dalle nel nello nella nei negli nelle
        sul sullo sulla sui sugli sulle che chi cui e ed o od ma se come quando dove perche quindi poi anche ancora gia sempre solo ogni tutto tutti tutta tutte questo questa
        questi queste quello quella quelli quelle mi ti si ci vi ne io tu lui lei noi voi loro mio tuo suo sono sei siamo e' essere sia stato era fa fai fare fatto fanno metti mettere usa usi usare
        usate deve devi devono dovere vorrei voglio vuole puoi puo possono ok ciao grazie video canale lezione the a an of to
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    static func piega(_ s: String) -> String {
        s.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX")).replacingOccurrences(of: "’", with: "'")
    }
    private static func parole(_ s: String) -> [String] { piega(s).split { !$0.isLetter && !$0.isNumber }.map(String.init) }
    /// "titolo" e "titoli", "domanda" e "domande", "inizia" e "inizio" hanno la stessa radice.
    private static func radice(_ w: String) -> String? {
        guard w.count > 2, !vuote.contains(w) else { return nil }
        var r = Substring(w)
        while let u = r.last, "aeiou".contains(u), r.count > 3 { r.removeLast() }
        if r.count > 4, r.hasSuffix("h") { r.removeLast() }   // "ganci" / "ganchi", "poche" / "poca"
        return String(r.prefix(7))
    }
    static func radici(_ s: String) -> Set<String> { Set(parole(s).filter { !negazioni.contains($0) }.compactMap(radice)) }
    private static func haIndirizzo(_ s: String) -> Bool { s.range(of: #"https?://|www\.|\b[\w-]+\.(?:com|it|net|org|io)\b"#, options: [.regularExpression, .caseInsensitive]) != nil }

    // MARK: diario degli stili (stile.md)

    /// Tiene il titolo e le ultime `quante` voci ("## data"), senza due voci con lo stesso stile.
    static func sfoltisci(diario: String, quante: Int = 12) -> String {
        let pezzi = diario.components(separatedBy: "\n## ")
        guard pezzi.count > 1 else { return diario }
        var visti: Set<String> = [], voci: [String] = []
        for p in pezzi.dropFirst().reversed() where voci.count < quante {
            let stile = p.components(separatedBy: "\n").dropFirst().first { !$0.isEmpty } ?? p
            if visti.insert(chiave(stile)).inserted { voci.append(p) }
        }
        return ([pezzi[0]] + voci.reversed()).joined(separator: "\n## ")
    }
}
