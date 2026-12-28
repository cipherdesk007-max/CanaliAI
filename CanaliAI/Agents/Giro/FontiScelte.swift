import Foundation

// Le fonti di una domanda: il modello SCEGLIE, il codice COPIA. Il modello scrive solo parole da cercare e numeri di un elenco; tutto quello che arriva a chi scrive
// e' testo della pagina, a paragrafi interi e nell'ordine della pagina. Una risposta che non si legge non vale niente: mai un fatto preso da quello che dice il modello.
// Se il modello non c'e' o non risponde come si deve, restano le regole di prima (FontiMotivo.swift).

/// Quello che il modello legge e risponde quando sceglie. Chiamate corte: poche parole, o solo numeri.
enum MetodoFonti {
    static let ricerca = ParametriAI(tetto: 110, temperatura: 0)
    static let spiega = ParametriAI(tetto: 170, temperatura: 0)
    static let ancora = ParametriAI(tetto: 110, temperatura: 0.6, topP: 0.8, topK: 20)
    static let scelta = ParametriAI(tetto: 14, temperatura: 0)
    static let system = "Aiuti a trovare la pagina di enciclopedia che spiega una cosa. Non rispondi alla domanda. Segui il formato chiesto, senza altro testo."

    static func cerca(_ domanda: String, lette: [String] = []) -> String {
        """
        Domanda: \(domanda)
        \(lette.isEmpty ? "" : "\nQueste voci non rispondono, cercane altre: \(lette.prefix(8).joined(separator: "; "))\n")
        Quale fenomeno, processo o proprietà lo spiega? Scrivi i titoli delle voci di enciclopedia dove si trova la spiegazione: prima il nome esatto del fenomeno, poi la cosa di cui si parla.
        Rispondi con queste quattro righe:
        VOCI: tre o quattro titoli in italiano, separati da ;
        CERCA: da due a quattro parole in italiano
        TITLES: tre o quattro titoli in inglese, separati da ;
        SEARCH: da due a quattro parole in inglese
        """
    }
    /// Il secondo giro: la pagina della cosa non risponde, si cerca il meccanismo che c'e' dietro. L'ipotesi del modello serve solo a trovare parole da cercare: a chi scrive non arriva mai.
    static func meccanismo(_ domanda: String, lette: [String] = []) -> String {
        """
        Domanda: \(domanda)
        \(lette.isEmpty ? "" : "\nQueste voci non rispondono, cercane altre: \(lette.prefix(8).joined(separator: "; "))\n")
        Spesso la spiegazione non sta nella pagina della cosa, ma in quella della funzione, del comportamento o del meccanismo che c'è dietro, con parole diverse da quelle della domanda.
        Esempio: "Perché le lucertole stanno ferme al sole?" si trova in Eterotermia e Termoregolazione, cercando "lucertola calore temperatura corporea".
        Rispondi con queste righe:
        IPOTESI: a che cosa serve o che cosa lo provoca, in massimo dodici parole
        VOCI: tre o quattro titoli in italiano, separati da ; prima il meccanismo
        CERCA: la cosa della domanda e due o tre parole dell'ipotesi
        CERCA2: solo parole del meccanismo, da due a quattro
        TITLES: tre o quattro titoli in inglese, separati da ;
        SEARCH: da tre a cinque parole in inglese, la cosa e il meccanismo
        """
    }
    static func voci(_ domanda: String, _ elenco: [String], web: Bool = false) -> String {
        """
        Domanda: \(domanda)

        \(web ? "Pagine trovate, col sito" : "Voci di enciclopedia"):
        \(MetodoFrasi.numerate(elenco))

        In quali \(web ? "pagine" : "voci") c'è di sicuro la spiegazione? Scegli quelle sul fenomeno o sulla cosa in generale, non quelle su un caso solo, un luogo, un'opera o un'altra cosa con un nome simile.
        Scrivi da uno a tre numeri, prima il più utile, separati da virgola. Se nessuna va bene scrivi 0.
        """
    }
    static func paragrafi(_ domanda: String, _ elenco: [String]) -> String {
        """
        Domanda: \(domanda)

        Paragrafi:
        \(MetodoFrasi.numerate(elenco))

        Quali paragrafi spiegano la causa o il meccanismo, cioè rispondono proprio a questa domanda? Un paragrafo che parla dell'argomento ma non spiega questo non va bene.
        Scrivi da uno a quattro numeri, prima quello che risponde meglio, separati da virgola. Se nessuno risponde scrivi 0.
        """
    }
    /// L'ultima domanda, sulle frasi che riceverebbe chi scrive: qual e' quella che da' il motivo? Scegliere fra tanti paragrafi spinge a prenderne comunque uno.
    static func conferma(_ domanda: String, _ frasi: [String]) -> String {
        """
        Domanda: \(domanda)

        Frasi:
        \(MetodoFrasi.numerate(frasi))

        C'è una frase che dà la risposta, cioè dice proprio la causa o il meccanismo di quello che si chiede? Scrivi solo il suo numero. Se nessuna lo dice scrivi 0.
        """
    }
    /// La controprova: un numero lo trova quasi sempre, anche in una pagina vicina che non risponde. Qui deve dire si' o no.
    static func basta(_ domanda: String, _ frasi: [String]) -> String {
        """
        Domanda: \(domanda)

        Testo:
        \(frasi.joined(separator: "\n"))

        Chi legge solo questo testo sa rispondere alla domanda? Rispondi SÌ se nel testo c'è la causa o il meccanismo di quello che si chiede, anche spiegato in più frasi. Rispondi NO se il testo parla dell'argomento ma non dice perché, o se spiega un'altra cosa.
        Rispondi con una parola sola: SÌ oppure NO.
        """
    }
}

