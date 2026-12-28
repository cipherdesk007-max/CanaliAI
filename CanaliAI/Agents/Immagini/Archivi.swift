import Foundation

/// Una foto o un filmato trovato in un archivio, gia' con licenza buona.
struct Candidata: Codable, Hashable {
    var credito: CreditoImmagine
    var file: URL               // la versione da scaricare
    var larga: Int
    var alta: Int
    var filmato = false
    var parole: String          // titolo, descrizione e categorie in minuscolo: per capire se c'entra
    var raffigura = false       // l'archivio dichiara che ritrae proprio il soggetto
    var ordine: Int
    /// Fotografia premiata dall'archivio: 2 in vetrina, 1 di qualita'.
    var premio = 0
}

/// Archivi con API ufficiale senza chiave. Qui solo indirizzi, lettura delle risposte e scelta: niente rete, cosi' si prova con risposte salvate.
///  - Wikimedia Commons (MediaWiki Action API): licenza per ogni file; si chiede gia' filtrata con i dati strutturati (P275/P6216).
///  - NASA Image and Video Library (images-api.nasa.gov): materiale NASA senza diritti, salvo dove e' scritto altro; marchi NASA e persone esclusi.
///  - Openverse (WordPress Foundation): cerca in musei e raccolte CC. Senza chiave concede pochissime ricerche al giorno: e' solo l'ultima riserva.
enum Archivi {
    // MARK: indirizzi

    private static func url(_ base: String, _ q: [(String, String)]) -> URL {
        var c = URLComponents(string: base)!
        c.queryItems = q.map { URLQueryItem(name: $0.0, value: $0.1) }
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url!
    }
    /// CC0, CC BY 2.0/2.5/3.0/4.0 oppure pubblico dominio, secondo i dati strutturati di Commons.
    static let licenzeCommons = "haswbstatement:P275=Q6938433|P275=Q19125117|P275=Q18810331|P275=Q14947546|P275=Q18810333|P275=Q20007257|P6216=Q19652"

    /// Chi e' il soggetto: voce di Wikipedia in italiano, nome inglese, elemento Wikidata e descrizione breve. Fino a 50 titoli insieme.
    static func soggetti(_ titoli: [String]) -> URL {
        url("https://it.wikipedia.org/w/api.php", [("action", "query"), ("format", "json"), ("formatversion", "2"), ("redirects", "1"), ("prop", "pageprops|description|langlinks"),
            ("lllang", "en"), ("lllimit", "500"), ("ppprop", "wikibase_item|disambiguation"), ("titles", titoli.prefix(50).joined(separator: "|"))])
    }
    enum Modo { case ritrae, testo }
    static func commons(_ s: Soggetto, _ modo: Modo) -> URL {
        let cosa: String
        switch modo {
        case .ritrae: cosa = "haswbstatement:P180=\(s.elemento)"
        case .testo: cosa = s.inglese.contains(" ") ? "\"\(s.inglese)\"" : s.inglese
        }
        return url("https://commons.wikimedia.org/w/api.php", [("action", "query"), ("format", "json"), ("formatversion", "2"), ("generator", "search"), ("gsrnamespace", "6"), ("gsrlimit", "40"),
            ("gsrsearch", "\(cosa) filetype:bitmap filew:>1400 \(licenzeCommons)"), ("prop", "imageinfo"), ("iiprop", "url|size|mime|extmetadata"), ("iiurlwidth", "1920"),
            ("iiextmetadatafilter", "LicenseShortName|LicenseUrl|Artist|ImageDescription|Restrictions|Categories|ObjectName|Attribution")])
    }
    static func nasa(_ s: Soggetto, filmati: Bool) -> URL {
        url("https://images-api.nasa.gov/search", [("q", s.inglese), ("media_type", filmati ? "video" : "image"), ("page_size", "60")])
    }
    static func nasaFile(_ id: String) -> URL { URL(string: "https://images-api.nasa.gov/asset/")!.appendingPathComponent(id) }
    /// Solo raccolte che curano i propri diritti: niente Flickr, dove la licenza la mette chi carica.
    static let fontiOpenverse = "stocksnap,rawpixel,met,clevelandmuseum,smithsonian_national_museum_of_natural_history,smithsonian_zoo_and_conservation,smithsonian_air_and_space_museum,inaturalist,nasa,spacex"
    static func openverse(_ s: Soggetto) -> URL {
        url("https://api.openverse.org/v1/images/", [("q", s.inglese), ("license", "cc0,pdm,by"), ("source", fontiOpenverse), ("extension", "jpg"), ("size", "large"), ("page_size", "20"), ("mature", "false")])
    }

