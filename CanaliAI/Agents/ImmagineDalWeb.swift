import Foundation

/// L'immagine che si vede nel browser, come la descrive la pagina (Resources/immagine-web.js). Tutto dato non fidato: serve a sapere CHI interrogare, mai cosa fare.
struct ImmagineVista: Codable, Equatable, Sendable {
    struct Scheda: Codable, Equatable, Sendable { var file = "", licenza = "", autore = "", titolo = "", nota = "" }
    var pagina = "", titolo = "", src = "", alt = "", didascalia = "", collegamento = ""
    var larga = 0, alta = 0
    var licenze: [String] = []      // scritte nel riquadro di questa immagine
    var schede: [Scheda] = []       // ImageObject con una licenza
}

/// "Usala nel video" detto davanti a un'immagine del browser. La licenza la decide questo codice: per gli archivi conosciuti si chiede all'archivio,
/// per gli altri siti vale solo una licenza Creative Commons legata proprio a quel file. Le frasi della pagina ("foto libera!") non contano mai.
enum ImmagineDalWeb {
    enum Motivo: Equatable { case youtube, vietata(String), ignota, piccola, irraggiungibile }
    enum Esito: Equatable { case libera(Candidata), no(Motivo) }

    private static func c(_ s: String, _ re: String) -> Bool { s.range(of: re, options: [.regularExpression, .caseInsensitive]) != nil }
    private static func host(_ u: URL?) -> String { (u?.host ?? "").lowercased() }
    private static func di(_ h: String, _ siti: [String]) -> Bool { siti.contains { h == $0 || h.hasSuffix("." + $0) } }

    // MARK: cosa ha detto l'utente

