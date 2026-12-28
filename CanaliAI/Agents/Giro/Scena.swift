import Foundation

// I tipi del contratto fra chi scrive (Swift) e chi disegna (pagina): progetto/CONTRATTO-SCENA.md, versione 1.
// Le forme e i limiti stanno negli schemi (Resources/Contratto), il significato in ControlloScena.swift.

/// Un valore semplice, oppure il rimando a una scheda: {"fatto": "S4"}.
enum Valore: Hashable, Codable, Sendable {
    case numero(Double), siNo(Bool), testo(String), fatto(String)
    private struct Rimando: Codable { let fatto: String }
    init(from d: Decoder) throws {
        let c = try d.singleValueContainer()
        if let b = try? c.decode(Bool.self) { self = .siNo(b) }
        else if let n = try? c.decode(Double.self) { self = .numero(n) }
        else if let s = try? c.decode(String.self) { self = .testo(s) }
        else { self = .fatto(try c.decode(Rimando.self).fatto) }
    }
    func encode(to e: Encoder) throws {
        var c = e.singleValueContainer()
        switch self {
        case .numero(let n): if n == n.rounded(), abs(n) < 1e15 { try c.encode(Int(n)) } else { try c.encode(n) }
        case .siNo(let b): try c.encode(b)
        case .testo(let s): try c.encode(s)
        case .fatto(let f): try c.encode(Rimando(fatto: f))
        }
    }
}

struct Scena: Codable, Hashable, Sendable {
    struct Aspetto: Codable, Hashable, Sendable { var tinta: String, luce: String, ritmo: String }
    /// Una scheda con un valore. `origine`: "fonte" (citazione, sito, verifica) oppure "calcolo" (conto, da).
    struct Fatto: Codable, Hashable, Sendable {
        var id: String, origine: String, soggetto: String, proprieta: String
        var valore: Double, unita: String, decimali: Int
        var condizione: String?, citazione: String?, sito: String?, verifica: String?
        var conto: String?, da: [String]?
    }
    struct Soggetto: Codable, Hashable, Sendable { var costruttore: String, parametri: [String: Valore] }
    struct Vista: Codable, Hashable, Sendable { var piano: String, ambiente: String, lato: String?, mossa: String? }
    struct Conseguenza: Codable, Hashable, Sendable { var parte: String, evento: String, argomenti: [String: Valore], quando: String }
    struct Etichetta: Codable, Hashable, Sendable { var ancora: String, testo: String?, fatto: String? }
    struct Misura: Codable, Hashable, Sendable { var quale: String, fatto: String? }
    struct Immagine: Codable, Hashable, Sendable {
        var id: String, parola: String
        var volta = 1
        var parte: String, evento: String, argomenti: [String: Valore] = [:]
        var prima: String, dopo: String
        var taglio: String
        var taglioParola: String? = nil
        var durata: Double? = nil
        var vista: Vista
        var nascondi: [String] = [], insieme: [Conseguenza] = [], etichette: [Etichetta] = []
        var misura: Misura? = nil
        enum CodingKeys: String, CodingKey {
            case id, parola, volta, parte, evento, argomenti, prima, dopo, taglio, taglioParola = "taglio_parola", durata, vista, nascondi, insieme, etichette, misura
        }
        func encode(to e: Encoder) throws {
            var c = e.container(keyedBy: CodingKeys.self)
            try c.encode(id, forKey: .id); try c.encode(parola, forKey: .parola); try c.encode(volta, forKey: .volta)
            try c.encode(parte, forKey: .parte); try c.encode(evento, forKey: .evento); try c.encode(argomenti, forKey: .argomenti)
            try c.encode(prima, forKey: .prima); try c.encode(dopo, forKey: .dopo); try c.encode(taglio, forKey: .taglio)
            try c.encodeIfPresent(taglioParola, forKey: .taglioParola); try c.encodeIfPresent(durata, forKey: .durata)
            try c.encode(vista, forKey: .vista); try c.encode(nascondi, forKey: .nascondi); try c.encode(insieme, forKey: .insieme)
            try c.encode(etichette, forKey: .etichette)
            if let misura { try c.encode(misura, forKey: .misura) } else { try c.encodeNil(forKey: .misura) }   // il campo c'e' sempre, anche vuoto
        }
    }
    struct Frase: Codable, Hashable, Sendable {
        var id: String, testo: String, detto: String
        var fatti: [String] = [], sottotitoli: [String] = [], immagini: [Immagine] = []
    }
    struct Atto: Codable, Hashable, Sendable {
        var id: String, causa: String, continua: Bool
        var stato: [String: [String: Valore]] = [:], frasi: [Frase] = []
        var immagini: [Immagine] { frasi.flatMap(\.immagini) }
    }
    var versione = 1
    var id: String, catalogo: String
    var formato = "verticale", lingua = "it"
    var seme: Int
    var domanda: String, risposta: String, struttura: String, aspetto: Aspetto
    var fatti: [Fatto], soggetti: [String: Soggetto], atti: [Atto]
    /// I soggetti creati apposta per questo video, con tutto quello che serve a disegnarli. nil = solo pezzi del catalogo.
    var creati: [String: SoggettoCreato]? = nil

