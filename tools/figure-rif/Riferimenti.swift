import Foundation

/// Prima di disegnare: due o tre immagini libere della cosa (dalla voce inglese di Wikipedia), guardate dal modello che vede. Il nome dice se e' uno spaccato o il retro, il modello conferma che i pezzi si vedono.
/// Dopo aver disegnato: si guarda se nel disegno si vedono quei pezzi. Qui indirizzi, letture, domande e giro; rete e modello arrivano da fuori.
/// Due elenchi: `leggi` = da GUARDARE (anche CC BY-SA: serve solo a scegliere da che parte disegnare, niente dell'immagine finisce nel video); `daDisegnare` = quelle da cui si puo' anche ricavare una figura (CC0, CC BY, pubblico dominio).
enum Riferimenti {
    enum Vista: String, Sendable { case fuori, dentro, dietro
        var dice: String { switch self { case .fuori: "da fuori"; case .dentro: "tagliato, con l'interno in vista"; case .dietro: "da dietro" } }
    }
    static let guardate = 3, attesa: TimeInterval = 20

    // MARK: dove si trovano

    /// Le figure della voce: gli schemi scelti da chi l'ha scritta. La ricerca di Commons a parole spesso e' occupata o vuota.
    static func indirizzo(_ inglese: String) -> URL? {
        var c = URLComponents(string: "https://en.wikipedia.org/w/api.php")
        c?.queryItems = [("action", "query"), ("format", "json"), ("formatversion", "2"), ("redirects", "1"), ("generator", "images"), ("gimlimit", "50"), ("titles", inglese),
                         ("prop", "imageinfo"), ("iiprop", "url|size|mime|extmetadata"), ("iiurlwidth", "960"), ("iiextmetadatafilter", "LicenseShortName|LicenseUrl|Artist|Attribution|ImageDescription|Restrictions")].map { URLQueryItem(name: $0.0, value: $0.1) }
        let q = c?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        c?.percentEncodedQuery = q
        return c?.url
    }
    /// `credito` nil = CC BY-SA: si puo' solo guardare.
    struct Trovata: Hashable, Sendable { var titolo: String, dice: String, file: URL, licenza: String, credito: CreditoImmagine?, voto: Int }
    private static let inutili = #"\b(?:logo|icon|flag|map|coat of arms|signature|wiktionary|commons-logo|wikidata|ambox|protection|energy label|advert\w*|patent|portrait|stamp|poster|graph|chart|history|symbol)\b"#
    /// Spaccati sicuri, e schemi che forse lo sono: "diagram" si scrive anche sotto un'ape intera.
    private static let aperte = #"\b(?:cutaway|cut-away|cut view|cut in half|cross[- ]?section\w*|sectional|exploded|section (?:view|through|drawing)|(?:longitudinal|vertical|horizontal) section|internal (?:parts?|structure|components?|view|mechanism))\b"#
    /// Nel nome del file bastano; nella didascalia no: "dentro il museo", "questa sezione".
    private static let aperteNome = #"\b(?:section|interior|inside|internal)\b"#
    private static let schemi = #"\b(?:diagram|schem\w*|anatomy|components?|cycle)\b"#
    /// "risale a" si scrive "dates back to": da solo "back" non dice da che parte si guarda. La serpentina dei frigoriferi sta dietro.
    private static let retro = #"\b(?:rear|from behind|from the back|back (?:side|view|of|panel|cover))\b|\b(?:refriger\w*|fridge|freezer)\b.{0,40}\b(?:coils?|condenser|comp(?:ressor)?)\b"#
    private static func trova(_ s: String, _ re: String) -> Bool { s.range(of: re, options: [.regularExpression, .caseInsensitive]) != nil }
    private static func aperta(_ nome: String, _ dice: String) -> Bool { trova(dice, aperte) || trova(nome.replacingOccurrences(of: "_", with: " "), aperteNome) }
    private static func bySa(_ nome: String) -> Bool { trova(nome, #"^cc[ -]by-sa[ -][1-4]\.[0-9]\b"#) }

    /// Da guardare. Prima gli spaccati, poi schemi e retro, poi le altre. NC, ND, GFDL e licenze sconosciute no.
    static func leggi(_ d: Data, massimo: Int = guardate) -> [Trovata] {
        guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let q = o["query"] as? [String: Any], let P = q["pages"] as? [[String: Any]] else { return [] }
        let T = P.compactMap { p -> Trovata? in
            guard let t = p["title"] as? String, let i = (p["imageinfo"] as? [[String: Any]])?.first, let m = i["extmetadata"] as? [String: Any],
                  let mime = i["mime"] as? String, ["image/jpeg", "image/png", "image/svg+xml"].contains(mime), let w = i["width"] as? Int, let h = i["height"] as? Int, max(w, h) >= 400, min(w, h) >= 200 else { return nil }
            func v(_ k: String) -> String { Attribuzioni.pulito((m[k] as? [String: Any]).flatMap { $0["value"] as? String } ?? "", 300) }
            let nome = String(t.drop { $0 != ":" }.dropFirst()).replacingOccurrences(of: #"\.\w{3,4}$"#, with: "", options: .regularExpression), tutto = nome.replacingOccurrences(of: "_", with: " ") + " | " + v("ImageDescription")
            guard v("Restrictions").isEmpty, !trova(nome, inutili), let s = i["thumburl"] as? String ?? i["url"] as? String, let u = URL(string: s), u.scheme == "https" else { return nil }
            // un SVG senza la sua copia in PNG il modello non lo apre
            guard mime != "image/svg+xml" || i["thumburl"] is String else { return nil }
            let autore = v("Attribution").isEmpty ? v("Artist") : v("Attribution"), corta = v("LicenseShortName"), lic = LicenzaImmagine(corta, url: v("LicenseUrl"))
            guard lic != nil || bySa(corta) else { return nil }
            let pagina = "https://commons.wikimedia.org/wiki/" + (t.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "")
            let credito = lic.flatMap { l in l.obbligo && autore.isEmpty ? nil : CreditoImmagine(id: "commons:" + nome, titolo: nome, autore: autore, licenza: l, archivio: "Wikimedia Commons", pagina: pagina) }
            return Trovata(titolo: nome, dice: tutto, file: u, licenza: lic?.nome ?? corta, credito: credito, voto: (aperta(nome, tutto) ? 6 : trova(tutto, schemi) ? 4 : 0) + (trova(tutto, retro) ? 3 : 0) + (max(w, h) >= 800 ? 1 : 0))
        }
        return Array(T.sorted { ($1.voto, $0.titolo) < ($0.voto, $1.titolo) }.prefix(massimo))
    }
    /// Quelle da cui si puo' ricavare una figura: licenza che lo permette, e un autore da scrivere.
    static func daDisegnare(_ T: [Trovata]) -> [Trovata] { T.filter { $0.credito != nil } }

    // MARK: il giro

    struct Guardata: Sendable { var t: Trovata, visto: String, immagine: Data }
    /// `perche`: come mai non ha guardato niente, in parole semplici.
    struct Esito: Sendable { var guardate: [Guardata] = [], perche: String? }

    /// Una voce per nome, nello stesso ordine. Prima tutta la rete, poi l'occhio aperto una volta sola per tutte. Qualunque cosa manchi, la cosa si disegna come se questo non ci fosse.
    static func guarda(_ nomi: [String], prendi: @escaping @Sendable (URL) async -> Data?, caldo: @Sendable () -> Bool, occhio: ([Data]) async -> [String?], attesa: TimeInterval = attesa) async -> [Esito] {
        if caldo() { return nomi.map { _ in .init(perche: "il telefono e' caldo") } }
        let fine = Date().addingTimeInterval(attesa * Double(max(1, nomi.count)))
        @Sendable func entro(_ u: URL) async -> Data? {
            let resta = fine.timeIntervalSinceNow
            guard resta > 0, !Task.isCancelled else { return nil }
            return await withTaskGroup(of: Data?.self) { g in
                g.addTask { await prendi(u) }
                g.addTask { try? await Task.sleep(nanoseconds: UInt64(resta * 1e9)); return nil }
                let x = await g.next() ?? nil
                g.cancelAll()
                return x
            }
        }
        var E: [Esito] = [], foto: [(chi: Int, t: Trovata, d: Data)] = []
        for (n, nome) in nomi.enumerated() {
            guard let u = indirizzo(nome), let d = await entro(u) else { E.append(.init(perche: "la rete non risponde")); continue }
            let T = leggi(d)
            var prese = 0
            for t in T { if let f = await entro(t.file) { foto.append((n, t, f)); prese += 1 } }
            E.append(.init(perche: prese > 0 ? nil : T.isEmpty ? "nella voce \"\(nome)\" non c'e' un'immagine libera adatta" : "le immagini non si scaricano"))
        }
        guard !foto.isEmpty, !Task.isCancelled else { return E }
        guard !caldo() else { return nomi.map { _ in .init(perche: "il telefono e' caldo") } }
        for (f, r) in zip(foto, await occhio(foto.map(\.d))) { if let r, haRisposto(r) { E[f.chi].guardate.append(.init(t: f.t, visto: r, immagine: f.d)) } }
        for i in E.indices where E[i].guardate.isEmpty && E[i].perche == nil { E[i].perche = "il modello che guarda non ha risposto" }
        return E
    }

    // MARK: che cosa ci vede il modello

    /// Mai nominare il pezzo: "dov'e' la serpentina?" su un frigorifero chiuso ha risposto INSIDE, e l'occhio intero era "OPEN" (provato). Alla cieca dice quello che c'e'.
    static let domandaCieca = "Describe in at most 15 words what is visible in this picture: only shapes, colours and openings you can point at."
    static func haRisposto(_ r: String) -> Bool { r.split { !$0.isLetter }.filter { $0.count > 2 }.count >= 3 }
    /// Alla cieca nomina spesso la forma e non il pezzo: la serpentina e' "zigzag lines", il pistone "cylindrical shapes" (risposte vere del 4B).
    private static let forme: [([String], [String])] = [
        (["coil", "condenser", "evaporator", "tube", "tubing", "pipe"], ["coil", "tube", "tubing", "pipe", "zigzag", "winding", "serpentine"]),
        (["piston", "cylinder"], ["piston", "cylinder", "cylindrical"]),
        (["compressor", "motor"], ["compressor", "motor"]),
        (["chamber", "room", "gallery", "passage", "corridor", "tunnel", "shaft"], ["chamber", "room", "gallery", "passage", "corridor", "tunnel", "shaft", "cavity", "hollow"]),
        (["lens"], ["lens", "lense"]), (["mirror"], ["mirror", "reflective"]),
        (["gear", "cog", "pulley"], ["gear", "cog", "cogwheel", "wheel", "toothed", "pulley"]),
        (["jaw", "clamp", "brake", "wedge"], ["jaw", "clamp", "brake", "wedge"]),
        (["cable", "wire", "rope"], ["cable", "wire", "rope"]), (["spring"], ["spring", "spiral", "helical"]), (["seed", "pip"], ["seed", "pip"]), (["blade", "fan"], ["blade", "fan", "propeller"])]
    private static func parole(_ s: String) -> [String] { s.lowercased().split { !$0.isLetter }.map { $0.count > 3 && $0.hasSuffix("s") && !$0.hasSuffix("ss") && $0 != "lens" ? String($0.dropLast()) : String($0) } }
    /// I pezzi (in inglese) che il modello ha nominato da solo guardando l'immagine, col nome o con la forma.
    static func visti(_ r: String, _ pezzi: [String]) -> [String] {
        let v = Set(parole(r))
        return pezzi.filter { p in
            guard let n = parole(p).last else { return false }
            return v.contains(n) || forme.contains { $0.0.contains(n) && !v.isDisjoint(with: $0.1) }
        }
    }
    struct Scelta: Sendable { var vista: Vista, quale: Guardata, pezzi: [String] }
    /// Cambia la vista solo un'immagine che lo dice nel nome o nella didascalia E dove il modello ha visto da solo almeno un pezzo. Uno schema generico vale come spaccato solo se fa vedere un pezzo `nascosto`: un'ape intera non si taglia. nil = resta quella di prima.
    static func scegli(_ G: [Guardata], pezzi: [(nome: String, nascosto: Bool)]) -> Scelta? {
        let nascosti = pezzi.filter(\.nascosto).map(\.nome)
        let S = G.compactMap { g -> Scelta? in
            let x = visti(g.visto, pezzi.map(\.nome))
            guard !x.isEmpty else { return nil }
            if aperta(g.t.titolo, g.t.dice) || trova(g.t.dice, schemi) && x.contains(where: nascosti.contains) { return .init(vista: .dentro, quale: g, pezzi: x) }
            return trova(g.t.dice, retro) ? .init(vista: .dietro, quale: g, pezzi: x) : nil
        }
        return S.enumerated().max { ($0.element.pezzi.count, -$0.offset) < ($1.element.pezzi.count, -$1.offset) }?.element
    }
    /// L'inizio della descrizione per chi disegna. nil = quello di sempre.
    static func capo(_ v: Vista, _ inglese: String) -> String? {
        v == .dietro ? "A single \(inglese) seen from behind, its complete back side facing the viewer, \(FiguraGenerata.intera)" : nil
    }

    // MARK: la figura disegnata

    /// Due immagini: il riferimento e il disegno. Va solo nel diario: su un disegno buono ma diverso dal riferimento non e' mai stata provata.
    static let domandaConfronto = "Picture 1 is a correct reference. Does picture 2 expose the same parts? Answer YES or NO."
    static func confronto(_ r: String) -> String? { switch r.uppercased().split(whereSeparator: { !$0.isLetter }).first { case "NO": "NO"; case "YES": "SI"; default: nil } }
    /// L'inizio della descrizione per rifarla, quando dei pezzi chiesti non se ne vede nessuno.
    static func capoRifatto(_ v: Vista, _ inglese: String, _ pezzi: [String]) -> String? {
        let p = pezzi.joined(separator: ", ")
        switch v {
        case .fuori: return nil
        case .dentro: return "A \(inglese) sliced exactly in half through its middle, only the far half remains, the flat cut face turned to the viewer, showing \(p), \(FiguraGenerata.intera)"
        case .dietro: return "The rear side of a single \(inglese), viewed straight from behind, \(p) in the foreground, \(FiguraGenerata.intera)"
        }
    }
}
