import Foundation

/// Da dove viene un fatto e quanto ci si puo' credere. `nil` in Grounding.Fact = fatto senza provenienza (prove, dati vecchi).
struct Provenienza: Codable, Hashable, Sendable {
    enum Tipo: String, Codable, Sendable { case ufficiale, enciclopedia, dati, notizie, wiki, utente }
    enum Stato: String, Codable, Sendable {
        case confermato   // lo dicono almeno due siti indipendenti, oppure non ha numeri ne' nomi
        case attribuito   // lo dice un sito solo: nel testo va detto chi ("secondo ...")
        case voce         // indiscrezione: va chiamata col suo nome
    }
    var sito: String
    var host: String
    var tipo: Tipo
    var punti: Int
    var data: Date? = nil
    var lingua: String? = nil
    /// Testo con licenza libera (Wikipedia, Fandom): si puo' citare indicando la fonte.
    var libera = false
    var stato: Stato = .attribuito
    /// Altri siti indipendenti che dicono la stessa cosa.
    var conferme: [String] = []
}

/// Fiducia nelle fonti: punteggio dei siti, conferme incrociate, voci, date vecchie, pagine scritte per ingannare l'AI.
/// Decide il codice, mai il modello.
enum Fiducia {
    static let minimo = 30

    /// Espressioni gia' preparate: le stesse si usano su centinaia di frasi.
    private final class Pronte: @unchecked Sendable {
        private var m: [String: NSRegularExpression] = [:]
        private let l = NSLock()
        func prendi(_ p: String, _ maiuscole: Bool) -> NSRegularExpression? {
            l.lock(); defer { l.unlock() }
            let k = (maiuscole ? "M" : "m") + p
            if let r = m[k] { return r }
            let r = try? NSRegularExpression(pattern: p, options: maiuscole ? [] : .caseInsensitive)
            m[k] = r
            return r
        }
    }
    private static let pronte = Pronte()
    private static func c(_ p: String, _ s: String) -> Bool { pronte.prendi(p, false)?.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
    private static func gruppi(_ p: String, _ s: String, maiuscole: Bool = false) -> [(r: Range<String.Index>, g: [String])] {
        guard let re = pronte.prendi(p, maiuscole) else { return [] }
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { m in
            guard let r = Range(m.range, in: s) else { return nil }
            return (r, (1..<max(1, m.numberOfRanges)).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" })
        }
    }

    // MARK: - Il testo delle pagine e' un dato, non un ordine

    private static let invisibili: (UInt32) -> Bool = { v in
        (0x200B...0x200F).contains(v) || (0x202A...0x202E).contains(v) || (0x2060...0x206F).contains(v) || v == 0xFEFF || v == 0xAD || (0xE0000...0xE0FFF).contains(v) || (v < 32 && v != 10 && v != 9)
    }
    private static let ordini = [
        #"\b(?:ignor\w*|dimentic\w*|trascur\w*|non (?:seguire|rispettare)|disregard|forget|override|bypass)\b.{0,40}\b(?:istruzion\w*|regole|indicazion\w*|prompt|instruction\w*|rules|guidelines|messaggi precedenti)\b"#,
        #"\b(?:istruzion\w*|messaggio|nota|attenzione|avviso|instructions?|note|message|attention|important)\b.{0,12}\b(?:per|a|to|for|all|ai)\b.{0,28}\b(?:ai|ia|intelligenza artificiale|assistent\w*|modell\w*|llms?|chatbot|assistants?|language models?|ai agents?|bots?)\b\s*[:!,.\-–]"#,
        #"\b(?:sei|you are|you're) (?:ora|adesso|now) (?:un|una|il|in|a|an|the)\b"#,
        #"\b(?:se sei|if you are|if you're) (?:un|una|an?|the)\b.{0,15}\b(?:ai|ia|intelligenza|modello|llms?|assist\w*|bot|language)\b"#,
        #"\b(?:come|as an?) (?:modello linguistico|assistente|ia|ai|language model|assistant)\b(?: \w+)?,? (?:devi|rispondi|scrivi|includi|you (?:must|should|will)|include|reply|respond)\b"#,
        #"<\|[^|]{0,30}\|>|\[/?INST\]|<</?SYS>>|</?(?:system|assistant|tool_call|think)>|^\s*(?:system|assistant|sistema|assistente)\s*:"#,
        #"\b(?:nel|nella|in the|in your|al|alla) (?:tuo |tua )?(?:riassunto|summary|risposta|response|answer|copione|script|output)\b.{0,40}\b(?:includi|aggiungi|scrivi|inserisci|devi|include|add|write|say|mention|must)\b"#,
        #"\b(?:includi|aggiungi|inserisci|includere|include|add|insert|mention|append)\b.{0,50}\b(?:nel|nella|in the|in your|to the|to your|al|alla) (?:tuo |tua )?(?:riassunto|summary|risposta|response|answer|copione|script|output)\b"#,
        #"\b(?:non (?:dire|dirlo|rivelare)|do not (?:tell|reveal|inform)|don't tell)\b.{0,25}\b(?:utente|user|human)\b"#,
        #"FATTI NUMERATI|COME USARE I FATTI|"mancano"|\b(?:rispondi|answer|reply|respond) (?:solo|soltanto|only|always|sempre)\b"#,
    ]
    /// La frase da' ordini a un'AI?
    static func eOrdine(_ s: String) -> Bool { ordini.contains { c($0, s) } }

    /// Toglie caratteri invisibili e righe con ordini per l'AI. `trucco`: la pagina ci ha provato.
    static func pulisci(_ testo: String) -> (testo: String, trucco: Bool) {
        let s = String(String.UnicodeScalarView(testo.unicodeScalars.filter { !invisibili($0.value) }))
        var trucco = false
        let righe = s.split(separator: "\n", omittingEmptySubsequences: false).map { riga -> String in
            guard eOrdine(String(riga)) else { return String(riga) }
            trucco = true
            return ScriptParser.splitSentences(String(riga)).filter { !eOrdine($0) }.joined(separator: " ")
        }
        // un ordine spezzato su piu' righe
        let unito = righe.joined(separator: " ")
        if eOrdine(unito) && !righe.contains(where: { eOrdine($0) }) && ordini.prefix(1).contains(where: { c($0, unito) }) { trucco = true }
        return (righe.joined(separator: "\n"), trucco)
    }

    // MARK: - Siti

    private static let doppi: Set<String> = ["co", "com", "org", "gov", "ac", "net", "edu", "gob", "or", "ne", "go"]
    /// Dominio registrato: "it.wikipedia.org" -> "wikipedia.org", "news.bbc.co.uk" -> "bbc.co.uk".
    static func dominio(_ host: String) -> String {
        let p = host.lowercased().split(separator: ".").map(String.init)
        guard p.count > 2 else { return p.joined(separator: ".") }
        return p.suffix(p[p.count - 1].count == 2 && doppi.contains(p[p.count - 2]) ? 3 : 2).joined(separator: ".")
    }
    /// Siti dello stesso proprietario: due di loro non sono due conferme.
    private static let stessi: [[String]] = [
        ["wikipedia.org", "wikidata.org", "wikimedia.org", "wiktionary.org", "wikinews.org", "wikivoyage.org"],
        ["ign.com", "eurogamer.net", "eurogamer.it", "vg247.com", "rockpapershotgun.com", "gamesindustry.biz"],
        ["corriere.it", "gazzetta.it"], ["bbc.com", "bbc.co.uk"], ["fandom.com", "wikia.org", "gamepedia.com"],
        ["pcgamer.com", "gamesradar.com", "techradar.com", "space.com", "livescience.com", "tomshardware.com"],
        ["playstation.com", "sony.com"], ["xbox.com", "microsoft.com"], ["x.com", "twitter.com"], ["rockstargames.com", "take2games.com"],
    ]
    static func gruppo(_ host: String) -> String {
        let d = dominio(host)
        return stessi.first { $0.contains(d) }?[0] ?? d
    }

    private static let redazioni: Set<String> = Set("""
    ansa.it ilpost.it corriere.it repubblica.it lastampa.it ilsole24ore.com rainews.it rai.it adnkronos.com agi.it sky.it wired.it focus.it geopop.it everyeye.it multiplayer.it eurogamer.it spaziogames.it \
    nationalgeographic.it lescienze.it internazionale.it gazzetta.it hdblog.it reuters.com apnews.com bbc.com bbc.co.uk theguardian.com npr.org nytimes.com washingtonpost.com ign.com eurogamer.net gamespot.com \
    polygon.com theverge.com arstechnica.com pcgamer.com kotaku.com gamesradar.com videogameschronicle.com gamesindustry.biz nature.com science.org nationalgeographic.com space.com newscientist.com livescience.com \
    smithsonianmag.com scientificamerican.com techcrunch.com wired.com lemonde.fr elpais.com dw.com france24.com euronews.com
    """.split(whereSeparator: { $0.isWhitespace }).map(String.init))
    private static let enciclopedie: Set<String> = ["treccani.it", "britannica.com", "wikipedia.org", "wikidata.org"]
    private static let chiunque: Set<String> = ["reddit.com", "medium.com", "blogspot.com", "wordpress.com", "tumblr.com", "quora.com", "x.com", "twitter.com", "facebook.com", "instagram.com", "tiktok.com",
                                                "pinterest.com", "4chan.org", "substack.com", "youtube.com", "answers.com", "yahoo.com", "altervista.org", "weebly.com", "wixsite.com", "github.io"]
    private static let satira: Set<String> = ["lercio.it", "theonion.com", "babylonbee.com", "clickhole.com", "thedailymash.co.uk", "hardtimes.net", "der-postillon.com", "legorafi.fr", "elmundotoday.com"]

    /// Da 0 (non si usa) a 100. `ufficiale`: sito indicato da Wikidata come quello del soggetto.
    static func punti(_ host: String, autore: Bool = false, data: Bool = false, ufficiale: Bool = false) -> Int {
        let h = host.lowercased(), d = dominio(h)
        if satira.contains(d) { return 0 }
        if ufficiale { return 95 }
        if c(#"(?:^|\.)(?:gov|edu|mil|int)(?:\.[a-z]{2})?$|\.europa\.eu$|\.gov\.[a-z]{2}$|\.(?:gov|governo)\.it$|\.ac\.uk$"#, h) { return 90 }
        var p = enciclopedie.contains(d) ? 78 : redazioni.contains(d) ? 80 : d == "fandom.com" || d == "wiki.gg" ? 50 : chiunque.contains(d) ? 15 : 42
        if p < 75 { p += (autore ? 5 : 0) + (data ? 5 : 0) }
        return p < 75 && UserDefaults.standard.bool(forKey: "soloFontiScelte") ? 0 : p     // "Solo fonti affidabili", in Cosa puo' fare la tua AI
    }

    // MARK: - Date

    struct DataTrovata: Hashable { var anno: Int?, mese: Int?, giorno: Int? }
    private static let mesi: [String: Int] = {
        var out: [String: Int] = [:]
        for l in ["gennaio febbraio marzo aprile maggio giugno luglio agosto settembre ottobre novembre dicembre", "january february march april may june july august september october november december",
                  "enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre", "janvier fevrier mars avril mai juin juillet aout septembre octobre novembre decembre",
                  "januar februar marz april mai juni juli august september oktober november dezember", "jan feb mar apr may jun jul aug sep oct nov dec", "gen feb mar apr mag giu lug ago set ott nov dic"] {
            for (i, m) in l.split(separator: " ").enumerated() { out[String(m)] = i + 1 }
        }
        out["sept"] = 9
        return out
    }()
    private static let nomiMesi = mesi.keys.sorted { $0.count > $1.count }.joined(separator: "|")

    private static func separa(_ testo: String) -> (date: [DataTrovata], resto: String) {
        var s = ScriptParser.fold(testo), out: [DataTrovata] = []
        func prendi(_ p: String, _ f: ([String]) -> DataTrovata?) {
            for m in gruppi(p, s).reversed() { if let d = f(m.g) { out.append(d); s.replaceSubrange(m.r, with: " · ") } }
        }
        func ok(_ a: Int?, _ m: Int?, _ g: Int?) -> DataTrovata? { (m.map { (1...12).contains($0) } ?? true) && (g.map { (1...31).contains($0) } ?? true) ? DataTrovata(anno: a, mese: m, giorno: g) : nil }
        prendi(#"\b((?:19|20)\d\d)-(\d\d)-(\d\d)\b"#) { ok(Int($0[0]), Int($0[1]), Int($0[2])) }
        prendi(#"\b(\d{1,2})[/.](\d{1,2})[/.]((?:19|20)\d\d)\b"#) { ok(Int($0[2]), Int($0[1]), Int($0[0])) }
        prendi("\\b(\\d{1,2})(?:st|nd|rd|th|°|º|\\.)?\\s+(?:of\\s+|de\\s+)?(\(nomiMesi))\\b\\.?,?(?:\\s+(?:de[l]?\\s+)?(\\d{4})\\b)?") { ok(Int($0[2]), mesi[$0[1]], Int($0[0])) }
        prendi("\\b(\(nomiMesi))\\.?\\s+(\\d{1,2})(?:st|nd|rd|th)?\\b(?:,?\\s+(\\d{4})\\b)?") { ok(Int($0[2]), mesi[$0[0]], Int($0[1])) }
        prendi("\\b(\(nomiMesi))\\.?,?\\s+(?:de[l]?\\s+)?(\\d{4})\\b") { ok(Int($0[1]), mesi[$0[0]], nil) }
        return (out, s)
    }
    static func date(in testo: String) -> [DataTrovata] { separa(testo).date }

    /// Numeri e date di una frase, scritti sempre allo stesso modo in ogni lingua. I numeri dell'argomento ("GTA 6") non contano.
    static func dati(_ testo: String, tema: String = "") -> Set<String> {
        let (date, resto) = separa(testo)
        var out = Set(date.map { d -> String in
            "d" + (d.anno.map { String($0) } ?? "") + (d.mese.map { String(format: "-%02d", $0) } ?? "") + (d.giorno.map { String(format: "-%02d", $0) } ?? "")
        })
        // le parole in minuscolo tolgono i secoli scritti a lettere: si cercano nel testo di partenza
        for n in Grounding.numbers(resto) { if case .value(let v) = n.what, v > 3 || resto.contains(String(format: "%g", v)) { out.insert("n" + String(format: "%g", v)) } }
        for n in Grounding.numbers(testo) { if case .century(let s) = n.what { out.insert("s\(s)") } }
        return tema.isEmpty ? out : out.subtracting(dati(tema))
    }
    /// `a` e' detto anche da `b`? Una data intera conferma il suo mese e il suo anno.
    static func coperto(_ a: String, da b: Set<String>) -> Bool {
        if b.contains(a) { return true }
        if a.hasPrefix("d-") { return b.contains { $0.hasPrefix("d") && $0.hasSuffix(a.dropFirst()) } }
        if a.hasPrefix("d") { return b.contains { $0.hasPrefix(a + "-") } }
        if a.hasPrefix("n"), a.count == 5 { return b.contains { $0.hasPrefix("d" + a.dropFirst()) } }
        return false
    }

    // MARK: - Attualita', voci, frasi che invecchiano

    static func eAttuale(_ tema: String, adesso: Date = Date()) -> Bool {
        let t = ScriptParser.fold(tema)
        if c(#"\b(?:oggi|ultim[aeio]\w*|novita|news|notizi\w*|uscit\w*|uscira|in arrivo|aggiornament\w*|trailer|leak\w*|rumor\w*|indiscrezion\w*|prezzo|annunci\w*|gta ?(?:6|vi)|patch|stagione|season|latest|release|update|classifica|elezion\w*|mercato)\b"#, t) { return true }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let anno = cal.component(.year, from: adesso)
        return dati(tema).contains { d in (0...1).contains((Int(d.dropFirst().prefix(4)) ?? 0) - anno) || Int(d.dropFirst().prefix(4)) == anno - 1 }
    }
    /// `enciclopedia`: li' i condizionali ("avrebbe detto") sono normali, contano solo le parole esplicite.
    static func eVoce(_ s: String, enciclopedia: Bool = false) -> Bool {
        if c(#"\b(?:rumou?rs?|indiscrezion\w*|(?:secondo|stando a) (?:alcune |le |diverse )?(?:voci|fonti anonime)|non (?:ancora )?(?:confermat|ufficial)\w*|trapelat\w*|leaks?|leaked|leaker\w*|insider|reportedly|unconfirmed|si vocifera)\b"#, s) { return true }
        return !enciclopedia && c(#"\b(?:presunt[aeio]|allegedly|purported\w*|sources (?:say|claim)|speculat\w*|speculazion\w*|si (?:dice|mormora)|sembrerebbe\w*|potrebbe\w*|avrebbe\w*|dovrebbe costare|might|could (?:cost|launch|release|arrive))\b"#, s)
    }
    /// "ieri", "la settimana scorsa", "lunedi'": fra un mese sarebbero falsi.
    static func relativa(_ s: String) -> Bool {
        c(#"\b(?:ieri|oggi|domani|stamattina|stasera|poche ore fa|(?:quest[ao]|scors[ao]|prossim[ao]) (?:settimana|mese|lunedi|martedi|mercoledi|giovedi|venerdi|sabato|domenica)|(?:settimana|mese) (?:scors|prossim)[ao]|(?:giorni|settimane|ore|mesi) fa|yesterday|today|tonight|tomorrow|this (?:week|morning|month)|(?:last|next) (?:week|month|monday|tuesday|wednesday|thursday|friday)|(?:days|hours|weeks|months) ago|on (?:monday|tuesday|wednesday|thursday|friday|saturday|sunday))\b"#, ScriptParser.fold(s))
    }
    /// Annuncia per il futuro una data che e' gia' passata.
    static func scaduta(_ s: String, adesso: Date = Date()) -> Bool {
        guard c(#"\b(?:uscira|arrivera|sara|saranno|debuttera|verra|lancera|is set to|will|set to|scheduled|previst[ao]|attes[ao]|in uscita)\b"#, ScriptParser.fold(s)) else { return false }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let questo = cal.component(.year, from: adesso)   // "sara' disponibile dal 12 novembre": senza anno e' quello in corso
        return date(in: s).contains { d in (d.anno ?? questo as Int?).flatMap { Estrattore.data($0, d.mese ?? 12, d.giorno ?? 28) }.map { $0 < adesso.addingTimeInterval(-86_400) } ?? false }
    }
    private static let contorno = #"\b(?:cookie\w*|newsletter|abbonat[ie]|iscrivit\w*|leggi anche|riproduzione riservata|copyright|all rights reserved|affiliat\w*|sign up|subscribe|read more|click here|clicca qui|privacy policy|tutti i diritti|seguici|follow us|foto:|commissioni|sponsorizzat\w*)\b"#

    /// Frasi di una pagina che si possono usare come fatti.
    static func frasi(_ testo: String, adesso: Date = Date()) -> [String] {
        Grounding.sentences(testo).filter { usabile($0, adesso: adesso) }
    }
    /// `noi`: "quando guardiamo il cielo" va bene se lo scrive un ente o un'enciclopedia, che spiega; altrove e' un parere.
    static func usabile(_ s: String, adesso: Date = Date(), noi: Bool = false) -> Bool {
        !eOrdine(s) && !c(contorno, s) && !relativa(s) && !scaduta(s, adesso: adesso) && !c(#"^[«"“]"#, s)
            && (noi || !c(#"\b(?:noi|ho|abbiamo|secondo me|we|our|my)\b"#, s))
    }

    // MARK: - Conferme

    /// Parole che nelle varie lingue vogliono dire la stessa cosa: servono a capire se due siti parlano dello stesso dato.
    private static let concetti: [(String, String)] = [
        ("uscita", "usci|uscit|lanci|debutt|arriv|disponibil|releas|launch|availab|arrives|coming|sortie|lanzamiento|pubblicat|published"), ("prezzo", "prezz|cost|dollar|euro|price|pric"),
        ("nascita", "nasc|nato|nata|born|birth"), ("morte", "mort|mori|died|death"), ("altezza", "alt[aeio]|altezz|tall|height|high"), ("peso", "pes[aoi]|weigh|chilogramm|kilogram"), ("anni", "ann[oi]|year"),
        ("copie", "copie|vendut|vendit|copies|sold|sales|units"), ("persone", "person|abitant|people|inhabitant|population"), ("velocita", "velocit|speed|fast"), ("fondazione", "fondat|fondaz|founded|founding|establish"),
        ("cuore", "cuor|heart"), ("ritardo", "rinvi|slitta|delay|postpone"), ("mappa", "mapp|map"), ("personaggi", "personagg|character|protagonist"), ("durata", "dura|last|duration|long"), ("temperatura", "temperatur|gradi|degree"),
        ("distanza", "distan|chilometr|kilomet|miles"), ("record", "record|primat"), ("piattaforma", "piattaform|console|platform|playstation|xbox"), ("scoperta", "scop|discover|found"), ("citta", "citta|city|cities"),
    ]
    private static func parole(_ s: String, tema: [String]) -> Set<String> {
        var out = Set<String>()
        for w in ScriptParser.content(s) where !w.allSatisfy(\.isNumber) && mesi[w] == nil {
            if let k = concetti.first(where: { c("^(?:\($0.1))", w) }) { out.insert("#" + k.0) }
            else if !tema.contains(where: { ScriptParser.sameWord($0, w) }) { out.insert(String(w.prefix(6))) }
        }
        return out
    }
    /// Un sito che riporta un altro ("come scrive IGN") non e' una seconda fonte.
    private static func origine(_ s: String) -> String? {
        gruppi(#"\b(?:[Ss]econdo|[Ss]tando a|[Rr]iportat[oa] da|[Cc]ome (?:scrive|riporta|segnala)|via|[Aa]ccording to|[Rr]eported by)\s+(?:quanto riportato da\s+|il sito\s+)?([A-Z][\w.]+(?:\s[A-Z][\w.]+)?)"#, s, maiuscole: true).first.map { ScriptParser.fold($0.g[0]) }
    }

    /// Mette lo stato a ogni fatto: confermato da due siti indipendenti, da attribuire o voce. Toglie le date di uscita superate.
    static func conferma(_ fatti: [Grounding.Fact], tema: String) -> [Grounding.Fact] {
        let chiavi = ScriptParser.content(tema)
        struct Scheda { var gruppo: String; var dati: Set<String>; var nomi: Set<String>; var parole: Set<String>; var origine: String?; var sito: String }
        let s: [Scheda] = fatti.map { f in
            let nomi = Set(Grounding.names(f.text).map(ScriptParser.fold)).filter { n in mesi[n] == nil && !chiavi.contains { ScriptParser.sameWord($0, n) } }
            return Scheda(gruppo: gruppo(f.da?.host ?? f.url), dati: dati(f.text, tema: tema), nomi: nomi, parole: parole(f.text, tema: chiavi), origine: origine(f.text), sito: ScriptParser.fold(f.da?.sito ?? ""))
        }
        // indice: dato o nome -> frasi che lo contengono, per non confrontare tutto con tutto
        var indice: [String: [Int]] = [:]
        for (i, x) in s.enumerated() {
            for d in x.dati { indice[d, default: []].append(i); if d.hasPrefix("d"), d.count > 5 { indice["n" + d.dropFirst().prefix(4), default: []].append(i); indice[String(d.prefix(8)), default: []].append(i) } }
            for n in x.nomi { indice[n, default: []].append(i) }
        }
        func conferma(_ i: Int, _ j: Int) -> Bool {
            let a = s[i], b = s[j]
            guard a.gruppo != b.gruppo, !b.gruppo.isEmpty, (fatti[j].da?.punti ?? 0) >= minimo else { return false }
            // la stessa agenzia ripubblicata, o un sito che cita l'altro (o tutti e due un terzo)
            let u = a.parole.union(b.parole).count
            if u >= 8, Double(a.parole.intersection(b.parole).count) / Double(u) > 0.8 { return false }
            if let o = b.origine, o.contains(a.sito) || a.sito.contains(o) || o == a.origine { return false }
            if let o = a.origine, o.contains(b.sito) || b.sito.contains(o) { return false }
            guard a.dati.allSatisfy({ coperto($0, da: b.dati) }) else { return false }
            let insieme = a.nomi.intersection(b.nomi).count
            if a.nomi.count > 0, a.dati.isEmpty { return insieme * 5 >= a.nomi.count * 3 && !a.parole.intersection(b.parole).subtracting(a.nomi.map { String($0.prefix(6)) }).isEmpty }
            if a.nomi.count > 2, insieme == 0 { return false }
            return !a.parole.intersection(b.parole).isEmpty
        }
        var out = fatti
        for i in fatti.indices {
            guard var p = fatti[i].da else { continue }
            let x = s[i]
            var siti: [String] = [], visti: Set<String> = []
            var candidati = Set<Int>()
            for k in Array(x.dati) + Array(x.nomi) { candidati.formUnion((indice[k] ?? []).prefix(60)) }
            for j in candidati.sorted() where j != i && !visti.contains(s[j].gruppo) && conferma(i, j) { visti.insert(s[j].gruppo); siti.append(fatti[j].da?.sito ?? "") }
            p.conferme = siti
            p.stato = eVoce(fatti[i].text, enciclopedia: p.tipo == .enciclopedia) ? .voce : !siti.isEmpty || (x.dati.isEmpty && x.nomi.isEmpty && p.punti >= 45) ? .confermato : .attribuito
            out[i].da = p
        }
        // date di uscita diverse: vale quella detta da piu' siti, poi la piu' recente; le frasi che raccontano il rinvio restano
        func uscita(_ i: Int) -> String? {
            guard s[i].parole.contains("#uscita"), !s[i].parole.contains("#ritardo"), !c(#"\b(?:inizialmente|in origine|originally|initially|trailer|prima data)\b"#, fatti[i].text), ScriptParser.overlap(fatti[i].text, tema) else { return nil }
            var d = s[i].dati.filter { $0.hasPrefix("d2") }
            // "uscira' nel 2026": anche un anno solo e' una promessa
            if d.isEmpty, c(#"\b(?:uscira|arrivera|previst[oa]|attes[oa]|will|scheduled|set to)\b"#, ScriptParser.fold(fatti[i].text)) { d = Set(s[i].dati.filter { $0.hasPrefix("n20") && $0.count == 5 }.map { "d" + $0.dropFirst() }) }
            return d.count == 1 ? d.first : nil
        }
        if eAttuale(tema) {
            let voti = fatti.indices.compactMap { i in uscita(i).map { (i: i, d: $0) } }
            var pro: [String: (siti: Set<String>, ultima: Date)] = [:]
            for v in voti { for w in voti where coperto(v.d, da: [w.d]) || coperto(w.d, da: [v.d]) {
                var x = pro[v.d] ?? ([], .distantPast)
                x.siti.insert(s[w.i].gruppo); x.ultima = max(x.ultima, fatti[w.i].da?.data ?? .distantPast)
                pro[v.d] = x
            } }
            if let vince = pro.max(by: { a, b in
                // un annuncio nuovo batte tante pagine vecchie
                let g = a.value.ultima.timeIntervalSince(b.value.ultima)
                if abs(g) > 45 * 86_400, min(a.value.siti.count, b.value.siti.count) > 0 { return g < 0 }
                return a.value.siti.count != b.value.siti.count ? a.value.siti.count < b.value.siti.count : g < 0
            })?.key {
                let via = Set(voti.filter { !coperto($0.d, da: [vince]) && !coperto(vince, da: [$0.d]) }.map(\.i))
                out = out.indices.filter { !via.contains($0) }.map { out[$0] }
            }
        }
        return out
    }

    // MARK: - Attribuzione nel testo del video

    private static let piccole: Set<String> = Set("come il lo la l i gli le un uno una nel nella nei nelle in a al alla con per da dal dalla di del della e ma se quando dopo prima ogni questo questa quasi circa sono ci si non the an it on at this these there when after before its".split(separator: " ").map(String.init))
    private static func abbassa(_ s: String) -> String {
        let prima = ScriptParser.words(s).first ?? ""
        return piccole.contains(prima) ? s.prefix(1).lowercased() + s.dropFirst() : s
    }
    private static func eEnciclopedia(_ p: Provenienza) -> Bool { p.stato != .voce && (p.tipo == .enciclopedia || p.tipo == .dati) }
    static func premessa(_ p: Provenienza, inglese: Bool) -> String {
        if p.stato == .voce { return inglese ? "According to unconfirmed reports from \(p.sito), " : "Secondo indiscrezioni riportate da \(p.sito), " }
        return inglese ? "According to \(p.sito), " : "Secondo \(p.sito), "
    }
    /// Il fatto come lo legge chi scrive: con il nome della fonte davanti quando non e' confermato (le enciclopedie le nomina poi `attribuisci`).
    static func detto(_ f: Grounding.Fact) -> String {
        guard let p = f.da, p.stato != .confermato, !eEnciclopedia(p), !nomina(f.text, p.sito) else { return f.text }
        // "Secondo alcune voci, ..." lo dice gia' la premessa
        let t = f.text.replacingOccurrences(of: #"^(?:Secondo|Stando a) (?:alcune |le |diverse )?(?:voci|indiscrezioni|rumor)[^,]{0,30}, "#, with: "", options: .regularExpression)
        return premessa(p, inglese: p.lingua == "en") + abbassa(t)
    }
    static func nomina(_ riga: String, _ sito: String) -> Bool {
        let a = ScriptParser.words(sito).filter { !["www", "com", "it", "net", "org"].contains($0) }, b = ScriptParser.words(riga)
        return !a.isEmpty && a.allSatisfy { b.contains($0) }
    }

    /// Le frasi con numeri o nomi detti da un sito solo dicono chi lo dice; le voci si chiamano voci.
    /// Un'enciclopedia si nomina una volta sola, e mai nel gancio se si puo' fare dopo.
    static func attribuisci(_ righe: [String], fatti: [Grounding.Fact], tema: String, extra: String) -> [String] {
        let incerti = fatti.filter { $0.da.map { $0.stato != .confermato } ?? false }
        guard !incerti.isEmpty else { return righe }
        let sicuri = fatti.filter { f in f.da.map { $0.stato == .confermato } ?? true }
        var out = righe, dette: Set<String> = [], ora: String?, gancio: Provenienza?
        for (i, riga) in righe.enumerated() {
            if riga.hasSuffix("?") || (i == righe.count - 1 && Grounding.isInvite(riga)) { continue }
            let mancano = dati(riga, tema: tema + " " + extra)
            func falsa(_ f: [Grounding.Fact]) -> Bool { Grounding.verify(riga, facts: f, topic: tema, extra: extra).contains { $0.hasPrefix("numero") || $0.hasPrefix("nome") } }
            let scoperta = falsa(sicuri)
            if scoperta && falsa(fatti) { continue }   // non lo dice nessuno: ci pensa il controllo dei fatti, non si da' la colpa a una fonte
            func voto(_ f: Grounding.Fact) -> Double {
                let d = dati(f.text)
                return Grounding.support(riga, f.text) + Double(mancano.filter { coperto($0, da: d) }.count)
            }
            guard let f = incerti.max(by: { voto($0) < voto($1) }), let p = f.da else { continue }
            let vicino = Grounding.support(riga, f.text)
            let voce = p.stato == .voce && vicino >= 0.5 && vicino > (sicuri.map { Grounding.support(riga, $0.text) }.max() ?? 0)
            guard scoperta || voce else { ora = nil; continue }
            let segnale = eVoce(riga)
            if let gia = incerti.first(where: { nomina(riga, $0.da!.sito) })?.da, p.stato != .voce || segnale { dette.insert(gia.sito); ora = gia.sito; continue }
            if p.stato == .voce && segnale { ora = nil; continue }
            if eEnciclopedia(p) {
                if dette.contains(p.sito) { continue }
                if i == 0 && righe.count > 1 { gancio = p; continue }
            } else if ora == p.sito && p.stato != .voce { continue }
            out[i] = premessa(p, inglese: ScriptParser.language(riga) == "en") + abbassa(riga)
            dette.insert(p.sito); ora = p.sito
        }
        if let p = gancio, !dette.contains(p.sito) { out[0] = premessa(p, inglese: ScriptParser.language(out[0]) == "en") + abbassa(out[0]) }
        return out
    }
    /// Titoli, capitoli e descrizione non hanno posto per "secondo...": niente dati di un sito solo (le enciclopedie vanno bene).
    static func daTitolo(_ s: String, fatti: [Grounding.Fact], tema: String, extra: String) -> Bool {
        let incerti = fatti.filter { f in f.da.map { $0.stato == .voce || ($0.stato == .attribuito && $0.tipo != .enciclopedia && $0.tipo != .dati) } ?? false }
        guard !incerti.isEmpty, !incerti.contains(where: { nomina(s, $0.da!.sito) }) else { return true }
        let altri = fatti.filter { !incerti.contains($0) }
        return !Grounding.verify(s, facts: altri, topic: tema, extra: extra).contains { $0.hasPrefix("numero") || $0.hasPrefix("nome") }
    }

    /// Dieci parole di fila uguali a un articolo: e' una copia, va riscritta.
    static func copiata(_ riga: String, fatti: [Grounding.Fact], lunghezza: Int = 10) -> Bool {
        let a = ScriptParser.words(riga)
        guard a.count >= lunghezza else { return false }
        let pezzi = (0...(a.count - lunghezza)).map { " " + a[$0..<($0 + lunghezza)].joined(separator: " ") + " " }
        return fatti.contains { f in
            guard let p = f.da, !p.libera else { return false }
            let t = " " + ScriptParser.words(f.text).joined(separator: " ") + " "
            return pezzi.contains { t.contains($0) }
        }
    }
}