    var frasi: [Frase] { atti.flatMap(\.frasi) }
    var immagini: [Immagine] { atti.flatMap(\.immagini) }
    /// Come la chiama la scheda: "Scena 3", mai il codice "I3". Quello che non e' un'immagine resta com'e'.
    func nome(_ id: String) -> String { immagini.firstIndex { $0.id == id }.map { "Scena \($0 + 1)" } ?? id }

    static let scrittore: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; return e }()
    func json() throws -> Data { try Self.scrittore.encode(self) }
}

/// Quando si sente ogni parola. `origine`: stima (dalle lettere, per la scheda), voce o misurati.
struct TempiScena: Codable, Hashable, Sendable {
    struct Parola: Codable, Hashable, Sendable {
        var testo: String, da: Double, a: Double
        init(_ t: String, _ da: Double, _ a: Double) { testo = t; self.da = da; self.a = a }
        init(from d: Decoder) throws { var c = try d.unkeyedContainer(); testo = try c.decode(String.self); da = try c.decode(Double.self); a = try c.decode(Double.self) }
        func encode(to e: Encoder) throws { var c = e.unkeyedContainer(); try c.encode(testo); try c.encode(da); try c.encode(a) }
    }
    struct Frase: Codable, Hashable, Sendable { var id: String, inizio: Double, fine: Double, parole: [Parola] }
    var versione = 1
    var scena: String, origine: String, durata: Double, frasi: [Frase]
    func json() throws -> Data { try Scena.scrittore.encode(self) }
}

