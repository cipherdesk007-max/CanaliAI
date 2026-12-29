import Foundation

/// Un soggetto che nel catalogo non c'e', creato apposta per un video: una scultura (righe di elenchi chiusi) o una foto libera scontornata.
/// Viaggia dentro scena.json (campo `creati`): cosi' telefono e Mac disegnano la stessa cosa, e un video vecchio resta com'era.
struct SoggettoCreato: Codable, Hashable, Sendable {
    struct Parte: Codable, Hashable, Sendable { var id: String, dice: String, parole: [String] }
    struct Credito: Codable, Hashable, Sendable { var id: String, titolo: String, autore: String, licenza: String, archivio: String, pagina: String }
    struct Foto: Codable, Hashable, Sendable {
        /// data URL: la pagina 3D non apre mai file o indirizzi.
        var immagine: String, maschera: String
        /// parte -> riquadro x0 y0 x1 y1, 0...1 dall'alto a sinistra.
        var zone: [String: [Double]]? = nil
        var credito: Credito? = nil, propria: Bool? = nil
        /// Chi ha guardato ci legge una marca: la scheda lo dice, e la persona decide.
        var marchio: Bool? = nil
        /// Il nome inglese: chi guarda le figure lo sa molto meglio in inglese.
        var inglese: String? = nil
        /// data URL PNG grigia con la stessa cornice della foto, chiaro = vicino. nil = la pagina gonfia la sagoma.
        var profondita: String? = nil
        /// Disegnata dall'AI (FiguraGenerata.swift): non e' una foto, quindi niente autore.
        var generata: Bool? = nil
    }
    enum Via: String, Codable, Sendable { case scultura, foto, schema, disegno, macchie }
    var nome: String, dice: String, parole: [String], via: Via
    var famiglia: String? = nil
    var parti: [Parte], righe: [RigaScultura]? = nil, foto: Foto? = nil
    /// Solo per via = macchie: un oggetto 3D vero (Macchie.swift).
    var macchie: Macchie? = nil
    /// Solo per via = schema: un passo per parte (Schema.swift).
    var schema: SchemaVideo? = nil
    /// Solo per via = disegno: i componenti fatti nel laboratorio, uno per parte (Disegno.swift).
    var disegni: [String: DisegnoVideo]? = nil
    /// Una cosa vera (scolpita o da una foto): si puo' rifare e resta nella libreria. Schemi e disegni no.
    var cosa: Bool { via == .scultura || ritagliata }
    /// Una figura sola, tutta intera, che si puo' mettere in una frase: ritagliata da una foto o da un disegno, o l'oggetto 3D nato da li'.
    var ritagliata: Bool { via == .foto || via == .macchie }
    var generata: Bool { foto?.generata == true || macchie?.generata == true }
    var inglese: String? { foto?.inglese ?? macchie?.inglese }
    /// Come l'ho fatto, per la scheda e per la chat.
    var comeFatto: String { via == .macchie ? (generata ? "con un oggetto 3D inventato dall'AI" : "con un oggetto 3D ricavato da una foto") : via != .foto ? "scolpendolo pezzo per pezzo" : generata ? "con una figura disegnata dall'AI" : foto?.propria == true ? "dalla tua foto" : "da una foto libera" }

    /// La figura, il suo spaccato e le cose nominate dalle frasi.
    static let maxCreati = 7, maxFigure = 6
    /// Il nome nel catalogo di quel video: creato_ape.
    var chiave: String { Self.chiave(nome) }
    static func chiave(_ nome: String) -> String { "creato_" + String(Scultura.id(nome).prefix(30)) }