enum FontiScelte {
    struct Voce: Hashable, Sendable { var titolo: String, lingua: String, inizio: String, web: PaginaWeb? = nil
        var riga: String { "\(titolo)\(web.map { " (\($0.sito))" } ?? ""): \(inizio)" }
        /// Il nome da dire al modello quando deve cercarne altre: "Ortica", non "Ortica, Enciclopedia dei ragazzi (Treccani)", che poi lui ricopia.
        var semplice: String { web == nil ? titolo : titolo.components(separatedBy: ", ")[0] }
        var chiave: String { web?.url.absoluteString ?? lingua + titolo } }
    /// Un capoverso della pagina, gia' diviso in frasi. `posto`: il suo numero nella pagina.
    struct Paragrafo: Hashable, Sendable { var voce: String, url: String, lingua: String, capitolo: String, posto: Int, frasi: [String], utente = false, da: Provenienza? = nil, grado = Siti.Grado.enciclopedie
        var testo: String { frasi.joined(separator: " ") }
        var riga: String { "(\(voce)\(capitolo.isEmpty ? "" : ", \(capitolo)")) \(FontiScelte.assaggio(frasi, FontiScelte.mostrati))" }
        /// Il titolo del capitolo dice che li' si spiega.
        var capitoloCheSpiega: Bool { ScriptParser.fold(capitolo).range(of: #"\b(?:caus[ae]|origin[ei]|formazion\w+|genesi|spiegazion\w+|meccanism\w+|funzionament\w+|principi\w*|fisiologi\w+|perche|processo|ipotesi|teori[ae]|interpretazion\w+|causes|hypothes[ei]s|theor(?:y|ies)|formation|explanation|mechanism|physiology|how|why|principle\w*|function)\b"#, options: .regularExpression) != nil } }
    enum Esito: Sendable {
        /// Paragrafi interi, frase per frase.
        case trovate([Grounding.Fact])
        /// Letto e cercato due volte: nessun paragrafo risponde.
        case nessuna(lette: [String])
        /// Il modello o la rete non hanno risposto: valgono le regole di prima.
        case nonRiuscita(String)
    }
    typealias Dillo = @Sendable (String) async -> Void

    /// Paragrafi e caratteri mostrati al modello che sceglie, frasi e caratteri dati a chi scrive: il contesto sul telefono resta corto.
    static let vociMostrate = 14, paragrafiMostrati = 14, mostrati = 330, frasiMassime = MetodoFrasi.frasiScelte, caratteriMassimi = 2600
    static let massimoRichieste = 34
    /// Tenute da parte per la frase che conferma la premessa: una ricerca e due pagine.
    static let perPremessa = 3
    /// Domande al modello, tutte insieme: di solito da cinque a otto. Finite queste si dice che non si e' trovato.
    /// Erano 24: una domanda senza risposta costava piu' di uno Short finito.
    static let massimoChiamate = 16
    /// Giri su Wikipedia: con le parole della domanda, col meccanismo che c'e' dietro, e un'altra volta con parole diverse.
    static let giri = 3

    /// Domande che hanno una spiegazione. Le notizie restano al giro di prima: l'enciclopedia arriva tardi.
    static func adatta(_ domanda: String) -> Bool { (SceltaFatti.chiedeIlMotivo(domanda) || domanda.hasSuffix("?")
        || ScriptParser.fold(domanda).range(of: #"^(?:come|cos'e|che cos'e|cosa|che cosa|chi|quando|dove|quant[oaie]|qual[ei]?)\b"#, options: .regularExpression) != nil) && !Fiducia.eAttuale(domanda, adesso: Date()) }

    // MARK: quello che risponde il modello

    struct Ricerca: Hashable, Sendable { var voci: [String] = [], cerca = "", cerca2 = "", titles: [String] = [], search = ""
        var vuota: Bool { voci.isEmpty && cerca.isEmpty } }
    static func ricerca(_ raw: String) -> Ricerca {
        var r = Ricerca()
        func titoli(_ s: String) -> [String] {
            s.split(whereSeparator: { ";,|".contains($0) }).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .\"«»*[]")) }.filter { (2...60).contains($0.count) }
                .map { $0.prefix(1).uppercased() + $0.dropFirst() }.reduce(into: []) { if !$0.contains($1), $0.count < 4 { $0.append($1) } }
        }
        // "deserto freddo notte; calore specifico; irradianza": tutte insieme non stanno in nessuna pagina, vale il primo gruppo di almeno due parole
        func parole(_ s: String) -> String {
            let g = s.split(separator: ";").map { ScriptParser.words(String($0)) }
            return (g.first { $0.count >= 2 } ?? g.flatMap { $0 }).prefix(6).joined(separator: " ")
        }
        for l in LettoreFatti.righe(raw) {
            guard let i = l.firstIndex(of: ":") else { continue }
            let v = String(l[l.index(after: i)...])
            switch l[..<i].trimmingCharacters(in: .whitespaces).uppercased() {
            case "VOCI": r.voci = titoli(v)
            case "CERCA": r.cerca = parole(v)
            case "CERCA2": r.cerca2 = parole(v)
            case "TITLES": r.titles = titoli(v)
            case "SEARCH": r.search = parole(v)
            default: break
            }
        }
        return r
    }
    /// Solo numeri dell'elenco, nell'ordine dato. [] = nessuno (0). nil = risposta che non si legge.
    static func numeri(_ raw: String, fra n: Int, massimo: Int) -> [Int]? {
        let s = ScriptParser.stripNoise(raw), x = s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        if x.first == 0 { return [] }
        let buoni = x.filter { (1...max(1, n)).contains($0) }.reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }
        // "nessuno" detto a parole
        if x.isEmpty { return ScriptParser.fold(s).range(of: #"\bnessun"#, options: .regularExpression) != nil ? [] : nil }
        return buoni.isEmpty ? nil : Array(buoni.prefix(massimo))
    }

    // MARK: le voci

    /// La cosa di cui si parla, come la chiamerebbe il titolo di una voce: "diamanti" → Diamante. Una forma che non esiste non torna indietro e non costa niente.
    static func soggetti(_ domanda: String) -> [String] {
        var out: [String] = []
        for w in Grounding.keywords(domanda).prefix(4) where w.count >= 3 {
            var f: [String] = []
            for (a, b) in [("chi", ["co"]), ("ghi", ["go"]), ("che", ["ca"]), ("ghe", ["ga"]), ("i", ["e", "o", "io"]), ("e", ["a"])] where f.isEmpty && w.hasSuffix(a) { f = b.map { w.dropLast(a.count) + $0 } }
            for x in f + [w] { let t = x.prefix(1).uppercased() + x.dropFirst(); if !out.contains(t) { out.append(t) } }
        }
        return out
    }

    private struct Risp: Decodable {
        struct Q: Decodable { let pages: [P]? }
        struct P: Decodable { let title: String; let ns: Int?; let index: Int?; let missing: Bool?; let extract: String?; let fullurl: String?; let pageprops: [String: String]?; let description: String? }
        let query: Q?
    }
    static func leggiVoci(_ d: Data, lingua: String) -> [Voce] {
        ((try? JSONDecoder().decode(Risp.self, from: d))?.query?.pages ?? []).sorted { ($0.index ?? 0) < ($1.index ?? 0) }.compactMap { p in
            guard p.ns ?? 0 == 0, p.missing != true, p.pageprops?["disambiguation"] == nil, let e = p.extract, e.count > 30 else { return nil }
            let inizio = e.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return scarta(p.title, inizio + " " + (p.description ?? "")) ? nil : Voce(titolo: p.title, lingua: lingua, inizio: corto(inizio, 170))
        }
    }
    /// Una ricerca che dice anche dove ha trovato le parole.
    static func trovateCon(_ d: Data) -> [(titolo: String, pezzo: String)] {
        struct R: Decodable { struct Q: Decodable { struct S: Decodable { let title: String; let snippet: String? }; let search: [S]? }; let query: Q? }
        return ((try? JSONDecoder().decode(R.self, from: d))?.query?.search ?? []).map { ($0.title, ($0.snippet ?? "").replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)) }
    }
    /// Un caso solo, un'opera, una persona, un posto, un elenco: raccontano quello, non spiegano la cosa in generale.
    static func scarta(_ titolo: String, _ inizio: String) -> Bool {
        let t = ScriptParser.fold(titolo), i = ScriptParser.fold(inizio)
        func c(_ s: String, _ p: String) -> Bool { s.range(of: p, options: .regularExpression) != nil }
        if c(t, #"^(?:lista|elenco|cronologia|storia|glossario|(?:episodi|puntate|personaggi|stagioni) d(?:i|el|ella|ell|ei)|list|timeline|history|glossary|outline)\b"#) { return true }
        if c(t, #"\((?:film|album|singolo|brano|romanzo|serie|gruppo|programma|videogioco|personaggio|nome|cognome|prenome|disambigua|novel|song|band|tv series|video game|disambiguation)\b[^)]*\)$"#) || c(i, #"\b(?:puo riferirsi a|puo indicare|may refer to|may also refer to)\b"#) { return true }
        if c(t, #"^(?:volo|incidente|disastro|collisione|attentato|naufragio|battaglia|strage|esplosione|incendio|terremoto|alluvione|eruzione|uragano|tempesta|flight|battle)\b"#), c(titolo.dropFirst().description, #"\s\p{Lu}|\d"#) { return true }
        if c(titolo, #"\b(?:1[0-9]|20)\d\d\b"#) { return true }
        // "(Torino, 9 agosto 1776 – ...) e' stato un chimico"
        if c(i, #"^[^.]{0,60}\([^)]*\b1?\d{3}\b[^)]*\)[, ]*(?:e|e'|fu|e stat[oa]|was|is) (?:un|una|a|an)\b"#), titolo.split(separator: " ").count >= 2, titolo.split(separator: " ").allSatisfy({ $0.first?.isUppercase == true }) { return true }
        return c(i, #"^[^.]{0,120}?\b(?:e|e'|sono|fu|e stat[oa]|is|was|are|were) (?:un['’]?|una|uno|il|la|l['’]|a|an|the)? ?(?:\S+ ){0,3}?(?:film|romanzo|album|singolo|brano musicale|canzone|videogioco|fumetto|manga|anime|serie televisiva|serie animata|serie tv|cartone animato|dipinto|gruppo musicale|squadra|societa calcistica|comune (?:italiano|francese|spagnolo|tedesco|sparso)|frazione|asteroide|cratere|incidente aereo|attrice|attore|cantante|calciatore|politico|novel|song|band|television series|video game|footballer|municipality|village|commune|asteroid)\b"#)
    }
    /// Un paragrafo lungo si mostra con le frasi che spiegano, non solo con l'inizio: chi sceglie deve vedere il motivo, se c'e'.
    static func assaggio(_ frasi: [String], _ n: Int) -> String {
        guard frasi.reduce(0, { $0 + $1.count + 1 }) > n, frasi.count > 1 else { return corto(frasi.joined(separator: " "), n) }
        var presi: Set<Int> = [], c = 0
        for i in frasi.indices.sorted(by: { (SceltaFatti.diceIlMotivo(frasi[$0]) ? 0 : 1, $0) < (SceltaFatti.diceIlMotivo(frasi[$1]) ? 0 : 1, $1) }) where presi.isEmpty || c + frasi[i].count <= n { presi.insert(i); c += frasi[i].count + 1 }
        return corto(presi.sorted().map { frasi[$0] }.joined(separator: " "), n)
    }
    static func corto(_ s: String, _ n: Int) -> String {
        guard s.count > n else { return s }
        return s.prefix(n).split(separator: " ").dropLast().joined(separator: " ") + "..."
    }

    /// Verbi e parole che dicono solo "succede", non di che cosa si parla.
    private static let generiche: Set<String> = ["fanno", "facciamo", "forma", "formano", "forme", "viene", "vengono", "avviene", "avvengono", "succede", "diventa", "diventano", "bisogno", "causa", "cause", "motivo", "how", "why", "what", "does", "form", "forms", "formed", "formation", "make", "makes", "work", "works", "causes", "reason", "process", "explanation", "mechanism", "have", "need"]
    /// La pagina intera nomina almeno meta' delle parole di quello che si cerca. "Osmosi" non parla mai di dita che si raggrinziscono: che sia la causa lo direbbe solo il modello, non la fonte.
    static func parlaDi(_ parole: [String], _ testo: String) -> Bool {
        let k = parole.filter { !generiche.contains($0) }.reduce(into: [String]()) { a, x in if !a.contains(where: { ScriptParser.sameWord($0, x) }) { a.append(x) } }
        guard !k.isEmpty else { return true }
        let t = Set(ScriptParser.content(testo))
        return k.filter { x in t.contains { ScriptParser.sameWord(x, $0) } }.count * 2 >= k.count
    }

    // MARK: i paragrafi

    private static let inutili: Set<String> = ["note", "bibliografia", "voci correlate", "altri progetti", "collegamenti esterni", "riferimenti", "fonti", "esplicative", "bibliografiche", "nella cultura di massa", "nella cultura", "nei media", "galleria d'immagini", "etimologia", "notes", "references", "see also", "external links", "further reading", "bibliography", "sources", "in popular culture", "etymology", "gallery"]
    /// La pagina intera a capoversi. I corti si uniscono al seguente dello stesso capitolo, i lunghissimi si dividono fra una frase e l'altra.
    static func paragrafi(_ testo: String, voce: String, url: String, lingua: String) -> [Paragrafo] {
        var out: [Paragrafo] = [], capitolo = "", salta = false, corpo: [String] = []
        func chiudi() {
            var insieme: [String] = []
            func metti() { if insieme.joined().count >= 60 { out.append(.init(voce: Grounding.cleanTitle(voce), url: url, lingua: lingua, capitolo: capitolo, posto: out.count, frasi: insieme)) }; insieme = [] }
            for r in Grounding.conElenchi(corpo) {
                let f = Grounding.frasiIntere(r)
                if insieme.joined().count >= 220 || insieme.joined().count + f.joined().count > 900 { metti() }
                for x in f { if insieme.joined().count + x.count > 900 { metti() }; insieme.append(x) }
            }
            metti(); corpo = []
        }
        for r in Fiducia.pulisci(testo).testo.split(whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }) where !r.isEmpty {
            guard r.hasPrefix("="), r.hasSuffix("=") else { if !salta { corpo.append(r) }; continue }
            chiudi()
            capitolo = r.trimmingCharacters(in: CharacterSet(charactersIn: "= ")); salta = inutili.contains(capitolo.lowercased())
        }
        chiudi()
        return Array(out.prefix(160))
    }
    /// Il codice toglie solo i paragrafi che non c'entrano per niente, perche' il modello ne legga pochi: chi risponde lo dice lui.
    static func daMostrare(_ p: [Paragrafo], domanda: String, ricerca r: Ricerca, massimo: Int = paragrafiMostrati) -> [Paragrafo] {
        guard p.count > massimo else { return p }
        func radici(_ s: String) -> Set<String> { Set(ScriptParser.content(s)) }
        let mie = radici(Grounding.keywords(domanda).joined(separator: " ")), sue = radici((r.voci + [r.cerca, r.cerca2] + (p.contains { $0.lingua == "en" } ? r.titles + [r.search] : [])).joined(separator: " ")).subtracting(mie)
        // una parola che sta in tutti i paragrafi ("aereo" nella voce Aeroplano) non ne distingue nessuno
        let parole = p.map { ScriptParser.content($0.testo + " " + $0.capitolo) }
        func pesi(_ k: Set<String>) -> [(String, Double)] { k.map { x in let n = parole.filter { w in w.contains { ScriptParser.sameWord(x, $0) } }.count; return (x, n == 0 ? 0 : min(1.6, log2(Double(p.count) / Double(n)) * 0.5)) } }
        let pm = pesi(mie), ps = pesi(sue)
        func c_e(_ k: [(String, Double)], _ w: [String]) -> Double { k.reduce(0) { t, x in t + (x.1 > 0 && w.contains { ScriptParser.sameWord(x.0, $0) } ? x.1 : 0) } }
        var pagine: [String] = []
        for x in p where !pagine.contains(x.url) { pagine.append(x.url) }
        let voti = p.indices.map { i -> Double in
            let x = p[i], motivi = x.frasi.filter { SceltaFatti.diceIlMotivo($0) }.count
            var v = c_e(pm, parole[i]) * 1.2 + min(2.5, c_e(ps, parole[i])) + min(2, Double(motivi)) * 0.8 + (x.capitoloCheSpiega ? 1.2 : 0) - 0.3 * Double(pagine.firstIndex(of: x.url) ?? 0)
            if x.posto == 0 { v += 1.5 } else if x.posto < 3 { v += 0.5 }
            if SceltaFatti.parlaDiStoria(x.testo) { v -= 1.2 }
            // il primo del capitolo presenta la cosa; "Un'altra", "Secondo loro", "Inoltre" la danno per gia' detta
            if x.posto > 0, i > 0, p[i - 1].capitolo != x.capitolo { v += 0.6 }
            if x.frasi[0].range(of: #"^(?:Un['’]altr|Altr[ie]\b|Secondo (?:lor|quest|costor)|Inoltre|Peraltro|Another|Other\b|Moreover|Furthermore)"#, options: .regularExpression) != nil { v -= 1 }
            if x.utente { v += 1 }
            return v
        }
        // ogni pagina scelta ha almeno qualche paragrafo: la prima di solito e' la piu' lunga e li prenderebbe tutti
        let ordine = p.indices.sorted { voti[$0] != voti[$1] ? voti[$0] > voti[$1] : $0 < $1 }, tetto = pagine.count == 1 ? massimo : massimo * 6 / 10
        var presi: [Int] = [], per: [String: Int] = [:]
        for giro in 0..<2 { for i in ordine where presi.count < massimo && !presi.contains(i) && (giro == 1 || per[p[i].url, default: 0] < tetto) { presi.append(i); per[p[i].url, default: 0] += 1 } }
        return presi.sorted().map { p[$0] }
    }
    /// I paragrafi scelti, interi, per chi scrive: prima si tengono i piu' utili, poi si rimettono nell'ordine della pagina. Pochi? Si aggiunge quello accanto.
    static func perChiScrive(_ scelti: [Paragrafo], _ tutti: [Paragrafo]) -> [Paragrafo] {
        var presi: [Paragrafo] = []
        func frasi() -> Int { presi.reduce(0) { $0 + $1.frasi.count } }
        func entra(_ x: Paragrafo) -> Bool { !presi.contains(x) && frasi() + x.frasi.count <= frasiMassime && presi.reduce(0, { $0 + $1.testo.count }) + x.testo.count <= caratteriMassimi }
        for x in scelti where entra(x) { presi.append(x) }
        // l'inizio della voce dice che cos'e' la cosa: senza, chi scrive comincia da meta' del discorso
        if let x = scelti.first, let y = tutti.first(where: { $0.url == x.url && $0.posto == 0 }), frasi() + y.frasi.count <= 12, entra(y) { presi.append(y) }
        for x in scelti where frasi() < 7 {
            for d in [1, -1] { if frasi() < 7, let y = tutti.first(where: { $0.url == x.url && $0.posto == x.posto + d && (d == -1 || $0.capitolo == x.capitolo) }), entra(y) { presi.append(y) } }
        }
        let pagine = scelti.map(\.url)
        return presi.sorted { a, b in a.url == b.url ? a.posto < b.posto : (pagine.firstIndex(of: a.url) ?? 0) < (pagine.firstIndex(of: b.url) ?? 0) }
    }
    static func fatti(_ p: [Paragrafo]) -> [Grounding.Fact] {
        var n = -1, prima = "", i = 0
        return p.flatMap { x -> [Grounding.Fact] in
            if x.url != prima { n += 1; prima = x.url; i = 0 }
            let da = x.da ?? Provenienza(sito: x.utente ? URL(string: x.url)?.host ?? "la tua pagina" : "Wikipedia", host: URL(string: x.url)?.host ?? "", tipo: x.utente ? .utente : .enciclopedia, punti: 78, lingua: x.lingua, libera: !x.utente)
            return x.frasi.map { f in defer { i += 1 }; return .init(title: x.voce, text: f, article: n, index: i, url: x.url, da: da, pertinente: true) }
        }
    }
    /// Le pagine e i testi che hai mandato tu: si guardano per primi.
    static func tuoi(testo: String, titolo: String, url: String) -> [Paragrafo] {
        let l = ScriptParser.language(String(testo.prefix(1500))) == "en" ? "en" : "it"
        // un testo incollato puo' non avere il punto in fondo alle righe: si legge tutto di seguito
        let p = paragrafi(testo, voce: titolo, url: url, lingua: l), q = p.isEmpty ? paragrafi(testo.split(whereSeparator: \.isNewline).joined(separator: " ") + ".", voce: titolo, url: url, lingua: l) : p
        return q.map { var x = $0; x.utente = true; return x }
    }
    // MARK: tutto il giro

    /// Quando si guardano gli altri siti. `dopo`: solo se Wikipedia, italiana e inglese, non da' niente che regga. `subito`: l'hai chiesto tu ("cerca sul web").
    enum QuandoWeb: Sendable { case dopo, subito }
    /// `web`: le pagine degli altri siti (CandidatiWeb.swift); nil = solo Wikipedia. L'italiano per primo; l'inglese solo se in italiano nessun paragrafo risponde. I siti che hai scelto tu si guardano insieme a Wikipedia, gli altri dopo.
    /// Tre giri su Wikipedia, poi gli altri siti; ci si ferma appena un paragrafo risponde, o a `massimoChiamate`.
    static func cerca(_ domanda: String, tuoi: [Paragrafo] = [], rete: ReteFonti = .shared, web: CandidatiWeb? = nil, quando: QuandoWeb = .dopo, dillo: Dillo = { _ in }, chiedi domandaAI: @escaping Giro.Chiedi) async throws -> Esito {
        var chiamate = 0, letti: [Paragrafo] = []
        // finite le chiamate vale "nessuna": la risposta a ogni scelta e' 0, e una ricerca vuota
        func chiedi(_ a: String, _ s: String, _ p: String, _ c: ParametriAI) async throws -> String {
            guard chiamate < massimoChiamate else { return "0" }
            chiamate += 1
            return try await domandaAI(a, s, p, c)
        }
        var richieste = 0, viste: Set<String> = [], lette: [String] = [], dette: [String] = [], risposte = 0, voci = 0
        func api(_ lingua: String, _ x: [String: String], inPiu: Int = 0) async -> Data? {
            guard richieste < massimoRichieste + inPiu, !Task.isCancelled else { return nil }
            richieste += 1
            return await Grounding.query(lingua, x, rete: rete)
        }
        var prima = Ricerca(), ora = Ricerca(), dietro = Ricerca()
        func apri(_ v: Voce, _ gia: [Paragrafo], filtra: Bool = true) async -> [Paragrafo] {
            viste.insert(v.chiave)
            if v.web != nil { return await web?.paragrafi(v, gia: gia) ?? [] }
            guard let d = await api(v.lingua, ["prop": "extracts|info", "inprop": "url", "explaintext": "1", "titles": v.titolo], inPiu: filtra ? 0 : perPremessa), let p = (try? JSONDecoder().decode(Risp.self, from: d))?.query?.pages?.first, let t = p.extract else { return [] }
            guard filtra else { return paragrafi(t, voce: p.title, url: p.fullurl ?? "https://\(v.lingua).wikipedia.org", lingua: v.lingua) }
            guard parlaDi(v.lingua == "it" ? Grounding.keywords(domanda) : ScriptParser.content(prima.search.isEmpty ? ora.search : prima.search), p.title + " " + t) else { await dillo("scartata, non parla di quello che si chiede: \(p.title)"); return [] }
            return paragrafi(t, voce: p.title, url: p.fullurl ?? "https://\(v.lingua).wikipedia.org", lingua: v.lingua)
        }
        func scegliParagrafi(_ tutti: [Paragrafo], _ r: Ricerca, altre: [Voce] = []) async throws -> [Paragrafo]? {
            let m = daMostrare(tutti, domanda: domanda, ricerca: r)
            guard !m.isEmpty else { return nil }
            guard let n = numeri(try await chiedi("Fonti", MetodoFonti.system, MetodoFonti.paragrafi(domanda, m.map(\.riga)), MetodoFonti.scelta), fra: m.count, massimo: 4) else { return nil }
            risposte += 1
            var p = perChiScrive(n.map { m[$0 - 1] }, tutti)
            if let web, p.contains(where: { $0.da != nil }) { guard CandidatiWeb.reggono(p) else { return nil }; p = await web.verifica(p, letti: tutti, altre: altre) { await apri($0, tutti) } }
            let f = p.flatMap(\.frasi)
            guard f.count >= 3 else { return nil }
            // una conferma che non si legge non toglie niente: vale la scelta gia' fatta
            guard let c = numeri(try await chiedi("Fonti", MetodoFonti.system, MetodoFonti.conferma(domanda, f), MetodoFonti.scelta), fra: f.count, massimo: 1) else { return p }
            if c.isEmpty { await dillo("i paragrafi scelti non dicono il motivo: " + p.map(\.voce).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ")) }
            guard !c.isEmpty else { return nil }
            // la pagina l'hai mandata tu: la conferma basta
            if p.contains(where: \.utente) { return p }
            let b = try await chiedi("Fonti", MetodoFonti.system, MetodoFonti.basta(domanda, f), MetodoFonti.scelta).trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if b.hasPrefix("NO") || b == "0" { await dillo("parlano dell'argomento ma non rispondono: " + p.map(\.voce).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ")); return nil }
            return p
        }
        /// La domanda da' per vera una cosa che le frasi scelte non dicono ("gli orsi vanno in letargo"): si cerca la frase che la dice, o che la smentisce, nelle pagine gia' lette e poi con una ricerca sola.
        /// Qui non si decide niente: la legge la Porta. Se non c'e', la Porta si ferma come prima.
        func conPremessa(_ p: [Paragrafo]) async -> [Grounding.Fact] {
            let f = fatti(p)
            guard let q = Porta.premessa(domanda), !Porta.esiste(q, f), !Porta.scontata(q, f), !f.contains(where: { Porta.dice(q, $0, pagina: f) }) else { return f }
            var x = Porta.perLaPremessa(domanda, fra: fatti(letti.filter { $0.lingua == "it" }))
            if x.isEmpty, let d = await api("it", ["list": "search", "srsearch": Porta.cose(q).map(\.parola).joined(separator: " "), "srlimit": "10", "srprop": "snippet"], inPiu: perPremessa) {
                // la ricerca dice gia' il pezzo di pagina dove ha trovato le parole
                let t = trovateCon(d).filter { !scarta($0.titolo, $0.pezzo) }, voto = { (y: (titolo: String, pezzo: String)) in let w = ScriptParser.content(y.titolo + " " + y.pezzo); return Porta.cose(q).filter { $0.dentro(w) }.count }
                for y in t.enumerated().sorted(by: { (voto($0.element), -$0.offset) > (voto($1.element), -$1.offset) }).prefix(2).map(\.element) where x.isEmpty && voto(y) > 0 && !letti.contains(where: { $0.voce == Grounding.cleanTitle(y.titolo) }) {
                    let l = await apri(Voce(titolo: y.titolo, lingua: "it", inizio: ""), [], filtra: false)
                    x = Porta.perLaPremessa(domanda, fra: fatti(l))
                }
            }
            guard !x.isEmpty else { return f }
            await dillo("per la premessa aggiungo da \(x[0].title): " + x.map { corto($0.text, 160) }.joined(separator: " / "))
            let n = (f.map(\.article).max() ?? -1) + 1
            return x.enumerated().map { k, y in .init(title: y.title, text: y.text, article: f.first { $0.url == y.url }?.article ?? n, index: 900 + k, url: y.url, da: y.da, pertinente: true) } + f.prefix(frasiMassime - x.count)
        }
        func nome(_ v: Voce) -> String { v.titolo + (v.web.map { " (\($0.sito))" } ?? "") }
        if !tuoi.isEmpty, let p = try await scegliParagrafi(tuoi, .init()) { return .trovate(fatti(p)) }

        // un elenco numerato, le pagine scelte, i paragrafi scelti, la conferma. nil = qui niente risponde
        func prova(_ elenco: [Voce]) async throws -> Esito? {
            guard !elenco.isEmpty else { return nil }
            voci += elenco.count
            guard let n = numeri(try await chiedi("Fonti", MetodoFonti.system, MetodoFonti.voci(domanda, elenco.map(\.riga), web: elenco.contains { $0.web != nil }), MetodoFonti.scelta), fra: elenco.count, massimo: 3) else { return nil }
            risposte += 1
            await dillo("voci trovate: " + elenco.map(nome).joined(separator: ", ") + ". Scelte: " + (n.isEmpty ? "nessuna" : n.map { nome(elenco[$0 - 1]) }.joined(separator: ", ")))
            var tutti: [Paragrafo] = []
            for v in n.map({ elenco[$0 - 1] }) {
                let p = await apri(v, tutti)
                // una pagina di un altro sito che non si e' aperta non e' una pagina che non risponde
                if !p.isEmpty || v.web == nil { lette.append(nome(v)); if !dette.contains(v.semplice) { dette.append(v.semplice) } }
                tutti += p; letti += p
            }
            if let s = await web?.scartate, !s.isEmpty { await dillo("lasciate da parte: " + s.suffix(4).joined(separator: "; ")) }
            var buoni = try await scegliParagrafi(tutti, ora, altre: elenco.filter { !viste.contains($0.chiave) })
            if buoni == nil {
                // le pagine scelte non rispondono, ma nell'elenco c'era anche quella della cosa ("Canis lupus familiaris" per i cani): si legge prima di cercare altro
                let k = Concetto.di(domanda).prefix(1), sue = elenco.filter { v in v.web == nil && !viste.contains(v.chiave) && { w in k.contains { $0.dentro(w) } }(ScriptParser.content(v.titolo + " " + v.inizio)) }.prefix(2)
                var altri: [Paragrafo] = []
                for v in sue { let p = await apri(v, altri); lette.append(nome(v)); if !dette.contains(v.semplice) { dette.append(v.semplice) }; altri += p; letti += p }
                if !altri.isEmpty { await dillo("guardo anche: " + sue.map(nome).joined(separator: ", ")); buoni = try await scegliParagrafi(altri, ora) }
            }
            guard let p = buoni else { return nil }
            await dillo("paragrafi scelti da: " + p.map { $0.voce + ($0.capitolo.isEmpty ? "" : " (\($0.capitolo))") }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", "))
            return .trovate(await conPremessa(p))
        }

        let base = ["prop": "extracts|pageprops|description", "exintro": "1", "explaintext": "1", "exchars": "260", "exlimit": "20", "ppprop": "disambiguation"]
        for giro in 0..<giri where chiamate < massimoChiamate {
            let r = ricerca(try await chiedi("Fonti", MetodoFonti.system, giro == 1 ? MetodoFonti.meccanismo(domanda, lette: dette) : MetodoFonti.cerca(domanda, lette: giro == 0 ? [] : dette), giro == 0 ? MetodoFonti.ricerca : giro == 1 ? MetodoFonti.spiega : MetodoFonti.ancora))
            if r.vuota { continue }
            ora = r
            if giro == 0 { prima = r } else if giro == 1 { dietro = r }
            for lingua in giro == 0 ? ["it"] : ["it", "en"] {
                let titoli = lingua == "it" ? r.voci : (prima.titles + r.titles).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }, parole = lingua == "it" ? r.cerca : r.search
                // le voci chieste per nome (quelle che non esistono non costano niente), poi quelle che trova la ricerca
                var elenco: [Voce] = []
                func aggiungi(_ d: Data?) { for v in d.map({ leggiVoci($0, lingua: lingua) }) ?? [] where elenco.count < vociMostrate && !elenco.contains(where: { $0.titolo == v.titolo }) && !viste.contains(lingua + v.titolo) { elenco.append(v) } }
                let chiesti = titoli + (lingua == "it" && giro == 0 ? soggetti(domanda) : [])
                if !chiesti.isEmpty { aggiungi(await api(lingua, base.merging(["titles": chiesti.joined(separator: "|"), "redirects": "1"]) { $1 })) }
                let chiavi = lingua == "it" ? Grounding.keywords(domanda).joined(separator: " ") : ""
                // in inglese le parole della prima ricerca, le piu' vicine alla domanda, non sono ancora state usate
                let frasi: [String] = lingua == "en" ? (giro == 1 ? [parole, prima.search] : [parole]) : [parole, giro == 0 ? chiavi : r.cerca2]
                for (n, q) in frasi.enumerated() where !q.isEmpty && elenco.count < (n == 0 ? vociMostrate : giro == 1 ? 12 : 8) { aggiungi(await api(lingua, base.merging(["generator": "search", "gsrsearch": String(q.prefix(200)), "gsrlimit": "6"]) { $1 })) }
                if let web, quando == .subito || !Siti.miei.isEmpty { elenco = CandidatiWeb.insieme(elenco, await web.candidati(domanda, parole: parole, voci: titoli, lingua: lingua, viste: viste, soloMiei: quando != .subito)) }
                if let e = try await prova(elenco) { return e }
            }
        }
        // Wikipedia non da' niente che regga: adesso gli altri siti, con le parole della prima ricerca
        if let web, quando == .dopo {
            await dillo("Wikipedia non lo spiega: guardo gli altri siti")
            // poi con quelle del meccanismo; le pagine gia' viste non tornano, e il tetto delle richieste e' quello di prima
            for r in [prima.vuota ? ora : prima, dietro] where !r.vuota {
                for lingua in ["it", "en"] where chiamate < massimoChiamate {
                    if let e = try await prova(await web.candidati(domanda, parole: lingua == "it" ? r.cerca : r.search, voci: lingua == "it" ? r.voci : r.titles, lingua: lingua, viste: viste)) { return e }
                }
            }
        }
        if risposte == 0 { return .nonRiuscita(voci == 0 ? "non sono riuscito a leggere le voci" : "l'AI non ha scelto fra le voci trovate") }
        return .nessuna(lette: lette)
    }
    /// L'avviso quando nessun paragrafo risponde, con una via d'uscita vera.
    static func avviso(_ domanda: String, lette: [String]) -> String {
        "Nelle fonti che ho letto non trovo il motivo di \"\(domanda)\"" + (lette.isEmpty ? "" : " (ho guardato: \(lette.prefix(5).joined(separator: ", ")))") + ": non scrivo uno Short che lo inventerebbe. Se conosci una pagina che lo spiega, incolla qui il link o il testo e lo scrivo da quella."
    }
}
