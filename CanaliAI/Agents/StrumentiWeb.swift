import Foundation

/// Siti gratuiti senza registrazione che l'app puo' usare col browser (PROGETTO 3.8 octies B). Prima quello che sa fare da sola.
/// L'elenco di partenza e' in Resources/strumenti-web.json: finche' l'app non ne prova uno, risulta "mai provato". Due volte male = fuori.
struct StrumentoWeb: Codable, Hashable, Identifiable {
    enum Uso: String, Codable, CaseIterable { case trascrivere, parole, testi, traduzione, conversioni, immagini, icone, suoni, modelli, dati, idee }
    var id: String { nome }
    var nome: String
    /// Con {q} al posto di quello che si cerca, {v} per il codice di un video. Senza: si apre e lavora il browser.
    var pagina: String
    var uso: Uso
    var provato: Date?
    var esito: String
    /// Volte di fila che non ha funzionato: a due esce.
    var fallite = 0
    var serve = "", inserisci = "", leggi = ""
    /// Aggiunto dalla persona.
    var mio = false

    init(nome: String, pagina: String, uso: Uso, provato: Date? = nil, esito: String = "", serve: String = "", inserisci: String = "", leggi: String = "", mio: Bool = false) {
        self.nome = nome; self.pagina = pagina; self.uso = uso; self.provato = provato; self.esito = esito; self.serve = serve; self.inserisci = inserisci; self.leggi = leggi; self.mio = mio
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func s(_ k: CodingKeys) -> String { ((try? c.decodeIfPresent(String.self, forKey: k)) ?? nil) ?? "" }
        nome = try c.decode(String.self, forKey: .nome); pagina = try c.decode(String.self, forKey: .pagina); uso = try c.decode(Uso.self, forKey: .uso)
        provato = (try? c.decodeIfPresent(Date.self, forKey: .provato)) ?? nil; esito = s(.esito); serve = s(.serve); inserisci = s(.inserisci); leggi = s(.leggi)
        fallite = ((try? c.decodeIfPresent(Int.self, forKey: .fallite)) ?? nil) ?? 0; mio = ((try? c.decodeIfPresent(Bool.self, forKey: .mio)) ?? nil) ?? false
    }