    /// Salire, scendere, galleggiare, essere premuta; riempirsi, svuotarsi, essere attraversata (cs-flussi.js, stesso elenco). Li mette PuntaParti, che guarda di chi parla la frase: "la temperatura sale" non fa salire la figura.
    static let flussi = (insieme: ["solleva", "cade", "galleggia", "spinge", "allinea", "scorre", "orbita", "gonfia", "stringe"], parte: ["riempie", "svuota", "scorre", "spinge"])
    /// Quello che ogni parte sa fare dipende dalla forma, non dal nome. Stesso elenco di eventiDi in cs-creato.js: una prova li confronta.
    func eventi(_ parte: String) -> [String] {
        if via == .schema { return schema?.passi.first { $0.id == parte }.map { [$0.azione.evento] } ?? [] }
        if via == .disegno { return disegni?[parte] == nil ? [] : [DisegnoVideo.evento] }
        if via == .macchie { return parte == "insieme" ? Self.eventiMacchie.insieme : Self.eventiMacchie.parte }
        if via == .foto { return parte == "insieme" ? ["propaga", "libera", "assorbe", "ricopre", "scalda", "raffredda", "forma"] + Self.flussi.insieme : ["accende", "scalda", "libera", "assorbe", "propaga", "ricopre"] + Self.flussi.parte }
        let R = righe ?? []
        let molli = Scultura.fuse(R)
        if parte == "insieme" { return (molli.isEmpty ? ["separa"] : []) + (R.contains { $0.dove == "dentro" } ? ["seziona"] : []) + ["libera", "assorbe", "propaga"] }
        if molli.contains(parte) { return ["accende", "scalda", "libera", "assorbe", "propaga", "riempie", "svuota"] }
        let f = R.first { $0.id == parte }?.forma ?? ""
        var e = ["accende", "scalda", "gonfia", "libera", "assorbe", "propaga"]
        if ["ala", "pinna", "foglia", "zampa"].contains(f) { e.append("batte") }
        if ["ruota", "ingranaggio", "pedali", "lancetta", "molla"].contains(f) { e.append("orbita") }
        if ["tubo", "filo", "corno", "corde", "cilindro", "capsula"].contains(f) { e.append("scorre") }
        if ["tornio", "uovo", "palla", "scatola", "cilindro", "sagoma", "goccia", "capsula", "cupola"].contains(f) { e += ["riempie", "svuota"] }
        return e
    }
    /// La scheda come quelle del catalogo: da qui in poi scelta delle immagini, controllo e correzioni non sanno che e' stato creato.
    var costruttore: Catalogo.Costruttore {
        func ev(_ p: String) -> [String: [String: Catalogo.Parametro]] { Dictionary(uniqueKeysWithValues: (["avvicina", "allontana", "sorvola"] + eventi(p)).map { ($0, [:]) }) }
        // uno schema non ha un "tutto insieme": metterebbe accanto cose che nessuna frase lega
        var P = !cosa ? [:] : ["insieme": Catalogo.Parte(dice: dice, eventi: ev("insieme"))]
        for p in parti { P[p.id] = .init(dice: p.dice, eventi: ev(p.id), parole: p.parole) }
        if !cosa {
            return .init(stato: "pronto", dice: dice, parole: parole, scalaVera: false, parametri: [:], modelli: [:], parti: P, stati: [:], piani: ["medio"], ambienti: ["vuoto": ["studio_nero", "studio_freddo", "studio_caldo"]],
                         ancore: [], misure: [:], nonSa: ["persone"], schedaVisiva: .init(semplificato: [via == .schema ? "e' uno schema: blocchi al posto di cose che non hanno una forma" : "disegno fatto apposta: forme semplici, non una cosa vera"], controllata: nil), crediti: schema?.crediti, spiega: true, unita: "")
        }
        let c = (foto?.credito ?? macchie?.credito).map { [CreditoPezzo(id: $0.id, titolo: $0.titolo, autore: $0.autore, licenza: $0.licenza, archivio: $0.archivio, pagina: $0.pagina, eventi: [])] }
        let dentro = righe?.contains { $0.dove == "dentro" } == true
        return .init(stato: "pronto", dice: dice, parole: parole, scalaVera: false, parametri: [:], modelli: [:], parti: P, stati: [:], piani: ["intero", "medio", "macro"] + (dentro ? ["sezione"] : []), ambienti: ["vuoto": ["studio_nero", "studio_freddo", "studio_caldo"]],
                     ancore: ["insieme"] + parti.map(\.id), misure: [:], nonSa: ["persone"], schedaVisiva: .init(semplificato: [via == .macchie ? (generata ? "oggetto 3D inventato dall'AI: anche i lati che nessuna immagine mostrava" : "oggetto 3D ricavato da una foto: i lati che la foto non mostra li ha immaginati l'AI") : generata ? "disegnata dall'AI, con la profondita' stimata: di dietro non si vede" : via == .foto ? "foto vera con un rilievo aggiunto: di dietro non si vede" : "forma semplificata, creata apposta per questo video"], controllata: nil), crediti: c, spiega: true, unita: "")
    }

    /// Le parole con cui una frase lo nomina: il nome, e la voce di Wikipedia quando e' un'altra ("ape" -> "Apis").
    static func parole(_ nome: String, altre: [String] = []) -> [String] {
        var out: [String] = []
        for x in [nome] + altre { let t = Scultura.piatto(x); if !t.isEmpty, !out.contains(t) { out.append(t) }; for w in t.split(separator: " ").map(String.init) where w.count > 3 && !out.contains(w) && !Self.generiche.contains(w) { out.append(w) } }
        return Array(out.prefix(8))
    }
    private static let generiche: Set = ["polso", "vapore", "comune", "grande", "piccolo", "vecchio", "moderno", "della", "delle", "degli", "animale", "strumento", "interna"]