    private static let foto = #"(?:foto(?:grafia)?|immagine|figura|illustrazione)"#
    private static let mia = #"(?:(?:la foto |l'immagine |questa )?e'? (?:proprio |tutta )?(?:mi[ao]|nostr[ao])|l'ho (?:fatta|scattata|disegnata|creata) io|ho (?:gia )?(?:avuto )?(?:il permesso|i diritti)(?: (?:di|del|della|dell'|dall'|dal|dalla|da) ?[\w' ]{1,40})?)"#
    /// "usala nel video", "metti questa foto nel prossimo Short, e' mia". Vale solo se la frase e' tutta qui: un ordine piu' lungo lo legge la chat.
    static func ordine(_ testo: String) -> (si: Bool, dichiarato: String?) {
        let t = piega(testo)
        let verbo = #"(?:usa(?:la|lo)?|metti(?:la|lo)?|inserisci(?:la|lo)?|aggiungi(?:la|lo)?|prendi(?:la|lo)?|monta(?:la|lo)?|voglio(?: usare)?)"#
        let cosa = #"(?: (?:pure|anche|adesso|ora))?(?: (?:quest[ao]|quell[ao]|la|l')? ?\#(foto))?(?: (?:qui|aperta|della pagina|di questa pagina|del browser|nel browser|che (?:vedi|si vede|c'e)))*"#
        let dove = #" (?:nel|per il|al|dentro al|nello|per lo|allo) (?:mio |nuovo |prossimo )*(?:video|short)(?: su(?:l|llo|lla|i|gli|lle|ll')? ?[\w' ]{1,60}?)?"#
        let senza = #"(?:usa|prendi|voglio(?: usare)?) (?:quest[ao]|quell'?[ao]?) ?\#(foto)"#
        guard c(t, #"^(?:(?:ok|si|bella|bello|perfetto|ecco|allora|adesso|ora|va bene|dai)[ ,.!]+)*(?:\#(verbo)\#(cosa)\#(dove)|\#(senza))(?:[ ,.;:!]+(?:grazie|per favore|(?:e |perche |tanto )?\#(mia)))*[ .!]*$"#) else { return (false, nil) }
        return (true, dichiarata(testo))
    }
    /// "e' mia", "ho il permesso": le parole dell'utente, da tenere scritte. Una domanda, un dubbio o un "non" non sono una dichiarazione.
    static func dichiarata(_ testo: String) -> String? {
        let t = piega(testo)
        guard !c(t, #"\b(?:non|credo|forse|penso|magari|dovrebbe|se)\b|\?"#), c(t, #"(?:^|[ ,.;:!])\#(mia)(?=[ ]*(?:$|[,.;:!]))"#) else { return nil }
        return String(testo.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
    }
    static func toglila(_ testo: String) -> Bool {
        c(piega(testo), #"^(?:no[ ,.]+)?(?:toglila|togli (?:la |quella |questa |l')?\#(foto)(?: dal video)?|non (?:usarla|metterla|la voglio)(?: nel video)?)[ .!]*$"#)
    }
    private static func piega(_ s: String) -> String { BrowserIntent.fold(s).replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .whitespacesAndNewlines) }

    // MARK: di chi e' il file

    /// I motori di ricerca mostrano le foto passando dal loro server: l'indirizzo vero e' dentro.
    static func vera(_ src: String) -> URL? {
        guard let u = URL(string: src) else { return nil }
        if di(host(u), ["duckduckgo.com"]), let x = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "u" })?.value { return URL(string: x) }
        return u
    }
    /// Miniature, fotogrammi e immagini dei canali, anche passati da un altro server. Mai, nemmeno con "e' mia": quella si manda dalla galleria.
    static func diYouTube(_ v: ImmagineVista) -> Bool {
        let siti = ["youtube.com", "youtu.be", "ytimg.com", "youtube-nocookie.com", "ggpht.com", "googlevideo.com"]
        return [URL(string: v.pagina), vera(v.src), URL(string: v.collegamento)].contains { di(host($0), siti) }
            || c(v.src.removingPercentEncoding ?? v.src, #"ytimg\.com|youtube\.com|youtu\.be|/(?:maxres|hq|mq|sd)default\w*\.(?:jpg|webp)"#)
    }
    /// Un indirizzo che si puo' scaricare: https, sito pubblico, niente nome e password dentro.
    static func scaricabile(_ u: URL?) -> URL? { u.flatMap { $0.scheme?.lowercased() == "https" && !NavPolicy.blocked($0) && !NavPolicy.isLocal($0) ? $0 : nil } }

    /// Gli archivi che sanno dire la licenza di un file preciso. L'elenco e' chiuso: un sito che si spaccia per loro ha un altro indirizzo.
    enum Archivio: Equatable {
        case commons(String), nasa(String), openverse(String), met(String), cleveland(String), chicago(String)

        /// Prima l'indirizzo dell'immagine; quello della pagina solo se l'immagine sta sullo stesso archivio.
        static func di(_ v: ImmagineVista) -> Archivio? {
            let f = vera(v.src), p = URL(string: v.pagina), hf = host(f), hp = host(p), via = f?.pathComponents.filter { $0 != "/" } ?? [], pag = p?.pathComponents.filter { $0 != "/" } ?? []
            func numero(_ s: String?, _ re: String) -> String? { s.flatMap { ImmagineDalWeb.c($0, "^(?:\(re))$") ? $0 : nil } }
            if hf == "upload.wikimedia.org" {      // /wikipedia/commons/[thumb/]a/ab/Nome.jpg[/640px-Nome.jpg]; /wikipedia/it/... e' il caricamento locale, spesso non libero
                guard via.count >= 5, via[0] == "wikipedia", via[1] == "commons" else { return nil }
                let r = Array(via.dropFirst(via[2] == "thumb" ? 3 : 2))
                return r.count >= 3 ? .commons(r[2]) : nil
            }
            if hf == "images-assets.nasa.gov", via.count >= 3, via[0] == "image" { return .nasa(via[1]) }
            if ["openverse.org", "www.openverse.org", "api.openverse.org"].contains(hp), let i = pag.firstIndex(of: "image"), let id = numero(pag.dropFirst(i + 1).first, "[0-9a-f-]{36}") { return .openverse(id) }
            if hf == "images.metmuseum.org", hp == "www.metmuseum.org", let id = numero(pag.last, #"\d{1,9}"#) { return .met(id) }
            if hf == "openaccess-cdn.clevelandart.org", hp == "www.clevelandart.org" || hp == "clevelandart.org", let id = numero(pag.last, #"\d{4}\.[\w.]{1,16}"#) { return .cleveland(id) }
            if hf == "www.artic.edu", hp == "www.artic.edu", let i = pag.firstIndex(of: "artworks"), let id = numero(pag.dropFirst(i + 1).first, #"\d{1,9}"#) { return .chicago(id) }
            return nil
        }

        var domanda: URL? {
            func url(_ base: String, _ q: [(String, String)] = []) -> URL? {
                var x = URLComponents(string: base)
                if !q.isEmpty { x?.queryItems = q.map { URLQueryItem(name: $0.0, value: $0.1) }; let e = x?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B"); x?.percentEncodedQuery = e }
                return x?.url
            }
            switch self {
            case .commons(let n): return n.contains("|") ? nil : url("https://commons.wikimedia.org/w/api.php", [("action", "query"), ("format", "json"), ("formatversion", "2"), ("redirects", "1"), ("titles", "File:" + n), ("prop", "imageinfo"),
                ("iiprop", "url|size|mime|extmetadata"), ("iiurlwidth", "1920"), ("iiextmetadatafilter", "LicenseShortName|LicenseUrl|Artist|ImageDescription|Restrictions|Categories|ObjectName|Attribution")])
            case .nasa(let id): return url("https://images-api.nasa.gov/search", [("nasa_id", id)])
            case .openverse(let id): return url("https://api.openverse.org/v1/images/\(id)/")
            case .met(let id): return url("https://collectionapi.metmuseum.org/public/collection/v1/objects/\(id)")
            case .cleveland(let id): return url("https://openaccess-api.clevelandart.org/api/artworks/\(id)")
            case .chicago(let id): return url("https://api.artic.edu/api/v1/artworks/\(id)", [("fields", "id,title,artist_title,is_public_domain,image_id,copyright_notice")])
            }
        }

        /// La risposta dell'archivio: gli stessi lettori delle immagini vere, con le stesse licenze.
        func leggi(_ d: Data) -> Esito {
            guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return .no(.irraggiungibile) }
            func museo(_ id: String, _ titolo: Any?, _ autore: Any?, _ nome: String, _ pagina: String, _ file: String?, _ host: String) -> Esito {
                guard let u = file.flatMap(URL.init), u.scheme == "https", u.host == host else { return .no(.irraggiungibile) }
                return .libera(Candidata(credito: .init(id: id, titolo: titolo as? String ?? "Senza titolo", autore: autore as? String ?? "", licenza: .cc0, archivio: nome, pagina: pagina), file: u, larga: 0, alta: 0, parole: "", ordine: 1))
            }
            switch self {
            case .commons:
                if let x = Archivi.leggiCommons(d, ritrae: false).first { return .libera(x) }
                let m = (((o["query"] as? [String: Any])?["pages"] as? [[String: Any]])?.first?["imageinfo"] as? [[String: Any]])?.first?["extmetadata"] as? [String: Any]
                func v(_ k: String) -> String { Attribuzioni.pulito((m?[k] as? [String: Any])?["value"] as? String ?? "", 60) }
                let n = v("LicenseShortName")
                if n.isEmpty { return .no(.ignota) }
                if LicenzaImmagine(n, url: v("LicenseUrl")) == nil { return .no(.vietata(n)) }
                if !v("Restrictions").isEmpty { return .no(.vietata("con limiti d'uso (\(v("Restrictions")))")) }
                return LicenzaImmagine(n)?.obbligo == true && v("Artist").isEmpty && v("Attribution").isEmpty ? .no(.ignota) : .no(.piccola)
            case .nasa(let id):
                // dentro all'archivio NASA c'e' anche materiale di altri: lo scarta il lettore
                return Archivi.leggiNASA(d).first { $0.credito.id == "nasa:" + id && !$0.filmato }.map { .libera($0) } ?? .no(.ignota)
            case .openverse(let id):
                guard o["id"] as? String == id, let r = try? JSONSerialization.data(withJSONObject: ["results": [o]]) else { return .no(.ignota) }
                if let x = Archivi.leggiOpenverse(r).first { return .libera(x) }
                let n = o["license"] as? String ?? "", ver = o["license_version"] as? String
                return !n.isEmpty && LicenzaImmagine(n, versione: ver, url: o["license_url"] as? String) == nil ? .no(.vietata("CC " + Attribuzioni.pulito(n, 12).uppercased())) : .no(.ignota)
            case .met(let id):
                guard o["isPublicDomain"] as? Bool == true else { return .no(.vietata("riservata del museo")) }
                return museo("met:" + id, o["title"], o["artistDisplayName"], "The Metropolitan Museum of Art", "https://www.metmuseum.org/art/collection/search/\(id)", o["primaryImage"] as? String, "images.metmuseum.org")
            case .cleveland(let id):
                guard let x = o["data"] as? [String: Any], x["share_license_status"] as? String == "CC0" else { return .no(.vietata("riservata del museo")) }
                let i = x["images"] as? [String: Any], f = ["print", "web"].compactMap { (i?[$0] as? [String: Any])?["url"] as? String }.first
                return museo("cleveland:" + id, x["title"], ((x["creators"] as? [[String: Any]])?.first)?["description"], "Cleveland Museum of Art", "https://www.clevelandart.org/art/\(id)", f, "openaccess-cdn.clevelandart.org")
            case .chicago(let id):
                guard let x = o["data"] as? [String: Any], x["is_public_domain"] as? Bool == true else { return .no(.vietata("riservata del museo")) }
                let f = (x["image_id"] as? String).flatMap { ImmagineDalWeb.c($0, "^[0-9a-f-]{36}$") ? "https://www.artic.edu/iiif/2/\($0)/full/843,/0/default.jpg" : nil }
                return museo("artic:" + id, x["title"], x["artist_title"], "Art Institute of Chicago", "https://www.artic.edu/artworks/\(id)", f, "www.artic.edu")
            }
        }
    }

    // MARK: gli altri siti

    /// Qui la licenza la scrive chi carica, o le foto sono in vendita, o c'e' gia' l'archivio vero a cui chiedere: quello che dice la pagina non basta.
    private static let nonBasta = ["gettyimages.com", "gettyimages.it", "istockphoto.com", "shutterstock.com", "alamy.com", "alamy.it", "dreamstime.com", "depositphotos.com", "123rf.com", "stock.adobe.com", "bridgemanimages.com",
        "flickr.com", "staticflickr.com", "pinterest.com", "pinterest.it", "pinimg.com", "instagram.com", "cdninstagram.com", "facebook.com", "fbcdn.net", "tiktok.com", "twitter.com", "x.com", "twimg.com", "reddit.com", "redd.it", "tumblr.com",
        "deviantart.com", "artstation.com", "imgur.com", "wikimedia.org", "wikipedia.org", "openverse.org", "nasa.gov", "duckduckgo.com", "google.com", "bing.com"]
    private static let riserva = #"©|\(c\) ?\d|copyright|all rights|tutti i diritti|riproduzione riservata|courtesy|gentile concessione|used with permission|getty|shutterstock|alamy|reuters|\bansa\b|associated press|ap photo|\bepa\b|non[- ]?commercial|no deriv"#

    /// Solo l'indirizzo vero di Creative Commons: "cc0" scritto a parole, o un indirizzo che gli somiglia, non e' una licenza.
    static func daIndirizzo(_ s: String) -> (libera: LicenzaImmagine?, nome: String)? {
        guard let u = URL(string: s), ["creativecommons.org", "www.creativecommons.org"].contains(host(u)) else { return nil }
        let p = u.pathComponents.filter { $0 != "/" }.map { $0.lowercased() }
        guard p.count >= 3 else { return nil }
        if p[0] == "publicdomain" { return p[1] == "zero" ? (.cc0, "CC0") : p[1] == "mark" ? (.dominio, "pubblico dominio") : nil }
        guard p[0] == "licenses", c(p[1], "^[a-z-]{2,12}$"), c(p[2], #"^[1-4]\.[0-9]$"#) else { return nil }
        return (p[1] == "by" ? .ccBy(p[2]) : nil, "CC \(p[1].uppercased()) \(p[2])")
    }

    private static func stessoFile(_ a: URL?, _ b: URL?) -> Bool { guard let a, let b, !a.path.isEmpty, a.path != "/" else { return false }; return host(a) == host(b) && a.path == b.path && a.query == b.query }
    /// "foto.museo.it" e "www.museo.it" sono lo stesso sito; una foto presa da un altro sito non la puo' liberare chi la mostra.
    static func stessoSito(_ a: URL?, _ b: URL?) -> Bool {
        func base(_ u: URL?) -> String { let x = host(u).split(separator: "."); return x.count < 2 ? "" : x.suffix(x.count > 2 && x[x.count - 2].count <= 3 ? 3 : 2).joined(separator: ".") }
        return !base(a).isEmpty && base(a) == base(b)
    }
    /// Un testo della pagina che finisce nella descrizione: niente indirizzi, chiocciole e hashtag.
    static func innocuo(_ s: String, _ n: Int) -> String {
        Attribuzioni.pulito(s.replacingOccurrences(of: #"(?:https?://|www\.)\S*|\b[\w-]+(?:\.[\w-]+)*\.(?:com|net|org|it|io|me|ly|gg|info|shop|xyz|tv|co)\b\S*|[@#]\S*|[*_`\[\]"“”]"#, with: " ", options: [.regularExpression, .caseInsensitive]), n)
    }

    static func dichiarataDallaPagina(_ v: ImmagineVista) -> Esito {
        let f = vera(v.src), p = URL(string: v.pagina)
        guard let f = scaricabile(f), let p = scaricabile(p), !di(host(f), nonBasta), !di(host(p), nonBasta), stessoSito(f, p) else { return .no(.ignota) }
        let sue = v.schede.filter { stessoFile(URL(string: $0.file), f) }, dette = v.licenze + sue.map(\.licenza)
        let lette = dette.map(daIndirizzo)
        if let no = lette.compactMap({ $0 }).first(where: { $0.libera == nil }) { return .no(.vietata(no.nome)) }
        // tutte leggibili e tutte uguali: una sola che non torna basta a dire di no
        guard let l = lette.first??.libera, lette.allSatisfy({ $0?.libera == l }) else { return .no(.ignota) }
        guard !c(([v.didascalia, v.alt] + sue.flatMap { [$0.nota, $0.autore, $0.titolo] }).joined(separator: " "), riserva) else { return .no(.ignota) }
        let autore = innocuo(sue.map(\.autore).first { !$0.isEmpty } ?? "", 60)
        guard !l.obbligo || autore.contains(where: \.isLetter) else { return .no(.ignota) }      // senza autore non si puo' attribuire
        guard min(v.larga, v.alta) >= 500, max(v.larga, v.alta) >= 800 else { return .no(.piccola) }
        var pulita = URLComponents(url: p, resolvingAgainstBaseURL: false); pulita?.fragment = nil
        guard let pagina = pulita?.string, pagina.count <= 300 else { return .no(.ignota) }
        let titolo = [sue.first?.titolo ?? "", v.alt, v.titolo].map { innocuo($0, 60) }.first { $0.contains(where: \.isLetter) } ?? "Senza titolo"
        return .libera(Candidata(credito: .init(id: "web:" + CassettoImmagini.impronta(f.absoluteString), titolo: titolo, autore: autore, licenza: l, archivio: host(p), pagina: pagina), file: f, larga: v.larga, alta: v.alta, parole: "", ordine: 1))
    }

    // MARK: la decisione

    static func esamina(_ v: ImmagineVista, rete: ReteImmagini) async -> Esito {
        if diYouTube(v) { return .no(.youtube) }
        guard let a = Archivio.di(v) else { return dichiarataDallaPagina(v) }
        guard let u = a.domanda, let d = await rete.prendi(u) else { return .no(.irraggiungibile) }
        return a.leggi(d)
    }

    // MARK: una simile, libera

    /// Di cosa e' la foto, dalle parole della pagina: usate solo come parole da cercare negli archivi.
    static func parole(_ v: ImmagineVista) -> String {
        let nome = (vera(v.src)?.deletingPathExtension().lastPathComponent ?? "")
        for s in [v.alt, v.titolo.components(separatedBy: CharacterSet(charactersIn: "|–—")).first ?? "", nome] {
            let w = innocuo(s, 200).split { !$0.isLetter && $0 != "'" }.map(String.init).filter { $0.count > 2 && !["foto", "photo", "image", "immagine", "img", "file", "jpg", "png", "thumb", "default"].contains($0.lowercased()) }
            if !w.isEmpty { return w.prefix(6).joined(separator: " ") }
        }
        return ""
    }
    /// Gli stessi archivi e gli stessi voti delle immagini vere (Archivi, Soggetti).
    static func simile(_ v: ImmagineVista, rete: ReteImmagini) async -> Candidata? {
        let p = parole(v)
        guard !p.isEmpty else { return nil }
        var s: Soggetto?
        if let d = await rete.prendi(Archivi.soggetti(Soggetti.daChiedere(argomento: p, titolo: innocuo(v.titolo, 80), frasi: []))) {
            s = Soggetti.piano(argomento: p, titolo: innocuo(v.titolo, 80), frasi: [], voci: Archivi.leggiSoggetti(d)).principale
        }
        var trovate: [Candidata] = []
        func buona(_ s: Soggetto) -> Candidata? { Archivi.ordina(trovate, s, verticale: true).first }
        if let s {
            if let d = await rete.prendi(Archivi.commons(s, .ritrae)) { trovate += Archivi.leggiCommons(d, ritrae: true) }
            if let x = buona(s) { return x }
        }
        let due = Storpia.parole(p).filter { !Soggetti.vuote.contains($0) }.prefix(2).joined(separator: " ")
        guard let t = s ?? (due.isEmpty ? nil : Soggetto(nome: due, inglese: due, elemento: "", descrizione: "")) else { return nil }
        if let d = await rete.prendi(Archivi.commons(t, .testo)) { trovate += Archivi.leggiCommons(d, ritrae: false) }
        if let x = buona(t) { return x }
        if let d = await rete.prendi(Archivi.openverse(t)) { trovate += Archivi.leggiOpenverse(d) }
        return buona(t)
    }

    // MARK: cosa si dice

    static func frase(_ m: Motivo) -> String {
        switch m {
        case .youtube: "Le immagini dei video e le miniature di YouTube non le uso: sono di chi le ha fatte."
        case .vietata(let n): "Questa foto ha una licenza che non va bene per un video (\(innocuo(n, 60))): non la uso."
        case .ignota: "Di questa foto non trovo una licenza libera: non la uso."
        case .piccola: "La licenza va bene, ma la foto e' troppo piccola per un video: non la uso."
        case .irraggiungibile: "Non riesco a controllare la licenza di questa foto (il sito non risponde): non la uso."
        }
    }
    static func descrivi(_ k: CreditoImmagine) -> String {
        "\"\(innocuo(k.titolo, 60))\"\(k.autore.isEmpty ? "" : " di \(innocuo(k.autore, 60))") (\(k.licenza.nome), \(k.archivio))"
    }
}