/// `catalogo.json`: lo scrive tools/build-scene.sh insieme alla pagina. Qui non ci sono elenchi di costruttori, parti, eventi o tinte.
struct Catalogo: Codable, Sendable {
    struct Piano: Codable, Sendable { var copre: Double }
    struct Colore: Codable, Sendable { var stato: String, evoca: [String]? }
    struct Evento: Codable, Sendable { var tipo: String, durata: [Double]?, suono: String?, parole: [String]? = nil }
    struct Parametro: Codable, Sendable {
        var tipo: String, min: Double?, max: Double?, predefinito: Valore?, valori: [String]?, fra: [String]?, facoltativo: Bool?
        var obbligatorio: Bool { predefinito == nil && facoltativo != true }
    }
    struct Modello: Codable, Sendable { var lastre: [String]?, ambienti: [String]?, senza: [String]? }
    struct Parte: Codable, Sendable { var dice: String, eventi: [String: [String: Parametro]], diventa: String? = nil, parole: [String]? = nil, dicono: [String: [String]]? = nil }
    struct Misura: Codable, Sendable { var unita: String, decimali: Int }
    struct SchedaVisiva: Codable, Sendable { var semplificato: [String]?, controllata: String? }
    struct Costruttore: Codable, Sendable {
        var stato: String, dice: String, parole: [String], scalaVera: Bool
        var parametri: [String: Parametro], modelli: [String: Modello], parti: [String: Parte], stati: [String: Parametro]
        var piani: [String], ambienti: [String: [String]], ancore: [String], misure: [String: Misura]
        var nonSa: [String]?, schedaVisiva: SchedaVisiva?, crediti: [CreditoPezzo]?, spiega: Bool?, unita: String?
        /// Le parti da mostrare a turno quando la frase parla del soggetto e basta; e i soggetti che valgono solo se la domanda li chiede (una vasca non e' il mare di Marte).
        var giro: [String]? = nil, soloSeChiesto: Bool? = nil
        enum CodingKeys: String, CodingKey {
            case stato, dice, parole, scalaVera = "scala_vera", parametri, modelli, parti, stati, piani, ambienti, ancore, misure, nonSa = "non_sa", schedaVisiva = "scheda_visiva", crediti, spiega, unita, giro, soloSeChiesto = "solo_se_chiesto"
        }
        var pronto: Bool { stato == "pronto" }
    }
    var versione: Int, impronta: String
    var piani: [String: Piano], luci: [String: Colore], tinte: [String: Colore], eventi: [String: Evento], costruttori: [String: Costruttore]
    /// Quali parole hanno gia' un oggetto negli schemi.
    var oggetti: ParoleOggetti? = nil
    /// Solo nel catalogo di un video (vedi `con`): nel file dell'app non c'e' mai.
    var creati: [String: SoggettoCreato]? = nil

    var pronti: [String] { costruttori.filter(\.value.pronto).keys.sorted() }

    /// "lastra.*" vale per ogni "lastra.x" (nel catalogo c'e' solo l'asterisco in fondo).
    static func combacia(_ s: String, _ g: String) -> Bool { g.hasSuffix("*") ? s.hasPrefix(g.dropLast()) : s == g }

    /// La variante scelta (parametro `modello`), con i nomi delle parti ripetute.
    func modello(_ s: Scena.Soggetto) -> Modello? {
        guard let c = costruttori[s.costruttore], case .testo(let m)? = s.parametri["modello"] ?? c.parametri["modello"]?.predefinito else { return nil }
        return c.modelli[m]
    }
    /// La parte `p` di quel soggetto, se esiste davvero in quella variante.
    func parte(_ s: Scena.Soggetto, _ p: String) -> Parte? {
        guard let c = costruttori[s.costruttore] else { return nil }
        let m = modello(s)
        if p.hasPrefix("lastra."), let l = c.parti["lastra.*"] { return m?.lastre?.contains(String(p.dropFirst(7))) == true ? l : nil }
        if (m?.senza ?? []).contains(where: { Self.combacia(p, $0) }) { return nil }
        return c.parti[p]
    }
    /// Tutte le parti di quel soggetto coi loro nomi veri ("lastra.mezzo").
    func parti(_ s: Scena.Soggetto) -> [String] {
        guard let c = costruttori[s.costruttore] else { return [] }
        let m = modello(s)
        return c.parti.keys.flatMap { k in k == "lastra.*" ? (m?.lastre ?? []).map { "lastra." + $0 } : [k] }.filter { parte(s, $0) != nil }.sorted()
    }
    /// Gli ambienti ammessi, il preferito per primo.
    func ambienti(_ s: Scena.Soggetto) -> [String] {
        if let a = modello(s)?.ambienti, !a.isEmpty { return a }
        let a = costruttori[s.costruttore]?.ambienti.keys.sorted() ?? []
        return a.filter { $0 == "vuoto" } + a.filter { $0 != "vuoto" }
    }

    // MARK: che cosa si sa mostrare

