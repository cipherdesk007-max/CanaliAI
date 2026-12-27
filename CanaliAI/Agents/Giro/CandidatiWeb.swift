import Foundation

// Le pagine del web fra cui sceglie il modello quando Wikipedia non basta, o quando lo chiedi tu: enti, musei, universita' e riviste, Treccani, stampa, e i siti di cui ti fidi tu (PROGETTO 3.6, punto 5).
// Qui si trovano i candidati e si leggono le pagine; chi sceglie e' FontiScelte.cerca, sempre per numero. Se la rete manca o i siti dicono di no la lista resta vuota e vale solo Wikipedia.
// Il testo delle pagine e' di chiunque: arriva al modello solo dentro un elenco numerato, mai nelle istruzioni; una pagina che prova a dare ordini a un'AI si butta tutta.

/// Una pagina trovata sul web, con quello che serve per mostrarla e aprirla.
struct PaginaWeb: Hashable, Sendable { var url: URL, sito: String, grado: Siti.Grado, testo = "" }

/// Uno per domanda: tiene il conto delle richieste e dei byte.
actor CandidatiWeb {
    typealias Voce = FontiScelte.Voce
    typealias Paragrafo = FontiScelte.Paragrafo
    static let mostrate = 7, massimoRichieste = 16, massimoByte = 12_000_000

    private let rete: ReteFonti, cassetto: Cassetto, fine: Date
    private var fatte = 0, byte = 0, motoreFermo = false, treccaniLetta = false
    /// Pagine non usate, col perche': va nel diario.
    private(set) var scartate: [String] = []

    init(rete: ReteFonti = .shared, cassetto: Cassetto = .shared, secondi: Double = 90) { self.rete = rete; self.cassetto = cassetto; fine = Date().addingTimeInterval(secondi) }

    private var puo: Bool { fatte < Self.massimoRichieste && byte < Self.massimoByte && Date() < fine && !Task.isCancelled }
    /// Tutto quello che esce passa da qui: il conto si fa sulla rete vera, anche robots.txt e rimandi.
    private func conta<T>(_ f: () async -> T) async -> T {
        let (r, b) = await rete.usata
        let x = await f(), (r2, b2) = await rete.usata
        fatte += max(0, r2 - r); byte += max(0, b2 - b)
        return x
    }
    func usato() -> (richieste: Int, byte: Int) { (fatte, byte) }

    // MARK: i candidati

    /// `soloMiei`: soltanto i siti scelti da te. `parole`: due o quattro parole scelte dal modello. In italiano: Treccani, i tuoi siti, il motore di ricerca. In inglese: NASA, Europe PMC, il motore.
    func candidati(_ domanda: String, parole: String, voci: [String], lingua: String, viste: Set<String>, soloMiei: Bool = false) async -> [Voce] {
        guard puo else { return [] }
        // "come si forma la nebbia" -> "forma nebbia": queste ricerche vogliono solo le parole che contano
        let buone = ScriptParser.content(parole.isEmpty ? domanda : parole), chiavi = (buone.isEmpty ? Grounding.keywords(domanda) : buone).prefix(4).joined(separator: " ")
        let trovate = await conta { () -> [[Cercatori.Trovata]] in
            if soloMiei { return [await self.miei(chiavi, lingua).filter { Siti.mio($0.url.host ?? "") }] }
            // siti diversi insieme; dentro lo stesso sito la fila la tiene ReteFonti
            async let motore = self.motore(lingua == "it" ? domanda : chiavi, lingua)
            async let miei = self.miei(chiavi, lingua)
            if lingua == "it" { async let t = self.treccani(chiavi, voci); return await [t, miei, motore] }
            async let n = self.wordpress("www.nasa.gov", chiavi)
            async let s = self.studi(chiavi)
            return await [n, s, miei, motore]
        }
        var visti: [String: Int] = [:], out: [Voce] = []
        // uno per ricerca a turno, cosi' un sito solo non riempie la lista
        for i in 0..<(trovate.map(\.count).max() ?? 0) { for l in trovate where i < l.count {
            let t = l[i], g = Siti.grado(t.url), k = Fiducia.gruppo(t.url.host ?? "")
            guard g != .mai, k != "wikipedia.org", ReteFonti.pubblico(t.url) != nil, !LinkReader.isYouTube(t.url), !["pdf", "zip", "mp4", "jpg", "png", "mp3", "doc", "docx"].contains(t.url.pathExtension.lowercased()),
                  visti[k, default: 0] < (k == "treccani.it" ? 4 : 2), !viste.contains(t.url.absoluteString), !out.contains(where: { $0.web?.url == t.url }) else { continue }
            let titolo = Self.riga(t.titolo, 90), inizio = Self.riga(t.testo, 170)
            // un titolo che da' ordini, o che finge un altro numero dell'elenco, non arriva al modello
            guard titolo.count > 1, !Fiducia.eOrdine(t.titolo + "\n" + t.testo.prefix(600)), !FontiScelte.scarta(titolo, inizio) else { continue }
            visti[k, default: 0] += 1
            out.append(Voce(titolo: titolo, lingua: lingua, inizio: inizio, web: PaginaWeb(url: t.url, sito: t.sito ?? Estrattore.nomeSito(nil, host: t.url.host ?? ""), grado: g, testo: t.ufficiale ? t.testo : "")))
        } }
        return Array(out.enumerated().sorted { ($0.element.web!.grado, $0.offset) < ($1.element.web!.grado, $1.offset) }.map(\.element).prefix(Self.mostrate))
    }
    /// Una riga sola, corta, senza niente che somigli ai numeri dell'elenco.
    static func riga(_ s: String, _ n: Int) -> String {
        let t = Estrattore.entita(s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)).split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
        return FontiScelte.corto(Fiducia.pulisci(t).testo.replacingOccurrences(of: #"\[\s*\d+\s*\]|[\[\]{}<>|]"#, with: "", options: .regularExpression), n)
    }
    /// Le voci di Wikipedia e le pagine del web in un elenco solo: enti, enciclopedie, stampa, altri.
    static func insieme(_ wiki: [Voce], _ web: [Voce]) -> [Voce] {
        func g(_ v: Voce) -> Siti.Grado { v.web?.grado ?? .enciclopedie }
        return (wiki + web).enumerated().sorted { (g($0.element), $0.offset) < (g($1.element), $1.offset) }.map(\.element)
    }

    private func treccani(_ parole: String, _ voci: [String]) async -> [Cercatori.Trovata] {
        var liste: [[Cercatori.Trovata]] = []
        // la voce col nome del fenomeno, e le parole: un risultato dell'una e uno dell'altra
        var chieste: [String] = []
        for q in [voci.first ?? "", parole].map({ $0.lowercased().replacingOccurrences(of: "/", with: " ") }) where !q.isEmpty && !chieste.contains(q) { chieste.append(q) }
        for q in chieste where puo {
            guard let v = q.addingPercentEncoding(withAllowedCharacters: .alphanumerics), let u = URL(string: "https://www.treccani.it/enciclopedia/ricerca/\(v)/"),
                  case .success(let r) = await rete.prendi(u, modo: .pagina, durata: 7 * 86_400) else { continue }
            liste.append(Self.leggiTreccani(Estrattore.decodifica(r.dati, tipo: r.tipo)))
        }
        return (0..<(liste.map(\.count).max() ?? 0)).flatMap { i in liste.compactMap { i < $0.count ? $0[i] : nil } }.reduce(into: []) { a, t in if !a.contains(where: { $0.url == t.url }) { a.append(t) } }
    }
    /// La pagina dei risultati porta l'elenco in un blocco di dati: titolo, opera, prime righe.
    static func leggiTreccani(_ html: String) -> [Cercatori.Trovata] {
        guard let a = html.range(of: #"<script id="__NEXT_DATA__"[^>]*>"#, options: .regularExpression), let z = html.range(of: "</script>", range: a.upperBound..<html.endIndex) else { return [] }
        struct R: Decodable { struct P: Decodable { struct Q: Decodable { struct D: Decodable { struct M: Decodable { let title: String?; let url: String?; let abstract: String?; let description: String? }; let matches: [M]? }; let data: D? }; let pageProps: Q }; let props: P }
        let m = (try? JSONDecoder().decode(R.self, from: Data(html[a.upperBound..<z.lowerBound].utf8)))?.props.pageProps.data?.matches ?? []
        let trovate = m.compactMap { x -> (t: Cercatori.Trovata, posto: Int)? in
            guard let t = x.title, let v = x.url, v.contains("/enciclopedia/"), !v.contains("/ricerca/"), !v.contains("Biografico"), let u = URL(string: v.hasSuffix("/") ? v : v + "/", relativeTo: URL(string: "https://www.treccani.it"))?.absoluteURL, u.host == "www.treccani.it" else { return nil }
            let intera = x.description ?? "", anno = intera.range(of: #"(?:1[89]|20)\d\d(?=\)$)"#, options: .regularExpression).flatMap { Int(intera[$0]) }
            // biografie, Dante, cinema, grammatica non spiegano; un'opera di novant'anni fa spiega la scienza di allora
            guard anno ?? 2000 >= 1970, intera.range(of: #"Biografico|Dantesca|Cinema|grammatica|Diritto|Moda|Archeologia|Papi|Arte|dello Sport"#, options: .regularExpression) == nil else { return nil }
            let opera = intera.replacingOccurrences(of: #"\s*\(\d{4}\)"#, with: "", options: .regularExpression), online = opera.isEmpty || opera.hasPrefix("Enciclopedie on")
            var nudo = t.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            // "Nébbia, Cesare": una persona. "Doppler, effètto" no
            if nudo.range(of: #"^[^,]+, \p{Lu}"#, options: .regularExpression) != nil, (x.abstract ?? "").range(of: #"^[^.(]{0,90}\([^)]*\d{3}|\bNacque\b|\bnato a\b"#, options: .regularExpression) != nil { return nil }
            if nudo == nudo.uppercased() { nudo = nudo.lowercased() }
            // gli accenti dentro le parole dicono solo come si pronunciano
            nudo = nudo.replacingOccurrences(of: #"[àèéìòóùáíú](?=\p{L})"#, with: "§$0", options: .regularExpression).components(separatedBy: "§").enumerated().map { $0 == 0 ? $1 : $1.prefix(1).folding(options: .diacriticInsensitive, locale: nil) + $1.dropFirst() }.joined()
            return (.init(url: u, titolo: nudo.prefix(1).uppercased() + nudo.dropFirst() + (online ? "" : ", " + opera), testo: x.abstract ?? "", sito: "Treccani"), opera.contains("ragazzi") ? 0 : online ? 1 : 2)
        }
        // quella dei ragazzi spiega con parole semplici: fra voci cercate con le stesse parole viene prima, ma solo fra le prime trovate
        return trovate.prefix(6).enumerated().sorted { ($0.element.posto, $0.offset) < ($1.element.posto, $1.offset) }.map(\.element.t) + trovate.dropFirst(6).map(\.t)
    }
    /// Molti siti di enti e redazioni usano WordPress, che ha una ricerca pubblica fatta per i programmi. Chi non ce l'ha risponde di no, e basta.
    private func wordpress(_ host: String, _ parole: String) async -> [Cercatori.Trovata] {
        guard puo, let u = Cercatori.indirizzo("https://\(host)/wp-json/wp/v2/search", [("search", parole), ("per_page", "10"), ("_fields", "url,title")]), case .success(let r) = await rete.prendi(u, modo: .pagina, durata: 7 * 86_400) else { return [] }
        return Self.leggiWordpress(r.dati, host: host)
    }
    static func leggiWordpress(_ d: Data, host: String) -> [Cercatori.Trovata] {
        struct P: Decodable { let url: String; let title: String }
        var out: [Cercatori.Trovata] = []
        for p in (try? JSONDecoder().decode([P].self, from: d)) ?? [] where out.count < 4 {
            // la didascalia di una foto non spiega
            guard let u = URL(string: p.url), Fiducia.dominio(u.host ?? "") == Fiducia.dominio(host), !u.path.contains("/image-article/"), !out.contains(where: { $0.titolo == p.title }) else { continue }
            out.append(.init(url: u, titolo: p.title, sito: Fiducia.dominio(host) == "nasa.gov" ? "NASA" : nil))
        }
        return out
    }
    private func miei(_ parole: String, _ lingua: String) async -> [Cercatori.Trovata] {
        var out: [Cercatori.Trovata] = []
        for h in Siti.miei.prefix(4) where puo && !["wikipedia.org", "treccani.it", "nasa.gov"].contains(Fiducia.dominio(h)) { out += await wordpress(h, parole).prefix(2) }
        if !Siti.miei.isEmpty { out += await motore(parole + " (" + Siti.miei.prefix(6).map { "site:" + $0 }.joined(separator: " OR ") + ")", lingua) }
        return out
    }
    private func studi(_ parole: String) async -> [Cercatori.Trovata] {
        guard puo, let u = Cercatori.scienza(ScriptParser.words(parole)), case .success(let r) = await rete.prendi(u, modo: .api, durata: 7 * 86_400) else { return [] }
        // il riassunto e' gia' tutto qui: la pagina non si apre. `ufficiale` = il testo e' completo
        return Cercatori.leggiScienza(r.dati).prefix(3).map { var x = $0; x.ufficiale = true; return x }
    }
    /// Il motore gia' usato dall'app. Al primo no (429, 403, 202, verifica) per questa domanda non si richiama piu'.
    private func motore(_ q: String, _ lingua: String) async -> [Cercatori.Trovata] {
        guard puo, !motoreFermo else { return [] }
        let r = await WebFinder.duck(q, language: lingua == "en" ? "en-US" : "it-IT", rete: rete)
        if r.isEmpty { motoreFermo = true }
        return r.map { .init(url: $0.url, titolo: $0.title, testo: $0.snippet) }
    }

    // MARK: la pagina

    /// I paragrafi interi della pagina scelta. [] = non si apre, vende, copia, o prova a comandare l'AI.
    func paragrafi(_ v: Voce, gia: [Paragrafo]) async -> [Paragrafo] {
        guard let w = v.web else { return [] }
        func no(_ perche: String) -> [Paragrafo] { scartate.append("\(w.sito): \(perche)"); return [] }
        // Treccani: un articolo solo per domanda
        if Fiducia.dominio(w.url.host ?? "") == "treccani.it" { if treccaniLetta { return no("un articolo solo per domanda") }; treccaniLetta = true }
        var a = Articolo(url: w.url, titolo: v.titolo, testo: w.testo, sito: w.sito)
        if w.testo.isEmpty {
            guard puo else { return [] }
            guard let x = await conta({ await Fonti.leggi(w.url, modo: .pagina, rete: rete, cassetto: cassetto) }) else { return no("non si apre") }
            a = x
        }
        // dopo un rimando il sito puo' essere un altro
        let g = Siti.grado(a.url)
        if g == .mai || Fiducia.gruppo(a.url.host ?? "") != Fiducia.gruppo(w.url.host ?? "") && g > w.grado { return no("porta a un sito che non uso") }
        if a.aPagamento || a.riservata { return no("riservata, non la uso") }
        let (testo, trucco) = Fiducia.pulisci(a.testo)
        if trucco { return no("scritta per ingannare l'AI") }
        if g > .enciclopedie, Siti.vende(testo) { return no("vende qualcosa") }
        guard let l = ScriptParser.language(String(testo.prefix(1500))), l == "it" || l == "en" else { return no("in un'altra lingua") }
        let host = a.url.host ?? "", treccani = Fiducia.dominio(host) == "treccani.it"
        let da = Provenienza(sito: w.sito, host: host, tipo: g == .enciclopedie ? .enciclopedia : g == .enti ? .ufficiale : .notizie, punti: g == .enti ? 90 : Fiducia.punti(host, autore: a.autore != nil, data: a.data != nil), data: a.data, lingua: l)
        let p = FontiScelte.paragrafi(treccani ? Self.sciolta(testo, v.titolo) : testo, voce: v.titolo, url: a.url.absoluteString, lingua: l).compactMap { x -> Paragrafo? in
            var y = x
            y.frasi = x.frasi.filter { Fiducia.usabile($0, noi: g <= .enciclopedie) }
            y.da = da; y.grado = g
            return y.frasi.isEmpty ? nil : y
        }
        // un sito che ricopia un'enciclopedia non e' un altro sito
        if g > .enciclopedie, Self.copia(p.flatMap { $0.frasi }, di: gia.filter { $0.grado == .enciclopedie }.flatMap { $0.frasi }) { return no("ricopia Wikipedia") }
        return p
    }
    /// "nell'a. primario", "le p. coltivate": Treccani accorcia il nome della voce alla prima lettera, anche al plurale.
    static func sciolta(_ testo: String, _ titolo: String) -> String {
        let nome = titolo.components(separatedBy: ",")[0].lowercased()
        guard let i = nome.first, i.isLetter, !"vs".contains(i), nome.count > 3, !nome.contains(" "), let fine = nome.last,     // v. = vedi, s. = secolo
              let re = try? NSRegularExpression(pattern: "(?<=[ '’(])\\Q\(i)\\E ?\\.(?= (\\p{Ll}+)\("cn".contains(i) ? "" : "|[,;)]"))") else { return testo }
        let molti = "aoe".contains(fine) ? String(nome.dropLast()) + (fine == "a" ? "e" : "i") : nome
        var out = testo
        for m in re.matches(in: testo, range: NSRange(testo.startIndex..., in: testo)).reversed() {
            guard let r = Range(m.range, in: out), let q = Range(m.range, in: testo) else { continue }
            let prima = testo[..<q.lowerBound].split(whereSeparator: { " '’(".contains($0) }).last.map { $0.lowercased() } ?? "", dopo = Range(m.range(at: 1), in: testo).map { String(testo[$0]) } ?? ""
            let uno = ["il", "lo", "la", "l", "un", "uno", "una", "del", "dello", "della", "dell", "al", "alla", "all", "nel", "nella", "nell", "dal", "dalla", "dall", "sul", "sulla", "sull", "ogni", "questa", "questo"].contains(prima)
            let tanti = ["i", "gli", "le", "dei", "degli", "delle", "ai", "agli", "alle", "nei", "negli", "nelle", "dai", "dagli", "dalle", "sui", "sulle", "molte", "molti", "alcune", "alcuni"].contains(prima)
            out.replaceSubrange(r, with: tanti || !uno && fine == "a" && dopo.count > 3 && "ei".contains(dopo.last ?? "x") ? molti : nome)
        }
        return out
    }
    private static func pezzi(_ s: [String], _ n: Int = 9) -> Set<String> {
        Set(s.flatMap { x -> [String] in let w = ScriptParser.words(x); return w.count < n ? [] : (0...(w.count - n)).map { w[$0..<($0 + n)].joined(separator: " ") } })
    }
    /// Almeno una frase su quattro ha nove parole di fila uguali.
    static func copia(_ a: [String], di b: [String]) -> Bool {
        let p = pezzi(b), lunghe = a.filter { ScriptParser.words($0).count >= 9 }
        guard !p.isEmpty, !lunghe.isEmpty else { return false }
        return lunghe.filter { !pezzi([$0]).isDisjoint(with: p) }.count * 4 >= lunghe.count
    }

    // MARK: quello che si puo' dare a chi scrive

    /// Siti che non conosciamo: mai da soli. Ci vuole almeno un paragrafo di un ente, un'enciclopedia o una redazione (o tuo).
    static func reggono(_ p: [Paragrafo]) -> Bool { p.contains { $0.utente || $0.grado < .altri } }

    /// Primati, assoluti, numeri enormi: se li dice un sito solo non bastano.
    static func sorprende(_ f: String) -> Bool {
        let t = ScriptParser.fold(f)
        return t.range(of: #"\b(?:record|primato|al mondo|del mondo|del pianeta|sulla terra|mai (?:vist|registrat|osservat)\w+|l['’ ]?unic[oa]|incredibil\w*|sorprendent\w*|sbalorditiv\w*|contrariamente a|al contrario di quanto|a differenza di quanto|milion[ei]|miliard[oi]|(?:\d+|cento|mille|due|tre|dieci|venti) volte (?:piu|meno)|il doppio|world(?:'s)?|on earth|the only|surprising\w*|incredibl\w*|million|billion|trillion|times (?:more|less|faster|larger|hotter|stronger))\b"#, options: .regularExpression) != nil
            || t.range(of: #"\b(?:il|la|i|le|gli) (?:\w+ )?piu (?:grand[ei]|piccol[oaie]|velo(?:ce|ci)|alt[oaie]|lung[oa]|fort[ei]|antic[oa]|cald[oa]|fredd[oa]|pesant[ei]|potent[ei]|pericolos[oa])\b[^.]*\b(?:di tutt\w+|al mondo|del|della|mai|esistent\w+)\b"#, options: .regularExpression) != nil
    }
    /// La stessa cosa la dice anche un sito indipendente, fra le pagine lette.
    static func confermata(_ f: Grounding.Fact, da altri: [Grounding.Fact]) -> Bool {
        let casa = Fiducia.gruppo(f.da?.host ?? ""), fuori = altri.filter { Fiducia.gruppo($0.da?.host ?? "") != casa && !["", casa].contains(Fiducia.gruppo($0.da?.host ?? "")) }
        guard !fuori.isEmpty else { return false }
        if !Fiducia.dati(f.text).isEmpty { return !(Fiducia.conferma([f] + fuori, tema: f.title)[0].da?.conferme.isEmpty ?? true) }
        return fuori.contains { sorprende($0.text) && Grounding.support(f.text, $0.text) >= 0.5 && !copia([f.text], di: [$0.text]) }
    }
    /// Toglie dai paragrafi scelti le frasi sorprendenti che dice un sito solo, e quella dopo se ne e' il seguito. Prima prova a leggere un altro sito.
    /// Vale appena si e' usato o letto qualcosa fuori da Wikipedia; se si e' letta solo quella resta il comportamento di prima.
    func verifica(_ scelti: [Paragrafo], letti: [Paragrafo], altre: [Voce], apri: (Voce) async -> [Paragrafo]) async -> [Paragrafo] {
        func fatti(_ p: [Paragrafo]) -> [Grounding.Fact] { FontiScelte.fatti(p.filter { !$0.utente }) }
        var letti = letti
        let strane = scelti.filter { !$0.utente }.flatMap(\.frasi).filter(Self.sorprende)
        guard !strane.isEmpty, (scelti + letti).contains(where: { $0.da != nil }) else { return scelti }
        func sole() -> Set<String> { let l = fatti(letti); return Set(fatti(scelti).filter { Self.sorprende($0.text) && !Self.confermata($0, da: l) }.map(\.text)) }
        var via = sole(), siti = Set(letti.map { Fiducia.gruppo(URL(string: $0.url)?.host ?? "") }), aperte = 0
        for v in altre where !via.isEmpty && aperte < 2 && siti.insert(Fiducia.gruppo(v.web?.url.host ?? "wikipedia.org")).inserted && (v.web?.grado ?? .enciclopedie) < .altri { letti += await apri(v); aperte += 1; via = sole() }
        guard !via.isEmpty else { return scelti }
        scartate += via.sorted().map { "lo dice un sito solo: " + FontiScelte.corto($0, 90) }
        return scelti.compactMap { x in
            var y = x, tolta = false
            y.frasi = x.utente ? x.frasi : x.frasi.filter { f in if via.contains(f) { tolta = true; return false }; defer { tolta = false }; return !(tolta && SceltaFatti.continua(f)) }
            return y.frasi.isEmpty ? nil : y
        }
    }
    /// Dieci parole di fila uguali a una pagina che non ha una licenza libera: si riscrive. Wikipedia si puo' citare.
    static func copiata(_ riga: String, _ schede: [SchedaFatto]) -> Bool {
        let p = pezzi([riga], 10)
        return !p.isEmpty && schede.contains { $0.sito.hasPrefix("http") && Fiducia.dominio(URL(string: $0.sito)?.host ?? "") != "wikipedia.org" && !p.isDisjoint(with: pezzi([$0.citazione], 10)) }
    }
}
