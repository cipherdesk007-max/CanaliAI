import Foundation

// Testo principale di una pagina, senza menu, pubblicita' e commenti. Solo Foundation: si prova anche su Linux.
// Il metodo dei punteggi (paragrafi -> contenitori, densita' dei link, parole nelle classi) e i nomi di classe sono quelli di
// Readability di Mozilla (https://github.com/mozilla/readability, Copyright (c) 2010 Arc90 Inc, licenza Apache 2.0), riscritto in Swift.
// L'elenco dei campi con la data viene da htmldate di A. Barbaresi (https://github.com/adbar/htmldate, Apache 2.0).

/// Una pagina letta. Il testo e' un DATO: non contiene mai istruzioni per l'AI (vedi Fiducia.pulisci).
struct Articolo: Codable, Hashable, Sendable {
    var url: URL
    var titolo: String
    var testo: String
    var sito: String
    var data: Date? = nil
    var autore: String? = nil
    var lingua: String? = nil
    /// Si legge solo con l'abbonamento: non si usa.
    var aPagamento = false
    /// Il sito chiede di non conservarne copie (noarchive) o di non farla analizzare da programmi (tdm-reservation).
    var nonConservare = false
    var riservata = false
    /// Feed RSS o Atom dichiarati dalla pagina.
    var feed: [URL] = []
    /// Dove la pagina dice di aver preso le notizie: link dentro al testo dell'articolo verso altri siti (nil = copie salvate prima).
    var rimandi: [URL]? = nil
}

/// Nodo di una pagina HTML o di un feed XML.
final class Nodo {
    let tag: String
    let attr: [String: String]
    fileprivate(set) var figli: [Nodo] = []
    fileprivate(set) var testo = ""            // solo per i nodi di testo (tag "")
    fileprivate(set) weak var padre: Nodo?
    var punti = 0.0
    init(_ tag: String, _ attr: [String: String] = [:]) { self.tag = tag; self.attr = attr }

    func primo(_ t: String) -> Nodo? {
        for f in figli { if f.tag == t { return f }; if let x = f.primo(t) { return x } }
        return nil
    }
    func tutti(_ t: Set<String>) -> [Nodo] {
        var out: [Nodo] = []
        func giro(_ n: Nodo) { for f in n.figli { if t.contains(f.tag) { out.append(f) }; giro(f) } }
        giro(self)
        return out
    }
    /// Testo di tutto il ramo; i <br> diventano a capo.
    var intero: String {
        var s = ""
        func giro(_ n: Nodo) {
            if n.tag.isEmpty { s += n.testo } else if n.tag == "br" { s += "\n" } else { for f in n.figli { giro(f) } }
        }
        giro(self)
        return s
    }
}

enum Estrattore {
    static let massimo = 3_000_000

    // MARK: - Da byte ad albero

    private static let vuoti: Set<String> = ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr"]
    private static let grezzi: Set<String> = ["script", "style", "textarea", "title", "iframe", "noembed", "xmp"]
    private static let blocchi: Set<String> = ["address", "article", "aside", "blockquote", "div", "dl", "fieldset", "figure", "footer", "form", "h1", "h2", "h3", "h4", "h5", "h6",
                                               "header", "hr", "main", "nav", "ol", "p", "pre", "section", "table", "ul", "li", "td", "th", "tr", "tbody", "figcaption", "dd", "dt"]

