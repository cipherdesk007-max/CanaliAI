import Foundation

// Una domanda "perche'" ha bisogno della frase che risponde, non solo della pagina del soggetto: "Foglia" non dice perche' e' verde, lo dicono "Verde" e "Clorofilla".
// Qui si giudica se una frase risponde proprio a quello che si chiede e, se nelle fonti lette non c'e', si va a cercarla: soggetto e fenomeno insieme, poi le voci collegate
// dalle frasi che ci vanno vicino, poi il fenomeno col suo nome. Tutto con l'API ufficiale di Wikipedia, piu' pagine intere per richiesta: al massimo quattro richieste.

/// Una cosa della domanda, con le parole che dicono la stessa cosa.
struct Concetto: Hashable, Sendable {
    var parola: String, radici: [String] = [], nome: String? = nil, colore = false
    func tocca(_ w: String) -> Bool { ScriptParser.sameWord(parola, w) || radici.contains { Self.vale($0, w) } }
    /// "verd*" = comincia cosi'; senza asterisco la parola intera ("dura" non e' "durante").
    private static func vale(_ r: String, _ w: String) -> Bool { r.hasSuffix("*") ? w.hasPrefix(r.dropLast()) : w == r }
    func dentro(_ w: [String]) -> Bool { w.contains(where: tocca) }

    /// Famiglie di parole italiane comuni che l'inizio uguale non basta a riconoscere ("cadono" e "caduta", "sonno" e "dormire"). `nome` = come si chiama il fenomeno in una enciclopedia.
    private static let famiglie: [(nome: String, radici: [String], colore: Bool)] = """
    verde c: verd* rinverd*
    rosso c: ross* arross*
    blu c: blu bluastr* azzurr* celest*
    giallo c: giall* ingiall*
    nero c: nero nera neri nere anneri* nerastr*
    bianco c: bianc* sbianc* imbianc*
    marrone c: marron* brun* imbrun*
    rosa c: rosa rosat*
    grigio c: grigi* ingrigi*
    scuro c: scur* oscur*
    caduta: cade cadon* cader* cadut* cadent* casca* distacc*
    volo: vola volan* volar* volat* volo voli
    sonno: sonno dorm* addorment* assopi*
    salita: sale salgon* salir* salit* risal* ascen*
    morte: muor* morir* mort*
    visione: vede vedi* vedon* veder* vista visto visiv* vision*
    udito: udir* udit* odon* ascolt* sente senton* sentir* uditiv*
    pianto: piang* pianto lacrim*
    riso: ride ridi* ridon* rider* risat*
    corsa: corre corri* corron* correr* corsa corse
    nuoto: nuot*
    crescita: cresc* accresc*
    rotazione: ruot* rotaz* rotant* gira girano girare giro giri
    calore: cald* calor* riscald* surriscald* scald*
    freddo: fredd* raffredd*
    congelamento: gela gelan* gelar* gelat* gelo gelid* congel* ghiacci*
    puntura: punge pungi* pungo* punger* puntur*
    morso: morde mordi* mordon* morder* morso morsi
    odore: odor* puzz* maleodor* profum* olfatt*
    sapore: sapor* gusto gusti gustat*
    durezza: duro dura duri dure durezz* rigid*
    acidità: acid*
    trasparenza: traspar*
    scintillazione: tremol* scintill* luccic* sfarfall*
    luminosità: brill* lumin* splend*
    galleggiamento: galleggi* affond*
    solubilità: sciolg* sciogl* solubil* dissol*
    fusione: fonde fondon* fonder* fuso fusi fusa fuse fusion*
    miscela: mescol* miscel* miscib* immiscib*
    riproduzione: moltiplic* riprodu* duplic* replica* replich*
    movimento: muov* moto moti moviment*
    esplosione: esplo* scoppi*
    dolore: dolor* dolent* dolg*
    resistenza: resist*
    mutazione: muta mutano mutar* mutaz* cambia* evolv*
    ingrandimento: ingrand*
    suono: suon* rumor* sonor*
    migrazione: migra*
    respirazione: respir*
    corrosione: arruggin* ruggin* corros* ossida*
    vibrazione: trema tremano tremar* vibr* scuot*
    evaporazione: evapor*
    ebollizione: bolle bollon* bollir* bollent* ebolliz*
    attrazione: attrae attir* attrag* attraz*
    adesione: attacc* aderi* aderen* adesi* incoll* appiccic*
    """.split(separator: "\n").map { r in
        let p = r.split(separator: ":"), testa = p[0].split(separator: " ").map(String.init)
        return (testa[0], p[1].split(separator: " ").map(String.init), testa.count > 1)
    }
    /// Parole che non dicono niente da cercare: "vengono i crampi" chiede dei crampi.
    private static let vuote: Set<String> = Set("formano forma formarsi formare vengono viene venire avvengono avviene succede succedono diventano diventa diventare riesce riescono abbiamo hanno resta restano sembra sembrano proprio invece piu cosi fatto".split(separator: " ").map(String.init))