    /// La stessa cosa, al singolare o al plurale. Piu' severo di sameWord: per lui "mare" e "marte", "luna" e "lungo" sono uguali, e uscirebbe un'immagine che non c'entra.
    static func nomina(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        guard min(a.count, b.count) >= 3, !["solo", "sola", "soli"].contains(a), !["solo", "sola", "soli"].contains(b) else { return false }
        let r = a.dropLast(), q = b.dropLast()
        // "batteria" non e' il batterio, "foglio" non e' la foglia: -io e -ia sono due cose diverse, e "-ie" e' il plurale di quella in -ia
        if a.count >= 5, b.count >= 5, r == q || a == q || b == r, a.hasSuffix("io") && ["ia", "ie"].contains(b.suffix(2)) || b.hasSuffix("io") && ["ia", "ie"].contains(a.suffix(2)) { return false }
        if a.count >= 5, a == q && a.hasSuffix("i") && !b.hasSuffix("o") || b.count >= 5 && b == r && b.hasSuffix("i") && !a.hasSuffix("o") { return false }
        if r == q, "aeio".contains(a.last!), "aeio".contains(b.last!) { return true }                       // foglia, foglie
        if (a.hasSuffix("i") && a == q) || (b.hasSuffix("i") && b == r) || a + "no" == b || b + "no" == a { return true }   // occhi, occhio; gira, girano
        if stessaRadice(a, b) { return true }
        return (a.hasSuffix("iamo") || b.hasSuffix("iamo")) && ScriptParser.sameWord(a, b)                   // sudiamo, sudore
    }

    /// La stessa parola con un'altra desinenza italiana: "evapora" ed "evaporazione" si', "batte" e "batteri", "elettrico" ed "elettroni", "raffreddare" e "raffreddore" no. L'inizio uguale da solo non basta.
    private static func stessaRadice(_ a: String, _ b: String) -> Bool {
        let n = zip(a, b).prefix(while: { $0.0 == $0.1 }).count
        guard n >= 5 else { return false }
        // "processo" non e' il processore, "editto" non e' l'editore: -o e -ore sono due nomi diversi
        for (x, y) in [(a, b), (b, a)] where x.hasSuffix("o") && y == x + "re" || x.hasSuffix("i") && y == x.dropLast() + "ori" { return false }
        for k in [n, n - 1] where k >= 5 {
            let x = String(a.dropFirst(k)), y = String(b.dropFirst(k))
            if x.isEmpty || y.isEmpty { if dopoVocale.contains(x + y) { return true } } else if desinenze.contains(x), desinenze.contains(y) { return true }
        }
        return false
    }
    private static let dopoVocale: Set<String> = Set("re rsi to ta ti te ndo nte nti va vano sce scono zione zioni mento menti tura co ca ci che le li".split(separator: " ").map(String.init))
    private static let desinenze: Set<String> = Set("a e i o ie he hi are ere ire arsi ersi irsi ato ata ati ate uto uta uti ute ito ita iti ite ando endo ante ente anti enti ano ono iamo ava eva iva avano evano ivano isce iscono azione azioni izione izioni amento amenti imento imenti atura ico ica ici iche ale ali oso osa osi ose ina ino ini ismo ifero igno igna igni igne ita icita".split(separator: " ").map(String.init))

