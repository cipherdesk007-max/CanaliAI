import Foundation

/// Copioni ancorati ai fatti. Un modello piccolo scrive bene ma inventa: qui non gli si crede sulla parola.
/// 1) `library` legge Wikipedia, notizie, siti ufficiali e le altre fonti (cartella Fonti/); 2) `pick` sceglie poche frasi utili e le numera; 3) il modello scrive solo
/// da quelle e cita [n]; 4) `verify` controlla nel codice che numeri, date e nomi di ogni frase siano nei fatti;
/// 5) `AgentTeam.grounded` riscrive le frasi sbagliate o le toglie. Se i fatti non bastano si dice, non si inventa.
/// La stessa logica e' in training/fatti/grounding.py (prove: prova_grounding.py): se cambi una, cambia l'altra.
enum Grounding {
    static let maxFacts = 10, maxChars = 1900, minFacts = 4

    struct Fact: Hashable, Sendable {
        let title: String
        let text: String
        let article: Int
        let index: Int
        let url: String
        /// Sito, data e conferme del fatto; nil = non si sa (prove e dati vecchi).
        var da: Provenienza? = nil
        /// La pagina parla proprio di questo argomento, anche se la frase non lo nomina ("Il gioco esce a novembre").
        var pertinente = false
    }
    struct Citation: Sendable {
        let text: String
        let ids: [Int]
    }
    struct Checked: Sendable {
        var line: String
        var ids: [Int]
        var problems: [String]
        /// Numeri, date o nomi che nei fatti non ci sono: la frase non si puo' dire. (La "lontananza" dai fatti e' solo un avviso.)
        var isFalse: Bool { problems.contains { $0.hasPrefix("numero") || $0.hasPrefix("nome") } }
    }

    // MARK: - Fonti

    /// Una voce di Wikipedia: le sue frasi, il numero della scheda Wikidata e le pagine che cita.
    struct Voce: Sendable {
        var fatti: [Fact]
        var wikidata: String?
        var citate: [URL]
    }

    static func query(_ lang: String, _ items: [String: String], rete: ReteFonti) async -> Data? {
        // in ordine: lo stesso indirizzo ritrova la copia su disco
        let q = ["action": "query", "format": "json", "formatversion": "2", "utf8": "1"].merging(items) { _, b in b }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        guard let url = Cercatori.indirizzo("https://\(lang).wikipedia.org/w/api.php", q), case .success(let r) = await rete.prendi(url, modo: .api, durata: 7 * 86_400) else { return nil }
        return r.dati
    }

    /// Tutte le frasi utilizzabili sull'argomento, da tutte le fonti (vedi Fonti.cerca). `pagine`: quelle mandate dall'utente.
    static func library(topic: String, language: String, pagine: [Articolo] = []) async -> [Fact] {
        guard WebResearch.enabled else { return [] }
        return await Fonti.cerca(tema: topic, lingua: language, pagine: pagine).fatti
    }

    /// Le prime 3 voci di Wikipedia sull'argomento (testo intero, non solo il riassunto).
    static func read(_ topic: String, lang: String, rete: ReteFonti = .shared, numero: Int = 0) async -> [Voce] {
        struct Search: Decodable { struct Q: Decodable { struct Hit: Decodable { let title: String }; let search: [Hit] }; let query: Q }
        struct Page: Decodable {
            struct Q: Decodable {
                struct L: Decodable { let url: String }
                struct P: Decodable { let title: String; let extract: String?; let fullurl: String?; let pageprops: [String: String]?; let extlinks: [L]? }
                let pages: [P]
            }
            let query: Q
        }
        var titles: [String] = []
        // prima le parole che contano ("polpo cuori"), poi la domanda intera
        for q in [keywords(topic).joined(separator: " "), topic] where titles.count < 3 {
            guard let d = await query(lang, ["list": "search", "srsearch": String(q.prefix(200)), "srlimit": "4"], rete: rete),
                  let hits = try? JSONDecoder().decode(Search.self, from: d).query.search else { continue }
            for h in hits where !titles.contains(h.title) { titles.append(h.title) }
        }
        var out: [Voce] = []
        for t in titles where out.count < 3 {
            guard let d = await query(lang, ["prop": "extracts|info|pageprops|extlinks", "inprop": "url", "ppprop": "wikibase_item", "ellimit": "200", "explaintext": "1", "redirects": "1", "titles": t], rete: rete),
                  let p = try? JSONDecoder().decode(Page.self, from: d).query.pages.first, let text = p.extract, text.count > 200 else { continue }
            let head = String(text.prefix(400))
            // le pagine di disambiguazione e quelle che non c'entrano non sono fonti
            if head.contains("può riferirsi a") || head.contains("may refer to") { continue }
            guard let url = p.fullurl.flatMap({ URL(string: $0) }) ?? URL(string: "https://\(lang).wikipedia.org") else { continue }
            let a = Articolo(url: url, titolo: p.title, testo: Fiducia.pulisci(text).testo, sito: "Wikipedia", lingua: lang)
            let sul = Pertinenza.pagina(a, tema: topic)
            if !ScriptParser.overlap(p.title + " " + head, topic) && !sul.titolo { continue }
            if Pertinenza.serie(topic) != nil && !sul.titolo { continue }   // "GTA 6" non e' la voce su GTA V
            let da = Provenienza(sito: "Wikipedia", host: "\(lang).wikipedia.org", tipo: .enciclopedia, punti: 78, lingua: lang, libera: true)
            out.append(Voce(fatti: sentences(a.testo).prefix(400).enumerated().map { i, s in
                Fact(title: cleanTitle(p.title), text: s, article: numero + out.count, index: i, url: url.absoluteString, da: da, pertinente: sul.titolo && Pertinenza.serie(topic) != nil)
            }, wikidata: sul.titolo ? p.pageprops?["wikibase_item"] : nil, citate: sul.titolo || Pertinenza.serie(topic) == nil ? (p.extlinks ?? []).compactMap { URL(string: $0.url.hasPrefix("//") ? "https:" + $0.url : $0.url) } : []))
        }
        return out
    }

