import Foundation

/// Di cosa parla un canale o un video, con la parola larga che usa chi cerca e la categoria di YouTube (videoCategories, uguali in tutti i paesi).
struct Famiglia: Equatable {
    var nome: String
    var radici: [String]
    /// La parola larga per hashtag e ricerche, lingua per lingua.
    var larga: [String: String]
    var categoria: String

    static let tutte: [Famiglia] = [
        .init(nome: "animali", radici: ["animal", "gatt", "cani", "cane", "pesci", "uccell", "insett", "polp", "squal", "delfin", "dinosaur", "wildlife", "mammif", "rettil"], larga: ["it": "animali", "en": "animals", "es": "animales", "fr": "animaux", "de": "tiere", "pt": "animais"], categoria: "15"),
        .init(nome: "spazio", radici: ["spazial", "spazio", "astronom", "pianet", "stell", "galass", "universo", "luna", "marte", "venere", "saturno", "space", "planet", "buchi neri", "buco nero"], larga: ["it": "spazio", "en": "space", "es": "espacio", "fr": "espace", "de": "weltraum", "pt": "espaço"], categoria: "28"),
        .init(nome: "tecnologia", radici: ["tecnolog", "intelligenza artificiale", "artificial intelligence", "computer", "telefon", "smartphone", "robot", "software", "algoritm", "chatbot", "technolog", "reti neurali", "internet"], larga: ["it": "tecnologia", "en": "technology", "es": "tecnologia", "fr": "technologie", "de": "technik", "pt": "tecnologia"], categoria: "28"),
        .init(nome: "storia", radici: ["storia", "storic", "antica roma", "roman", "medioev", "medieval", "guerra mondiale", "faraon", "egizi", "history", "imperator", "imperi"], larga: ["it": "storia", "en": "history", "es": "historia", "fr": "histoire", "de": "geschichte", "pt": "história"], categoria: "27"),
        .init(nome: "cucina", radici: ["ricett", "cucin", "dolci", "cibo", "cibi", "cooking", "recipe"], larga: ["it": "cucina", "en": "cooking", "es": "cocina", "fr": "cuisine", "de": "kochen", "pt": "culinaria"], categoria: "26"),
        .init(nome: "sport", radici: ["sport", "calciator", "pallone", "basket", "tennis", "olimpi", "allenament", "palestra", "football"], larga: ["it": "sport", "en": "sports", "es": "deportes", "fr": "sport", "de": "sport", "pt": "esportes"], categoria: "17"),
        .init(nome: "giochi", radici: ["videogioc", "videogiochi", "gaming", "gameplay"], larga: ["it": "videogiochi", "en": "gaming", "es": "videojuegos", "fr": "jeuxvideo", "de": "gaming", "pt": "jogos"], categoria: "20"),
        .init(nome: "soldi", radici: ["finanz", "econom", "risparmi", "invest", "borsa valori", "finance"], larga: ["it": "economia", "en": "finance", "es": "economia", "fr": "economie", "de": "finanzen", "pt": "economia"], categoria: "27"),
        .init(nome: "mente", radici: ["psicolog", "emozion", "psycholog"], larga: ["it": "psicologia", "en": "psychology", "es": "psicologia", "fr": "psychologie", "de": "psychologie", "pt": "psicologia"], categoria: "27"),
        .init(nome: "viaggi", radici: ["viagg", "turism", "travel"], larga: ["it": "viaggi", "en": "travel", "es": "viajes", "fr": "voyage", "de": "reisen", "pt": "viagens"], categoria: "19"),
        .init(nome: "natura", radici: ["natura", "piante", "alberi", "ocean", "vulcan", "terremot", "forest", "clima", "mare", "nature"], larga: ["it": "natura", "en": "nature", "es": "naturaleza", "fr": "nature", "de": "natur", "pt": "natureza"], categoria: "28"),
        .init(nome: "scienza", radici: ["scien", "fisica", "fisici", "chimic", "biolog", "matematic", "esperiment", "corpo umano", "cervell", "atom", "cellul", "wissenschaft"], larga: ["it": "scienza", "en": "science", "es": "ciencia", "fr": "science", "de": "wissenschaft", "pt": "ciencia"], categoria: "28"),
    ]
    /// Quante volte un testo parla di questa famiglia (inizio di parola, mai dentro a un'altra).
    func voti(_ testo: String) -> Int {
        let t = " " + ScriptParser.words(testo).joined(separator: " ") + " "
        return radici.reduce(0) { $0 + t.components(separatedBy: " " + $1).count - 1 }
    }
    static func di(_ testo: String) -> Famiglia? {
        let v = tutte.map { ($0, $0.voti(testo)) }.filter { $0.1 > 0 }
        guard let m = v.map(\.1).max() else { return nil }
        return v.first { $0.1 == m }?.0
    }
    /// Il video vince sul canale: argomento, titolo e testo; se non dicono niente, la nicchia.
    static func di(_ p: VideoProject, _ c: Channel) -> Famiglia? {
        let tema = [p.topic, p.topic, p.youtubeTitle].joined(separator: " . ")
        return di(tema) ?? di(p.shots.map(\.narration).joined(separator: " ")) ?? di(c.niche)
    }
    static func categoria(_ p: VideoProject, _ c: Channel) -> String { p.fiction == true ? "24" : di(p, c)?.categoria ?? "28" }
    static let nomiCategorie = ["15": "Animali", "17": "Sport", "19": "Viaggi", "20": "Giochi", "24": "Intrattenimento", "26": "Come si fa", "27": "Istruzione", "28": "Scienza e tecnologia"]
    func parola(_ lingua: String) -> String { larga[String(lingua.prefix(2)).lowercased()] ?? larga["en"]! }
}

