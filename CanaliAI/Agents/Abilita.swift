import Foundation

// Le abilita': quello che la tua AI ha imparato a fare cercandolo. Un'abilita' non e' mai un programma: e' un elenco di REGOLE CHIUSE
// ("titolo sotto 60 caratteri", "copertina di 2 parole") che il codice sa applicare e controllare, piu' qualche consiglio per chi scrive.
// Come si impara sta in Impara.swift, dove si salva e si usa in Store/ImparaStore.swift. Prove in tools/prove/impara.

/// La parte del lavoro su cui agisce, cioe' lo strumento che la usa.
enum CampoAbilita: String, Codable, CaseIterable, Identifiable {
    case titoli, copertine, spiegazione, descrizione, musica, aspetto, sito
    /// Un programmino scritto dal laboratorio: si usa quando lo chiedi tu, non da solo nei video.
    case strumento
    var id: String { rawValue }
    var nome: String {
        switch self {
        case .titoli: "Titoli"
        case .copertine: "Copertine"
        case .spiegazione: "Come si spiega"
        case .descrizione: "Descrizione"
        case .musica: "Musica"
        case .aspetto: "Colori e luce"
        case .sito: "Passi su un sito"
        case .strumento: "Strumento fatto da lei"
        }
    }
    /// Come lo capisce il modello nel menu a scelta chiusa.
    var menu: String {
        switch self {
        case .titoli: "scrivere i titoli dei video"
        case .copertine: "fare copertine e miniature"
        case .spiegazione: "spiegare o raccontare un argomento a voce nel video"
        case .descrizione: "scrivere la descrizione, i capitoli, gli hashtag"
        case .musica: "scegliere la musica di fondo"
        case .aspetto: "scegliere colori e luce del video"
        case .sito: "fare qualcosa su un sito internet col browser"
        case .strumento: "fare un conto, un grafico, un disegno o sistemare dati per un video"
        }
    }
    /// Parole da aggiungere alla ricerca, italiano e inglese: i consigli migliori sui video sono quasi sempre in inglese.
    var ricerca: (it: String, en: String) {
        switch self {
        case .titoli: ("come scrivere titoli YouTube", "how to write YouTube titles")
        case .copertine: ("come fare miniature YouTube", "YouTube thumbnail text best practices")
        case .spiegazione: ("come spiegare in modo semplice", "how to explain simply")
        case .descrizione: ("descrizione video YouTube come scriverla", "YouTube description best practices")
        case .musica: ("musica di sottofondo video quale scegliere", "background music for videos how to choose")
        case .aspetto: ("colori e luce nei video", "color and lighting for videos")
        case .sito: ("come si fa passo passo", "step by step how to")
        case .strumento: ("", "")
        }
    }
}

/// Una regola che il codice sa applicare e controllare da solo. `n`: il numero, dove serve; `valore`: la scelta, per musica e aspetto.
struct Leva: Codable, Hashable, Identifiable {
    enum Tipo: String, Codable, CaseIterable {
        case titoloCorto, titoloDomanda, titoloNumero, titoloParola, titoloSobrio, titoloComePerche
        case copertinaParole, copertinaNumero
        case frasiCorte, esempio, domandaInizio, inOrdine, paroleSemplici
        case capitoli, primaRiga, hashtag
        case musica, aspetto
    }
    var tipo: Tipo
    var n: Int? = nil
    var valore: String? = nil
    var id: String { tipo.rawValue + (valore ?? "") }