    static func di(_ domanda: String) -> [Concetto] {
        let k = Grounding.keywords(domanda), piene = k.filter { !vuote.contains($0) }
        return (piene.isEmpty ? k : piene).map { p in
            let f = famiglie.first { x in x.radici.contains { vale($0, p) } }
            return Concetto(parola: p, radici: f?.radici ?? [], nome: f?.nome, colore: f?.colore ?? false)
        }
    }
}

/// Quanto una frase risponde a una domanda precisa.
struct Risposta {
    let concetti: [Concetto], origine: Bool
    init(_ domanda: String) {
        concetti = Concetto.di(domanda)
        origine = concetti.count == 1
    }
    private static let forte = #"\b(?:perche|poiche|siccome|giacche|dal momento che|in quanto|dovut[oaie]|a causa|causat[oaie]|caus(?:a|ano)|provoca\w*|per via|per effetto|grazie a\w*|conseguenza|deriva(?:no)? da\w*|responsabil\w*|rend(?:e|ono)|serv(?:e|ono) (?:a|per)|ha(?:nno)? lo scopo|permett\w*|consent\w*|si form(?:a|ano)|ha(?:nno)? origine|quando|si verifica\w*)\b"#
    private static let mito = #"\b(?:leggenda|mito|credenza|si credeva|si riteneva|erroneamente|falso|romanzo|film|canzone|album|partito|squadra|stemma|bandiera)\b"#

    /// 0...1: quante cose della domanda ci sono, nella frase o (un po' meno) nel titolo e nella frase di cui e' il seguito.
    func copre(_ f: Grounding.Fact, prima: Grounding.Fact? = nil) -> Double {
        let w = ScriptParser.content(f.text), t = ScriptParser.content(f.title), p = prima.map { ScriptParser.content($0.text) } ?? []
        guard !concetti.isEmpty else { return 0 }
        return concetti.reduce(0.0) { $0 + ($1.dentro(w) ? 1 : $1.dentro(t) ? 0.8 : $1.dentro(p) ? 0.5 : 0) } / Double(concetti.count)
    }
    /// Il fenomeno, cioe' l'ultima cosa chiesta, deve stare nella frase o nel titolo della voce.
    func fenomeno(_ f: Grounding.Fact) -> Bool { concetti.last.map { $0.dentro(ScriptParser.content(f.text)) || $0.dentro(ScriptParser.content(f.title)) } ?? false }
    func voto(_ f: Grounding.Fact, prima: Grounding.Fact? = nil) -> Double {
        let t = ScriptParser.fold(f.text)
        var v = copre(f, prima: prima) * 2
        if t.range(of: Self.forte, options: .regularExpression) != nil { v += 1 } else if SceltaFatti.diceIlMotivo(f.text) { v += 0.5 }
        if concetti.last?.dentro(ScriptParser.content(f.text)) == true { v += 0.3 }
        if SceltaFatti.parlaDiStoria(f.text) { v -= 0.8 }
        if t.range(of: Self.mito, options: .regularExpression) != nil { v -= 1 }
        if SceltaFatti.senzaNome(f.text) { v -= 0.6 } else if SceltaFatti.appesa(f.text) { v -= 0.2 }
        return v - 0.004 * Double(max(0, f.text.count - 200))
    }
    static let basta = 2.3
    /// Dice perche' succede proprio quello che si chiede.
    func risponde(_ f: Grounding.Fact, prima: Grounding.Fact? = nil) -> Bool {
        f.text.count < 330 && fenomeno(f) && copre(f, prima: prima) >= 0.6 && SceltaFatti.diceIlMotivo(f.text) && voto(f, prima: prima) >= Self.basta
    }
    /// Le frasi che rispondono, la migliore per prima, con la loro posizione.
    func migliori(_ l: [Grounding.Fact]) -> [(i: Int, voto: Double)] {
        l.indices.compactMap { i -> (i: Int, voto: Double)? in
            let p = Self.prima(l, i)
            return risponde(l[i], prima: p) ? (i, voto(l[i], prima: p)) : nil
        }.sorted { $0.voto != $1.voto ? $0.voto > $1.voto : $0.i < $1.i }
    }
    static func prima(_ l: [Grounding.Fact], _ i: Int) -> Grounding.Fact? { i > 0 && l[i - 1].article == l[i].article && l[i - 1].index == l[i].index - 1 ? l[i - 1] : nil }
}

