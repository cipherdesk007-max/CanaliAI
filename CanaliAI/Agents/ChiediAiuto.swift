import Foundation

// Quando un lavoro si ferma e le strade sono finite: una domanda gia' scritta da portare a chi programma l'app, e il posto dove incollare la risposta.
// La domanda e' fatta solo di voci di questi elenchi: canali, email, link, chat e percorsi non ci possono finire. La risposta e' testo, mai un comando.

struct SchedaAiuto: Codable, Hashable, Identifiable {
    enum Compito: String, Codable, CaseIterable {
        case fonti, copione, video, chat, altro
        var nome: String {
            switch self {
            case .fonti: "scelta della fonte"
            case .copione: "scrittura del testo"
            case .video: "montaggio del video"
            case .chat: "capire una richiesta in chat"
            case .altro: "un lavoro dell'app"
            }
        }
        var volevo: String {
            switch self {
            case .fonti: "una pagina che risponde alla domanda"
            case .copione: "frasi chiare e uguali alla fonte"
            case .video: "il video finito"
            case .chat: "una risposta leggibile, con l'azione giusta"
            case .altro: "finire il lavoro"
            }
        }
    }
    enum Errore: String, Codable, CaseIterable { case fonte = "FONTE_NON_RISPONDE", testo = "TESTO_NON_REGGE", video = "VIDEO_NON_RIUSCITO", risposta = "RISPOSTA_ILLEGGIBILE", altro = "ALTRO" }
    enum Tentativo: String, Codable, CaseIterable {
        case parole, inglese, pagine, riscritto, ripetuto
        var nome: String {
            switch self {
            case .parole: "altre parole di ricerca"
            case .inglese: "ricerca in inglese"
            case .pagine: "altre pagine"
            case .riscritto: "testo riscritto"
            case .ripetuto: "rifatto da capo"
            }
        }
    }
    enum Mac: String, Codable, CaseIterable {
        case no, provato
        var nome: String { self == .no ? "non l'ho chiesto" : "ha provato, non ci e' riuscito" }
    }
    var id = UUID()
    var compito = Compito.altro, errore = Errore.altro
    var provate: [Tentativo] = []
    var mac = Mac.no
    /// Resta sul telefono: nella domanda entra solo con la spunta, e ripulito.
    var argomento: String? = nil