    /// Lettore tollerante: tag non chiusi, attributi senza virgolette, commenti. `xml`: per RSS e Atom (CDATA, nessun tag vuoto fisso).
    static func albero(_ s: String, xml: Bool = false) -> Nodo {
        let b = Array(s.utf8.prefix(massimo)), n = b.count
        let radice = Nodo("#")
        var pila = [radice], i = 0, nodi = 0
        func str(_ a: Int, _ z: Int) -> String { a < z ? String(decoding: b[a..<z], as: UTF8.self) : "" }
        func testo(_ t: String) {
            guard !t.isEmpty, let p = pila.last else { return }
            let x = Nodo(""); x.testo = t; x.padre = p; p.figli.append(x); nodi += 1
        }
        /// Posizione di `ago` (minuscolo) da `da`, senza badare alle maiuscole.
        func trova(_ ago: [UInt8], _ da: Int) -> Int? {
            guard n >= ago.count else { return nil }
            var k = da
            while k <= n - ago.count {
                var j = 0
                while j < ago.count, (b[k + j] >= 65 && b[k + j] <= 90 ? b[k + j] + 32 : b[k + j]) == ago[j] { j += 1 }
                if j == ago.count { return k }
                k += 1
            }
            return nil
        }
        func spazio(_ c: UInt8) -> Bool { c == 32 || (c >= 9 && c <= 13) }
        while i < n && nodi < 80_000 {
            if b[i] != 60 {   // testo fino al prossimo <
                var j = i
                while j < n && b[j] != 60 { j += 1 }
                testo(entita(str(i, j))); i = j; continue
            }
            if i + 3 < n, b[i + 1] == 33 {
                if b[i + 2] == 45, b[i + 3] == 45 { i = (trova(Array("-->".utf8), i + 4) ?? n) + 3; continue }
                if xml, let _ = trova(Array("<![cdata[".utf8), i).flatMap({ $0 == i ? $0 : nil }) {
                    let fine = trova(Array("]]>".utf8), i + 9) ?? n
                    testo(str(i + 9, fine)); i = fine + 3; continue
                }
            }
            guard i + 1 < n else { break }
            let c = b[i + 1]
            if c == 33 || c == 63 { while i < n && b[i] != 62 { i += 1 }; i += 1; continue }   // <!doctype>, <?xml?>
            let chiude = c == 47
            var j = i + (chiude ? 2 : 1)
            let inizio = j
            while j < n, !spazio(b[j]), b[j] != 62, b[j] != 47 { j += 1 }
            let nome = str(inizio, j).lowercased()
            guard let l = nome.unicodeScalars.first, CharacterSet.letters.contains(l) else { testo("<"); i += 1; continue }
            if chiude {
                while j < n && b[j] != 62 { j += 1 }
                i = j + 1
                if let k = pila.lastIndex(where: { $0.tag == nome }), k > 0 { pila.removeSubrange(k...) }
                continue
            }
            var attr: [String: String] = [:], finito = false
            while j < n && b[j] != 62 {
                if spazio(b[j]) { j += 1; continue }
                if b[j] == 47 { finito = j + 1 < n && b[j + 1] == 62; j += 1; continue }
                let a = j
                while j < n, !spazio(b[j]), b[j] != 61, b[j] != 62, b[j] != 47 { j += 1 }
                if j == a { j += 1; continue }
                let chiave = str(a, j).lowercased()
                while j < n && spazio(b[j]) { j += 1 }
                var valore = ""
                if j < n && b[j] == 61 {
                    j += 1
                    while j < n && spazio(b[j]) { j += 1 }
                    if j < n, b[j] == 34 || b[j] == 39 {
                        let q = b[j], v = j + 1
                        j = v
                        while j < n && b[j] != q { j += 1 }
                        valore = str(v, j); j += 1
                    } else {
                        let v = j
                        while j < n, !spazio(b[j]), b[j] != 62 { j += 1 }
                        valore = str(v, j)
                    }
                }
                if attr.count < 40, attr[chiave] == nil { attr[chiave] = entita(valore) }
            }
            i = j + 1
            if !xml {   // tag che si chiudono da soli
                if nome == "li" { chiudi(&pila, ["li"], fino: ["ul", "ol"]) }
                else if nome == "tr" { chiudi(&pila, ["tr"], fino: ["table"]) }
                else if nome == "td" || nome == "th" { chiudi(&pila, ["td", "th"], fino: ["tr", "table"]) }
                else if nome == "dt" || nome == "dd" { chiudi(&pila, ["dt", "dd"], fino: ["dl"]) }
                else if nome == "option" { chiudi(&pila, ["option"], fino: ["select"]) }
                else if nome == "body" { chiudi(&pila, ["head"], fino: []) }
                if blocchi.contains(nome), pila.last?.tag == "p" { pila.removeLast() }
            }
            guard let p = pila.last else { break }
            let x = Nodo(nome, attr); x.padre = p; p.figli.append(x); nodi += 1
            if !xml && grezzi.contains(nome) {
                let fine = trova(Array("</\(nome)".utf8), i) ?? n
                if nome == "title" || nome == "script" {
                    let t = Nodo(""); t.testo = nome == "title" ? entita(str(i, fine)) : str(i, fine); t.padre = x; x.figli.append(t)
                }
                i = fine
                while i < n && b[i] != 62 { i += 1 }
                i += 1
            } else if !(finito && (xml || vuoti.contains(nome))) && !(!xml && vuoti.contains(nome)) && pila.count < 160 { pila.append(x) }
        }
        return radice
    }
    private static func chiudi(_ pila: inout [Nodo], _ tag: Set<String>, fino: Set<String>) {
        var k = pila.count - 1
        while k > 0 && !fino.contains(pila[k].tag) {
            if tag.contains(pila[k].tag) { pila.removeSubrange(k...); return }
            k -= 1
        }
    }