    static func scultura(_ nome: String, righe: [RigaScultura], famiglia: Scultura.Famiglia, altre: [String] = []) -> SoggettoCreato {
        .init(nome: nome, dice: conArticolo(nome), parole: parole(nome, altre: altre), via: .scultura, famiglia: famiglia.nome,
              parti: righe.map { .init(id: $0.id, dice: $0.nome, parole: paroleParte($0.nome)) }, righe: righe)
    }
    static func paroleParte(_ nome: String) -> [String] { Array(Scultura.piatto(nome).split(separator: " ").map(String.init).filter { $0.count > 2 && !["sul", "del", "della", "dei", "delle", "con", "per", "davanti", "dietro", "corpo", "base"].contains($0) }.prefix(4)) }
    static func conArticolo(_ n: String) -> String {
        let t = n.lowercased().trimmingCharacters(in: .whitespaces), w = String(t.split(separator: " ").first ?? ""), v = "aeiouàèéìòù".contains(w.first ?? "x")
        if ["un ", "uno ", "una ", "un'", "il ", "lo ", "la ", "i ", "le ", "gli ", "l'"].contains(where: { t.hasPrefix($0) }) { return t }
        if w.hasSuffix("i") && !["i", "crisi", "bici"].contains(w) { return t }                                  // polmoni, forbici
        if w.hasSuffix("a") || ["ape", "nave", "volpe", "torre", "noce", "bici", "moto", "auto"].contains(w) { return (v ? "un'" : "una ") + t }
        return (w.range(of: #"^(?:s[^aeiou]|z|gn|ps|x|y)"#, options: .regularExpression) != nil ? "uno " : "un ") + t
    }

    // MARK: controllo

    private static let nomeParte = "^[a-z][a-z0-9_]{0,39}$"

    /// Le stesse misure di guastiMappa (cs-creato.js): una mappa di un altro formato fermerebbe tutta la scena sulla pagina.
    static func mappaBuona(_ p: String, _ foto: String) -> Bool {
        guard p.hasPrefix("data:image/png;base64,"), p.utf8.count <= 1_600_000, let a = LatiImmagine.dati(p), let b = LatiImmagine.dati(foto), min(a.w, a.h, b.w, b.h) >= 16, a.w * a.h <= 5_000_000 else { return false }
        return abs(Double(a.w) / Double(a.h) * Double(b.h) / Double(b.w) - 1) <= 0.04
    }

    /// Come guastiCreati della pagina: elenchi chiusi e tetti, prima che i dati arrivino al disegno.
    static func guasti(_ creati: [String: SoggettoCreato]?) -> [ErroreScena] {
        var e: [ErroreScena] = []
        guard let C = creati else { return e }
        if C.count > maxCreati { e.append(.init("creato_non_valido", "creati", "troppi soggetti creati")) }
        for (n, c) in C.sorted(by: { $0.key < $1.key }) {
            func no(_ m: String) { e.append(.init("creato_non_valido", n, m)) }
            if n.range(of: #"^creato_[a-z0-9_]{1,33}$"#, options: .regularExpression) == nil { no("nome non valido") }
            if c.nome.isEmpty || c.nome.count > 60 || c.dice.count > 90 || c.parole.count > 12 || c.parole.contains(where: { $0.isEmpty || $0.count > 40 }) { no("nome o parole non validi") }
            if c.parti.contains(where: { $0.id.range(of: Self.nomeParte, options: .regularExpression) == nil || $0.dice.isEmpty || $0.dice.count > 60 }) { no("parti non valide") }
            if c.parti.count > (c.via == .schema ? SchemaVideo.massimo : Scultura.maxRighe) || Set(c.parti.map(\.id)).count != c.parti.count || c.parti.contains(where: { $0.id == "insieme" || $0.id.isEmpty }) { no("parti non valide") }
            switch c.via {
            case .scultura:
                let r = c.righe ?? []; var viste = Set<String>()
                if !(2...Scultura.maxRighe).contains(r.count) { no("numero di righe") }
                for x in r where !Scultura.inElenco(x) { no("riga \(x.id.prefix(40)) fuori dagli elenchi") }
                for x in r { if x.m.count != 3 || x.m.contains(where: { !($0 > 0 && $0 <= 110) }) || !(1...Scultura.maxCopie).contains(x.quante) || !viste.insert(x.id).inserted || x.su.map({ !viste.contains($0) || $0 == x.id }) == true { no("riga \(x.id) non valida") } }
            case .schema: for x in SchemaVideo.guasti(c.schema, parti: c.parti.map(\.id)) { no(x) }
            case .disegno: for x in DisegnoVideo.guasti(c.disegni, parti: c.parti.map(\.id)) { no(x) }
            case .macchie:
                guard let m = c.macchie else { no("mancano le macchie"); continue }
                for x in m.guasti(parti: c.parti.map(\.id)) { no(x) }
            case .foto:
                guard let f = c.foto, f.immagine.hasPrefix("data:image/jpeg;base64,"), f.maschera.hasPrefix("data:image/jpeg;base64,") || f.maschera.hasPrefix("data:image/png;base64,"), f.immagine.utf8.count <= 3_200_000, f.maschera.utf8.count <= 800_000 else { no("foto non valida"); continue }
                if f.credito == nil, f.propria != true, f.generata != true { no("foto senza provenienza") }
                // un disegno dell'AI con un autore o detto "foto tua" direbbe il falso
                if f.generata == true, f.credito != nil || f.propria == true { no("figura dell'AI con la provenienza di una foto") }
                if let p = f.profondita, !Self.mappaBuona(p, f.immagine) { no("profondita' non valida") }
                if (f.zone ?? [:]).values.contains(where: { $0.count != 4 || $0.contains { !(0...1).contains($0) } || $0[2] <= $0[0] || $0[3] <= $0[1] }) { no("zona non valida") }
            }
        }
        return e
    }
}

extension Catalogo {
    /// Il catalogo di un video: quello di tutti piu' i soggetti creati per lui. L'impronta resta quella della pagina, che riceve i creati dentro la scena.
    func con(_ nuovi: [String: SoggettoCreato]?) -> Catalogo {
        guard let n = nuovi, !n.isEmpty else { return self }
        var c = self
        for (k, s) in n { c.costruttori[k] = s.costruttore }
        c.creati = (creati ?? [:]).merging(n) { $1 }
        return c
    }
    /// Quelli che una scena usa davvero: gli altri non ci viaggiano dentro.
    func creati(usati s: [String: Scena.Soggetto]) -> [String: SoggettoCreato]? {
        let u = Set(s.values.map(\.costruttore)), c = (creati ?? [:]).filter { u.contains($0.key) }
        return c.isEmpty ? nil : c
    }
}

// MARK: - La catena

/// Quando nessun soggetto pronto va bene: capisce che cosa si deve vedere, lo cerca nella libreria della persona, poi lo crea con le due strade. Solo se falliscono entrambe si dice "non so".
struct Creatore: Sendable {
    let catalogo: Catalogo
    let chiedi: Giro.Chiedi
    /// La foto libera, gia' scontornata e con le parti trovate; nil = nessuna abbastanza buona. Sul telefono: FotoCreata.swift.
    var foto: @Sendable (_ cosa: String, _ parti: [String]) async -> SoggettoCreato? = { _, _ in nil }
    /// Le figure disegnate dall'AI, tutte insieme: cosa -> soggetto, senza quelle venute male. nil = qui non si disegna, resta la foto. Sul telefono: FiguraGenerata.swift.
    var disegna: (@Sendable (_ cose: [String]) async throws -> [String: SoggettoCreato])? = nil
    var libreria: LibreriaCreati? = nil
    var log: @Sendable (String) async -> Void = { _ in }

    /// "l'ape e l'aereo", "differenza fra...": un soggetto pronto puo' non bastare. Solo allora si chiede al modello se manca qualcosa.
    static func piuCose(_ domanda: String) -> Bool {
        " \(Scultura.piatto(domanda)) ".range(of: #" differenz\w* | rispetto a[l ]| contro (?:il|lo|la|i|gli|le|un) | (?:e|o) (?:il|lo|la|i|gli|le|un|uno|una|l) "#, options: .regularExpression) != nil
    }
    static func nonRiuscito(_ s: String, perche: String? = nil) -> String {
        if let p = perche { return s + " Non lo creo apposta: \(p). Prova a chiedere di una cosa che si puo' fotografare." }
        return s + " Ho provato anche a crearlo apposta da una foto libera, ma non ne ho trovata una dove si riconosca bene: se mi mandi una foto tua della cosa, uso quella."
    }

    struct Esito: Sendable { var creati: [String: SoggettoCreato] = [:], note: [String] = [], falliti: [String] = []
        /// Perche' uno non si crea, detto a chi l'ha chiesto. nil = ci ho provato e non si riconosceva.
        var perche: String? = nil
    }
    /// Una persona vera, un marchio, un personaggio di altri o un'idea non si creano. Nella prova col 4B vero: fermati 16 su 16 di questi, 3 cose buone su 23 fermate per sbaglio (moka, polmoni, jeans): meglio cosi' che il contrario.
    static let genereSystem = "Scegli una voce della lista. Rispondi solo col suo numero."
    static func generePrompt(_ cosa: String) -> String {
        "Che cos'e': \(cosa)?\n1. un oggetto, un animale, una pianta, un cibo, un edificio o un'altra cosa che si puo' fotografare\n2. una persona famosa\n3. una marca o un prodotto di una marca precisa\n4. un personaggio inventato (film, fumetti, giochi)\n5. un'idea, un sentimento o un fenomeno che non si puo' toccare"
    }
    /// nil = si puo' creare.
    static func vietato(_ raw: String, _ cosa: String) -> String? {
        switch raw.first(where: \.isNumber) {
        case "2": "\(cosa) e' una persona vera: non ne creo l'immagine"
        case "3": "\(cosa) e' una marca o un prodotto di marca: non lo copio"
        case "4": "\(cosa) e' un personaggio inventato da altri: non lo copio"
        case "5": "\(cosa) non e' una cosa che si puo' vedere"
        default: nil
        }
    }

    /// "5" da solo non basta a dire che e' un'idea: lo diceva di occhio, cuore, vulcano, sottomarino, Luna, e non si creavano. MISURATO col 4B su 87 nomi: con queste due domande in piu' resta fuori per sbaglio solo "nave vichinga".
    static func idea(_ cosa: String, _ chiedi: Giro.Chiedi) async throws -> Bool {
        let c = Scultura.piatto(try await chiedi("Scultore", "Rispondi con una parola sola.", "\"\(cosa)\" e' una cosa che esiste davvero e ha una forma, oppure un concetto astratto? Rispondi COSA o CONCETTO.", .init(tetto: 5, temperatura: 0)))
        if c.hasPrefix("cosa") { return false }
        return !Scultura.piatto(try await chiedi("Scultore", "Rispondi solo SI o NO.", "\(cosa): e' una parte del corpo di una persona, di un animale o di una pianta?", .init(tetto: 3, temperatura: 0))).hasPrefix("si")
    }
    /// nil = si puo' creare. Persone, marche e personaggi restano fuori come prima.
    static func nonSiCrea(_ cosa: String, _ chiedi: Giro.Chiedi) async throws -> String? {
        let raw = try await chiedi("Scultore", genereSystem, generePrompt(cosa), .init(tetto: 4, temperatura: 0.1))
        guard let no = vietato(raw, cosa) else { return nil }
        guard raw.first(where: \.isNumber) == "5" else { return no }
        return try await idea(cosa, chiedi) ? no : nil
    }

    static let soggettoSystem = "Rispondi solo con il nome della cosa, al singolare, da una a tre parole."
    static func soggettoPrompt(_ domanda: String) -> String {
        "Un video risponde alla domanda: \"\(domanda)\"\nQuale cosa concreta, che si puo' toccare o fotografare, deve stare al centro dello schermo? Se la domanda ne nomina una, scrivi quella. Se le cose da vedere insieme sono due, scrivile separate da una virgola."
    }
    /// La cosa che la domanda nomina per prima, dopo un articolo: "Perché gli orsi vanno in letargo?" -> orsi. Alla domanda aperta il modello ha risposto "orologio" per gli orsi e "tavolo" per le squadre di calcio.
    static func nominata(_ domanda: String) -> String? {
        let intera = domanda.replacingOccurrences(of: "’", with: "'")
        // "come hanno fatto gli etruschi a scavare le tombe": si guarda la cosa fatta, non chi l'ha fatta
        let opera = intera.range(of: #"(?i)\b(?:costru|innalz|alza|erig|scolp|scav|fabbric|invent|dipin)\p{L}*\s+(?=(?:il|lo|la|i|gli|le|un|uno|una)\s|l'|un')"#, options: .regularExpression)
        let t = opera.map { String(intera[$0.upperBound...]) } ?? intera, re = try! NSRegularExpression(pattern: #"(?i)(?<![\p{L}'])(?:(?:il|lo|la|i|gli|le|un|uno|una)\s+|(?:l|un)')(\p{L}{3,})"#)
        return re.matches(in: t, range: NSRange(t.startIndex..., in: t)).lazy.compactMap { Range($0.range(at: 1), in: t).map { String(t[$0]).lowercased() } }.first { !vuote.contains($0) && !Soggetti.vuote.contains(Scultura.piatto($0)) }
    }
    /// "orsi" e "orso", "api" e "ape": cambia solo la desinenza.
    static func stessa(_ a: String, _ b: String) -> Bool {
        let x = Scultura.piatto(a), y = Scultura.piatto(b), n = x.commonPrefix(with: y).count
        return n >= 2 && n >= min(x.count, y.count) - 1 && max(x.count, y.count) - n <= 2
    }
    static func singolarePrompt(_ n: String) -> String { "Scrivi al singolare, senza articolo: \(n)" }
    private static let vuote: Set = ["egizi", "egiziani", "romani", "greci", "maya", "aztechi", "inca", "vichinghi", "sumeri", "antichi", "uomini", "donne", "scienziati", "astronauti", "contadini", "operai", "costruttori", "motivo", "modo", "cosa", "video", "domanda", "risposta", "nessuno", "nessuna", "niente", "persona", "persone", "uomo", "donna", "bambino", "bambini", "gente", "energia", "tempo", "scienza", "concetto", "idea", "fenomeno", "processo", "emozione", "non", "nulla"]
    /// Una o due cose, ripulite. Una parola che non e' una cosa ("motivo", "modo") non vale.
    static func leggiSoggetti(_ raw: String, domanda: String) -> [String] {
        var out: [String] = []
        for p in (raw.split(separator: "\n").first ?? "").split(whereSeparator: { ",;/".contains($0) }).prefix(3) {
            var t = p.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .\"'*-:"))
            t = t.replacingOccurrences(of: #"^(?:un['o]?a?|il|lo|la|i|gli|le|l')\s*(?=\p{L}{3})"#, with: "", options: .regularExpression)
            let w = Scultura.piatto(t).split(separator: " ")
            if (1...4).contains(w.count), (3...40).contains(t.count), !vuote.contains(String(w[0])), !out.contains(t) { out.append(t) }
        }
        return Array(out.prefix(2))
    }

    /// Una strada si usa da sola solo dove funziona. Giudizio alla cieca su 31 figure (crea-prova/crea.md): foto riconosciute 17 su 18, sculture 4 su 13 e nessuna da pubblicare. La scultura resta spenta finche' non arriva a 8 su 10: la fa solo chi la chiede dalla scheda ("Scolpiscilo").
    static let daSole: [SoggettoCreato.Via] = [.foto]

    /// `solo`: la strada chiesta dalla persona ("Rifallo").
    func crea(_ domanda: String, cose: [String]? = nil, fonti: [String], solo via: SoggettoCreato.Via? = nil, seme: Int = 0) async throws -> Esito {
        var out = Esito()
        var lista = cose ?? []
        if lista.isEmpty { lista = Self.leggiSoggetti(try await chiedi("Scultore", Self.soggettoSystem, Self.soggettoPrompt(domanda), .init(tetto: 24, temperatura: 0.1)), domanda: domanda) }
        // la cosa nominata nella domanda viene prima di quella pensata dal modello, che resta di riserva solo se nella domanda c'e'
        var riserva: Set<String> = []
        if cose == nil, let n = Self.nominata(domanda), !lista.contains(where: { $0.split(separator: " ").contains { Self.stessa(String($0), n) } }) {
            let s = Self.leggiSoggetti(try await chiedi("Scultore", Self.soggettoSystem, Self.singolarePrompt(n), .init(tetto: 12, temperatura: 0)), domanda: domanda).first
            let parole = domanda.split(whereSeparator: { !$0.isLetter }).map(String.init)
            lista = lista.filter { c in c.split(separator: " ").contains { x in parole.contains { Self.stessa($0, String(x)) } } }
            if !Self.piuCose(domanda) { riserva = Set(lista) }
            lista.insert(s.flatMap { Self.stessa($0, n) ? $0 : nil } ?? n, at: 0)
        }
        guard !lista.isEmpty else { return out }
        /// false = c'e' gia', o non si crea.
        func daCreare(_ cosa: String) async throws -> Bool {
            // un pezzo pronto vale sempre piu' di uno creato: insieme nello stesso video vanno d'accordo
            if cose == nil, !catalogo.adatti(cosa).isEmpty { await log("\(cosa): c'e' gia' nel catalogo"); return false }
            if cose == nil, let s = libreria?.cerca(cosa) { out.creati[s.chiave] = s; if let k = SoggettoCreato.chiaveDentro(s.nome), let x = libreria?.prendi(chiave: k) { out.creati[k] = x }; await log("\(cosa): preso dalla tua libreria"); return false }
            if cose == nil, let no = try await Self.nonSiCrea(cosa, chiedi) { await log(no); out.falliti.append(cosa); out.perche = out.perche ?? no; return false }
            return true
        }
        // chi disegna tiene in memoria i suoi modelli: prima si sa di tutte le cose se si possono fare, poi si disegnano insieme
        var viste: [String: Bool] = [:], disegnate: [String: SoggettoCreato] = [:]
        if let disegna, via == nil {
            for cosa in lista where !riserva.contains(cosa) { viste[cosa] = try await daCreare(cosa) }
            let cose = lista.filter { viste[$0] == true }
            if !cose.isEmpty { disegnate = try await disegna(cose) }
        }
        for cosa in lista where !(riserva.contains(cosa) && !out.creati.isEmpty) {
            if let v = viste[cosa] { if !v { continue } } else { guard try await daCreare(cosa) else { continue } }
            if let s = disegnate[cosa] { out.creati[s.chiave] = s; if let x = disegnate[cosa + SoggettoCreato.nomeDentro] { out.creati[x.chiave] = x }; await log("\(cosa): creato apposta, disegnato dall'AI"); continue }
            // c'e' chi disegna, ma questa non e' venuta o e' stata saltata: niente foto al suo posto. Le figure sono solo quelle disegnate dalla nostra AI
            if disegna != nil, via == nil { await log("\(cosa): il disegno manca, e al suo posto non metto una foto"); out.falliti.append(cosa); continue }
            let raw = try await chiedi("Scultore", Scultura.famigliaSystem, Scultura.famigliaPrompt(cosa), .init(tetto: 8, temperatura: 0.1)), f = Scultura.leggiFamiglia(raw)
            let vie: [SoggettoCreato.Via] = via.map { [$0] } ?? Self.daSole
            var fatto: SoggettoCreato?
            for v in vie where fatto == nil {
                switch v {
                case .schema, .disegno: break     // non e' una cosa: lo costruisce Giro.immaginiSchema dalle frasi
                case .foto, .macchie: fatto = await foto(cosa, f.map { Self.nomiParti($0) } ?? [])
                case .scultura: if let f { fatto = try await scolpisci(cosa, f, fonti: fonti, seme: seme, note: &out.note) }
                }
                await log(fatto == nil ? "\(cosa): con \(v != .scultura ? "la foto" : "la scultura") non ci sono riuscito" : "\(cosa): creato apposta, \(v != .scultura ? "da una foto libera" : "scolpito pezzo per pezzo")")
            }
            if let s = fatto { out.creati[s.chiave] = s } else { out.falliti.append(cosa) }
        }
        return out
    }
    static func nomiParti(_ f: Scultura.Famiglia) -> [String] { var n: [String] = []; return Scultura.leggi(f.pulite, note: &n).map(\.nome) }

    /// Al massimo due tentativi. Una scultura bocciata non si mostra.
    func scolpisci(_ cosa: String, _ f: Scultura.Famiglia, fonti: [String], seme: Int = 0, note: inout [String]) async throws -> SoggettoCreato? {
        for giro in 0..<2 {
            let raw = try await chiedi("Scultore", Scultura.system, Scultura.prompt(cosa, f, fonti: Scultura.comeFatta(fonti)), .init(tetto: 340, temperatura: giro == 0 && seme == 0 ? 0.3 : 0.7))
            let r = Scultura.ripara(Scultura.leggi(raw, note: &note), f, note: &note)
            if let b = Scultura.boccia(r, f) { note.append("\(cosa): \(b)"); continue }
            return .scultura(cosa, righe: r, famiglia: f)
        }
        return nil
    }
}

/// I soggetti creati e approvati dalla persona: la volta dopo sono pronti, senza rifarli.
struct LibreriaCreati: Sendable {
    let cartella: URL
    var tetto = 60
    /// I numeri di un oggetto 3D pesano due megabyte: stanno in un file loro (.splat), e si leggono solo quando servono.
    var tettoMacchie = 24
    /// La rete 3D di adesso: i tentativi si contano per ognuna, cambiarla da' un'altra possibilita' (ScultoreModello.scelta).
    var rete = ""
    private var fm: FileManager { .default }
    private func file(_ c: String, _ tipo: String = ".json") -> URL { cartella.appendingPathComponent(c + tipo) }
    private var schede: [SoggettoCreato] { ((try? fm.contentsOfDirectory(atPath: cartella.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted().compactMap { try? JSONDecoder().decode(SoggettoCreato.self, from: Data(contentsOf: cartella.appendingPathComponent($0))) } }
    /// nil = rovinato, o il suo file non c'e' piu'.
    private func intero(_ s: SoggettoCreato) -> SoggettoCreato? {
        var x = s
        if x.macchie?.dati == "" { guard let d = try? Data(contentsOf: file(s.chiave, ".splat")) else { return nil }; x.macchie?.dati = d.base64EncodedString() }
        return SoggettoCreato.guasti([x.chiave: x]).isEmpty ? x : nil
    }
    var tutti: [SoggettoCreato] { schede.compactMap(intero) }
    func prendi(chiave c: String) -> SoggettoCreato? { (try? JSONDecoder().decode(SoggettoCreato.self, from: Data(contentsOf: file(c)))).flatMap(intero) }
    func cerca(_ cosa: String) -> SoggettoCreato? {
        let w = Scultura.piatto(cosa); guard !w.isEmpty else { return nil }
        return schede.lazy.filter { s in s.parole.contains(w) || Catalogo.nomina(s.parole.first ?? "", w) }.compactMap(intero).first
    }
    /// Quelli nominati da una domanda: si uniscono al catalogo prima ancora di accendere il modello.
    func nominati(_ domanda: String) -> [String: SoggettoCreato] {
        let w = ScriptParser.content(domanda), intera = " " + Scultura.piatto(domanda) + " "
        let suoi = Dictionary(schede.lazy.filter { s in guard let n = s.parole.first else { return false }; return n.contains(" ") ? intera.contains(" \(n) ") : w.contains { Catalogo.nomina(n, $0) } }.compactMap(intero).prefix(SoggettoCreato.maxCreati).map { ($0.chiave, $0) }) { a, _ in a }
        // chi ha anche lo spaccato lo porta con se'
        return suoi.values.sorted { $0.chiave < $1.chiave }.reduce(into: suoi) { d, s in if d.count < SoggettoCreato.maxCreati, let k = SoggettoCreato.chiaveDentro(s.nome), let x = prendi(chiave: k) { d[k] = x } }
    }
    /// Quante volte da questo disegno si e' provato a fare il 3D senza riuscirci: ogni volta sono minuti e calore. Dopo due basta, finche' non si rifa' il disegno o non cambia la rete.
    static let tentativi3D = 2
    private func prove(_ c: String) -> [String: Int] { (try? JSONDecoder().decode([String: Int].self, from: Data(contentsOf: file(c, ".tentativi")))) ?? [:] }
    func tentativi(_ chiave: String) -> Int { prove(chiave)[rete] ?? 0 }
    func segna(_ chiave: String, _ n: Int) {
        guard fm.fileExists(atPath: file(chiave).path) else { return }
        try? JSONEncoder().encode(prove(chiave).merging([rete: n]) { $1 }).write(to: file(chiave, ".tentativi"), options: .atomic)
    }
    /// C'e' gia', ed e' lo stesso disegno.
    func ha(_ s: SoggettoCreato) -> Bool { s.foto != nil && prendi(chiave: s.chiave)?.foto?.immagine == s.foto?.immagine }
    func salva(_ s: SoggettoCreato) throws {
        if !ha(s) { try? fm.removeItem(at: file(s.chiave, ".tentativi")) }      // un disegno nuovo riparte da zero
        try fm.createDirectory(at: cartella, withIntermediateDirectories: true)
        var x = s
        if let m = s.macchie {
            guard let d = Data(base64Encoded: m.dati), !d.isEmpty else { throw ErroreGiro.nonRiuscito("\(s.nome): l'oggetto 3D e' rovinato") }
            try d.write(to: file(s.chiave, ".splat"), options: .atomic)      // prima i numeri, poi la scheda che li nomina
            x.macchie?.dati = ""
        }
        try Scena.scrittore.encode(x).write(to: file(s.chiave), options: .atomic)
        if s.macchie == nil { try? fm.removeItem(at: file(s.chiave, ".splat")) }
        // le piu' vecchie lasciano il posto; un .splat senza scheda e' un avanzo
        func quando(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast }
        let f = ((try? fm.contentsOfDirectory(at: cartella, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []), json = f.filter { $0.pathExtension == "json" }.map { ($0, quando($0)) }.sorted { $0.1 > $1.1 }.map(\.0)
        let nomi = Set(f.filter { $0.pathExtension == "splat" }.map { $0.deletingPathExtension().lastPathComponent })
        var pesanti = 0
        for (i, u) in json.enumerated() {
            let c = u.deletingPathExtension().lastPathComponent
            if nomi.contains(c) { pesanti += 1 }
            if c != s.chiave, i >= tetto || nomi.contains(c) && pesanti > tettoMacchie { togli(c) }
        }
        for c in nomi where !fm.fileExists(atPath: file(c).path) { togli(c) }
    }
    func togli(_ chiave: String) { for t in [".json", ".splat", ".tentativi"] { try? fm.removeItem(at: file(chiave, t)) } }
}