/// Cosa cercare per capire la nicchia, anche di un canale nato oggi: solo le parole che dicono qualcosa.
enum Nicchia {
    private static let vuote: Set<String> = Set("""
    canale canali video videos shorts short youtube spiegata spiegato spiegati spiegate spiego spiegare semplice semplici semplicemente facile facili breve brevi corti corto lungo lunghi tono \
    simpatico simpatica pubblico giorno giorni settimana nuovo nuovi nuova nuove parla parlare parlano principianti bambini adulti fatto fatti fatta fatte funziona funzionano funzionamento bene chiaro chiari davvero vorrei voglio mio miei italiano italiani \
    contenuti argomenti spiegazione spiegazioni domande risposte cose tipo interessanti interessante belli belle channel about explained simple easy daily animazioni raccontata raccontate raccontati racconta
    """.split(whereSeparator: \.isWhitespace).map(String.init))
    /// Il primo pezzo della nicchia che vuol dire qualcosa, al massimo tre parole; poi le note del canale, poi il nome.
    static func parole(_ c: Channel) -> [String] {
        for testo in [c.niche, c.brief ?? "", c.title] {
            for pezzo in testo.components(separatedBy: CharacterSet(charactersIn: ":,;.(\n")) {
                let w = ScriptParser.content(pezzo).filter { !vuote.contains($0) && !$0.allSatisfy(\.isNumber) }
                if !w.isEmpty { return Array(w.prefix(3)) }
            }
        }
        return []
    }
    static func vuota(_ w: String) -> Bool { vuote.contains(w) }
    /// La parola con cui la nicchia si cerca. Due insieme solo se nel testo stanno attaccate: "animali marini" si', "curiosita' sugli animali" no.
    static func unita(_ c: Channel) -> String? {
        let w = parole(c)
        guard w.count > 1, w.prefix(2).joined().count <= 24, [c.niche, c.brief ?? "", c.title].contains(where: { let t = ScriptParser.words($0); return zip(t, t.dropFirst()).contains { $0 == w[0] && $1 == w[1] } }) else { return w.first }
        return w[0] + w[1]
    }
    /// Dalla ricerca precisa a quella larga. La seconda si usa solo se la prima trova poco.
    static func domande(_ c: Channel) -> [String] {
        let w = parole(c), larga = (Famiglia.di(c.niche) ?? Famiglia.di((c.brief ?? "") + " " + c.title))?.parola(c.language)
        let stretta = w.joined(separator: " ")
        let di_riserva = larga ?? (w.count > 1 ? w[0] : ["it": "curiosita", "es": "curiosidades", "fr": "curiosites", "de": "wissen", "pt": "curiosidades"][String(c.language.prefix(2)).lowercased()] ?? "facts")
        return [stretta, di_riserva].filter { !$0.isEmpty }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}

/// Cosa funziona adesso nella nicchia: conti sui video piu' visti, mai le loro frasi. Una voce conta solo se la usano almeno due canali diversi,
/// cosi' nomi, slogan e hashtag di qualcuno restano fuori.
struct StudioTendenze: Codable, Equatable {
    struct Voce: Codable, Equatable { var nome: String; var video: Int; var canali: Int; var alGiorno: Int }
    var cerca = ""
    var lingua = ""
    var quanti = 0
    var temi: [Voce] = []
    var forme: [Voce] = []
    var hashtag: [Voce] = []
    /// Parole chiave (tag) usate da piu' canali.
    var parole: [Voce] = []
    var titolo: Int? = nil
    var secondiShort: Int? = nil
    var secondiLunghi: Int? = nil
    /// Ora di uscita -> 0...1 (1 = l'ora piu' comune fra i piu' visti).
    var ore: [Int: Double] = [:]