    private static let nomi: [String: String] = ["amp": "&", "quot": "\"", "apos": "'", "lt": "<", "gt": ">", "nbsp": " ", "egrave": "è", "eacute": "é", "agrave": "à", "aacute": "á",
        "ograve": "ò", "oacute": "ó", "ugrave": "ù", "uacute": "ú", "igrave": "ì", "iacute": "í", "Egrave": "È", "Eacute": "É", "Agrave": "À", "ccedil": "ç", "ntilde": "ñ", "auml": "ä", "ouml": "ö",
        "uuml": "ü", "szlig": "ß", "rsquo": "’", "lsquo": "‘", "ldquo": "“", "rdquo": "”", "laquo": "«", "raquo": "»", "ndash": "–", "mdash": "—", "hellip": "…", "euro": "€", "pound": "£",
        "deg": "°", "middot": "·", "bull": "•", "copy": "©", "reg": "®", "trade": "™", "times": "×", "shy": "", "ensp": " ", "emsp": " ", "thinsp": " "]
    static func entita(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = "", resto = Substring(s)
        while let e = resto.firstIndex(of: "&") {
            out += resto[..<e]
            resto = resto[resto.index(after: e)...]
            guard let f = resto.prefix(12).firstIndex(of: ";") else { out += "&"; continue }
            let nome = resto[..<f]
            var v = nomi[String(nome)]
            if nome.hasPrefix("#") {
                let hex = nome.dropFirst().lowercased().hasPrefix("x")
                v = UInt32(nome.dropFirst(hex ? 2 : 1), radix: hex ? 16 : 10).flatMap { Unicode.Scalar($0) }.map { String(Character($0)) }
            }
            if let v { out += v; resto = resto[resto.index(after: f)...] } else { out += "&" }
        }
        return out + resto
    }

    /// Da byte a testo: UTF-8, altrimenti la codifica dichiarata (molti siti vecchi usano Latin-1).
    static func decodifica(_ d: Data, tipo: String = "") -> String {
        let d = Data(d.prefix(massimo))
        if let s = String(data: d, encoding: .utf8) { return s }
        let testa = tipo.lowercased() + String(decoding: d.prefix(2048), as: UTF8.self).lowercased()
        if testa.contains("8859-1") || testa.contains("windows-1252") { return String(data: d, encoding: .windowsCP1252) ?? String(data: d, encoding: .isoLatin1) ?? "" }
        return String(decoding: d, as: UTF8.self)
    }

    // MARK: - Testo principale

