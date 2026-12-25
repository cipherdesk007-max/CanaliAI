import Foundation

/// Da dove si parte per trovare le pagine: indirizzi da chiamare e lettura delle risposte. Qui niente rete.
/// Tutti servizi gratuiti e senza chiavi. Google News RSS non c'e': i suoi termini parlano di uso personale e non commerciale.
enum Cercatori {
    struct Trovata: Hashable, Sendable {
        var url: URL
        var titolo: String
        var data: Date? = nil
        /// Testo gia' completo (note ufficiali di Steam, feed con il testo intero).
        var testo = ""
        var sito: String? = nil
        var ufficiale = false
    }

    static func indirizzo(_ base: String, _ q: [(String, String)]) -> URL? {
        guard var c = URLComponents(string: base) else { return nil }
        c.queryItems = q.map { URLQueryItem(name: $0.0, value: $0.1) }
        // il "+" nelle ricerche ("C++") altrimenti arriva come uno spazio
        let testo = (c.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B")
        c.percentEncodedQuery = testo
        return c.url
    }

    // MARK: - Notizie: GDELT (dati aperti, da citare con un link)

    private static let lingueGDELT = ["it": "italian", "en": "english", "es": "spanish", "fr": "french", "de": "german", "pt": "portuguese"]
    /// GDELT vuole parole di almeno 3 lettere: "GTA 6" si cerca come frase.
    static func gdelt(_ parole: [String], lingua: String, tempo: String = "3m") -> URL? {
        guard let l = lingueGDELT[lingua] else { return nil }
        var pezzi: [String] = []
        for p in parole.prefix(5).map({ $0.filter { $0.isLetter || $0.isNumber } }) where !p.isEmpty {
            if p.count < 3, let u = pezzi.last { pezzi[pezzi.count - 1] = "\"" + (u + " " + p).replacingOccurrences(of: "\"", with: "") + "\"" } else if p.count >= 3 { pezzi.append(p) }
        }
        guard !pezzi.isEmpty else { return nil }
        return indirizzo("https://api.gdeltproject.org/api/v2/doc/doc", [("query", pezzi.joined(separator: " ") + " sourcelang:\(l)"), ("mode", "ArtList"), ("format", "json"), ("maxrecords", "25"), ("timespan", tempo), ("sort", "HybridRel")])
    }
    static func leggiGdelt(_ d: Data) -> [Trovata] {
        struct R: Decodable { struct A: Decodable { let url: String; let title: String?; let seendate: String? }; let articles: [A]? }
        return ((try? JSONDecoder().decode(R.self, from: d))?.articles ?? []).compactMap { a in
            URL(string: a.url).map { Trovata(url: $0, titolo: a.title ?? "", data: a.seendate.flatMap { Estrattore.giorno($0) }) }
        }
    }

    // MARK: - Studi scientifici: Europe PMC (servizio pubblico, senza chiave)

    static func scienza(_ parole: [String]) -> URL? {
        guard parole.count >= 1 else { return nil }
        return indirizzo("https://www.ebi.ac.uk/europepmc/webservices/rest/search", [("query", parole.prefix(5).joined(separator: " AND ") + " AND HAS_ABSTRACT:Y"), ("format", "json"), ("resultType", "core"), ("pageSize", "6")])
    }
    /// Riassunti degli studi: si usano come fatti da riscrivere, mai copiati.
    static func leggiScienza(_ d: Data) -> [Trovata] {
        struct R: Decodable { struct L: Decodable { let result: [P] }; struct P: Decodable { let id: String?; let source: String?; let title: String?; let journalTitle: String?; let abstractText: String?; let firstPublicationDate: String? }; let resultList: L? }
        return ((try? JSONDecoder().decode(R.self, from: d))?.resultList?.result ?? []).compactMap { p in
            guard let i = p.id, let s = p.source, let t = p.title, let a = p.abstractText, let u = URL(string: "https://europepmc.org/article/\(s)/\(i)") else { return nil }
            let testo = Estrattore.entita(a.replacingOccurrences(of: #"<h4>.*?</h4>"#, with: " ", options: .regularExpression).replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)).trimmingCharacters(in: .whitespacesAndNewlines)
            return testo.count < 120 ? nil : Trovata(url: u, titolo: t, data: p.firstPublicationDate.flatMap { Estrattore.giorno($0) }, testo: testo, sito: p.journalTitle ?? "Europe PMC")
        }
    }

    // MARK: - RSS e Atom

    static func leggiFeed(_ testo: String, base: URL) -> [Trovata] {
        let r = Estrattore.albero(testo, xml: true)
        return r.tutti(["item", "entry"]).prefix(40).compactMap { n in
            func t(_ nomi: [String]) -> String? { nomi.lazy.compactMap { x in n.figli.first { $0.tag == x } }.first?.intero.trimmingCharacters(in: .whitespacesAndNewlines) }
            let link = n.figli.filter { $0.tag == "link" }
            let h = link.first { ($0.attr["rel"] ?? "alternate") == "alternate" && $0.attr["href"] != nil }?.attr["href"] ?? link.first?.intero.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let h, let u = URL(string: h, relativeTo: base)?.absoluteURL, u.host != nil else { return nil }
            let corpo = t(["content:encoded", "content"]).map { Estrattore.leggi("<body><article>\($0)</article></body>", url: u).testo } ?? ""
            return Trovata(url: u, titolo: Estrattore.entita(t(["title"]) ?? ""), data: t(["pubdate", "published", "dc:date", "updated"]).flatMap { Estrattore.giorno($0) }, testo: corpo.count > 600 ? corpo : "")
        }
    }
    static func eFeed(_ testo: String) -> Bool {
        testo.prefix(1200).range(of: #"<(?:rss|feed|rdf:RDF)[\s>]"#, options: .regularExpression) != nil
    }
    /// Blog ufficiali con un feed pubblico, per argomenti che li riguardano. Se un indirizzo cambia si va avanti senza.
    static func feedUfficiali(_ tema: String) -> [URL] {
        let t = ScriptParser.fold(tema)
        func ha(_ p: String) -> Bool { t.range(of: "\\b(?:\(p))\\b", options: .regularExpression) != nil }
        var out: [String] = []
        if ha("playstation|ps5|ps6|gta|videogioc\\w*") { out.append("https://blog.playstation.com/feed/") }
        if ha("xbox|gta|videogioc\\w*") { out.append("https://news.xbox.com/en-us/feed/") }
        if ha("nasa|spazio|marte|luna|artemis|astronaut\\w*|pianet\\w*|telescopio") { out.append("https://www.nasa.gov/feed/") }
        return out.compactMap { URL(string: $0) }
    }

    // MARK: - Steam (note ufficiali dei giochi)

    static func steam(_ id: String) -> URL? { indirizzo("https://api.steampowered.com/ISteamNews/GetNewsForApp/v2/", [("appid", id), ("count", "8"), ("maxlength", "6000"), ("format", "json")]) }
    static func leggiSteam(_ d: Data) -> [Trovata] {
        struct R: Decodable {
            struct N: Decodable { struct I: Decodable { let title: String; let url: String; let contents: String; let date: Double; let feedname: String?; let is_external_url: Bool? }; let newsitems: [I] }
            let appnews: N
        }
        return ((try? JSONDecoder().decode(R.self, from: d))?.appnews.newsitems ?? []).compactMap { n in
            // solo gli annunci di chi fa il gioco: gli articoli dei giornali qui sono tagliati
            guard n.feedname == "steam_community_announcements", let u = URL(string: n.url) else { return nil }
            let testo = n.contents.replacingOccurrences(of: #"\[/?(?:p|list|\*|h\d|b|i|u|url|img|br|quote|table|tr|td)[^\]]*\]"#, with: "\n", options: [.regularExpression, .caseInsensitive])
            return Trovata(url: u, titolo: n.title, data: Date(timeIntervalSince1970: n.date), testo: testo, sito: "Steam", ufficiale: true)
        }
    }

    // MARK: - Wikidata: data, sito ufficiale, wiki di settore

    struct Scheda: Sendable {
        var nome = "", ufficiali: [URL] = [], steam: String?, fandom: (wiki: String, voce: String)?, date: [(cosa: String, giorno: String)] = [], inglese: String?
    }
    static func wikidata(_ id: String) -> URL? {
        indirizzo("https://www.wikidata.org/w/api.php", [("action", "wbgetentities"), ("format", "json"), ("ids", id), ("props", "claims|labels|sitelinks"), ("languages", "it|en"), ("sitefilter", "enwiki")])
    }
    /// P856 sito ufficiale, P1733 numero su Steam, P6262 voce su Fandom ("wiki:Titolo"), P577 uscita, P571 fondazione, P569/P570 nascita e morte.
    static func leggiWikidata(_ d: Data, id: String) -> Scheda? {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let e = (j["entities"] as? [String: Any])?[id] as? [String: Any] else { return nil }
        var s = Scheda()
        let l = e["labels"] as? [String: [String: Any]]
        s.nome = (l?["it"]?["value"] ?? l?["en"]?["value"]) as? String ?? ""
        s.inglese = (e["sitelinks"] as? [String: [String: Any]])?["enwiki"]?["title"] as? String
        let c = e["claims"] as? [String: [[String: Any]]] ?? [:]
        func valori(_ p: String) -> [Any] {
            let r = (c[p] ?? []).filter { ($0["rank"] as? String) != "deprecated" }
            let migliori = r.filter { ($0["rank"] as? String) == "preferred" }
            return (migliori.isEmpty ? r : migliori).compactMap { (($0["mainsnak"] as? [String: Any])?["datavalue"] as? [String: Any])?["value"] }
        }
        s.ufficiali = valori("P856").compactMap { ($0 as? String).flatMap { URL(string: $0) } }
        s.steam = valori("P1733").first as? String
        if let f = valori("P6262").first as? String, let p = f.firstIndex(of: ":") {
            let w = String(f[..<p])
            if w.range(of: #"^[a-z0-9-]{2,40}$"#, options: .regularExpression) != nil { s.fandom = (w, String(f[f.index(after: p)...]).replacingOccurrences(of: "_", with: " ")) }
        }
        for (p, cosa) in [("P577", "uscita"), ("P571", "fondazione"), ("P569", "nascita"), ("P570", "morte")] {
            // una data sola e precisa al giorno: con piu' date (paesi, versioni) non si sa quale dire
            let v = valori(p).compactMap { $0 as? [String: Any] }
            guard v.count == 1, v[0]["precision"] as? Int == 11, let t = v[0]["time"] as? String, t.hasPrefix("+") else { continue }
            s.date.append((cosa, String(t.dropFirst().prefix(10))))
        }
        return s
    }

    // MARK: - Fandom (testo CC BY-SA, da citare)

    static func fandomCerca(_ wiki: String, _ q: String) -> URL? {
        indirizzo("https://\(wiki).fandom.com/api.php", [("action", "query"), ("format", "json"), ("list", "search"), ("srsearch", String(q.prefix(200))), ("srlimit", "2")])
    }
    static func fandomVoce(_ wiki: String, _ titolo: String) -> URL? {
        indirizzo("https://\(wiki).fandom.com/api.php", [("action", "parse"), ("format", "json"), ("page", titolo), ("prop", "text"), ("redirects", "1"), ("disabletoc", "1")])
    }
    static func leggiFandomCerca(_ d: Data) -> [String] {
        struct R: Decodable { struct Q: Decodable { struct H: Decodable { let title: String }; let search: [H] }; let query: Q }
        return ((try? JSONDecoder().decode(R.self, from: d))?.query.search ?? []).map(\.title)
    }
    static func leggiFandomVoce(_ d: Data, wiki: String) -> Articolo? {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let p = j["parse"] as? [String: Any], let titolo = p["title"] as? String else { return nil }
        let html = (p["text"] as? [String: Any])?["*"] as? String ?? p["text"] as? String ?? ""
        let via = titolo.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? titolo
        guard let u = URL(string: "https://\(wiki).fandom.com/wiki/\(via)") else { return nil }
        var a = Estrattore.leggi("<body><article>\(html)</article></body>", url: u)
        a.titolo = titolo; a.sito = "Fandom"
        return a
    }
}