    static let vaghe: Set<String> = ["luce", "colori", "strati", "gravita", "universo", "mondo", "nucleo"]
    /// I costruttori pronti che c'entrano con queste parole, dal piu' vicino.
    func adatti(_ testo: String) -> [String] {
        let w = ScriptParser.content(testo)
        let intero = " " + ScriptParser.words(testo).joined(separator: " ") + " "
        // "la luce si divide", "buco nero": piu' parole valgono solo tutte insieme
        func c_e(_ p: String) -> Bool { p.contains(" ") ? intero.contains(" " + p + " ") : w.contains { Self.nomina(p, $0) } }
        var voti: [(nome: String, punti: Int)] = []
        for n in pronti {
            guard let c = costruttori[n] else { continue }
            let forti = Set(c.parole + c.modelli.keys.flatMap { $0.split(separator: "_").map(String.init) })
                .filter { c_e(ScriptParser.fold($0)) }
            // le parole della descrizione aiutano a scegliere, ma da sole non bastano: "strati" non fa di una torta un vetro
            let deboli = Set(ScriptParser.content(c.dice)).filter { $0.count >= 5 && c_e($0) }.count
            // "la luce fa crescere lo stelo" non parla di un prisma: una parola vaga da sola non basta
            if forti.count > 1 || forti.contains(where: { !Self.vaghe.contains($0) }) { voti.append((n, forti.count * 3 + deboli)) }
        }
        return voti.sorted { a, b in a.punti != b.punti ? a.punti > b.punti : a.nome < b.nome }.map(\.nome)
    }
    /// Come `adatti`, senza i doppioni: "le bolle" dell'acqua che bolle non sono bolle di sapone, "il ferro" di una calamita non e' un bullone.
    /// Un soggetto cade quando tutto cio' che di lui si nomina e' gia' una parte di un altro, che e' nominato anche con una parola sua. `fra`: chi puo' coprirlo (nil = tutti).
    func scelti(_ testo: String, fra: [String]? = nil) -> [String] {
        let t = adatti(testo), w = Set(ScriptParser.content(testo))
        func dette(_ p: [String]) -> Set<String> { w.filter { x in p.contains { Self.nomina(ScriptParser.fold($0), x) } } }
        func sue(_ n: String) -> Set<String> { dette(costruttori[n]?.parole.flatMap { $0.split(separator: " ").map(String.init) } ?? []) }
        func parti(_ n: String) -> Set<String> { dette(costruttori[n]?.parti.flatMap { k, q in q.parole == nil ? [] : k.split(separator: "_").map(String.init) + (q.parole ?? []) } ?? []) }
        return t.filter { n in
            let x = sue(n)
            return x.isEmpty || !(fra ?? t).contains { m in m != n && x.isSubset(of: parti(m)) && (fra != nil || !sue(m).isSubset(of: x)) }
        }
    }
    /// Questa cosa ha un posto in un costruttore pronto: il soggetto, una variante, una parte o la descrizione. E non e' fra quelle che dichiara di non sapere.
    func saMostrare(_ cosa: String, fra nomi: [String]? = nil) -> Bool {
        let w = ScriptParser.content(cosa)
        func tocca(_ testi: [String]) -> Bool { ScriptParser.content(testi.joined(separator: " ").replacingOccurrences(of: "[_.*]", with: " ", options: .regularExpression)).contains { x in w.contains { ScriptParser.sameWord(x, $0) } } }
        if w.isEmpty { return false }
        return (nomi ?? pronti).contains { n in
            guard let c = costruttori[n], c.pronto else { return false }
            // "ali e motori" esclude i motori; "lastre curve" solo le lastre curve
            let mai = (c.nonSa ?? []).flatMap { $0.components(separatedBy: " e ").flatMap { $0.components(separatedBy: " o ") } }.map(ScriptParser.content)
            if mai.contains(where: { p in !p.isEmpty && p.allSatisfy { x in w.contains { ScriptParser.sameWord(x, $0) } } }) { return false }
            var testi: [String] = [c.dice] + c.parole
            for m in c.modelli { testi.append(m.key); testi += m.value.lastre ?? [] }
            for p in c.parti { testi += [p.key, p.value.dice] }
            return tocca(testi)
        }
    }
    /// "finestrino, vetro, schermo..."
    var elenco: String {
        var out: [String] = []
        for n in pronti { for p in costruttori[n]?.parole.prefix(5) ?? [] where !out.contains(p) { out.append(p) } }
        return out.joined(separator: ", ")
    }
    func nonSo(_ cosa: String) -> String {
        let q = cosa.trimmingCharacters(in: CharacterSet(charactersIn: " .?!\""))
        let nomi = pronti.compactMap { costruttori[$0]?.parole.first }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return pronti.isEmpty ? "Non so mostrare \(q): in questa versione non c'e' ancora nessun soggetto 3D pronto." : "Non so mostrare \(q). Posso mostrare: \(nomi.joined(separator: ", "))."
    }
}