    static func campo(_ t: Tipo) -> CampoAbilita {
        switch t {
        case .titoloCorto, .titoloDomanda, .titoloNumero, .titoloParola, .titoloSobrio, .titoloComePerche: .titoli
        case .copertinaParole, .copertinaNumero: .copertine
        case .frasiCorte, .esempio, .domandaInizio, .inOrdine, .paroleSemplici: .spiegazione
        case .capitoli, .primaRiga, .hashtag: .descrizione
        case .musica: .musica
        case .aspetto: .aspetto
        }
    }
    static func tipi(_ c: CampoAbilita) -> [Tipo] { Tipo.allCases.filter { campo($0) == c } }
    /// Fra quali numeri si puo' muovere, e quello di serie.
    static func limiti(_ t: Tipo) -> (ClosedRange<Int>, Int)? {
        switch t {
        case .titoloCorto: (30...90, 60)
        case .copertinaParole: (1...4, 3)
        case .frasiCorte: (8...22, 14)
        case .hashtag: (1...5, 3)
        default: nil
        }
    }
    var testo: String {
        switch tipo {
        case .titoloCorto: "Titolo di al massimo \(n ?? 60) caratteri"
        case .titoloDomanda: "Titolo che fa una domanda"
        case .titoloNumero: "Titolo con un numero vero del video"
        case .titoloParola: "L'argomento nelle prime parole del titolo"
        case .titoloSobrio: "Titolo senza parole tutte maiuscole"
        case .titoloComePerche: "Titolo che comincia con \"Come\" o \"Perche'\""
        case .copertinaParole: "Copertina di al massimo \(n ?? 3) parol\(n == 1 ? "a" : "e")"
        case .copertinaNumero: "Un numero sulla copertina, se il video ne ha uno"
        case .frasiCorte: "Frasi di al massimo \(n ?? 14) parole"
        case .esempio: "Un paragone con una cosa di tutti i giorni"
        case .domandaInizio: "Si comincia con una domanda"
        case .inOrdine: "Un passo alla volta: prima, poi, infine"
        case .paroleSemplici: "Niente parole difficili"
        case .capitoli: "Capitoli con i minuti nella descrizione"
        case .primaRiga: "L'argomento nella prima riga della descrizione"
        case .hashtag: "Al massimo \(n ?? 3) hashtag"
        case .musica: "Musica \((valore.flatMap(VideoMood.init)?.label ?? "").lowercased())"
        case .aspetto: "Aspetto \((valore.flatMap(VideoLook.init)?.label ?? "").lowercased())"
        }
    }
    /// Le parole che, in una riga letta su una pagina, parlano di questa regola.
    fileprivate static func parole(_ t: Tipo) -> String {
        switch t {
        case .titoloCorto: #"\b\d{2,3} (?:caratteri|battute|characters)\b|\btitol\w+.{0,40}\b(?:brev\w+|cort\w+|concis\w+)\b|\b(?:short|concise|brief)\b.{0,30}\btitle|\btitles?\b.{0,40}\b(?:short|concise|brief)\b"#
        case .titoloDomanda: #"\bdomand\w+\b|\bquestions?\b|\binterrogativ\w+"#
        case .titoloNumero: #"\bnumer[oi]\b|\bcifr[ae]\b|\bnumbers?\b"#
        case .titoloParola: #"\bparol[ae] chiave\b|\bkeywords?\b|\bfront.?load|\b(?:prime parole|first (?:few )?words)\b"#
        case .titoloSobrio: #"\bmaiuscol\w+|\ball.?caps\b|\bcapital letters\b"#
        case .titoloComePerche: #"["“«'](?:come|perche'?|how|why)["”»']|\b(?:inizi\w+|cominci\w+|start\w*|begin\w*)\b.{0,25}\b(?:come|perche'?|how|why)\b"#
        case .copertinaParole: #"\b(?:una|due|tre|quattro|cinque|\d|one|two|three|four|five)(?: ?(?:-|o|or|to|a) ?(?:due|tre|quattro|cinque|\d|two|three|four|five))? (?:parol[ae]|words?)\b|\b(?:poc(?:o|he)|meno|minimo) (?:testo|parole|scritte)\b|\b(?:less|minimal|little|fewer) (?:text|words)\b"#
        case .copertinaNumero: #"\bnumer[oi]\b|\bcifr[ae]\b|\bnumbers?\b"#
        case .frasiCorte: #"\bfras\w+.{0,25}\b(?:brev\w+|cort\w+|semplic\w+)\b|\b(?:brev\w+|cort\w+) fras\w+|\bshort(?:er)? sentences?\b|\b\d{1,2} parole\b.{0,20}\bfras"#
        case .esempio: #"\b(?:analogi\w+|paragon\w+|metafor\w+|esemp\w+ (?:concret\w+|di tutti i giorni|quotidian\w+|pratic\w+)|vita quotidiana|oggetti comuni|modellin\w+|analog(?:y|ies)|everyday (?:objects?|examples?|life)|metaphors?)\b"#
        case .domandaInizio: #"\b(?:inizi\w+|cominci\w+|apr\w+|part\w+|start\w*|open\w*|begin\w*)\b.{0,40}\b(?:domand\w+|question)\b|\b(?:domand\w+|question)\b.{0,30}\b(?:inizio|all'inizio|start|beginning)\b"#
        case .inOrdine: #"\bpasso (?:dopo|per|alla volta)\b|\bun (?:concetto|passo|passaggio|idea) alla volta\b|\bin ordine\b|\bstep.by.step\b|\bone (?:idea|step|concept) at a time\b|\bprima\b.{3,80}\bpoi\b"#
        case .paroleSemplici: #"\btermin\w+ (?:tecnic\w+|difficil\w+|complicat\w+)|\bgergo\b|\bjargon\b|\b(?:parole|linguaggio|language|words) (?:semplic\w+|chiar\w+|simple|plain)\b|\b(?:simple|plain) (?:words|language)\b|\btechnical terms\b"#
        case .capitoli: #"\bcapitol\w+|\bchapters?\b|\btimestamps?\b|\bminutagg\w+|\b0?0:00\b"#
        case .primaRiga: #"\b(?:prim[ae] (?:due |tre |2 |3 )?righ[ae]|primi \d+ caratteri|first (?:one or two |two |three |few |\d+ )?(?:lines?|sentences?|characters))\b"#
        case .hashtag: #"\bhashtags?\b"#
        case .musica, .aspetto: "^$"   // la scelta e' un nome: vedi `trovaScelta`
        }
    }
    private static let musiche: [(VideoMood, String)] = [
        (.calm, #"\b(?:calm\w+|rilass\w+|tranquill\w+|ambient|soft|relax\w+|lo.?fi)\b"#), (.mysterious, #"\b(?:mister\w+|mysterious|suspense)\b"#), (.tense, #"\b(?:tes[ao]|tension\w+|tense|thriller)\b"#),
        (.epic, #"\b(?:epic\w+|orchestral\w+|cinematic\w*|cinematografic\w+)\b"#), (.energetic, #"\b(?:energic\w+|energetic|upbeat|ritmat\w+|veloc\w+)\b"#), (.warm, #"\b(?:cald\w+|warm|acustic\w+|acoustic|dolc\w+)\b"#)]
    private static let aspetti: [(VideoLook, String)] = [
        (.documentary, #"\b(?:documentar\w+|natural light|luce naturale|realistic\w*)\b"#), (.cinematic, #"\b(?:cinematic\w*|cinematografic\w+|contrast\w+|teal)\b"#), (.pastel, #"\b(?:pastell\w*|soft colors?)\b"#),
        (.nature, #"\b(?:verd\w+|green|natura|earth tones?)\b"#), (.luxury, #"\b(?:elegant\w*|luss\w+|oro|gold\w*|luxury)\b"#), (.neon, #"\b(?:neon|vivid\w*|sgargiant\w+)\b"#), (.blueprint, #"\b(?:tecnic\w+|blueprint|schem[ai])\b"#)]

    private static func c(_ p: String, _ t: String) -> Bool { t.range(of: p, options: .regularExpression) != nil }
    private static let vieta = #"\b(?:non|mai|evit\w+|senza|niente|smett\w+|don't|do not|avoid|never|without|no)\b"#

    /// Le regole di cui parla una riga. "Evita i numeri nel titolo" non e' un invito a metterli: con un divieto davanti non si propone.
    static func trova(in riga: String, campo: CampoAbilita) -> [Leva] {
        let t = ScriptParser.fold(riga).replacingOccurrences(of: "\u{2019}", with: "'")
        if campo == .musica { return musiche.filter { c($0.1, t) && !negata($0.1, t) }.map { Leva(tipo: .musica, valore: $0.0.rawValue) } }
        if campo == .aspetto { return aspetti.filter { c($0.1, t) && !negata($0.1, t) }.map { Leva(tipo: .aspetto, valore: $0.0.rawValue) } }
        return tipi(campo).compactMap { k in
            let p = parole(k)
            guard c(p, t) else { return nil }
            // queste due si dicono proprio con un divieto: "evita le maiuscole", "niente gergo"
            if k == .titoloSobrio { return c(vieta, t) || c(#"\btropp\w+|\bpoch\w+|\bless\b"#, t) ? Leva(tipo: k) : nil }
            if k != .paroleSemplici, k != .copertinaParole, negata(p, t) { return nil }
            return Leva(tipo: k, n: limiti(k).map { numero(t, k) ?? $0.1 })
        }
    }
    /// Il divieto riguarda proprio quella cosa: sta poco prima, nella stessa frase.
    private static func negata(_ p: String, _ t: String) -> Bool {
        guard let r = t.range(of: p, options: .regularExpression) else { return false }
        let prima = String(t[..<r.lowerBound].suffix(28)).components(separatedBy: CharacterSet(charactersIn: ".;:")).last ?? ""
        return c(vieta, prima)
    }
    private static let lettere = ["una": 1, "due": 2, "tre": 3, "quattro": 4, "cinque": 5, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5]
    private static func numero(_ t: String, _ k: Tipo) -> Int? {
        guard let (dentro, _) = limiti(k) else { return nil }
        let unita: String
        switch k {
        case .titoloCorto: unita = #"(?:caratteri|battute|characters)"#
        case .copertinaParole, .frasiCorte: unita = #"(?:parol[ae]|words?)"#
        default: unita = "hashtags?"
        }
        guard let r = t.range(of: #"\b(?:\d{1,3}|una|due|tre|quattro|cinque|one|two|three|four|five)(?= (?:massimo |max |only )?"# + unita + ")", options: .regularExpression) else { return nil }
        let x = String(t[r]), n = Int(x) ?? lettere[x]
        return n.map { min(dentro.upperBound, max(dentro.lowerBound, $0)) }
    }
}

/// Una fonte letta per imparare.
struct FonteAbilita: Codable, Hashable { var titolo: String; var url: String; var sito: String }

struct Abilita: Codable, Identifiable, Hashable {
    enum Stato: String, Codable {
        case attiva, spenta
        /// Passi su un sito: li prova solo l'utente, e solo lui puo' dire se hanno funzionato.
        case daProvare
    }
    var id = UUID()
    var nome: String
    var campo: CampoAbilita
    /// Quando usarla: parole dell'argomento ("scienza", "eclissi"). Vuoto = sempre.
    var quando: [String] = []
    /// Le parole con cui l'hai chiesta.
    var richiesta: String
    var leve: [Leva] = []
    var consigli: [String] = []
    var fonti: [FonteAbilita] = []
    var nata = Date()
    var stato = Stato.attiva
    var riuscite = 0
    var fallite = 0
    var fallitaDiFila = 0
    /// Com'e' venuta la prova: quello che ha scritto.
    var prova = ""
    /// L'ultima volta che non ha funzionato, e perche'.
    var problema: String? = nil
    var spentaDaSola: Bool? = nil
    /// Il programmino del laboratorio (campo `.strumento`).
    var programma: UUID? = nil

    init(nome: String, campo: CampoAbilita, richiesta: String) { self.nome = nome; self.campo = campo; self.richiesta = richiesta }
    /// Quello che manca prende il valore di serie; una regola che questa versione non conosce si salta, il resto dell'abilita' resta.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        struct Forse: Decodable { var l: Leva?; init(from d: Decoder) throws { l = try? Leva(from: d) } }
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        nome = try c.decode(String.self, forKey: .nome)
        campo = try c.decode(CampoAbilita.self, forKey: .campo)
        richiesta = (try? c.decode(String.self, forKey: .richiesta)) ?? nome
        quando = (try? c.decode([String].self, forKey: .quando)) ?? []
        leve = ((try? c.decode([Forse].self, forKey: .leve)) ?? []).compactMap(\.l)
        consigli = (try? c.decode([String].self, forKey: .consigli)) ?? []
        fonti = (try? c.decode([FonteAbilita].self, forKey: .fonti)) ?? []
        nata = (try? c.decode(Date.self, forKey: .nata)) ?? Date()
        stato = (try? c.decode(Stato.self, forKey: .stato)) ?? .attiva
        riuscite = (try? c.decode(Int.self, forKey: .riuscite)) ?? 0
        fallite = (try? c.decode(Int.self, forKey: .fallite)) ?? 0
        fallitaDiFila = (try? c.decode(Int.self, forKey: .fallitaDiFila)) ?? 0
        prova = (try? c.decode(String.self, forKey: .prova)) ?? ""
        problema = try? c.decode(String.self, forKey: .problema)
        spentaDaSola = try? c.decode(Bool.self, forKey: .spentaDaSola)
        programma = try? c.decode(UUID.self, forKey: .programma)
    }

    /// "scienza, eclissi" scritto a mano nella pagina.
    static func argomenti(_ s: String) -> [String] {
        s.split(separator: ",").map { ScriptParser.fold($0.trimmingCharacters(in: .whitespaces)) }.filter { !$0.isEmpty }
    }

    func vale(per argomento: String) -> Bool {
        guard stato == .attiva, campo != .sito, campo != .strumento else { return false }
        if quando.isEmpty { return true }
        let w = ScriptParser.content(argomento)
        return quando.contains { q in w.contains { ScriptParser.sameWord(q, $0) } }
    }
    var quandoDetto: String { campo == .strumento ? "quando me lo chiedi (\"usa \(nome)\")" : quando.isEmpty ? "in tutti i video" : "nei video su " + quando.joined(separator: ", ") }

    /// Due volte di fila male e si spegne da sola; una volta bene azzera il conto.
    mutating func esito(_ ok: Bool, _ perche: String? = nil) {
        if ok { riuscite += 1; fallitaDiFila = 0; problema = nil; return }
        fallite += 1; fallitaDiFila += 1; problema = perche
        if fallitaDiFila >= 2 { stato = .spenta; spentaDaSola = true }
    }

    /// Cosa si dice al modello che scrive. Solo forma: i fatti restano quelli delle fonti del video.
    var guida: String {
        let r = leve.map(\.testo) + consigli
        return r.isEmpty ? "" : "\n\nCOME FARE (\(campo.nome.lowercased()), solo la forma, non sono fatti):\n" + r.map { "- \($0)" }.joined(separator: "\n")
    }
}

/// Una cosa che non si e' riusciti a imparare.
struct Mancanza: Codable, Identifiable, Hashable {
    var id = UUID()
    var richiesta: String
    /// Strumento, permesso, capacita' del modello.
    var manca: String
    var vicino: String
    var quando = Date()
}

// MARK: - I controlli, in codice

enum ControlloAbilita {
    /// Cosa non torna in questo testo rispetto alle regole; [] = tutto a posto.
    static func titolo(_ s: String, _ leve: [Leva], argomento: String, righe: [String]) -> [String] {
        let t = s.replacingOccurrences(of: #"\s*#\w+"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return leve.compactMap { l in
            switch l.tipo {
            case .titoloCorto: return t.count <= l.n ?? 60 ? nil : "ha \(t.count) caratteri, massimo \(l.n ?? 60)"
            case .titoloDomanda: return t.hasSuffix("?") ? nil : "deve essere una domanda e finire con ?"
            case .titoloNumero:
                // se il video non dice numeri non se ne inventa uno
                return t.contains(where: \.isNumber) || !righe.contains(where: { $0.contains(where: \.isNumber) }) ? nil : "deve avere un numero che c'e' nel testo"
            case .titoloParola:
                let primi = ScriptParser.words(t).prefix(6), a = ScriptParser.content(argomento)
                return a.isEmpty || primi.contains { p in a.contains { ScriptParser.sameWord($0, p) } } ? nil : "l'argomento (\(a.prefix(2).joined(separator: " "))) deve stare nelle prime parole"
            case .titoloSobrio: return ScriptParser.spoken(t).contains { $0.count > 4 && $0 == $0.uppercased() && $0.contains(where: \.isLetter) } ? "niente parole tutte maiuscole" : nil
            case .titoloComePerche: return ScriptParser.fold(t).range(of: #"^(?:come|perche)\b"#, options: .regularExpression) != nil ? nil : "deve cominciare con Come o Perche'"
            default: return nil
            }
        }
    }
    static func copertina(_ s: String, _ leve: [Leva]) -> [String] {
        leve.compactMap { l in
            guard l.tipo == .copertinaParole else { return nil }
            let k = ScriptParser.spoken(s).count
            return k <= l.n ?? 3 ? nil : "\"\(s)\" ha \(k) parole, massimo \(l.n ?? 3)"
        }
    }
    private static let paragone = #"\b(?:immagina\w*|pensa a|e' come|come (?:un|uno|una|quando|se)|proprio come|un po' come|somiglia a|grande quanto)\b"#
    static func spiegazione(_ righe: [String], _ leve: [Leva]) -> [String] {
        guard !righe.isEmpty else { return ["non c'e' il testo"] }
        let tutto = ScriptParser.fold(righe.joined(separator: " ")).replacingOccurrences(of: "\u{2019}", with: "'")
        return leve.compactMap { l in
            switch l.tipo {
            case .frasiCorte:
                let m = l.n ?? 14
                // una frase appena piu' lunga non rovina il parlato: conta che non sia l'abitudine
                let lunghe = righe.flatMap(ScriptParser.splitSentences).filter { ScriptParser.spoken($0).count > m }
                return lunghe.isEmpty || lunghe.count * 4 <= righe.count && lunghe.allSatisfy { ScriptParser.spoken($0).count <= m + 4 } ? nil : "frasi troppo lunghe, massimo \(m) parole"
            case .esempio: return tutto.range(of: paragone, options: .regularExpression) != nil ? nil : "manca un paragone con una cosa di tutti i giorni (\"e' come…\")"
            case .domandaInizio: return righe[0].contains("?") ? nil : "la prima frase deve essere una domanda"
            case .inOrdine: return Set(["prima", "poi", "infine", "alla fine", "dopo", "quando"].filter { tutto.range(of: "\\b\($0)\\b", options: .regularExpression) != nil }).count >= 2 ? nil : "manca l'ordine: prima…, poi…, infine…"
            case .paroleSemplici: return ScriptParser.words(righe.joined(separator: " ")).filter { $0.count > 14 }.isEmpty ? nil : "ci sono parole difficili"
            default: return nil
            }
        }
    }
    static func descrizione(_ p: VideoProject, _ leve: [Leva]) -> [String] {
        let corpo = p.descriptionWithoutChapters
        return leve.compactMap { l in
            switch l.tipo {
            case .capitoli: return Capitoli.problema(p.description, durata: p.totalDuration)
            case .primaRiga: return ScriptParser.overlap(p.topic, String(corpo.prefix(120))) ? nil : "l'argomento non e' nella prima riga"
            case .hashtag: return corpo.components(separatedBy: "#").count - 1 <= l.n ?? 3 ? nil : "piu' di \(l.n ?? 3) hashtag"
            default: return nil
            }
        }
    }
}

// MARK: - I capitoli, tutti in codice

/// "0:00 Titolo" nella descrizione, dai tempi veri della voce. YouTube li accetta se sono almeno 3, il primo a 0:00, ognuno di almeno
/// 10 secondi: i pezzi piu' corti si uniscono a quello prima. E' la stessa regola di RuleBook.withChapters (la guida di YouTube non e' stata riaperta).
enum Capitoli {
    static let minimo = 10.0
    enum Esito: Equatable { case fatti(String), no(String) }

    static func fai(_ p: VideoProject) -> Esito {
        guard p.format == .horizontal || p.isLong else { return .no("negli Short YouTube non mostra i capitoli: li metto nei video orizzontali e in quelli lunghi") }
        guard p.shots.contains(where: { $0.speech > 0 }) else { return .no("i minuti si sanno solo quando c'e' la voce: li metto appena il video e' fatto") }
        var pezzi: [(da: Double, nome: String)] = [], t = 0.0, prima: Int?
        for (i, s) in p.shots.enumerated() {
            let nome: String?
            if let c = s.chapter, let titoli = p.chapters, titoli.indices.contains(c) { nome = i == 0 || c != prima ? titoli[c] : nil }
            else { nome = s.title.isEmpty ? ScriptParser.keyPhrase(s.narration) : s.title }
            prima = s.chapter
            if let n = nome.map(pulisci), !n.isEmpty, pezzi.last.map({ t - $0.da >= minimo }) ?? true { pezzi.append((t, n)) }
            t += s.duration
        }
        // l'ultimo troppo corto si unisce a quello prima
        while let u = pezzi.last, pezzi.count > 1, t - u.da < minimo { pezzi.removeLast() }
        guard pezzi.count >= 3 else { return .no("il video e' troppo corto: servono almeno 3 capitoli da 10 secondi") }
        return .fatti(pezzi.map { String(format: "%d:%02d %@", Int($0.da) / 60, Int($0.da) % 60, $0.nome) }.joined(separator: "\n"))
    }
    private static func pulisci(_ s: String) -> String { String(s.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: CharacterSet(charactersIn: " .,;:!"))).prefix(60).description }

    /// Rilegge la descrizione come farebbe YouTube.
    static func problema(_ descrizione: String, durata: Double) -> String? {
        var tempi: [Double] = []
        for r in descrizione.components(separatedBy: "\n") {
            guard let m = r.range(of: #"^\d{1,2}:\d{2}(?::\d{2})? \S"#, options: .regularExpression) else { continue }
            tempi.append(r[m].dropLast(2).split(separator: ":").reduce(0.0) { $0 * 60 + (Double($1) ?? 0) })
        }
        if tempi.count < 3 { return "meno di 3 capitoli" }
        if tempi[0] != 0 { return "il primo capitolo non e' a 0:00" }
        // i minuti sono arrotondati al secondo
        for i in 1..<tempi.count where tempi[i] - tempi[i - 1] < minimo - 1 { return "un capitolo dura meno di 10 secondi" }
        return durata > 0 && durata - tempi.last! < minimo - 1 ? "l'ultimo capitolo dura meno di 10 secondi" : nil
    }
    static func metti(_ p: inout VideoProject) -> Esito {
        let e = fai(p)
        if case .fatti(let righe) = e { p.description = p.descriptionWithoutChapters + VideoProject.chaptersMarker + righe }
        return e
    }
}