/// Il testo di una voce come lo scrive chi la compila: le frasi pulite e le voci a cui rimandano. Cosi' una richiesta porta molte pagine intere coi loro collegamenti.
enum Wikitesto {
    struct Pagina: Sendable { var testo: String, legami: [(detto: String, voce: String)] }
    /// Modelli che nel testo non si vedono; quelli con un valore dentro (misure, formule) lasciano un segno e la frase non si usa: mai un numero perso.
    private static let invisibili = ["cita", "sfn", "nota", "vedi anche", "senza fonte", "citazione necessaria", "webarchive", "portale", "interprogetto", "controllo di autorit", "collegamenti esterni", "nota disambigua", "tassobox", "p", "s", "f", "nn", "c", "chiarire", "non chiaro", "treccani", "tmp", "infobox", "torna a", "avvisounicode", "dead link", "clear", "div col", "div col end", "references"]
    static let segno = "\u{FFFC}"

    static func leggi(_ grezzo: String) -> Pagina {
        var s = grezzo.replacingOccurrences(of: #"(?s)<!--.*?-->"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?i)<ref[^>]*/>"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?is)<ref[^>]*>.*?</ref>"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?is)<(math|chem|gallery|timeline|code|syntaxhighlight|score)[^>]*>.*?</\1>"#, with: segno, options: .regularExpression)
        var pila: [(tipo: Character, testo: [UInt8])] = [("t", [])], legami: [(String, String)] = []
        let b = Array(s.utf8), n = b.count
        var i = 0
        func due(_ x: UInt8) -> Bool { i + 1 < n && b[i] == x && b[i + 1] == x }
        func inizioRiga() -> Bool { i == 0 || b[i - 1] == 10 }
        while i < n {
            if due(123) { pila.append(("m", [])); i += 2; continue }                       // {{
            if b[i] == 123, i + 1 < n, b[i + 1] == 124, inizioRiga() { pila.append(("b", [])); i += 2; continue }     // {| tabella
            if due(91) { pila.append(("l", [])); i += 2; continue }                        // [[
            if due(125), pila.last?.tipo == "m" { let x = pila.removeLast(); pila[pila.count - 1].testo += modello(String(decoding: x.testo, as: UTF8.self)).utf8; i += 2; continue }
            if b[i] == 124, i + 1 < n, b[i + 1] == 125, pila.last?.tipo == "b" { pila.removeLast(); i += 2; continue }
            if due(93), pila.last?.tipo == "l" {
                let x = pila.removeLast(), r = legame(String(decoding: x.testo, as: UTF8.self))
                pila[pila.count - 1].testo += r.detto.utf8
                if let v = r.voce, !r.detto.isEmpty { legami.append((r.detto, v)) }
                i += 2; continue
            }
            pila[pila.count - 1].testo.append(b[i]); i += 1
        }
        // un segno mai chiuso: quello che viene dopo resta testo, non sparisce mezza pagina
        while pila.count > 1 { let x = pila.removeLast(); if x.tipo != "b" { pila[pila.count - 1].testo += x.testo } }
        s = String(decoding: pila[0].testo, as: UTF8.self)
        for (p, r) in [(#"\[https?://[^\s\]]+ ?([^\]]*)\]"#, "$1"), (#"'{2,5}"#, ""), (#"(?i)<br ?/?>"#, " "), (#"<[^>\n]{1,200}>"#, ""), (#"(?m)^[*#:;]+ *"#, ""), (#"__[A-Z]+__"#, "")] { s = s.replacingOccurrences(of: p, with: r, options: .regularExpression) }
        for (a, z) in [("&nbsp;", " "), ("\u{A0}", " "), ("&ndash;", "–"), ("&mdash;", "—"), ("&minus;", "−"), ("&amp;", "&"), ("&deg;", "°"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\"")] { s = s.replacingOccurrences(of: a, with: z) }
        return Pagina(testo: s, legami: legami.map { (detto: $0.0, voce: $0.1) })
    }
    private static func legame(_ t: String) -> (detto: String, voce: String?) {
        let p = t.split(separator: "|", omittingEmptySubsequences: false).map(String.init), voce = (p.first ?? "").trimmingCharacters(in: .whitespaces)
        // immagini, categorie, altre lingue: niente
        if voce.contains(":"), !voce.hasPrefix(":") { return ("", nil) }
        let v = String(voce.drop { $0 == ":" }.prefix { $0 != "#" })
        return (p.count > 1 ? p[p.count - 1] : voce, v.isEmpty ? nil : v)
    }
    private static func modello(_ t: String) -> String {
        let p = t.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }, nome = (p.first ?? "").lowercased()
        if nome == "lang" || nome == "abbr" || nome == "ill", p.count > 1 { return nome == "lang" ? p[p.count - 1] : p[1] }
        if nome.hasPrefix("formatnum:") { return String((p.first ?? "").dropFirst(10)) }
        // {{M|100|ul=°C}}: valore e unita', quando si leggono
        if nome == "m" || nome == "val" {
            let u = p.first { $0.hasPrefix("ul=") || $0.hasPrefix("u=") }.map { String($0.drop { $0 != "=" }.dropFirst()) }, v = p.dropFirst().filter { !$0.contains("=") }
            if v.count == 1, let x = v.first, !x.isEmpty { return x + (u.map { " " + $0 } ?? "") }
            if v.count == 2, let x = v.first, u == nil, v[1].rangeOfCharacter(from: .letters) != nil { return x + " " + v[1] }
            return segno
        }
        if t.contains("\n") || invisibili.contains(where: { nome == $0 || nome.hasPrefix($0 + " ") || $0.count > 3 && nome.hasPrefix($0) }) { return "" }
        return segno
    }
}

/// Cerca la frase che risponde quando le fonti lette non ce l'hanno.
enum Approfondisci {
    struct Letta: Sendable { var titolo: String, url: String, frasi: [String], legami: [(detto: String, voce: String)] }
    static let massimoRichieste = 4

    private struct Risp: Decodable {
        struct Q: Decodable { let pages: [P]? }
        struct P: Decodable { let title: String; let index: Int?; let revisions: [R]?; let ns: Int? }
        struct R: Decodable { struct S: Decodable { struct M: Decodable { let content: String? }; let main: M }; let slots: S }
        let query: Q?
    }
    /// Pagine intere in una richiesta sola: quelle di una ricerca, o quelle con questi titoli.
    static func pagine(_ cosa: [String: String], lingua: String = "it", rete: ReteFonti) async -> [Letta] {
        guard let d = await Grounding.query(lingua, ["prop": "revisions", "rvprop": "content", "rvslots": "main"].merging(cosa) { _, b in b }, rete: rete),
              let r = try? JSONDecoder().decode(Risp.self, from: d), let p = r.query?.pages else { return [] }
        return p.sorted { ($0.index ?? 0) < ($1.index ?? 0) }.compactMap { x in
            guard x.ns ?? 0 == 0, let w = x.revisions?.first?.slots.main.content, w.count > 200, w.range(of: #"(?i)\{\{\s*disambigua|#(?:redirect|rinvia)"#, options: .regularExpression) == nil else { return nil }
            let t = Wikitesto.leggi(w), via = x.title.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
            let f = Grounding.sentences(Fiducia.pulisci(t.testo).testo).filter { !$0.contains(Wikitesto.segno) }
            return f.isEmpty ? nil : Letta(titolo: x.title, url: "https://\(lingua).wikipedia.org/wiki/" + via, frasi: Array(f.prefix(400)), legami: t.legami)
        }
    }
    static func ricerca(_ parole: String) -> [String: String] { ["generator": "search", "gsrsearch": String(parole.prefix(200)), "gsrlimit": "8"] }

    /// Le parole da cercare, in ordine: soggetto e fenomeno come li dice la domanda, poi il fenomeno col suo nome.
    static func ricerche(_ domanda: String) -> [String] {
        let c = Concetto.di(domanda)
        guard let u = c.last else { return [] }
        let a = c.map(\.parola).joined(separator: " ") + (u.colore ? " colore" : c.count == 1 ? " causa formazione" : "")
        var b = [String]()
        if let n = u.nome, !ScriptParser.fold(n).hasPrefix(ScriptParser.fold(u.parola).prefix(5)) || c.count > 1 { b = c.dropLast().map(\.parola) + [n] + (u.colore ? ["pigmento"] : []) }
        let due = b.isEmpty ? c.map(\.parola).joined(separator: " ") + " perché" : b.joined(separator: " ")
        return a == due ? [a] : [a, due]
    }

    /// Le voci da aprire: quelle collegate dalle frasi che vanno piu' vicino alla risposta.
    static func collegate(_ p: [Letta], _ r: Risposta, gia: Set<String>) -> [String] {
        var punti: [String: Double] = [:]
        for x in p {
            var fatti: [Grounding.Fact] = []
            for (i, s) in x.frasi.enumerated() { fatti.append(.init(title: Grounding.cleanTitle(x.titolo), text: s, article: 0, index: i, url: x.url)) }
            for i in fatti.indices {
                let c = r.copre(fatti[i], prima: Risposta.prima(fatti, i)), v = r.voto(fatti[i], prima: Risposta.prima(fatti, i))
                guard c >= 0.5, v >= 1.3, r.concetti.contains(where: { $0.dentro(ScriptParser.content(fatti[i].text)) }) else { continue }
                var visti: Set<String> = []
                for l in x.legami where l.detto.count >= 4 && fatti[i].text.contains(l.detto) {
                    let voce = l.voce.prefix(1).uppercased() + l.voce.dropFirst()
                    guard !gia.contains(ScriptParser.fold(voce)), voce.first?.isNumber == false, visti.insert(voce).inserted else { continue }
                    punti[voce, default: 0] += v * v * (r.concetti.contains { $0.dentro(ScriptParser.content(voce)) } ? 1.5 : 1)
                }
            }
        }
        return punti.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(6).map(\.key)
    }

    /// Dalle pagine nuove entra solo cio' che serve: tutto se la voce e' quella del soggetto, se no le frasi che rispondono con quelle accanto.
    static func utili(_ p: [Letta], _ r: Risposta, da base: Int) -> [Grounding.Fact] {
        var out: [Grounding.Fact] = [], n = base
        let da = Provenienza(sito: "Wikipedia", host: "it.wikipedia.org", tipo: .enciclopedia, punti: 78, lingua: "it", libera: true)
        for x in p {
            let f = x.frasi.enumerated().map { Grounding.Fact(title: Grounding.cleanTitle(x.titolo), text: $1, article: n, index: $0, url: x.url, da: da) }
            guard !SceltaFatti.opere(f).contains(n) else { continue }
            var tieni: Set<Int> = []
            for m in r.migliori(f).prefix(3) { tieni.formUnion((max(0, m.i - 1)...min(f.count - 1, m.i + 2))) }
            guard !tieni.isEmpty else { continue }
            out += tieni.sorted().map { f[$0] }; n += 1
        }
        return out
    }

    /// Le frasi in piu'. Ci si ferma appena una risponde.
    static func cerca(_ domanda: String, libreria: [Grounding.Fact], rete: ReteFonti = .shared) async -> [Grounding.Fact] {
        let r = Risposta(domanda)
        guard !r.concetti.isEmpty else { return [] }
        var lette: [Letta] = [], richieste = 0
        let base = (libreria.map(\.article).max() ?? -1) + 1
        func trovata() -> Bool { !r.migliori(utili(lette, r, da: base)).isEmpty }
        func aggiungi(_ cosa: [String: String]) async {
            guard richieste < massimoRichieste, !Task.isCancelled else { return }
            richieste += 1
            for x in await pagine(cosa, rete: rete) where !lette.contains(where: { $0.titolo == x.titolo }) { lette.append(x) }
        }
        for q in ricerche(domanda) {
            await aggiungi(ricerca(q))
            if trovata() { break }
            let gia = Set((lette.map(\.titolo) + libreria.map(\.title)).map(ScriptParser.fold))
            // la voce del fenomeno e quelle a cui rimandano le frasi piu' vicine
            let c = collegate(lette, r, gia: gia) + [r.concetti.last?.nome].compactMap { $0 }.map { $0.prefix(1).uppercased() + $0.dropFirst() }.filter { !gia.contains(ScriptParser.fold($0)) }
            if !c.isEmpty { await aggiungi(["titles": c.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: "|"), "redirects": "1"]) }
            if trovata() { break }
        }
        return utili(lette, r, da: base)
    }
}