struct ErroreScena: Codable, Hashable, Sendable {
    var livello: String, codice: String, dove: String, messaggio: String
    var blocca: Bool { livello == "blocca" }
    init(_ codice: String, _ dove: String, _ messaggio: String = "", avvisa: Bool = false) {
        self.codice = codice; self.dove = dove; self.messaggio = messaggio; livello = avvisa ? "avvisa" : "blocca"
    }
}

// MARK: - Risposte della pagina (contratto, sezione 4)

struct EsitoPagina: Codable, Sendable { var ok: Bool, versione: Int?, impronta: String?, errori: [ErroreScena]? }
struct LineaScena: Codable, Hashable, Sendable {
    struct Atto: Codable, Hashable, Sendable { var id: String, da: Int, a: Int }
    /// Qui `da` e `istante` sono secondi; negli atti `da` e `a` sono fotogrammi (contratto, sezione 4).
    struct Immagine: Codable, Hashable, Sendable { var id: String, atto: String?, frase: String?, da: Double?, istante: Double?, suono: String? }
    var ok: Bool, durata: Double, fotogrammi: Int, atti: [Atto], immagini: [Immagine], avvisi: [ErroreScena]? = nil
    /// Gli atti devono coprire tutto senza buchi: se no il video uscirebbe piu' corto o sfasato.
    var intera: Bool {
        var u = 0
        for a in atti { if a.da != u || a.a <= a.da { return false }; u = a.a }
        return u == fotogrammi && fotogrammi > 0
    }
}
struct ContiScena: Codable, Sendable {
    struct Righello: Codable, Sendable { var errore: Double?, fattoOk: Bool?; enum CodingKeys: String, CodingKey { case errore, fattoOk = "fatto_ok" } }
    struct Conto: Codable, Sendable {
        var id: String, copertura: Double?, minimo: Double?, coperturaOk: Bool?, eventoOk: Bool?, nera: Bool?, righello: Righello?, ok: Bool
        enum CodingKeys: String, CodingKey { case id, copertura, minimo, coperturaOk = "copertura_ok", eventoOk = "evento_ok", nera, righello, ok }
        /// Che cosa non va, detto in modo semplice. nil = passa.
        var difetto: ErroreScena? {
            if ok { return nil }
            if nera == true { return ErroreScena("immagine_nera", id, "l'immagine esce nera") }
            if eventoOk == false { return ErroreScena("evento_non_avvenuto", id, "l'evento non si vede succedere") }
            if coperturaOk == false { return ErroreScena("copertura_bassa", id, "il soggetto e' troppo piccolo" + (copertura.map { ": \(Int($0 * 100))% dello schermo" } ?? "")) }
            if let r = righello, (r.errore ?? 0) > 0.05 || r.fattoOk == false { return ErroreScena("righello_sbagliato", id, "la misura disegnata non torna con quella scritta") }
            return ErroreScena("evento_non_avvenuto", id, "l'immagine non passa i conti")
        }
    }
    struct Testo: Codable, Sendable { var t: Double, codice: String, testi: [String]? }
    var ok: Bool, immagini: [Conto], testi: [Testo]?, avvisi: [ErroreScena]? = nil
    /// Quello che si dice sulla scheda: i difetti e anche gli avvisi della pagina (parte piccola, etichetta fuori), che non fermano niente.
    var daMostrare: [ErroreScena] { difetti + (avvisi ?? []) }
    var difetti: [ErroreScena] {
        var out: [ErroreScena] = immagini.compactMap(\.difetto)
        for t in testi ?? [] { out.append(ErroreScena(t.codice, String(format: "%.1f s", t.t), "scritte: " + (t.testi ?? []).joined(separator: " / "))) }
        return out
    }
}
struct FermaScena: Codable, Sendable { var ok: Bool, id: String?, jpeg: String? }