    static let minimo = 6

    private static let modelliForme: [(String, String)] = [
        ("una domanda", #"\?"#), ("\"perche'\" all'inizio", #"^(?:ecco )?(?:perche|why|por que|pourquoi|warum)\b"#), ("\"come\" all'inizio", #"^(?:ecco )?(?:come|how|como|comment|wie)\b"#),
        ("un elenco (\"5 cose...\")", #"\b\d{1,2} (?:cose|modi|errori|motivi|trucchi|segreti|curiosita|consigli|fatti|animali|luoghi|things|ways|reasons|facts|cosas|formas|choses|dinge)\b|\btop \d+"#),
        ("un numero", #"\d"#), ("\"cosa succede\"", #"\b(?:cosa|che) (?:succede|accade|succederebbe)\b|\bwhat happens\b"#), ("un confronto", #"\b(?:vs|contro|versus|differenza|meglio)\b"#),
        ("un superlativo vero (\"il piu'...\")", #"\bpiu'? (?!di\b)\w+|\b(?:most|biggest|smallest|largest)\b"#),
    ]
    /// La forma del titolo, senza guardare le parole.
    static func forme(_ titolo: String) -> [String] {
        let t = ScriptParser.fold(ScriptParser.replace(#"\s*#[\p{L}\p{N}_]+"#, in: titolo, with: "")).trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{201C}\u{00AB}"))
        return modelliForme.filter { t.range(of: $0.1, options: .regularExpression) != nil }.map(\.0)
    }
    private static func mediana(_ v: [Double]) -> Double { v.isEmpty ? 0 : v.sorted()[v.count / 2] }
    static func unito(_ s: String) -> String { String(ScriptParser.fold(s).filter { $0.isLetter || $0.isNumber }) }
    static func hashtag(in s: String) -> [String] {
        var out: [String] = []
        for parola in s.split(whereSeparator: { $0.isWhitespace || $0 == "," }) {
            for pezzo in parola.components(separatedBy: "#").dropFirst() {
                let h = String(pezzo.prefix { $0.isLetter || $0.isNumber || $0 == "_" })
                if h.count >= 2, !h.allSatisfy(\.isNumber) { out.append(h) }
            }
        }
        return out
    }

    static func nellaLingua(_ x: YouTubeAPI.VideoVisto, _ lingua: String) -> Bool {
        let l = String(lingua.prefix(2)).lowercased()
        return (x.lingua ?? ScriptParser.language(x.titolo) ?? l) == l
    }
    static func fai(_ grezzi: [YouTubeAPI.VideoVisto], cerca: String, lingua: String, adesso: Date = Date(), calendario: Calendar = .current) -> StudioTendenze? {
        let l = String(lingua.prefix(2)).lowercased()
        var visti = Set<String>()
        let v = grezzi.filter { visti.insert($0.id).inserted && $0.viste > 0 && nellaLingua($0, l) }
        guard v.count >= minimo else { return nil }
        // il nome di un canale, anche attaccato (#nomecanale), non e' una parola di tutti
        let canali = Set(v.map { unito($0.canale) }.filter { $0.count >= 4 })
        func diQualcuno(_ k: String) -> Bool { canali.contains(k) || canali.contains { $0.count >= 5 && k.contains($0) || k.count >= 6 && $0.hasPrefix(k) } }
        var tabella: [String: (video: [Double], canali: Set<String>, nomi: [String: Int])] = [:]
        func classifica(_ estrai: (YouTubeAPI.VideoVisto) -> [String], chiave: (String) -> String, canaliMinimi: Int = 2) -> [Voce] {
            tabella = [:]
            for x in v {
                var fatti = Set<String>()
                for n in estrai(x) {
                    let k = chiave(n)
                    guard !k.isEmpty, fatti.insert(k).inserted else { continue }
                    var t = tabella[k] ?? ([], [], [:])
                    t.video.append(x.alGiorno(adesso)); t.canali.insert(x.canale); t.nomi[n, default: 0] += 1
                    tabella[k] = t
                }
            }
            let voci: [Voce] = tabella.values.filter { $0.canali.count >= canaliMinimi }.map { t -> Voce in
                // la scrittura piu' usata; a pari merito la prima in ordine alfabetico
                let nome: String = t.nomi.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }[0].key
                return Voce(nome: nome, video: t.video.count, canali: t.canali.count, alGiorno: Int(mediana(t.video)))
            }
            return voci.sorted { (a: Voce, b: Voce) -> Bool in
                let x: Double = Double(max(1, a.alGiorno)).squareRoot() * Double(a.canali), y: Double = Double(max(1, b.alGiorno)).squareRoot() * Double(b.canali)
                return x == y ? a.nome < b.nome : x > y
            }
        }
        var s = StudioTendenze(cerca: cerca, lingua: l, quanti: v.count)
        let nicchia = ScriptParser.content(cerca)
        func utile(_ w: String, _ x: YouTubeAPI.VideoVisto) -> Bool {
            w.count >= 4 && !w.allSatisfy(\.isNumber) && !Piano.generiche.contains(w) && !nicchia.contains { ScriptParser.sameWord($0, w) } && !unito(x.canale).contains(w)
        }
        let coppie = classifica({ x in
            let w = ScriptParser.words(ScriptParser.replace(#"#[\p{L}\p{N}_]+"#, in: x.titolo, with: " | "))
            return zip(w, w.dropFirst()).filter { utile($0.0, x) && utile($0.1, x) && !ScriptParser.stopWords.contains($0.0) && !ScriptParser.stopWords.contains($0.1) }.map { $0.0 + " " + $0.1 }
        }, chiave: { $0 })
        let singole = classifica({ x in ScriptParser.content(ScriptParser.replace(#"#[\p{L}\p{N}_]+"#, in: x.titolo, with: " ")).filter { utile($0, x) } }, chiave: { $0 })
            .filter { a in !coppie.contains { $0.nome.split(separator: " ").contains(Substring(a.nome)) && $0.video * 2 >= a.video } }
        s.temi = Array((coppie + singole).sorted { $0.canali == $1.canali ? $0.alGiorno > $1.alGiorno : $0.canali > $1.canali }.prefix(12))

        let base = mediana(v.map { $0.alGiorno(adesso) })
        // solo le forme che rendono piu' della meta' dei video guardati
        s.forme = classifica({ forme($0.titolo) }, chiave: { $0 }).filter { $0.video >= 3 && Double($0.alGiorno) > base }.sorted { $0.alGiorno > $1.alGiorno }
        s.hashtag = Array(classifica({ hashtag(in: $0.titolo + " " + $0.descrizione) }, chiave: unito).filter { let k = unito($0.nome); return !["shorts", "short", "youtubeshorts", "shortsvideo", "viral", "fyp", "perte", "foryou"].contains(k) && ($0.canali >= 4 || !diQualcuno(k)) && !Marche.contiene(k) }.prefix(40))
        s.parole = Array(classifica({ $0.tag.filter { (1...4).contains(ScriptParser.words($0).count) && $0.count >= 4 } }, chiave: { ScriptParser.words($0).joined(separator: " ") })
            .filter { ($0.canali >= 4 || !diQualcuno(unito($0.nome))) && !Marche.contiene(unito($0.nome)) }.prefix(40))

        let forti = v.sorted { $0.alGiorno(adesso) > $1.alGiorno(adesso) }.prefix(max(minimo, v.count / 2))
        s.titolo = Int(mediana(forti.map { Double(ScriptParser.replace(#"\s*#[\p{L}\p{N}_]+"#, in: $0.titolo, with: "").count) }))
        // sotto i 3 minuti = Short (cosi' li conta YouTube, se sono verticali: l'API non dice la forma)
        let corti = forti.compactMap(\.secondi).filter { $0 <= 180 }, lunghi = forti.compactMap(\.secondi).filter { $0 > 180 }
        if corti.count >= 3 { s.secondiShort = Int(mediana(corti.map(Double.init))) }
        if lunghi.count >= 3 { s.secondiLunghi = Int(mediana(lunghi.map(Double.init))) }
        var ore: [Int: Int] = [:]
        for x in forti { ore[calendario.component(.hour, from: x.uscito), default: 0] += 1 }
        if let m = ore.values.max(), forti.count >= 10, m >= 2 { s.ore = ore.mapValues { Double($0) / Double(m) } }
        return s
    }

    // MARK: per gli agenti (parole sole, mai titoli interi)

    var perStratega: String {
        var r: [String] = []
        if !temi.isEmpty { r.append("temi che tornano in piu' canali: " + temi.prefix(6).map(\.nome).joined(separator: ", ")) }
        if !forme.isEmpty { r.append("titoli che rendono di piu': " + forme.prefix(3).map(\.nome).joined(separator: ", ")) }
        return r.isEmpty ? "" : "\nStudio dei \(quanti) video piu' visti del mese nella nicchia: " + r.joined(separator: "; ") + ". Sono solo una direzione: argomento e parole devono essere nuovi e tuoi."
    }
    var perTitolo: String {
        var r: [String] = []
        if let f = forme.first { r.append("funziona bene \(f.nome)") }
        if let t = titolo { r.append("circa \(min(65, max(30, t))) caratteri") }
        return r.isEmpty ? "" : "\nNei titoli di questa nicchia adesso: " + r.joined(separator: ", ") + ". Solo se va bene per questo argomento e resta vero."
    }
    /// Per una pagina o la chat: righe brevi, in italiano semplice.
    var righe: [String] {
        var r = ["Ho guardato i \(quanti) video piu' visti del mese su \"\(cerca)\""]
        if !temi.isEmpty { r.append("Temi che tornano: " + temi.prefix(6).map(\.nome).joined(separator: ", ")) }
        if !forme.isEmpty { r.append("Titoli che rendono: " + forme.prefix(3).map(\.nome).joined(separator: ", ")) }
        if let titolo { r.append("Lunghezza dei titoli: circa \(titolo) caratteri") }
        if let secondiShort { r.append("Durata degli Short: circa \(secondiShort) secondi") }
        if let secondiLunghi { r.append("Durata dei video lunghi: circa \(max(1, secondiLunghi / 60)) minuti") }
        if !hashtag.isEmpty { r.append("Hashtag usati: " + hashtag.prefix(6).map { "#" + $0.nome }.joined(separator: " ")) }
        let o = ore.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(3).map { "\($0.key):00" }
        if !o.isEmpty { r.append("Escono spesso alle: " + o.joined(separator: ", ")) }
        return r
    }
}

/// Nomi di altri: mai come hashtag o parola chiave, anche se il video ne parla.
enum Marche {
    private static let nomi = ["tiktok", "instagram", "facebook", "netflix", "disney", "marvel", "youtube", "mrbeast", "geopop", "amazon", "apple", "iphone", "samsung", "google", "microsoft", "openai", "chatgpt", "gemini",
                               "tesla", "nike", "adidas", "cocacola", "mcdonald", "ferrari", "lego", "nintendo", "pokemon", "minecraft", "fortnite", "roblox", "playstation", "xbox", "spotify", "whatsapp", "natgeo", "nationalgeographic", "discovery", "pixar", "barbie", "ikea", "nutella"]
    static func contiene(_ k: String) -> Bool { nomi.contains { k == $0 || $0.count >= 5 && k.contains($0) } }
}

/// Gli hashtag di un video: parole che il video dice davvero, ordinate con lo studio; piu' uno della nicchia e uno largo.
enum HashtagMigliori {
    static let minimo = 3, massimo = 5

    /// Uguali anche al singolare e plurale ("cuore"/"cuori"), mai solo simili.
    private static func uguale(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let n = zip(a, b).prefix { $0.0 == $0.1 }.count
        return min(a.count, b.count) >= 4 && n >= min(a.count, b.count) - 1 && abs(a.count - b.count) <= 1
    }
    /// L'hashtag e' fatto solo di parole della fonte (anche attaccate: #buchineri, #cuoridelpolpo).
    static func dentro(_ tag: String, _ fonte: [String]) -> Bool {
        let t = Array(StudioTendenze.unito(tag)), f = Set(fonte)
        guard !t.isEmpty, t.count <= 40 else { return false }
        var ok: [Bool?] = [false] + Array(repeating: nil, count: t.count)     // nil = non ci si arriva; true = c'e' gia' una parola vera
        for fine in 1...t.count {
            for inizio in 0..<fine where ok[inizio] != nil {
                let w = String(t[inizio..<fine])
                if f.contains(w) || w.count >= 4 && f.contains(where: { uguale($0, w) }) { ok[fine] = true }
                else if ScriptParser.stopWords.contains(w), inizio > 0, fine < t.count, ok[fine] != true { ok[fine] = ok[inizio] }
            }
        }
        return ok[t.count] == true
    }

    /// Un tag scritto con gli spazi: "cuori del polpo" -> "cuoridelpolpo". Le paroline in mezzo restano, se no due parole lontane si attaccano a caso. nil = dentro c'e' una parola che da sola non dice niente.
    static func attaccato(_ tag: String) -> String? {
        let w = Array(ScriptParser.words(tag).drop { ScriptParser.stopWords.contains($0) }), piene = w.filter { !ScriptParser.stopWords.contains($0) }
        return piene.isEmpty || w.last.map(ScriptParser.stopWords.contains) == true || piene.contains(where: { verbi.contains($0) || Nicchia.vuota($0) }) ? nil : w.joined()
    }
    /// Verbi delle domande ("come si formano i fulmini"): nessuno li cerca come hashtag.
    private static let verbi = ["forma", "formano", "formato", "nasce", "nascono", "funziona", "funzionano", "succede", "succedono", "accade", "accadono", "esiste", "esistono", "diventa", "diventano", "serve", "servono", "spiega", "spiegano", "passaggi", "parole", "dentro", "viene", "vengono", "creano", "crea"]
    static func scegli(_ p: VideoProject, canale c: Channel, studio: StudioTendenze? = nil, massimo: Int = massimo) -> [String] {
        let copione = p.shots.map(\.narration).joined(separator: " "), testo = ScriptParser.content(copione), tema = ScriptParser.content(p.topic + " " + ScriptParser.replace(#"#\w+"#, in: p.youtubeTitle, with: ""))
        guard massimo > 0, !testo.isEmpty else { return [] }
        let detto = testo + tema.filter { t in testo.contains { ScriptParser.sameWord($0, t) } }
        let mioCanale = StudioTendenze.unito(c.title)
        var out: [String] = []
        func metti(_ x: String, larga: Bool = false) {
            let k = StudioTendenze.unito(x)
            guard k.count >= 3 || k == "ai", k.count <= 28, !["shorts", "short"].contains(k), k != mioCanale || dentro(k, detto), !Marche.contiene(k), larga || !Piano.generiche.contains(k), !out.contains(where: { uguale(StudioTendenze.unito($0), k) }) else { return }
            out.append(x.prefix(1) == "#" ? String(x.dropFirst()) : x)
        }
        func quante(_ w: String) -> Int { testo.filter { ScriptParser.sameWord($0, w) }.count }

        // 1. quelli di questo video: prima cio' che lo studio ha visto funzionare, poi le parole scelte dall'agente, poi l'argomento
        let nicchia = Nicchia.parole(c), famiglia = Famiglia.di(p, c), larga = famiglia?.parola(c.language)
        let deiVisti = (studio?.hashtag ?? []).map(\.nome).filter { dentro($0, detto) && $0.lowercased() != larga }
        let pezzi = p.description.components(separatedBy: VideoProject.chaptersMarker)
        let dellAgente = StudioTendenze.hashtag(in: pezzi[0]).filter { dentro($0, detto) && $0.lowercased() != larga }
        let daiTag = p.tags.filter { ScriptParser.words($0).count <= 3 && dentro($0, detto) }.compactMap(attaccato)
        var visti = Set<String>()
        let dallArgomento = tema.enumerated().filter { visti.insert($0.element).inserted && ($0.element.count >= 4 || $0.element == "ai") && !$0.element.contains(where: \.isNumber) && quante($0.element) > 0 && !verbi.contains($0.element) }
            .sorted { quante($0.element) == quante($1.element) ? $0.offset < $1.offset : quante($0.element) > quante($1.element) }.map(\.element)
        let suoi = max(1, massimo - 2)
        for x in deiVisti + dellAgente + daiTag + dallArgomento where out.count < suoi { metti(x) }
        let specifici = out

        // 2. uno di nicchia: solo se il video sta dentro alla nicchia del canale
        let famigliaCanale = Famiglia.di(c.niche)
        let vicine: Set = ["animali", "natura", "spazio", "scienza", "tecnologia", "mente"]
        let inTema = famigliaCanale == nil || famiglia == nil || famigliaCanale == famiglia || vicine.contains(famiglia!.nome) && vicine.contains(famigliaCanale!.nome)
            || nicchia.contains { n in detto.contains { ScriptParser.sameWord($0, n) } }
        if inTema, !nicchia.isEmpty {
            let k = (studio?.hashtag ?? []).map(\.nome).first { t in dentro(t, nicchia) } ?? Nicchia.unita(c)
            if let k, !verbi.contains(k) { metti(k) }
        }
        // 3. uno largo, dalla famiglia del video
        if let larga { metti(larga, larga: true) }
        // se sono pochi, altre parole dette piu' volte
        if out.count < min(minimo, massimo) {
            var gia = Set<String>()
            let ripetute = testo.filter { $0.count >= 5 && !$0.contains(where: \.isNumber) && gia.insert($0).inserted && quante($0) >= 2 && !verbi.contains($0) }.sorted { quante($0) == quante($1) ? $0 < $1 : quante($0) > quante($1) }
            for x in dallArgomento + ripetute where out.count < min(minimo, massimo) { metti(x) }
        }
        // sopra il titolo YouTube mostra i primi tre: due del video, poi nicchia e largo
        let comuni = out.filter { !specifici.contains($0) }
        let ordine: [String] = Array(specifici.prefix(2)) + comuni + Array(specifici.dropFirst(2))
        return ordine.prefix(massimo).map { $0.lowercased() }
    }

    /// Riscrive la riga degli hashtag: dopo testo e fonti, prima dei capitoli (al caricamento va in fondo a tutto).
    @discardableResult static func metti(_ p: inout VideoProject, canale c: Channel, studio: StudioTendenze? = nil, massimo: Int = massimo) -> [String] {
        let h = scegli(p, canale: c, studio: studio, massimo: massimo)
        guard !h.isEmpty else { return [] }
        let pezzi = p.description.components(separatedBy: VideoProject.chaptersMarker), coda = pezzi.count > 1 ? VideoProject.chaptersMarker + pezzi[1] : ""
        var righe = pezzi[0].components(separatedBy: "\n").map { ScriptParser.replace(#"(?:\s*#[\p{L}\p{N}_]+)+\s*$"#, in: $0, with: "") }
        while righe.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { righe.removeLast() }
        let fila = h.map { "#" + $0 }.joined(separator: " "), posto = TestiYouTube.massimoDescrizione - coda.utf8.count - TestiYouTube.spazioVoce - fila.utf8.count - 2
        var d = righe.joined(separator: "\n")
        while d.utf8.count > max(0, posto) { d.removeLast() }
        p.description = (d.isEmpty ? fila : d + "\n\n" + fila) + coda
        return h
    }
}