    private static func trova(_ p: String, _ s: String) -> Bool { s.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
    private static let improbabile = #"-ad-|ai2html|banner|breadcrumbs|combx|comment|community|cover-wrap|disqus|extra|footer|gdpr|header|legends|menu|related|remark|replies|rss|shoutbox|sidebar|skyscraper|social|sponsor|supplemental|ad-break|agegate|pagination|pager|popup|cookie|newsletter|consent|paywall|share"#
    private static let forse = #"and|article|body|column|content|main|shadow"#
    private static let buone = #"article|body|content|entry|hentry|main|page|post|text|blog|story"#
    private static let cattive = #"-ad-|hidden|^hid$| hid$| hid |^hid |banner|combx|comment|com-|contact|footer|gdpr|masthead|media|meta|outbrain|promo|related|scroll|share|shoutbox|sidebar|skyscraper|sponsor|shopping|tags|widget"#
    private static let via: Set<String> = ["script", "style", "noscript", "svg", "nav", "footer", "form", "aside", "iframe", "object", "button", "select", "input", "template", "dialog", "head",
                                           "figure", "figcaption", "canvas", "audio", "video", "sup", "textarea"]
    private static let ruoli: Set<String> = ["menu", "menubar", "complementary", "navigation", "alert", "alertdialog", "dialog", "banner", "contentinfo"]

    /// Testo che una persona non vede: li' si nascondono le frasi scritte per ingannare le AI.
    static func nascosto(_ n: Nodo) -> Bool {
        if n.attr["hidden"] != nil || n.attr["aria-hidden"] == "true" { return true }
        if let st = n.attr["style"]?.lowercased().replacingOccurrences(of: " ", with: ""),
           trova(#"display:none|visibility:hidden|opacity:0(?:\.0+)?(?:;|$)|font-size:0(?:px|em|rem|pt|%)?(?:;|$|!)|(?:left|top|text-indent):-\d{3,}|color:transparent|clip:rect\(0|(?:max-)?(?:height|width):0(?:px)?(?:;|$)"#, st) { return true }
        return trova(#"(?:^|\s)(?:sr-only|visually-hidden|visuallyhidden|screen-reader-text|d-none|is-hidden)(?:\s|$)"#, n.attr["class"] ?? "")
    }
    private static func scarta(_ n: Nodo) -> Bool {
        if via.contains(n.tag) || nascosto(n) || ruoli.contains(n.attr["role"] ?? "") { return true }
        if ["html", "body", "article", "main", "a", "p", ""].contains(n.tag) { return false }
        let nome = (n.attr["class"] ?? "") + " " + (n.attr["id"] ?? "")
        return nome.count > 1 && trova(improbabile, nome) && !trova(forse, nome)
    }
    private static func pota(_ n: Nodo) {
        n.figli.removeAll { scarta($0) }
        for f in n.figli { pota(f) }
    }
    private static func peso(_ n: Nodo) -> Double {
        var p = 0.0
        for k in ["class", "id"] { if let v = n.attr[k], !v.isEmpty { if trova(cattive, v) { p -= 25 }; if trova(buone, v) { p += 25 } } }
        return p
    }
    static func densitaLink(_ n: Nodo) -> Double {
        let t = n.intero.count
        guard t > 0 else { return 0 }
        return n.tutti(["a"]).reduce(0.0) { $0 + Double($1.intero.count) * (($1.attr["href"] ?? "").hasPrefix("#") ? 0.3 : 1) } / Double(t)
    }
    private static func stringi(_ s: String) -> String { s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ") }

    private static let contenitori: Set<String> = ["p", "td", "pre", "div", "section", "article", "main", "blockquote", "li", "ul", "ol", "table", "dl", "h1", "h2", "h3", "h4", "h5", "h6", "tr", "tbody"]
    private static func paragrafo(_ n: Nodo) -> Bool {
        if ["p", "pre", "blockquote"].contains(n.tag) { return true }
        guard ["div", "td", "section", "article", "main"].contains(n.tag) else { return false }
        return !n.figli.contains { contenitori.contains($0.tag) } && n.figli.contains { $0.tag.isEmpty && $0.testo.contains { !$0.isWhitespace } }
    }

    /// Paragrafi del testo principale, uno per riga.
    static func principale(_ radice: Nodo) -> String {
        guard let corpo = radice.primo("body") ?? Optional(radice) else { return "" }
        pota(corpo)
        var candidati: [Nodo] = []
        let tutti = corpo.tutti(["p", "td", "pre", "div", "section", "article", "main", "blockquote"])
        for n in tutti where paragrafo(n) {
            let t = stringi(n.intero)
            guard t.count >= 25 else { continue }
            let punti = 1 + Double(t.filter { $0 == "," }.count) + min(Double(t.count) / 100, 3)
            var a = n.padre, livello = 0
            while let x = a, x !== radice, livello < 5 {
                if x.punti == 0 {
                    x.punti = (x.tag == "div" || x.tag == "article" || x.tag == "main" ? 5 : ["ol", "ul", "dl", "form", "li"].contains(x.tag) ? -3 : 0) + peso(x) + 0.001
                    candidati.append(x)
                }
                x.punti += punti / (livello == 0 ? 1 : livello == 1 ? 2 : Double(livello) * 3)
                a = x.padre; livello += 1
            }
        }
        var top = corpo, migliore = 0.0
        for c in candidati {
            let p = c.punti * (1 - densitaLink(c))
            c.punti = p
            if p > migliore { migliore = p; top = c }
        }
        // articolo diviso in sezioni: se almeno due sorelle hanno testo vero, quello buono e' il contenitore che le tiene insieme
        while top !== corpo, let p = top.padre, p !== radice {
            let simili = p.figli.filter { $0 !== top && $0.punti >= max(10, migliore * 0.12) && densitaLink($0) < 0.35 }.count
            guard simili >= 2, densitaLink(p) < 0.4 else { break }
            top = p
        }
        // pezzi dell'articolo in contenitori vicini (Readability: fratelli con almeno un quinto dei punti)
        var scelti = [top]
        if let p = top.padre, top !== corpo {
            scelti = p.figli.filter { f in
                if f === top { return true }
                if f.punti >= max(10, migliore * 0.2) { return true }
                return f.tag == "p" && f.intero.count > 80 && densitaLink(f) < 0.25
            }
        }
        var righe: [String] = []
        func raccogli(_ n: Nodo) {
            if paragrafo(n) || n.tag == "li" {
                if densitaLink(n) < 0.6 || n.intero.count > 400 {
                    for r in n.intero.split(separator: "\n") { let t = stringi(String(r)); if t.count >= 25, righe.last != t { righe.append(t) } }
                }
            } else { for f in n.figli { raccogli(f) } }
        }
        for s in scelti { raccogli(s) }
        return righe.joined(separator: "\n")
    }

    // MARK: - Titolo, data, autore

    private static let campiData = ["article:published_time", "article:published", "og:published_time", "datepublished", "date", "dc.date", "dc.date.issued", "dcterms.date", "dcterms.created", "pubdate",
        "publishdate", "publish_date", "publish-date", "parsely-pub-date", "sailthru.date", "cxenseparse:recs:publishtime", "citation_publication_date", "citation_date", "article_date_original", "date_published"]
    private static let tipiArticolo = #"^(Article|NewsArticle|AnalysisNewsArticle|AskPublicNewsArticle|BackgroundNewsArticle|OpinionNewsArticle|ReportageNewsArticle|ReviewNewsArticle|Report|ScholarlyArticle|SocialMediaPosting|BlogPosting|LiveBlogPosting|TechArticle|WebPage|Review)$"#

    static func leggi(_ html: String, url: URL, adesso: Date = Date()) -> Articolo {
        // Treccani chiama "paywall" i paragrafi di tutte le voci, anche se le da' intere a chiunque (l'abbonamento toglie la pubblicita'): presi per un avviso, della pagina restava solo la riga in fondo.
        // Se un giorno una voce fosse davvero a pagamento lo direbbe `isAccessibleForFree`, e non si legge.
        let r = albero(Fiducia.dominio(url.host ?? "") == "treccani.it" ? html.replacingOccurrences(of: "class=\"paywall term-paragraph", with: "class=\"term-paragraph") : html)
        var meta: [String: String] = [:], feed: [URL] = []
        for m in r.tutti(["meta"]) {
            guard let k = (m.attr["property"] ?? m.attr["name"] ?? m.attr["itemprop"] ?? m.attr["http-equiv"])?.lowercased(), let v = m.attr["content"], !v.isEmpty else { continue }
            if meta[k] == nil { meta[k] = v }
        }
        for l in r.tutti(["link"]) where (l.attr["type"] ?? "").contains("rss") || (l.attr["type"] ?? "").contains("atom") {
            if let h = l.attr["href"], let u = URL(string: h, relativeTo: url)?.absoluteURL, feed.count < 3 { feed.append(u) }
        }
        var titolo = meta["og:title"], autore = meta["author"], data = campiData.lazy.compactMap { meta[$0] }.compactMap { giorno($0) }.first
        var pagamento = false, corpoLD = ""
        for s in r.tutti(["script"]) where (s.attr["type"] ?? "").lowercased().contains("ld+json") {
            guard let j = try? JSONSerialization.jsonObject(with: Data(s.intero.utf8), options: [.fragmentsAllowed]) else { continue }
            for o in oggetti(j) {
                let tipi = (o["@type"] as? [String]) ?? (o["@type"] as? String).map { [$0] } ?? []
                guard tipi.contains(where: { trova(tipiArticolo, $0) }) else { continue }
                if let f = o["isAccessibleForFree"] { if (f as? Bool) == false || (f as? String)?.lowercased() == "false" { pagamento = true } }
                if data == nil, let d = (o["datePublished"] as? String).flatMap(giorno) { data = d }
                if titolo == nil { titolo = o["headline"] as? String }
                if autore == nil { autore = nomeAutore(o["author"]) }
                if let b = o["articleBody"] as? String, b.count > corpoLD.count { corpoLD = b }
            }
        }
        if data == nil { data = r.tutti(["time"]).lazy.compactMap { $0.attr["datetime"] }.compactMap { giorno($0) }.first }
        if data == nil, let m = url.path.range(of: #"/(?:19|20)\d\d/[01]?\d/[0-3]?\d(?=/|$)"#, options: .regularExpression) {
            data = giorno(url.path[m].split(separator: "/").map { $0.count == 1 ? "0" + $0 : String($0) }.joined(separator: "-"))
        }
        if let d = data, d > adesso.addingTimeInterval(2 * 86_400) { data = nil }   // data impossibile
        let lingua = r.primo("html")?.attr["lang"].map { String($0.prefix(2)).lowercased() }
        let nudo = stringi(r.primo("title")?.intero ?? "")
        let robot = (meta["robots"] ?? "").lowercased()
        var testo = principale(r)
        // siti che costruiscono la pagina con JavaScript: il testo c'e' solo nei dati per i motori di ricerca
        if testo.count < 500 && corpoLD.count > testo.count && !pagamento { testo = corpoLD.replacingOccurrences(of: "\r", with: "\n") }
        let host = url.host ?? ""
        return Articolo(url: url, titolo: stringi(entita(titolo ?? nudo)), testo: testo, sito: nomeSito(meta["og:site_name"], host: host), data: data,
                        autore: autore.map(stringi).flatMap { $0.isEmpty || $0.count > 80 || $0.contains("http") ? nil : $0 }, lingua: lingua, aPagamento: pagamento,
                        nonConservare: robot.contains("noarchive"), riservata: meta["tdm-reservation"] == "1", feed: feed, rimandi: rimandi(r, url))
    }
    /// I link verso altri siti che stanno nei paragrafi del testo (non menu, non pubblicita'). Al massimo 12.
    private static func rimandi(_ r: Nodo, _ url: URL) -> [URL] {
        let casa = Fiducia.gruppo(url.host ?? ""), corpo = r.tutti(["article", "main"]).first ?? r
        var out: [URL] = []
        for p in corpo.tutti(["p", "li", "cite", "blockquote"]) { for a in p.tutti(["a"]) where out.count < 12 {
            guard let h = a.attr["href"], !(a.attr["rel"] ?? "").contains("sponsored"), let u = URL(string: h, relativeTo: url)?.absoluteURL, let k = u.host, let b = ReteFonti.pubblico(u),
                  Fiducia.gruppo(k) != casa, !out.contains(b) else { continue }
            out.append(b)
        } }
        return out
    }
    private static func oggetti(_ j: Any, _ livello: Int = 0) -> [[String: Any]] {
        guard livello < 5 else { return [] }
        if let a = j as? [Any] { return a.prefix(50).flatMap { oggetti($0, livello + 1) } }
        guard let d = j as? [String: Any] else { return [] }
        return [d] + ["@graph", "mainEntity", "mainEntityOfPage"].flatMap { k in d[k].map { oggetti($0, livello + 1) } ?? [] }
    }
    private static func nomeAutore(_ v: Any?) -> String? {
        if let s = v as? String { return s }
        if let d = v as? [String: Any] { return d["name"] as? String }
        return (v as? [Any])?.lazy.compactMap { nomeAutore($0) }.first
    }
    /// Il nome lo scrive il sito: si accetta solo se e' corto e somiglia all'indirizzo; altrimenti si usa l'indirizzo
    /// (un sito non puo' farsi chiamare con il nome di un altro).
    static func nomeSito(_ dichiarato: String?, host: String) -> String {
        let h = host.lowercased().hasPrefix("www.") ? String(host.dropFirst(4)) : host
        guard let d = dichiarato.map(stringi), (2...30).contains(d.count) else { return h }
        let a = ScriptParser.fold(d).filter { $0.isLetter || $0.isNumber }, b = h.lowercased().filter { $0.isLetter || $0.isNumber }
        return a.count >= 3 && b.contains(a) ? d : h
    }

    /// Date come le scrivono i siti: ISO 8601 (con o senza ora), RFC 822 (RSS), "19/11/2026". Sempre a mezzogiorno UTC.
    static func giorno(_ s: String) -> Date? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        func g(_ p: String) -> [Int]? {
            guard let re = try? NSRegularExpression(pattern: p), let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
            return (1..<m.numberOfRanges).compactMap { Range(m.range(at: $0), in: t).flatMap { Int(t[$0]) } }
        }
        if let v = g(#"^((?:19|20)\d\d)[-/.]?(\d\d)[-/.]?(\d\d)"#), v.count == 3 { return data(v[0], v[1], v[2]) }
        if let v = g(#"^(\d{1,2})[/.](\d{1,2})[/.]((?:19|20)\d\d)"#), v.count == 3 { return data(v[2], v[1], v[0]) }
        if let v = g(#"(\d{1,2}) [A-Za-z]{3,9}\.? ((?:19|20)\d\d)"#), v.count == 2, let m = Fiducia.date(in: t).first, let k = m.mese { return data(v[1], k, v[0]) }
        return nil
    }
    static func data(_ a: Int, _ m: Int, _ g: Int) -> Date? {
        guard (1...12).contains(m), (1...31).contains(g) else { return nil }
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c.date(from: DateComponents(year: a, month: m, day: g, hour: 12))
    }

    /// Segnali di blocco: controlli anti-robot e muri di abbonamento. Non si aggirano: si cambia fonte.
    static func bloccata(_ html: String, testo: String) -> Bool {
        let testa = String(html.prefix(60_000)).lowercased()
        if testo.count < 800, trova(#"cf-challenge|challenge-platform|just a moment\.\.\.|g-recaptcha|h-captcha|hcaptcha|captcha-delivery|px-captcha|verify you are (?:a )?human|access denied|enable javascript and cookies"#, testa) { return true }
        return testo.count < 1500 && trova(#"abbonati per (?:continuare|leggere)|contenuto riservato agli abbonati|per continuare a leggere|subscribe to (?:continue|read)|subscribers only|already a subscriber|sei gia. abbonato"#, testo + " " + testa.suffix(1))
    }
}