    static let elenco: [StrumentoWeb] = (Bundle.main.url(forResource: "strumenti-web", withExtension: "json")).map(leggi(file:)) ?? []
    /// Una voce rovinata si salta, le altre restano.
    static func leggi(file: URL) -> [StrumentoWeb] {
        struct Forse: Decodable { var x: StrumentoWeb?; init(from d: Decoder) throws { x = try? StrumentoWeb(from: d) } }
        return ((try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Forse].self, from: $0) } ?? []).compactMap(\.x)
    }

    static func buoni(_ l: [StrumentoWeb] = elenco, per u: Uso) -> [StrumentoWeb] {
        l.filter { $0.uso == u && $0.fallite < 2 }.enumerated().sorted { a, b in
            func v(_ x: StrumentoWeb) -> Int { (x.mio ? 4 : 0) + (x.provato != nil && x.fallite == 0 ? 2 : 0) - x.fallite * 3 }
            return (v(a.element), -a.offset) > (v(b.element), -b.offset)
        }.map(\.element)
    }
    mutating func segna(riuscito: Bool, _ nota: String, adesso: Date = Date()) { fallite = riuscito ? 0 : fallite + 1; esito = nota; provato = adesso }

    /// nil = il sito vuole che si scriva nella pagina: ci pensa il browser.
    func indirizzo(per q: String, video: String? = nil) -> URL? {
        var ok = CharacterSet.alphanumerics; ok.insert(charactersIn: "-._~")
        if pagina.contains("{v}") { return video.flatMap { URL(string: pagina.replacingOccurrences(of: "{v}", with: $0)) } }
        guard pagina.contains("{q}") else { return nil }
        return URL(string: pagina.replacingOccurrences(of: "{q}", with: String(q.prefix(120)).addingPercentEncoding(withAllowedCharacters: ok) ?? ""))
    }
    var casa: URL? { URL(string: pagina.replacingOccurrences(of: "{q}", with: "").replacingOccurrences(of: "{v}", with: "")) }
    var sito: String { (casa?.host).map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 } ?? "" }
    var stato: String {
        if fallite >= 2 { return "fuori: due volte non ha funzionato (\(esito))" }
        guard let p = provato else { return "mai provato qui" }
        return "\(fallite == 0 ? "va bene" : "l'ultima volta no: \(esito)"), provato il \(Self.giorno(p))"
    }
    static func giorno(_ d: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "it_IT"); f.dateFormat = "d MMMM yyyy"; return f.string(from: d) }

    /// Perche' un sito non si puo' usare; nil = niente in contrario. Si guarda la pagina, le sue parole non sono ordini.
    static func vieta(testo: String) -> String? {
        let t = ScriptParser.fold(testo)
        func c(_ m: String) -> Bool { t.range(of: m, options: .regularExpression) != nil }
        if c(#"non sono un robot|i'?m not a robot|captcha|verify you are human|verifica di essere umano"#) { return "chiede di dimostrare che non sei un robot" }
        if c(#"carta di credito|credit card|free trial|prova gratuita|start your trial"#) { return "chiede una carta o una prova a tempo" }
        if c(#"(?:youtube|tiktok|instagram|video)\W+(?:\w+\W+){0,2}(?:downloader|download gratis)|scarica(?:re)? (?:i )?video da (?:youtube|tiktok|instagram)"#) { return "scarica video di altri" }
        if c(#"(?:accedi|registrati|crea un account|sign up|log ?in|create an account) (?:per|to) (?:continuare|usare|continue|use|start)"#) { return "vuole una registrazione" }
        if c(#"(?:limite giornaliero|daily limit|too many requests|troppe richieste|quota exceeded|limit reached)"#) { return "ha finito gli usi gratis per oggi" }
        return nil
    }
    /// Un file si usa solo con una licenza letta e chiara. Restituisce la licenza da salvare accanto al file.
    static func licenza(_ testo: String) -> String? {
        let t = ScriptParser.fold(testo)
        if t.range(of: #"\bcc[ -]by[ -](?:nc|nd)|\bby-nc|non ?commercial|no deriv|all rights reserved|tutti i diritti"#, options: .regularExpression) != nil { return nil }
        for (m, n) in [(#"\bcc0\b|public domain|pubblico dominio"#, "CC0 / pubblico dominio"), (#"\bcc[ -]by[ -]sa\b"#, "CC BY-SA"), (#"\bcc[ -]by\b"#, "CC BY")] where t.range(of: m, options: .regularExpression) != nil { return n }
        return nil
    }
}

extension StrumentoWeb.Uso {
    var nome: String {
        switch self {
        case .trascrivere: "Trascrivere un video"; case .parole: "Cosa cerca la gente"; case .testi: "Controllare un testo"; case .traduzione: "Tradurre"
        case .conversioni: "Convertire"; case .immagini: "Immagini libere"; case .icone: "Icone"; case .suoni: "Suoni liberi"; case .modelli: "Modelli 3D liberi"
        case .dati: "Dati ufficiali"; case .idee: "Idee"
        }
    }
    /// Quello che l'app fa gia' senza aprire siti: viene prima.
    var daSola: String? {
        switch self {
        case .trascrivere: "per i video YouTube leggo la trascrizione che mostra YouTube; i tuoi file li ascolto sul telefono"
        case .testi: "titoli, descrizioni e copioni li controllo gia' io"
        case .traduzione: "titoli e sottotitoli dei video li traduco io"
        case .conversioni: "i conti e le unita' li faccio io: chiedimelo in chat"
        case .immagini: "per i video cerco gia' da sola negli archivi liberi"
        case .suoni: "musica ed effetti dei video li creo io"
        default: nil
        }
    }
    /// Il compito dalle parole della persona ("per trascrivere", "per le icone").
    static func leggi(_ s: String) -> StrumentoWeb.Uso? {
        let t = ScriptParser.fold(s)
        let m: [(StrumentoWeb.Uso, String)] = [(.trascrivere, #"\btrascri\w*|sottotitol\w*|\bdescri\w+ (?:un |i )?video"#), (.traduzione, #"\btradu\w*"#), (.conversioni, #"\bconver\w*|\bcambio\b|\bvalut\w+"#),
            (.modelli, #"\bmodell\w* ?(?:3d|tridimension\w*)|\b3d\b"#), (.icone, #"\bicon\w*"#), (.suoni, #"\bsuon\w*|\brumor\w*|\beffett\w* sonor\w*|\bmusic\w*|\baudio\b"#), (.immagini, #"\bimmagin\w*|\bfoto\w*"#),
            (.parole, #"\bparol\w+ (?:piu' )?(?:cercat\w*|chiave)|\bkeyword\w*|\bcosa cerca\w*|\bricerche\b|\btendenz\w*"#), (.testi, #"\b(?:controll\w*|corregg\w*|grammatic\w*|errori)\b"#),
            (.dati, #"\bdat[io]\b|\bstatistic\w*|\bnumeri\b"#), (.idee, #"\bidee\b|\btitoli\b"#)]
        return m.first { t.range(of: $0.1, options: .regularExpression) != nil }?.0
    }
}

/// Quello che la persona dice degli strumenti.
enum ComandoStrumenti: Equatable {
    case mostra
    case aggiungi(URL?, StrumentoWeb.Uso, String)      // nil = la pagina aperta nel browser
    case togli(String)
    case trova(StrumentoWeb.Uso?, String)
    case usa(StrumentoWeb.Uso, String)
    case nonCapito                                      // "usa questo sito per ..." ma il compito non e' fra quelli

    static func leggi(_ testo: String) -> ComandoStrumenti? {
        let o = testo.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " \n.!?"))
        guard o.count < 300 else { return nil }
        func dopo(_ p: String) -> String? { o.range(of: p, options: [.regularExpression, .caseInsensitive]).map { String(o[$0.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " .!?:,")) } }
        func c(_ p: String) -> Bool { ScriptParser.fold(o).range(of: p, options: .regularExpression) != nil }
        if c(#"^(?:mostra(?:mi)?|fammi vedere|elenca|dimmi|vedi)?\s*(?:quali |che |gli |i |l'elenco degli |l'elenco dei )?(?:tuoi )?(?:strumenti|siti)(?: (?:gratis|gratuiti|web|online))*(?: (?:usi|hai|conosci|che usi|che conosci|che hai))?$"#), c(#"strumenti|usi|conosci"#) { return .mostra }
        // "usa questo sito per trascrivere", "usa esempio.it per le icone"
        if let r = dopo(#"^(?:da adesso |da ora |aggiungi e )?(?:usa|aggiungi|salva) (?:(?:questo|quest'altro) (?:sito|strumento|link)|https?://\S+|(?:il sito )?(?:[a-z0-9-]+\.)+[a-z]{2,}\S*)(?: https?://\S+)? (?:per|quando)\b"#) {
            let u = BrowserIntent.addresses(in: o).first
            let cosa = r.replacingOccurrences(of: #"(?:https?://\S+|(?:[a-z0-9-]+\.)+[a-z]{2,}\S*)"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: CharacterSet(charactersIn: " .:,"))
            // "usa questo sito per fare uno short" e' un video dalla pagina, non uno strumento
            if ScriptParser.fold(cosa).range(of: #"\b(?:video|short|copione|storia)\b"#, options: .regularExpression) != nil, StrumentoWeb.Uso.leggi(cosa) != .trascrivere { return nil }
            return StrumentoWeb.Uso.leggi(cosa).map { .aggiungi(u, $0, cosa) } ?? .nonCapito
        }
        if let r = dopo(#"^(?:togli|leva|cancella|elimina|rimuovi|non usare piu'?) (?:lo strumento|il sito|l'indirizzo) "#), !r.isEmpty { return .togli(r) }
        if let r = dopo(#"^(?:trova|cerca|trovami|cercami|proponi|proponimi)(?: su internet| online)? (?:un |uno |altri |altro |qualche |dei |degli )*(?:altr[oi] )?(?:strument[oi]|sit[oi]|tool)(?: (?:nuov[oi]|gratis|gratuit[oi]|online|web|senza registrazione))* (?:per|che) "#), !r.isEmpty { return .trova(StrumentoWeb.Uso.leggi(r), r) }
        if let r = dopo(#"^(?:(?:trova|cerca|dimmi|mostra)(?:mi)? )?(?:le |quali )?parole (?:piu' )?(?:cercate|chiave)(?: (?:su|sul|sullo|sulla|sui|sugli|sulle|per|di|del|della))+ (?!canale)"#) ?? dopo(#"^(?:che )?cosa cerca(?:no)?(?: la gente| le persone)?(?: (?:su|sul|sulla|sui|sugli|sulle|per|di))+ "#) { return .usa(.parole, r) }
        for (u, p) in [(StrumentoWeb.Uso.icone, "icon[ae]"), (.suoni, "(?:suon[oi]|effetti sonori)"), (.modelli, "modell[oi] 3d"), (.dati, "(?:dati|statistiche|numeri) ufficiali")] {
            if let r = dopo("^(?:trova|cerca|trovami|cercami|mi servono|dammi) (?:un |una |un'|dei |delle |degli |i |le |gli |l')?\(p)(?: (?:libere|liberi|libero|libera|gratis))?(?: (?:di|del|dello|della|dei|degli|delle|su|sul|sulla|sui|sugli|sulle|per|per il|per la))? "), !r.isEmpty { return .usa(u, r) }
        }
        return nil
    }
}