    static func cleanTitle(_ t: String) -> String {
        t.replacingOccurrences(of: #"\s*\([^)]*\)$"#, with: "", options: .regularExpression)
    }

    // MARK: - Frasi utili

    private static let ask: Set<String> = Set("""
    funziona funzionano funzionava spiegato spiegata spiegare zero davvero succede successo storia vero vera veri segreto segreti nascita nasce nascono nata nato esiste esistono serve servono \
    significa vuol dire capire sapere fatto fatti cosi tanto tanta tanti molti prima dopo mai sempre stato stata puo possono deve devono chiama chiamano inventato inventata inventa scoperta scoperto origine anni anno mondo volta volte modo
    """.split(whereSeparator: { $0.isWhitespace }).map(String.init))

    static func keywords(_ topic: String) -> [String] {
        var out: [String] = []
        for w in ScriptParser.content(topic) where !ask.contains(w) && !out.contains(w) { out.append(w) }
        return out.isEmpty ? ScriptParser.content(topic) : out
    }

    private static func matches(_ pattern: String, _ s: String, caseless: Bool = false) -> Bool {
        s.range(of: pattern, options: caseless ? [.regularExpression, .caseInsensitive] : .regularExpression) != nil
    }
    private static func swap(_ pattern: String, _ s: String, _ r: String) -> String {
        s.replacingOccurrences(of: pattern, with: r, options: .regularExpression)
    }

    private static func cleanText(_ t: String) -> String {
        var s = swap(#"\([^()]{0,160}\)"#, t, "")
        s = swap(#"\[[^\]]{0,60}\]"#, s, "")
        s = swap(#"\s+"#, s, " ")
        s = swap(#"\s+([.,;:!?])"#, s, "$1")
        return s.replacingOccurrences(of: " ,", with: ",").trimmingCharacters(in: .whitespaces)
    }

    private static let abbreviation = #"\b(?:et al|a|d|C|ca|sec|secc|es|ecc|prof|dott|dr|ing|art|n|nn|p|pp|cit|vol|fig|St|S|Mr|Dr|etc|lat|gr|ingl|ted|fr|D\.Lgs|Lgs|[A-Z])\.$"#

    static func sentences(_ text: String) -> [String] {
        var out: [String] = []
        for raw in conElenchi(text.split(whereSeparator: { $0.isNewline }).map { $0.trimmingCharacters(in: .whitespaces) }) {
            let heading = raw.trimmingCharacters(in: CharacterSet(charactersIn: "= "))
            if matches(#"^(note|bibliografia|voci correlate|altri progetti|collegamenti esterni|filmografia|discografia|riferimenti|fonti|notes|references|see also|external links)$"#, heading, caseless: true) { break }
            guard raw.count >= 40, let end = raw.last, ".!?»\"”)".contains(end) else { continue }
            var cur = ""
            for w in cleanText(raw).split(separator: " ") {
                cur += (cur.isEmpty ? "" : " ") + w
                let closes = w.last.map { ".!?".contains($0) } ?? false || w.hasSuffix(".»") || w.hasSuffix(".\"") || w.hasSuffix(".”")
                if closes && !matches(abbreviation, cur) { out.append(cur); cur = "" }
            }
            if cur.count > 30 { out.append(cur) }
        }
        return out.enumerated().filter { usable($0.element, intro: $0.offset < 6) }.map(\.element)
    }

    /// Un capoverso intero, frase per frase: si toglie solo quello che non e' testo (formule) o che ha perso un numero, non le frasi corte che tengono insieme il ragionamento.
    static func frasiIntere(_ capoverso: String) -> [String] {
        guard capoverso.count >= 40, let fine = capoverso.last, ".!?»\"”):;".contains(fine) else { return [] }
        var out: [String] = [], cur = ""
        for w in cleanText(capoverso).split(separator: " ") {
            cur += (cur.isEmpty ? "" : " ") + w
            if w.last.map({ ".!?".contains($0) }) ?? false || w.hasSuffix(".»") || w.hasSuffix(".\"") || w.hasSuffix(".”"), !matches(abbreviation, cur) { out.append(cur); cur = "" }
        }
        if cur.count > 30 { out.append(cur) }
        return out.filter(intera)
    }

    private static func intera(_ f: String) -> Bool {
        let n = f.split(separator: " ").count
        guard n >= 3, n <= 75, f.count <= 440, let a = f.first, a.isUppercase || a.isNumber || "«\"“".contains(a), !f.hasSuffix(":"), !f.hasSuffix(";"), !matches(#"[{}\\=|<>≃≈×⋅]|https?:|displaystyle|ISBN"#, f), f.filter({ $0 == "\"" }).count % 2 == 0, !ScriptParser.wrongScript(f) else { return false }
        // misura o formula persa: "alta circa , con", "dove e' la densita'". "Verso l'alto, e" va bene
        return !matches(#"\b(?:di|a|da|con|per|circa|oltre|tra|fra|fino a|(?:è|era|sono) (?:alt|lung|larg)[oaie]|pesa|pesava|in|al|del|dai|ai)\s*[,.;:]|\b(?:di|circa|oltre) e\b|,\s*,|\b(?:di|a|da|circa|oltre|tra|ai|agli) (?:km|m|cm|mm|kg|g|t|W|kW|litri|metri|chilometri|°C|anni luce)\b"#, f)
    }

    /// "La sudorazione ha le seguenti funzioni:" e sotto le voci: il motivo sta spesso li'. Diventa una frase sola, con le parole della pagina, finche' resta corta.
    static func conElenchi(_ righe: [String]) -> [String] {
        var out: [String] = [], i = 0
        while i < righe.count {
            let r = righe[i]; i += 1
            guard r.hasSuffix(":"), r.count >= 20, r.count < 160, !r.hasPrefix("=") else { out.append(r); continue }
            var f = r, n = 0, minuscole = false
            while i < righe.count, n < 4, let u = righe[i].last, !righe[i].hasPrefix("="), u != ":" {
                let v = righe[i].trimmingCharacters(in: CharacterSet(charactersIn: "•-–*;,. "))
                // una riga di piu' frasi non e' una voce dell'elenco
                guard v.count > 3, v.count < 160, !v.contains(". "), f.count + v.count < 270, (f + " " + v).split(separator: " ").count <= 38 else { break }
                // finito l'elenco comincia il testo: maiuscola dopo voci in minuscolo, o una voce chiusa col punto
                if n == 0 { minuscole = v.first?.isLowercase == true } else if minuscole, v.first?.isUppercase == true { break }
                f += (n == 0 ? " " : "; ") + v; n += 1; i += 1
                if u == "." { break }
            }
            out.append(n == 0 ? r : f + ".")
        }
        return out
    }

    private static func usable(_ s: String, intro: Bool) -> Bool {
        let n = s.split(separator: " ").count
        guard n >= 7, n <= (intro ? 50 : 40), s.count <= (intro ? 330 : 280), let a = s.first else { return false }
        guard a.isUppercase || a.isNumber || "«\"“".contains(a) else { return false }
        if matches(#"[{}\\=|<>]|https?:|displaystyle|ISBN"#, s) || s.filter({ $0 == "\"" }).count % 2 == 1 { return false }
        if ScriptParser.wrongScript(s) { return false }
        // misura persa nel testo di partenza ("alta circa , con una potenza di.")
        return !matches(#"\b(?:di|a|da|con|per|circa|oltre|tra|fra|fino a|alto|alta|lungo|lunga|pesa|pesava|in|al|del|dai|ai|e)\s*[,.;:]|\b(?:di|circa|oltre) e\b|,\s*,|\b(?:di|a|da|circa|oltre|tra|ai|agli|e) (?:km|m|cm|mm|kg|g|t|W|kW|litri|metri|chilometri|°C|anni luce)\b"#, s)
    }

    private static let pop = #"\b(romanz\w*|film|canzon\w*|album|videogioc\w*|gioco|cantant\w*|brano|episodio|serie televisiv\w*|cartone|fumett\w*|personaggio|regista|festival|zecchino|cover|edizione)\b"#
    private static let dangling = #"^(questo|questa|questi|queste|tale|tali|cio|esso|essa|essi|esse|egli|ella|quest'|inoltre|infatti|tuttavia|pero|quindi|percio|pertanto|anche|ma|e|lo stesso|la stessa|il primo|il secondo|entrambi|costui|in tal|in questo|in questa|a questo|per questo|di conseguenza|al contrario|invece|a lui|a lei|di lui|di lei|lui|lei|loro|altri|altre|altra|altro|altrimenti|ad esempio|per esempio|successivamente|ne|vi|fu|era|erano|furono)\b"#
    private static let because = #"\b(perche|poiche|grazie|dovut|causa|quindi|permett|serv|consent|signific)"#

    static func jaccard(_ a: [String], _ b: [String]) -> Double {
        let x = Set(a), y = Set(b)
        return Double(x.intersection(y).count) / Double(max(1, x.union(y).count))
    }

    /// Le frasi piu' utili per l'argomento (e per il capitolo `focus`), senza doppioni, nell'ordine delle voci.
    static func pick(_ facts: [Fact], topic: String, focus: String = "", limit: Int = maxFacts) -> [Fact] {
        guard !facts.isEmpty else { return [] }
        let keys = keywords(topic)
        let extra = focus.isEmpty ? [] : keywords(focus).filter { !keys.contains($0) }
        let tokens = facts.map { ScriptParser.content($0.text) }
        func has(_ i: Int, _ k: String) -> Bool { tokens[i].contains { ScriptParser.sameWord(k, $0) } }
        var weight: [String: Double] = [:]
        for k in keys + extra {
            let f = Double(facts.indices.filter { has($0, k) }.count) / Double(facts.count)
            weight[k] = 1.6 - min(1, 4 * f)
        }
        let popTopic = matches(pop, ScriptParser.fold(topic))
        func score(_ i: Int) -> Double {
            let f = facts[i], t = ScriptParser.fold(f.text)
            var s = 0.0
            for k in keys where has(i, k) { s += weight[k] ?? 0 }
            for k in extra where has(i, k) { s += 2 * (weight[k] ?? 0) }
            if f.pertinente || ScriptParser.overlap(f.title, topic) { s += 0.5 }
            s += f.index == 0 ? 1.5 : f.index < 5 ? 1 : f.index < 12 ? 0.4 : 0
            if !popTopic && matches(pop, t) { s -= 1.3 }
            s -= 0.35 * Double(f.article)
            if f.text.contains(where: { $0.isNumber }) { s += 0.35 }
            if matches(because, t) { s += 0.3 }
            if f.index > 0 && matches(dangling, t) { s -= 0.9 }
            if let p = f.da { s += (p.tipo == .utente ? 0.8 : 0) + (p.conferme.isEmpty ? 0 : 0.5) - (p.stato == .voce ? 0.6 : 0) - Double(78 - min(78, p.punti)) / 60 }
            return s - 0.03 * Double(max(0, f.text.split(separator: " ").count - 28))
        }
        let ranked = facts.indices.map { ($0, score($0)) }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
        var taken: [Int] = [], chars = 0, wiki = 0
        // la voce di Wikipedia e' lunga e vincerebbe sempre: se ci sono altri siti, al primo giro prende al massimo sei posti su dieci
        func dallaWiki(_ f: Fact) -> Bool { f.da.map { $0.host.hasSuffix("wikipedia.org") || $0.host.hasSuffix("wikidata.org") } ?? true }
        let altri = facts.contains { !dallaWiki($0) && $0.da?.stato != .voce }
        for giro in altri ? [0, 1] : [1] { for (i, _) in ranked where !taken.contains(i) {
            if taken.count >= limit { break }
            let f = facts[i]
            if giro == 0 && (dallaWiki(f) ? wiki >= limit * 6 / 10 : f.da?.stato == .voce) { continue }
            if !f.pertinente && !ScriptParser.overlap(topic + " " + focus, f.text + " " + f.title) { continue }
            if taken.contains(where: { jaccard(tokens[i], tokens[$0]) > 0.5 }) || chars + f.text.count > maxChars { continue }
            if giro == 0 && dallaWiki(f) { if chars + f.text.count > maxChars * 6 / 10 { continue }; wiki += 1 }
            taken.append(i)
            chars += f.text.count
        } }
        return taken.sorted().map { facts[$0] }
    }

    // MARK: - Blocco per i prompt

    static let rules = "\nCOME USARE I FATTI: scrivi SOLO cose che si leggono nei fatti numerati, con parole tue. In fondo a ogni frase metti il numero del fatto usato tra parentesi quadre, per esempio [2]. "
        + "Numeri, date e nomi: solo quelli scritti nei fatti, copiati uguali. Una domanda non ha numero. "
        + "Se i fatti non parlano dell'argomento, rispondi solo {\"mancano\": \"cosa manca\"}."

    /// `cite`: true per chi scrive il copione o un capitolo, false per Critico e scaletta.
    static func block(_ facts: [Fact], cite: Bool) -> String {
        guard !facts.isEmpty else { return "" }
        var rows: [String] = [], last = ""
        for (i, f) in facts.enumerated() {
            rows.append("[\(i + 1)] " + (f.title != last ? "(\(f.title)) " : "") + Fiducia.detto(f))
            last = f.title
        }
        // le parole dell'addestramento restano uguali quando la fonte e' solo Wikipedia
        let siti = facts.allSatisfy { $0.da == nil || $0.da?.sito == "Wikipedia" } ? "da Wikipedia" : "da piu' siti"
        return "\n\nFATTI NUMERATI (\(siti)):\n" + rows.joined(separator: "\n") + (cite ? rules : "")
    }

    // MARK: - Citazioni

    private static let cite = try! NSRegularExpression(pattern: #"\s*\[\s*(\d{1,2}(?:\s*[,;e]\s*\d{1,2})*)\s*\](\s*\.)?"#)

    /// Testo senza [n] + le frasi con i loro numeri, nell'ordine in cui compaiono.
    static func splitCitations(_ raw: String) -> (text: String, cites: [Citation]) {
        let ns = raw as NSString
        func tail(_ s: String) -> String {
            (s.split(omittingEmptySubsequences: false, whereSeparator: { "\"“”\n".contains($0) }).last.map(String.init) ?? "").trimmingCharacters(in: .whitespaces)
        }
        var out = "", cites: [Citation] = [], pos = 0
        for m in cite.matches(in: raw, range: NSRange(location: 0, length: ns.length)) {
            let piece = ns.substring(with: NSRange(location: pos, length: m.range.location - pos))
            var before = tail(piece)
            if before.isEmpty {
                let all = ns.substring(to: m.range.location).trimmingCharacters(in: CharacterSet(charactersIn: "\" ,\n”"))
                before = tail(all)
            }
            let ids = ns.substring(with: m.range(at: 1)).split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            cites.append(Citation(text: before, ids: ids))
            out += piece
            if m.range(at: 2).location != NSNotFound, let c = out.last, !".!?".contains(c) { out += "." }
            pos = m.range.location + m.range.length
        }
        return (out + ns.substring(from: pos), cites)
    }

    static func cited(_ line: String, _ cites: [Citation]) -> [Int] {
        let b = ScriptParser.words(line)
        guard !b.isEmpty else { return [] }
        for c in cites {
            let a = ScriptParser.words(c.text)
            if a.isEmpty { continue }
            if a == b || jaccard(a, b) >= 0.7 || (a.count >= 4 && b.joined(separator: " ").contains(a.joined(separator: " "))) { return c.ids }
        }
        return []
    }

    /// Il modello dice che i fatti non bastano: cosa manca, oppure nil.
    static func declined(_ raw: String) -> String? {
        guard let s = ScriptParser.loose(raw)?.value.get(["mancano"])?.string?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        return s
    }

    // MARK: - Numeri e date

    enum Quantity: Hashable { case value(Double), century(Int) }

    private static let units: [String: Double] = ["due": 2, "tre": 3, "quattro": 4, "cinque": 5, "sei": 6, "sette": 7, "otto": 8, "nove": 9, "dieci": 10, "undici": 11, "dodici": 12,
        "tredici": 13, "quattordici": 14, "quindici": 15, "sedici": 16, "diciassette": 17, "diciotto": 18, "diciannove": 19, "venti": 20, "trenta": 30, "quaranta": 40, "cinquanta": 50,
        "sessanta": 60, "settanta": 70, "ottanta": 80, "novanta": 90, "cento": 100, "duecento": 200, "trecento": 300, "quattrocento": 400, "cinquecento": 500, "seicento": 600,
        "settecento": 700, "ottocento": 800, "novecento": 900, "mille": 1000, "duemila": 2000, "tremila": 3000, "quattromila": 4000, "cinquemila": 5000, "diecimila": 10000, "centomila": 100_000]
    private static let multipliers: [String: Double] = ["mila": 1e3, "mille": 1e3, "milione": 1e6, "milioni": 1e6, "miliardo": 1e9, "miliardi": 1e9]
    private static let centuries: [String: Int] = ["duecento": 13, "trecento": 14, "quattrocento": 15, "cinquecento": 16, "seicento": 17, "settecento": 18, "ottocento": 19, "novecento": 20]
    private static let ordinals: [String: Int] = ["primo": 1, "secondo": 2, "terzo": 3, "quarto": 4, "quinto": 5, "sesto": 6, "settimo": 7, "ottavo": 8, "nono": 9, "decimo": 10,
        "undicesimo": 11, "dodicesimo": 12, "tredicesimo": 13, "quattordicesimo": 14, "quindicesimo": 15, "sedicesimo": 16, "diciassettesimo": 17, "diciottesimo": 18, "diciannovesimo": 19,
        "ventesimo": 20, "ventunesimo": 21]
    private static let about: Set<String> = ["circa", "quasi", "oltre", "piu", "meno", "intorno", "attorno"]
    private static let beforeCentury: Set<String> = ["nel", "del", "dell", "nell", "dall", "all", "sull", "dal", "il", "l", "al", "primo", "tardo", "pieno", "fine"]
    private static let seiBefore: Set<String> = ["tu", "ci", "ti", "che", "non", "se"]
    private static let seiAfter: Set<String> = ["tu", "un", "una", "il", "la", "lo", "in", "a", "gia", "piu", "stato", "stata", "mai", "pronto", "pronta", "sicuro", "sicura", ""]

    private static func roman(_ w: String) -> Int {
        let v: [Character: Int] = ["I": 1, "V": 5, "X": 10, "L": 50, "C": 100, "D": 500, "M": 1000]
        let n = w.compactMap { v[$0] }
        return n.indices.reduce(0) { $0 + ($1 + 1 < n.count && n[$1 + 1] > n[$1] ? -n[$1] : n[$1]) }
    }
    private static func all(_ pattern: String, _ s: String) -> [[String]] {
        guard let r = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = s as NSString
        return r.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
        }
    }

    static func numbers(_ text: String) -> [(what: Quantity, about: Bool)] {
        let t = text.replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "`", with: "'")
        var out: [(what: Quantity, about: Bool)] = all(#"\b([IVXLCDM]{1,6})\s+(?:secolo|sec\b)"#, t).map { (.century(roman($0[1])), false) }
        let raw = all("(?<!\\d)\\d{1,3}(?:[.,\\u00a0 ]\\d{3})+(?!\\d)(?:,\\d+)?|\\d+(?:[.,]\\d+)?|[^\\W\\d_]+", t).map { $0[0] }
        let low = raw.map { ScriptParser.fold($0) }
        for i in raw.indices {
            let w = low[i], next = i + 1 < low.count ? low[i + 1] : "", prev = i > 0 ? low[i - 1] : ""
            var v: Double
            if raw[i].first?.isNumber == true {
                if matches("^\\d{1,3}(?:[. \\u00a0]\\d{3})+(?:,\\d+)?$", raw[i]) {
                    v = Double(swap("[. \\u00a0]", raw[i], "").replacingOccurrences(of: ",", with: ".")) ?? 0
                } else { v = Double(raw[i].replacingOccurrences(of: ",", with: ".")) ?? 0 }
            } else if let c = centuries[w], multipliers[next] == nil, i == 0 || beforeCentury.contains(prev), raw[i].first?.isUppercase == true {
                out.append((.century(c), false)); continue
            } else if let o = ordinals[w], next == "secolo" {
                out.append((.century(o), false)); continue
            } else if w == "sei" && (seiBefore.contains(prev) || seiAfter.contains(next)) { continue }
            else if let u = units[w] { v = u }
            else if w == "un" && multipliers[next] != nil { v = 1 }
            else if w.hasSuffix("mila"), let u = units[String(w.dropLast(4))] { v = u * 1000 }
            else { continue }
            if let m = multipliers[next], w != "mille" { v *= m }
            let near = Set([prev, i > 1 ? low[i - 2] : "", i > 2 ? low[i - 3] : ""])
            out.append((.value(v), !near.isDisjoint(with: about)))
        }
        return out
    }

    private static func numberOK(_ n: (what: Quantity, about: Bool), _ have: [(what: Quantity, about: Bool)]) -> Bool {
        have.contains { h in
            switch (n.what, h.what) {
            case (.century(let a), .century(let b)): return a == b
            case (.century(let a), .value(let y)): return y >= 1000 && y <= 2100 && Int((y - 1) / 100) + 1 == a
            case (.value, .century): return false
            case (.value(let v), .value(let y)):
                if v == y || (y < 1000 && [y * 1e3, y * 1e6, y * 1e9].contains(v)) { return true }
                return n.about && y != 0 && abs(v - y) / y <= 0.08
            }
        }
    }

    // MARK: - Nomi

    private static let okNames: Set<String> = ["terra", "sole", "luna", "iscriviti", "segui", "youtube", "shorts", "stato", "stati", "paese", "paesi", "internet", "nord", "sud", "est", "ovest", "medioevo"]

    /// Parole con la maiuscola che non aprono una frase (persone, luoghi) e sigle.
    static func names(_ text: String) -> [String] {
        var out: [String] = [], start = true
        for m in all("[^\\W_]\\w*|[.!?:«\"“…]", text) {
            let w = m[0]
            guard let c = w.first, c.isLetter || c.isNumber else { start = true; continue }
            let isRoman = matches("^[IVXLCDM]+$", w)
            if c.isUppercase && w.count >= 2 && !isRoman && (!start || w == w.uppercased()) { out.append(w) }
            start = false
        }
        return out
    }
    private static func nameOK(_ w: String, _ known: Set<String>) -> Bool {
        let f = ScriptParser.fold(w)
        return okNames.contains(f) || centuries[f] != nil || known.contains(f) || (f.count >= 4 && known.contains { ScriptParser.sameWord(f, $0) })
    }

    // MARK: - Controllo

    private static let filler: Set<String> = Set("""
    sembra pensa pensi pensare credi credere sai sapevi vedi vedere guarda guardare senti immagina prova basta serve parte cosa cose punto motivo ragione risposta domanda trucco segreto grande piccolo vero vera proprio invece nulla niente nessuno tutti qualcosa \
    resta rimane diventa arriva succede ecco oggi giorno anni anno volta vita mondo gente persone casa mano occhi storia nome chiama chiamato chiamava semplice strano incredibile curioso altro altri altra altre stesso stessa ancora sotto sopra dentro fuori insieme
    """.split(whereSeparator: { $0.isWhitespace }).map(String.init))
    static let minSupport = 0.34

    static func isInvite(_ line: String) -> Bool { matches(#"\b(?:iscriv\w*|segui(?:ci|mi|te)?|seguite|subscribe|follow)\b"#, ScriptParser.fold(line)) }

    /// Quota delle parole importanti della frase che si ritrovano nei fatti.
    static func support(_ line: String, _ source: String) -> Double {
        let ws = ScriptParser.content(line).filter { !filler.contains($0) && !$0.allSatisfy(\.isNumber) }
        guard !ws.isEmpty else { return 1 }
        let src = ScriptParser.content(source)
        return Double(ws.filter { w in src.contains { ScriptParser.sameWord(w, $0) } }.count) / Double(ws.count)
    }

    /// Un numero vale solo se UN fatto lo contiene e parla della stessa cosa: scelto su training/fatti/prova_p2.py.
    static let minTie = 0.34
    /// "2,8 kg" e "tre chili" sono la stessa misura.
    private static func units(_ t: String) -> String {
        [(#"(?<=\d)\s*(?:kg|chilogramm[oi])\b"#, " chili"), (#"(?<=\d)\s*km\b"#, " chilometri"), (#"(?<=\d)\s*cm\b"#, " centimetri"),
         (#"(?<=\d)\s*mm\b"#, " millimetri"), (#"(?<=\d)\s*m\b"#, " metri")].reduce(t) { swap($1.0, $0, $1.1) }
    }
    /// Quota delle parole importanti della frase (tolte quelle del titolo della voce, comuni a tutti i fatti) che stanno in QUEL fatto.
    static func tie(_ line: String, _ fact: Fact) -> Double {
        let title = ScriptParser.content(fact.title)
        let ws = ScriptParser.content(units(line)).filter { w in
            !filler.contains(w) && !w.allSatisfy(\.isNumber) && !title.contains { ScriptParser.sameWord(w, $0) }
        }
        guard !ws.isEmpty else { return 1 }
        let src = ScriptParser.content(units(fact.text))
        return Double(ws.filter { w in src.contains { ScriptParser.sameWord(w, $0) } }.count) / Double(ws.count)
    }
    /// Il numero sta solo in fatti che c'entrano poco con la frase, e un altro fatto, senza quel numero, c'entra di piu'.
    private static func swapped(_ n: (what: Quantity, about: Bool), _ line: String, _ facts: [Fact]) -> Bool {
        var best = -1.0, other = 0.0
        for f in facts {
            let t = tie(line, f)
            if numberOK(n, numbers("\(f.title). \(f.text)")) { best = max(best, t) } else { other = max(other, t) }
        }
        return best >= 0 && best < minTie && other > best
    }

    /// Problemi della frase; [] = tutto si ritrova nei fatti. `extra`: nome e nicchia del canale, titoli dei capitoli.
    static func verify(_ line: String, facts: [Fact], topic: String, extra: String = "", last: Bool = false) -> [String] {
        let source = facts.map { "\($0.title). \($0.text)" + ($0.da.map { ". \($0.sito)" } ?? "") }.joined(separator: " ") + " " + topic
        var out: [String] = []
        let have = numbers(source + " " + extra), free = numbers(topic + " " + extra)
        for n in numbers(line) {
            // "due inventori", "tre passaggi": conteggi, non dati
            if case .value(let v) = n.what, v <= 3, !matches(#"(?<![\d.,])[123](?![\d.,]*\d)"#, line) { continue }
            if !numberOK(n, have) {
                switch n.what {
                case .century(let c): out.append("numero \(c)° secolo")
                case .value(let v): out.append("numero " + String(format: "%g", v))
                }
            } else if !numberOK(n, free), swapped(n, line, facts) {
                // il numero esiste, ma nel fatto di un'altra cosa: "il polpo ha 8 cuori"
                switch n.what {
                case .century(let c): out.append("numero \(c)° secolo preso da un altro fatto")
                case .value(let v): out.append("numero " + String(format: "%g", v) + " preso da un altro fatto")
                }
            }
        }
        let known = Set(ScriptParser.words(source + " " + extra))
        // in tedesco ogni sostantivo ha la maiuscola: i nomi non si distinguono
        for w in ScriptParser.language(line) == "de" ? [] : names(line) where !nameOK(w, known) { out.append("nome \(w)") }
        if !(last && isInvite(line)) && !line.hasSuffix("?") {
            let s = support(line, source)
            if s < minSupport { out.append("non si trova nei fatti (\(Int((s * 100).rounded()))%)") }
        }
        return out
    }

    static func audit(_ lines: [String], cites: [Citation], facts: [Fact], topic: String, extra: String = "") -> [Checked] {
        lines.enumerated().map { i, l in
            Checked(line: l, ids: cited(l, cites).filter { (1...max(1, facts.count)).contains($0) && !facts.isEmpty },
                    problems: verify(l, facts: facts, topic: topic, extra: extra, last: i == lines.count - 1))
        }
    }

    /// Titoli e nomi dei capitoli: niente numeri, date o nomi che non siano nelle fonti.
    static func holds(_ s: String, facts: [Fact], topic: String, extra: String) -> Bool {
        !audit([s], cites: [], facts: facts, topic: topic, extra: extra)[0].isFalse && Fiducia.daTitolo(s, fatti: facts, tema: topic, extra: extra)
    }
    /// Descrizione senza le frasi false (gli hashtag restano); nil = non resta niente.
    static func trueText(_ text: String, facts: [Fact], topic: String, extra: String) -> String? {
        let tags = text.split(whereSeparator: { $0.isWhitespace }).filter { $0.hasPrefix("#") }.joined(separator: " ")
        let body = text.split(whereSeparator: { $0.isWhitespace }).filter { !$0.hasPrefix("#") }.joined(separator: " ")
        let good = ScriptParser.splitSentences(body).filter { holds($0, facts: facts, topic: topic, extra: extra) }
        return good.isEmpty ? nil : (good + (tags.isEmpty ? [] : [tags])).joined(separator: " ")
    }
    /// Il testo finale del video si puo' pubblicare senza che lo legga una persona? Nessun numero o nome fuori dalle fonti,
    /// e al massimo un quarto delle frasi lontane da quello che dicono. Non prova che ogni frase sia vera.
    static func trusted(_ lines: [String], facts: [Fact], topic: String, extra: String) -> Bool {
        guard facts.count >= minFacts, !lines.isEmpty else { return false }
        let all = audit(lines, cites: [], facts: facts, topic: topic, extra: extra)
        // un dato di un sito solo va attribuito; una voce va chiamata voce
        guard Fiducia.attribuisci(lines, fatti: facts, tema: topic, extra: extra) == lines else { return false }
        return !all.contains(where: \.isFalse) && all.filter { !$0.problems.isEmpty }.count * 4 <= all.count
    }

    // MARK: - Correzione di una frase

    static let rewriteSystem = "Correggi una frase di un video usando solo il fatto dato. Rispondi solo con la frase corretta, senza commenti."
    static func rewritePrompt(_ line: String, problems: [String], fact: Fact) -> String {
        "Fatto: \(fact.title): \(fact.text)\nFrase da correggere: \(line)\nErrori: \(problems.joined(separator: ", ")) (non c'e' nel fatto)\n\n"
            + "Riscrivi la frase: massimo 20 parole, facile da dire ad alta voce, solo cose scritte nel fatto."
    }
    static func closest(_ line: String, ids: [Int], facts: [Fact]) -> Fact? {
        if let i = ids.first, facts.indices.contains(i - 1) { return facts[i - 1] }
        return facts.max { support(line, $0.text) < support(line, $1.text) }
    }

    // MARK: - Accenti: "perche'" -> "perché" (la voce legge male l'apostrofo al posto dell'accento)

    private static let accented: [String: String] = ["perche": "perché", "poiche": "poiché", "finche": "finché", "affinche": "affinché", "benche": "benché", "anziche": "anziché", "cosicche": "cosicché",
        "ne": "né", "se": "sé", "piu": "più", "puo": "può", "gia": "già", "giu": "giù", "cio": "ciò", "cosi": "così", "e": "è", "c'e": "c'è", "cioe": "cioè", "pero": "però", "percio": "perciò",
        "la": "là", "li": "lì", "lassu": "lassù", "quaggiu": "quaggiù", "laggiu": "laggiù", "meta": "metà", "ventitre": "ventitré", "caffe": "caffè", "tribu": "tribù", "virtu": "virtù",
        "gioventu": "gioventù", "schiavitu": "schiavitù"]
    private static let keepApostrophe: Set<String> = ["po", "mo", "di", "fa", "va", "da", "sta", "be", "to", "ca", "te", "tre", "si"]
    private static let accentPattern = try! NSRegularExpression(pattern: "(?<!\\w)((?:c['’])?[A-Za-zàèéìòù]+)['’](?=$|[\\s.,;:!?)\\]\"”])")

    static func accents(_ s: String) -> String {
        let ns = s as NSString
        var out = "", pos = 0
        for m in accentPattern.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: pos, length: m.range.location - pos))
            pos = m.range.location + m.range.length
            let w = ns.substring(with: m.range(at: 1)), low = w.lowercased().replacingOccurrences(of: "’", with: "'")
            var r: String?
            if keepApostrophe.contains(low) { r = nil }
            else if let a = accented[low] { r = a }
            else if matches("(?:it|t|lt|nt|rt)a$", low) && low.count > 2 || matches("(?:era|ira|ora|ara)$", low) && low.count > 3 { r = low.dropLast() + "à" }
            else if matches("(?:ro|to|no|co|so|vo|do|lo|go|zo|po|bo|io)$", low) && low.count > 3 { r = low.dropLast() + "ò" }
            else if low.hasSuffix("che") { r = low.dropLast() + "é" }
            else if matches("(?:edi|udi|idi|odi|ri|ni|pi|ti|ci|ui|li|gi|vi)$", low) && low.count > 3 { r = low.dropLast() + "ì" }
            if let r { out += w.first?.isUppercase == true ? r.prefix(1).uppercased() + r.dropFirst() : r } else { out += ns.substring(with: m.range) }
        }
        return out + ns.substring(from: pos)
    }
}

extension AgentTeam {
    /// Esito del controllo dei fatti su un copione o un capitolo.
    struct Grounded {
        var lines: [String]
        /// Per ogni frase i numeri dei fatti usati (per mostrare le fonti).
        var sources: [[Int]]
        var rewritten = 0
        var dropped = 0
    }

    /// Controlla ogni frase: quelle con numeri, date o nomi che non sono nei fatti si riscrivono (una prova), altrimenti si tolgono.
    /// nil = dopo il controllo restano troppo poche frasi: il testo va rifatto.
    func grounded(_ lines: [String], cites: [Grounding.Citation], facts: [Grounding.Fact], topic: String, extra: String, minimum: Int = 4) async -> Grounded? {
        guard !facts.isEmpty else { return Grounded(lines: lines, sources: lines.map { _ in [] }) }
        var out = Grounded(lines: [], sources: [])
        for c in Grounding.audit(lines, cites: cites, facts: facts, topic: topic, extra: extra) {
            var line = c.line
            let copia = Fiducia.copiata(c.line, fatti: facts)
            if c.isFalse || copia {
                let why = (c.problems + (copia ? ["copiata da un articolo"] : [])).joined(separator: ", ")
                guard let engine, let fact = Grounding.closest(c.line, ids: c.ids, facts: facts),
                      let raw = try? await chiedi(engine, Grounding.rewriteSystem, Grounding.rewritePrompt(c.line, problems: c.problems + (copia ? ["parole uguali all'articolo, usa parole tue"] : []), fact: fact), tetto: 100),
                      let new = ScriptParser.tidy([Grounding.splitCitations(ScriptParser.stripNoise(raw)).text], truncated: false, maximum: 1, minimum: 0).first,
                      !Grounding.audit([new], cites: [], facts: facts, topic: topic, extra: extra)[0].isFalse, !Fiducia.copiata(new, fatti: facts),
                      !(out.lines + lines.filter { $0 != c.line }).contains(where: { ScriptParser.similar($0, new) })
                else {
                    out.dropped += 1
                    await log("Controllo fatti", "frase tolta (\(why)): \(c.line)")
                    continue
                }
                out.rewritten += 1
                await log("Controllo fatti", "frase corretta (\(why)): \(c.line) -> \(new)")
                line = new
            }
            out.lines.append(Grounding.accents(line))
            out.sources.append(c.ids)
        }
        let prima = out.lines
        out.lines = Fiducia.attribuisci(prima, fatti: facts, tema: topic, extra: extra)
        for (a, b) in zip(prima, out.lines) where a != b { await log("Controllo fatti", "detta la fonte: \(b)") }
        return out.lines.count >= minimum ? out : nil
    }
}