    // MARK: lettura

    private static func oggetto(_ d: Data) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] }
    /// Il motore di ricerca di Wikipedia e Commons a volte risponde 200 ma "troppo occupato": va riprovato, non e' "nessun risultato".
    static func occupato(_ d: Data) -> Bool {
        guard let e = oggetto(d)?["error"] as? [String: Any], let c = e["code"] as? String else { return false }
        return ["cirrussearch-too-busy-error", "maxlag", "ratelimited", "readonly"].contains(c)
    }

    static func leggiSoggetti(_ d: Data) -> [String: Soggetto] {
        guard let q = oggetto(d)?["query"] as? [String: Any], let pagine = q["pages"] as? [[String: Any]] else { return [:] }
        var per: [String: Soggetto] = [:]
        for p in pagine where p["missing"] == nil {
            guard let t = p["title"] as? String, let pp = p["pageprops"] as? [String: Any], pp["disambiguation"] == nil, let el = pp["wikibase_item"] as? String,
                  let en = (p["langlinks"] as? [[String: Any]])?.first?["title"] as? String else { continue }
            per[t] = Soggetto(nome: t, inglese: en.replacingOccurrences(of: #" \([^)]*\)$"#, with: "", options: .regularExpression), elemento: el, descrizione: (p["description"] as? String ?? "").lowercased())
        }
        // si ritrova anche col nome chiesto ("Polpi" -> "Octopus vulgaris")
        for chiave in ["normalized", "redirects"] {
            for r in q[chiave] as? [[String: Any]] ?? [] { if let da = r["from"] as? String, let a = r["to"] as? String, var s = per[a] { s.altri.append(da); per[da] = s } }
        }
        return per
    }

    /// Le parole che dicono "questa non e' la foto che serve": marchi, schemi, opere d'arte, gente, animali morti, contenuti per adulti.
    static let vietate = #"\b(?:ep\.? ?\d+|episodes?|logos?|trademark|watermark\w*|screenshots?|maps?|diagrams?|charts?|graphs?|schem\w+|infographic|stamps?|banknotes?|coins?|flags?|coats? of arms|signatures?|posters?|advert\w*|album cover|book covers?|comics?|manga|anime|cartoon|folio|manuscripts?|text|labels?|sign ?boards?|qr|x-ray|radiograph|mri|histolog\w*|microtome|nude|nudity|naked|erotic\w*|sexual\w*|hentai|shunga|porn\w*|fisherman's wife|dead|carcass\w*|corpse|necropsy|dissect\w*|autopsy|slaughter\w*|butcher\w*|wound\w*|gore|surgery|taxiderm\w*|personality rights|weapons?|terror\w*|nazi|swastika|propaganda|war crimes?)\b"#
    static let arte = #"\b(?:pd-art|artworks?|paintings?|painters?|drawings?|engravings?|etchings?|lithograph\w*|illustrat\w*|watercolou?rs?|sculptures?|statues?|statuettes?|reliefs?|carvings?|fountains?|obelisk|murals?|graffiti|street art|mosaics?|tapestr\w*|embroider\w*|in art|chalk|toys?|costumes?|ewers?|ivory|figurines?|artist'?s? (?:concept|rendering|impression)|3d model|render(?:ing)?|cgi)\b"#
    static let gente = #"\b(?:people|persons?|portraits? of|m[ae]n|wom[ae]n|child(?:ren)?|girls?|boys?|bab(?:y|ies)|crowds?|crew ?members?|astronauts?|cosmonauts?|employees?|politicians?|presidents?|ministers?|scientists?|researchers?|divers?|scuba|tourists?|visitors?|ceremon\w*|conferences?|interview\w*|selfies?|wedding|soldiers?|riders?|mahout)\b"#
    static let fuori = #"\b(?:as food|for sale|markets?|dishes|cuisine|restaurants?|recipes?|frozen|cooked|grilled|fishing|fisher\w*|specimens?|museums?|skeletons?|skulls?|bones|anatom\w*|museo|aquarium|zoo)\b"#

    private static func c(_ s: String, _ re: String) -> Bool { s.range(of: re, options: [.regularExpression, .caseInsensitive]) != nil }
    /// Archivi e telefono: si leggono i JPEG e i PNG; il lato corto deve reggere uno schermo intero.
    static func misura(_ w: Int, _ h: Int) -> Bool { min(w, h) >= 900 && max(w, h) >= 1400 && Double(max(w, h)) / Double(max(1, min(w, h))) < 2.6 }

    static func leggiCommons(_ d: Data, ritrae: Bool) -> [Candidata] {
        guard let q = oggetto(d)?["query"] as? [String: Any], let pagine = q["pages"] as? [[String: Any]] else { return [] }
        return pagine.compactMap { p -> Candidata? in
            guard let id = p["pageid"] as? Int, let t = p["title"] as? String, let i = (p["imageinfo"] as? [[String: Any]])?.first, let m = i["extmetadata"] as? [String: Any],
                  let mime = i["mime"] as? String, mime == "image/jpeg" || mime == "image/png", let w = i["width"] as? Int, let h = i["height"] as? Int, misura(w, h) else { return nil }
            func v(_ k: String) -> String { Attribuzioni.pulito((m[k] as? [String: Any]).flatMap { $0["value"] as? String } ?? "", 900) }
            guard v("Restrictions").isEmpty, let lic = LicenzaImmagine(v("LicenseShortName"), url: v("LicenseUrl")) else { return nil }
            var autore = v("Attribution").isEmpty ? v("Artist") : v("Attribution")
            if ["null", "unknown", "unknown author", "unknown authorunknown author", "unknown artist"].contains(autore.lowercased()) { autore = "" }
            guard !lic.obbligo || !autore.isEmpty else { return nil }   // senza autore non si puo' attribuire
            // la versione larga 1920; per i ritagli verticali serve piu' altezza, quindi si prende il gradino dopo quando c'e'
            let piccola = i["thumburl"] as? String, grande = (i["responsiveUrls"] as? [String: Any])?["2"] as? String
            guard let u = (w > 2400 && Double(w) / Double(h) > 1 ? grande ?? piccola : piccola) ?? (i["url"] as? String), let file = URL(string: u), file.scheme == "https" else { return nil }
            let cat = v("Categories"), nome = (t.hasPrefix("File:") ? String(t.dropFirst(5)) : t).replacingOccurrences(of: #"\.\w{3,4}$"#, with: "", options: .regularExpression)
            let premio = c(cat, "featured pictures") ? 2 : c(cat, "quality images|valued images") ? 1 : 0
            return Candidata(credito: CreditoImmagine(id: "commons:\(id)", titolo: nome, autore: autore, licenza: lic, archivio: "Wikimedia Commons", pagina: "https://commons.wikimedia.org/?curid=\(id)"),
                             file: file, larga: w, alta: h, parole: "\(nome) | \(v("ImageDescription").prefix(300)) | \(cat)".lowercased(), raffigura: ritrae, ordine: p["index"] as? Int ?? 99, premio: premio)
        }.sorted { $0.ordine < $1.ordine }
    }

    static func leggiNASA(_ d: Data) -> [Candidata] {
        guard let col = oggetto(d)?["collection"] as? [String: Any], let items = col["items"] as? [[String: Any]] else { return [] }
        return items.enumerated().compactMap { n, it -> Candidata? in
            guard let x = (it["data"] as? [[String: Any]])?.first, let id = x["nasa_id"] as? String, let t = x["title"] as? String else { return nil }
            let des = x["description"] as? String ?? "", chi = [x["secondary_creator"], x["photographer"]].compactMap { $0 as? String }.joined(separator: " | ")
            // materiale di altri dentro all'archivio NASA: elaborazioni di appassionati (di solito CC BY-NC), agenzie, universita', "per gentile concessione"
            guard !c(des + " " + chi, #"©|\(c\)|copyright|courtesy|courtesty|all rights|used with permission|cc[- ]by|creative commons|image process\w* by|processed by|enhanced image by|getty|shutterstock|\besa\b|\bjaxa\b|spacex|boeing"#) else { return nil }
            let filmato = x["media_type"] as? String == "video", link = it["links"] as? [[String: Any]] ?? [], ente = x["center"] as? String ?? ""
            let firma = x["secondary_creator"] as? String ?? ""
            guard filmato || firma.isEmpty || firma.uppercased().hasPrefix("NASA") else { return nil }
            var file = nasaFile(id), w = 1920, h = 1080
            if !filmato {
                let jpg = link.filter { ($0["href"] as? String ?? "").lowercased().hasSuffix(".jpg") && ($0["width"] as? Int ?? 0) > 0 }
                let ok = jpg.filter { misura($0["width"] as? Int ?? 0, $0["height"] as? Int ?? 0) && ($0["size"] as? Int ?? 0) < 12_000_000 }
                // la piu' piccola che basta per un ritaglio verticale, altrimenti la piu' grande
                guard let l = ok.filter({ ($0["height"] as? Int ?? 0) >= 1600 }).min(by: { ($0["width"] as? Int ?? 0) < ($1["width"] as? Int ?? 0) }) ?? ok.max(by: { ($0["width"] as? Int ?? 0) < ($1["width"] as? Int ?? 0) }),
                      let u = indirizzo(l["href"] as? String ?? "") else { return nil }
                file = u; w = l["width"] as! Int; h = l["height"] as! Int
            }
            let chiavi = (x["keywords"] as? [String] ?? []).joined(separator: ", ")
            return Candidata(credito: CreditoImmagine(id: "nasa:\(id)", titolo: t, autore: firma.isEmpty ? "NASA" + (ente.isEmpty ? "" : "/\(ente)") : Attribuzioni.pulito(firma, 60), licenza: .dominio, archivio: "NASA",
                                                      pagina: "https://images.nasa.gov/details/" + (id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id)),
                             file: file, larga: w, alta: h, filmato: filmato, parole: "\(t) | \(Attribuzioni.pulito(des, 300)) | \(chiavi)".lowercased(), ordine: n + 1)
        }
    }
    /// La NASA scrive "http://" e spazi negli indirizzi: iOS vuole https e caratteri validi.
    static func indirizzo(_ s: String) -> URL? {
        let t = s.replacingOccurrences(of: "http://", with: "https://")
        return URL(string: t.contains("%") ? t : t.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? t).flatMap { $0.host == "images-assets.nasa.gov" ? $0 : nil }
    }
    /// Elenco dei file di un filmato NASA: 1080p se c'e' (serve per il ritaglio verticale), mai l'originale, che puo' pesare gigabyte.
    static func fileFilmato(_ d: Data) -> URL? {
        let f = ((oggetto(d)?["collection"] as? [String: Any])?["items"] as? [[String: Any]] ?? []).compactMap { $0["href"] as? String }
        for k in ["~large.mp4", "~medium.mp4"] { if let s = f.first(where: { $0.hasSuffix(k) }) { return indirizzo(s) } }
        return nil
    }

    static func leggiOpenverse(_ d: Data, fonti: String = fontiOpenverse) -> [Candidata] {
        (oggetto(d)?["results"] as? [[String: Any]] ?? []).enumerated().compactMap { n, x in
            guard let id = x["id"] as? String, let u = (x["url"] as? String).flatMap(URL.init), u.scheme == "https", x["mature"] as? Bool != true, let w = x["width"] as? Int, let h = x["height"] as? Int, misura(w, h),
                  let lic = LicenzaImmagine(x["license"] as? String ?? "", versione: x["license_version"] as? String, url: x["license_url"] as? String), let pagina = x["foreign_landing_url"] as? String, pagina.hasPrefix("https://"),
                  let fonte = x["source"] as? String, fonti.split(separator: ",").contains(Substring(fonte)) else { return nil }
            let autore = x["creator"] as? String ?? "", titolo = x["title"] as? String ?? "Senza titolo"
            guard !lic.obbligo || !autore.isEmpty else { return nil }
            let tag = (x["tags"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }.joined(separator: ", ")
            return Candidata(credito: CreditoImmagine(id: "openverse:\(id)", titolo: titolo, autore: autore, licenza: lic, archivio: fonte, pagina: pagina), file: u, larga: w, alta: h, parole: "\(titolo) | \(tag)".lowercased(), ordine: n + 1)
        }
    }

    // MARK: scelta

    /// Parole del soggetto ridotte alla radice: "Elephantidae" trova "elephants", "Common octopus" trova "octopus".
    static func radici(_ s: Soggetto) -> [[String]] {
        ([s.inglese, s.nome] + s.altri).map { n in
            Storpia.parole(n).filter { $0.count > 2 && !["common", "the", "del", "della", "great", "comune"].contains($0) }.map { String($0.prefix($0.count > 5 ? min(7, $0.count - 1) : $0.count)) }
        }.filter { !$0.isEmpty }
    }
    static func parla(_ c: Candidata, di s: Soggetto, soloTitolo: Bool = false) -> Bool {
        let campo = soloTitolo ? String(c.parole.split(separator: "|").first ?? "") : c.parole, w = Storpia.parole(campo)
        return radici(s).contains { nome in nome.allSatisfy { r in w.contains { $0.hasPrefix(r) } } }
    }

    /// Quanto e' adatta; nil = non si usa. `scena` = parole inglesi della frase (per preferire "sucker" quando si parla di ventose).
    static func voto(_ c: Candidata, _ s: Soggetto, verticale: Bool, scena: [String] = []) -> Double? {
        let testo = c.parole, titolo = String(testo.split(separator: "|").first ?? "")
        // le regole non valgono se e' proprio il soggetto ("statua", "scheletro", "astronauta")
        let chi = "\(s.inglese) \(s.nome) \(s.altri.joined(separator: " ")) \(s.descrizione)"
        if Self.c(titolo + " | " + testo, vietate), !Self.c(chi, vietate) { return nil }
        guard c.raffigura || parla(c, di: s, soloTitolo: !s.preciso) || (c.credito.archivio == "NASA" && parla(c, di: s)) else { return nil }
        var v = 3.0 - 0.06 * Double(min(c.ordine, 40)) + Double(c.premio) * 2.2
        if parla(c, di: s, soloTitolo: true) { v += 1.5 }
        if Self.c(testo, arte), !s.opera { v -= 7 }
        if Self.c(testo, gente), !Self.c(chi, gente) { v -= 5 }
        if Self.c(testo, fuori), !Self.c(chi, fuori) { v -= 2.5 }
        if !c.licenza.obbligo { v += 0.6 }
        let ar = Double(c.larga) / Double(c.alta)
        if verticale { v += ar < 0.9 ? 1.0 : ar < 1.2 ? 0.5 : ar > 1.8 ? -0.8 : 0 } else { v += ar > 1.3 ? 0.6 : ar < 0.9 ? -1.5 : 0 }
        if min(c.larga, c.alta) >= 1800 { v += 0.4 }
        if c.filmato {
            guard Self.c(titolo, #"time ?-?lapse|b-?roll|footage|fly-?(?:over|by|through)|visuali[sz]ation|animation|rotat|beauty|\bviews?\b"#), !Self.c(testo, #"interview|\blive\b|episode|trailer|narrat|we asked|hispan|explain|\bep\d|minute|webinar|briefing"#) else { return nil }
            v += 1.2
        }
        let w = Storpia.parole(testo)
        v += 1.4 * Double(scena.filter { p in p.count > 3 && w.contains { $0.hasPrefix(p.prefix(6)) } }.count)
        return v >= 1.5 ? v : nil
    }

    /// Serie di scatti quasi uguali ("... 29811", "... 29812"): il titolo senza numeri.
    static func serie(_ c: Candidata) -> String { "\(c.credito.autore)|" + c.credito.titolo.lowercased().replacingOccurrences(of: #"[\d()\-–_., ]+"#, with: " ", options: .regularExpression) }

    static func ordina(_ tutte: [Candidata], _ s: Soggetto, verticale: Bool, scena: [String] = []) -> [Candidata] {
        var visti = Set<String>(), diSerie: [String: Int] = [:]
        var votate: [(c: Candidata, v: Double)] = []
        for c in tutte where visti.insert(c.credito.id).inserted { if let v = voto(c, s, verticale: verticale, scena: scena) { votate.append((c, v)) } }
        votate.sort { a, b in a.v != b.v ? a.v > b.v : a.c.credito.id < b.c.credito.id }
        var out: [Candidata] = []
        for x in votate { let k = serie(x.c), n = (diSerie[k] ?? 0) + 1; diSerie[k] = n; if n <= 2 { out.append(x.c) } }
        return out
    }
}

extension Candidata { var licenza: LicenzaImmagine { credito.licenza } }

/// Parole semplici: minuscole, senza accenti.
enum Storpia {
    static func parole(_ s: String) -> [String] {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
}