    init(_ compito: Compito, _ errore: Errore, provate: [Tentativo] = [], argomento: String? = nil) { (self.compito, self.errore, self.provate, self.argomento) = (compito, errore, provate, argomento) }
    /// Una voce di una versione piu' nuova non fa perdere il messaggio.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        compito = (try? c.decode(Compito.self, forKey: .compito)) ?? .altro
        errore = (try? c.decode(Errore.self, forKey: .errore)) ?? .altro
        provate = ((try? c.decode([String].self, forKey: .provate)) ?? []).compactMap(Tentativo.init)
        mac = (try? c.decode(Mac.self, forKey: .mac)) ?? .no
        argomento = try? c.decodeIfPresent(String.self, forKey: .argomento)
    }

    /// Il testo da copiare. `conArgomento` = la spunta della persona; `canali` = i nomi da togliere dall'argomento.
    func domanda(versione: String, modello: String, conArgomento: Bool = false, canali: [String] = []) -> String {
        let v = versione.range(of: #"^\d{1,4}(?:\.\d{1,4}){0,3}$"#, options: .regularExpression) != nil ? versione : "?", m = ["2B", "4B", "9B"].contains(modello) ? modello : "?"
        let a = conArgomento ? argomento.flatMap { Self.pulito($0, canali: canali) } : nil
        return """
        Sei il programmatore dell'app YT Manager AI. L'app si e' fermata.
        Compito: \(compito.nome). Volevo: \(compito.volevo).
        Errore: \(errore.rawValue).
        Ho provato: \(provate.isEmpty ? "una volta sola" : provate.map(\.nome).joined(separator: "; ")).
        Il Mac: \(mac.nome).
        App \(v), modello \(m).\(a.map { "\nArgomento: \($0)" } ?? "")

        Rispondi così:
        REGOLA: (una frase, massimo \(RispostaAiuto.massimo) caratteri)
        PERCHÉ: (una frase)
        SERVE CODICE: sì/no
        """
    }
    /// Le strade provate davvero da SapereStore ("Ho gia' provato: altre parole: ...; parole inglesi: ..."): si prendono solo i nomi, mai le parole cercate.
    static func strade(_ provate: String) -> [Tentativo] {
        [(Strada.Genere.parole.nome, Tentativo.parole), (Strada.Genere.inglese.nome, .inglese), (Strada.Genere.fonte.nome, .pagine)].filter { provate.contains($0.0 + ":") }.map(\.1)
    }
    /// L'argomento senza link, email, nomi utente, percorsi, numeri lunghi e nomi dei canali. nil = non resta niente.
    static func pulito(_ s: String, canali: [String] = []) -> String? {
        var t = s.replacingOccurrences(of: #"[\r\n\t]+"#, with: " ", options: .regularExpression)
        for p in [#"\S*@\S*"#, #"(?i)\b(?:https?|file|ftp)://\S*|\bwww\.\S+"#, #"(?i)\b[\p{L}\p{N}-]+(?:\.[\p{L}\p{N}-]+)*\.(?:com|it|org|net|eu|io|tv|me|be|app|dev|info|co|uk|fr|de|es|ch|gov|edu)\b(?:/\S*)?"#, #"(?:~|\.{1,2})?(?:/[^\s/]+){2,}/?|\b[A-Za-z]:\\\S*"#, #"\+?\d(?:[\s./-]?\d){6,}"#] {
            t = t.replacingOccurrences(of: p, with: " ", options: .regularExpression)
        }
        for c in canali.map({ $0.trimmingCharacters(in: .whitespaces) }).filter({ !$0.isEmpty }).sorted(by: { $0.count > $1.count }) {
            let parole = c.split(whereSeparator: \.isWhitespace).map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: #"\s+"#)
            t = t.replacingOccurrences(of: "(?<![\\p{L}\\p{N}])\(parole)(?![\\p{L}\\p{N}])", with: " ", options: [.regularExpression, .caseInsensitive, .diacriticInsensitive])
        }
        t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        guard !ScriptParser.content(t).isEmpty else { return nil }
        return t.count <= 120 ? t : t.prefix(120).split(separator: " ").dropLast().joined(separator: " ") + "..."
    }
}

/// La risposta incollata: si prende solo la riga REGOLA, e solo se le protezioni la lasciano passare.
enum RispostaAiuto: Equatable {
    case regola(String), no(String)
    static let massimo = 200
    private static let riga = #"(?im)^[\s>*_#•\-]*REGOLA[\s*_]*:[\s*_]*"#, altra = #"(?i)[\s*_\-]*(?:PERCH(?:É|È|E['’`]?)|SERVE\s+CODICE)[\s*_]*:"#

    /// Sembra la risposta alla domanda copiata: incollata in chat non deve diventare una regola tua ne' un ordine.
    static func sembra(_ s: String) -> Bool { s.range(of: riga, options: .regularExpression) != nil && s.range(of: altra, options: .regularExpression) != nil }

    static func leggi(_ s: String) -> RispostaAiuto {
        guard !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .no("Prima incolla la risposta che hai ricevuto.") }
        var trovate: [String] = [], da = s.startIndex, domanda = false
        while let r = s.range(of: riga, options: .regularExpression, range: da..<s.endIndex) {
            da = r.upperBound
            // `\s*` dopo i due punti prende anche l'a capo: la regola puo' stare nella riga sotto
            var t = String(s[da...].prefix { !$0.isNewline })
            if let x = t.range(of: altra, options: .regularExpression) { t = String(t[..<x.lowerBound]) }
            t = t.trimmingCharacters(in: CharacterSet(charactersIn: " \t*_\"“”«»"))
            if t.hasPrefix("(una frase") { domanda = true } else if !t.isEmpty { trovate.append(t) }
        }
        guard let t = trovate.first else { return .no(domanda ? "Questa e' la domanda, non la risposta. Mandala a chi programma l'app, poi incolla qui quello che ti scrive." : "Non trovo la riga REGOLA. Copia tutta la risposta e incollala di nuovo.") }
        if ["nessuna", "niente", "no", "-", "nessuna regola", "non serve"].contains(ScriptParser.fold(t).trimmingCharacters(in: CharacterSet(charactersIn: " ."))) || ScriptParser.words(t).count < 2 { return .no("Qui non c'e' una regola da tenere.") }
        guard t.count <= massimo else { return .no("La regola e' troppo lunga. Chiedi una frase sola, di massimo \(massimo) caratteri.") }
        guard t.range(of: #"(?i)https?://|www\.|\S+@\S+\.\S+|[{}<>`\\|]|\$\("#, options: .regularExpression) == nil else { return .no("Nella regola c'e' un link o un codice: non la posso usare.") }
        if let v = SicurezzaRegole.vieta(t) ?? RegolaLetta.leggi(t).vietata { return .no("Questa regola non la posso usare: \(v).") }
        return .regola(t)
    }
}
