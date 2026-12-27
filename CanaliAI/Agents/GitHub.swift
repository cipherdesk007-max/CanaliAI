import Foundation

// GITHUB come fonte: progetti pubblici da leggere, non da eseguire. API pubblica senza chiave, coi suoi limiti (60 letture l'ora, 10 ricerche al minuto):
// le risposte restano un giorno sul telefono, e quando GitHub dice basta ci si ferma (ReteFonti). Mai chiavi, accessi, issue, codice eseguito.
// Prove in tools/prove/sapere.
enum GitHub {
    struct Progetto: Codable, Hashable, Sendable {
        var nome: String            // "chi/che-cosa"
        var descrizione = "", licenza: String? = nil, stelle = 0, lingua = "", aggiornato = "", argomenti: [String] = []
        var url: URL { URL(string: "https://github.com/\(nome)")! }
        /// La licenza permette di riusare i file, dicendo da dove vengono. Senza licenza valgono tutti i diritti riservati.
        var libera: Bool { licenza.map { GitHub.libere.contains($0) } ?? false }
        var riga: String { "**\(nome)**\(lingua.isEmpty ? "" : " · \(lingua)") · \(stelle) stelle · \(licenza ?? "senza licenza: si puo' solo leggere")\n\(descrizione.prefix(160))" }
    }
    struct File: Hashable, Sendable { var via: String; var peso: Int }
    enum No: Error, Equatable {
        case finito        // limite raggiunto o porta chiusa: si passa dalla pagina o da un'altra fonte
        case nonCe, senzaRete
        var testo: String { switch self { case .finito: "GitHub per adesso ha detto basta: riprova fra un'ora"; case .nonCe: "su GitHub non c'e'"; case .senzaRete: "GitHub non risponde" } }
    }
    typealias Prendi = @Sendable (URL) async -> Result<Data, No>

    static let libere: Set<String> = ["MIT", "MIT-0", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause", "0BSD", "ISC", "CC0-1.0", "CC-BY-4.0", "CC-BY-3.0", "CC-BY-SA-4.0", "Unlicense", "Zlib", "OFL-1.1"]

    static let rete: Prendi = { u in
        switch await ReteFonti.shared.prendi(u, modo: .api, durata: 86_400) {
        case .success(let r): return .success(r.dati)
        case .failure(let m):
            switch m { case .limite, .bloccato, .robots: return .failure(.finito); case .offline: return .failure(.senzaRete); default: return .failure(.nonCe) }
        }
    }

    // MARK: indirizzi

    private static func sano(_ s: String) -> Bool { s.range(of: #"^[A-Za-z0-9._-]{1,100}$"#, options: .regularExpression) != nil && s != "." && s != ".." }
    /// Un progetto (e magari un suo file) da un link. Pagine di accesso, impostazioni, issue e simili: nil.
    static func leggi(_ u: URL) -> (nome: String, file: String?)? {
        guard ["github.com", "www.github.com"].contains(u.host?.lowercased() ?? "") else { return nil }
        let p = u.path.split(separator: "/").map(String.init)
        guard p.count >= 2, sano(p[0]), sano(p[1]), !["settings", "login", "orgs", "topics", "search", "marketplace", "sponsors", "features", "about", "explore", "users", "collections", "trending", "notifications", "apps"].contains(p[0].lowercased()) else { return nil }
        let nome = p[0] + "/" + (p[1].hasSuffix(".git") ? String(p[1].dropLast(4)) : p[1])
        if p.count == 2 { return (nome, nil) }
        if p[2] == "blob", p.count > 4 { return (nome, p[4...].joined(separator: "/")) }
        return p[2] == "tree" ? (nome, nil) : nil
    }
    private static func q(_ s: String) -> String { var ok = CharacterSet.alphanumerics; ok.insert(charactersIn: "-._~"); return s.addingPercentEncoding(withAllowedCharacters: ok) ?? "" }
    static func ricerca(_ parole: String) -> URL { URL(string: "https://api.github.com/search/repositories?per_page=10&q=\(q(String(parole.prefix(120))))")! }
    /// La stessa ricerca nel browser visibile, quando l'API ha finito.
    static func paginaRicerca(_ parole: String) -> URL { URL(string: "https://github.com/search?type=repositories&q=\(q(String(parole.prefix(120))))")! }

    // MARK: leggere

    private struct R: Decodable {
        struct L: Decodable { let spdx_id: String? }
        let full_name: String, description: String?, license: L?, stargazers_count: Int?, language: String?, pushed_at: String?, topics: [String]?, archived: Bool?
        var p: Progetto { .init(nome: full_name, descrizione: Fiducia.eOrdine(description ?? "") ? "" : description ?? "", licenza: license?.spdx_id.flatMap { $0 == "NOASSERTION" ? nil : $0 },
                                stelle: stargazers_count ?? 0, lingua: language ?? "", aggiornato: String((pushed_at ?? "").prefix(10)), argomenti: topics ?? []) }
    }
    static func cerca(_ parole: String, prendi: Prendi = rete) async -> Result<[Progetto], No> {
        struct T: Decodable { let items: [R] }
        switch await prendi(ricerca(parole)) {
        case .failure(let n): return .failure(n)
        case .success(let d):
            guard let t = try? JSONDecoder().decode(T.self, from: d) else { return .failure(.nonCe) }
            return .success(t.items.filter { $0.archived != true || ($0.stargazers_count ?? 0) > 50 }.map(\.p))
        }
    }
    static func progetto(_ nome: String, prendi: Prendi = rete) async -> Result<Progetto, No> {
        guard let u = URL(string: "https://api.github.com/repos/\(nome)") else { return .failure(.nonCe) }
        return await prendi(u).flatMap { d in (try? JSONDecoder().decode(R.self, from: d)).map { .success($0.p) } ?? .failure(.nonCe) }
    }
    /// Il README, solo le parole: via codice, immagini, tabelle, distintivi e frasi che danno ordini a chi legge.
    static func readme(_ nome: String, prendi: Prendi = rete) async -> String? {
        struct C: Decodable { let content: String?; let encoding: String? }
        guard let u = URL(string: "https://api.github.com/repos/\(nome)/readme"), case .success(let d) = await prendi(u), let c = try? JSONDecoder().decode(C.self, from: d),
              let b = c.content, let x = Data(base64Encoded: b, options: .ignoreUnknownCharacters) else { return nil }
        let t = parole(String(decoding: x.prefix(120_000), as: UTF8.self))
        return t.count > 60 ? t : nil
    }
    static func parole(_ md: String) -> String {
        var s = md.replacingOccurrences(of: "\r", with: "")
        for (a, b) in [(#"(?s)```.*?(?:```|$)"#, "\n"), (#"(?s)<!--.*?-->"#, " "), (#"(?s)<(script|style|table)\b.*?</\1>"#, " "), (#"!\[[^\]]*\]\([^)]*\)"#, " "), (#"!\[[^\]]*\]\[[^\]]*\]"#, " "), (#"\[([^\]]*)\]\([^)]*\)"#, "$1"),
                       (#"\[([^\]]+)\]\[[^\]]*\]"#, "$1"), (#"(?m)^\s*\[[^\]]+\]:.*$"#, ""), (#"<[^>]+>"#, " "), (#"(?m)^\s*\|.*$"#, ""), (#"(?m)^ {4,}\S.*$"#, ""), (#"https?://\S+"#, " "), (#"[`*_]{1,3}"#, "")] {
            s = s.replacingOccurrences(of: a, with: b, options: .regularExpression)
        }
        let r = LinkReader.entities(s).components(separatedBy: "\n").map { $0.replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
        let buone = r.filter { x in !x.isEmpty && (x.hasPrefix("#") || x.split(separator: " ").count >= 3) && !Fiducia.eOrdine(x) }
        return String(Fiducia.pulisci(buone.joined(separator: "\n")).testo.prefix(12_000))
    }
    /// L'elenco dei file, col loro peso.
    static func files(_ nome: String, prendi: Prendi = rete) async -> [File] {
        struct T: Decodable { struct V: Decodable { let path: String; let type: String; let size: Int? }; let tree: [V] }
        guard let u = URL(string: "https://api.github.com/repos/\(nome)/git/trees/HEAD?recursive=1"), case .success(let d) = await prendi(u) else { return [] }
        return ((try? JSONDecoder().decode(T.self, from: d))?.tree ?? []).filter { $0.type == "blob" }.map { File(via: $0.path, peso: $0.size ?? 0) }
    }
    static let testi: Set<String> = ["md", "txt", "csv", "tsv", "json", "geojson", "yml", "yaml", "svg", "py", "js", "ts", "swift", "c", "h", "cpp", "rs", "go", "java", "rb", "tex", "obj"]
    static func indirizzo(_ nome: String, _ via: String) -> URL? {
        guard testi.contains((via as NSString).pathExtension.lowercased()), !via.contains("..") else { return nil }
        return URL(string: "https://raw.githubusercontent.com/\(nome)/HEAD/" + via.split(separator: "/").map { q(String($0)) }.joined(separator: "/"))
    }
    /// Un solo file di testo o di dati, fino a 400 KB. Un file che contiene quella che sembra una chiave non si legge.
    static func file(_ nome: String, _ via: String, prendi: Prendi = rete) async -> String? {
        guard let u = indirizzo(nome, via), case .success(let d) = await prendi(u), d.count <= 400_000, let t = String(data: d, encoding: .utf8) else { return nil }
        return t.range(of: #"AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{30}|-----BEGIN [A-Z ]*PRIVATE KEY"#, options: .regularExpression) == nil ? t : nil
    }

    // MARK: scegliere

    /// Prima quello che c'entra (parole nel nome, nella descrizione, negli argomenti), poi quello piu' usato. `daUsare`: servono i file, quindi solo licenze libere.
    static func ordina(_ p: [Progetto], per parole: String, daUsare: Bool = false) -> [Progetto] {
        let k = ScriptParser.content(parole)
        func n(_ x: Progetto) -> Double {
            let w = ScriptParser.words(x.nome.replacingOccurrences(of: #"[/_.-]"#, with: " ", options: .regularExpression) + " " + x.descrizione + " " + x.argomenti.joined(separator: " "))
            let c = Double(k.filter { q in w.contains { ScriptParser.sameWord($0, q) || q.count >= 4 && $0.contains(q) } }.count) / Double(max(1, k.count))
            return c * 6 + log10(Double(x.stelle + 1)) + (x.libera ? 1 : 0)
        }
        return p.filter { !daUsare || $0.libera }.map { ($0, n($0)) }.filter { $0.1 >= 2 }.sorted { $0.1 > $1.1 }.map(\.0)
    }
    /// I file che servono per un compito, i piu' piccoli e vicini alle parole per primi.
    static func adatti(_ f: [File], uso: StrumentoWeb.Uso, parole: String) -> [File] {
        let est: Set<String> = switch uso { case .icone, .immagini: ["svg"]; case .dati: ["csv", "json", "geojson", "tsv"]; case .modelli: ["obj"]; default: ["md", "txt"] }
        let k = ScriptParser.content(parole)
        func voto(_ x: File) -> Int { let n = ScriptParser.fold((x.via as NSString).lastPathComponent); return k.filter { n.contains($0) || $0.count > 4 && n.contains($0.dropLast()) }.count }
        let b = f.filter { est.contains(($0.via as NSString).pathExtension.lowercased()) && (40...400_000).contains($0.peso) && $0.via.range(of: #"(?i)(?:^|/)(?:package(?:-lock)?|tsconfig|manifest|composer|\.[^/]+)(?:\.json)?$|node_modules|(?:^|/)tests?/"#, options: .regularExpression) == nil }
        return b.map { ($0, voto($0)) }.filter { $0.1 > 0 || uso == .dati }.sorted { ($0.1, -$0.0.peso) > ($1.1, -$1.0.peso) }.map(\.0)
    }

    /// Un link a un progetto o a un suo file, letto come una pagina. nil = non e' GitHub, o GitHub non risponde.
    static func pagina(_ u: URL, prendi: Prendi = rete) async -> LinkReader.Page? {
        guard let (nome, via) = leggi(u) else { return nil }
        if let via {
            guard let t = await file(nome, via, prendi: prendi) else { return nil }
            return .init(url: u, title: "\((via as NSString).lastPathComponent) di \(nome)", text: String(t.prefix(12_000)), isVideo: false)
        }
        guard case .success(let p) = await progetto(nome, prendi: prendi) else { return nil }
        let r = await readme(nome, prendi: prendi) ?? ""
        return .init(url: p.url, title: nome.split(separator: "/").last.map(String.init) ?? nome, text: "Progetto \(nome) su GitHub. \(p.descrizione)\(p.descrizione.hasSuffix(".") || p.descrizione.isEmpty ? "" : ".") Linguaggio: \(p.lingua.isEmpty ? "non detto" : p.lingua). Licenza: \(p.licenza ?? "non dichiarata").\n\(r)", isVideo: false)
    }
    /// L'idea per il laboratorio: le parole del README, mai il codice. Il programmino se lo scrive lui e lo prova nella pagina chiusa.
    static func idea(_ parole: String, prendi: Prendi = rete) async -> (testo: String, progetto: Progetto)? {
        guard case .success(let p) = await cerca(parole, prendi: prendi), let x = ordina(p, per: parole).first, let r = await readme(x.nome, prendi: prendi) else { return nil }
        let k = ScriptParser.content(parole)
        let frasi = r.components(separatedBy: "\n").flatMap { ScriptParser.splitSentences($0) }.filter { f in f.count < 300 && k.contains { q in ScriptParser.words(f).contains { ScriptParser.sameWord($0, q) } } }
        let t = ([x.descrizione] + frasi).filter { !$0.isEmpty }.joined(separator: " ")
        return t.count < 20 ? nil : (String(t.prefix(700)), x)
    }
}

/// Quello che la persona chiede di GitHub.
enum ComandoGitHub: Equatable {
    case cerca(String)
    case trova(StrumentoWeb.Uso, String)        // un file da usare: icone, dati, modelli
    case spiega(URL)

    static func leggi(_ testo: String) -> ComandoGitHub? {
        let o = testo.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " \n.!?"))
        let l = LinkReader.links(in: o), t = ScriptParser.fold(o)
        if l.count == 1, GitHub.leggi(l[0]) != nil {
            let resto = t.replacingOccurrences(of: #"(?:https?://|www\.)\S+"#, with: " ", options: .regularExpression)
            // un video sul progetto lo fa la strada dei link: qui si spiega e basta
            if resto.range(of: #"\b(?:video|short|shorts|storia|copione)\b"#, options: .regularExpression) != nil { return nil }
            return resto.split(separator: " ").count <= 1 || resto.range(of: #"\b(?:spiega\w*|cos[a']|che|leggi\w*|guarda\w*|studia\w*|riassum\w*|serve|fa|funziona)\b"#, options: .regularExpression) != nil ? .spiega(l[0]) : nil
        }
        guard l.isEmpty, t.contains("github"), o.count < 200, t.range(of: #"\b(?:non|video|short|storia|accedi|collega|carica|pubblica|password|token)\b"#, options: .regularExpression) == nil,
              t.range(of: #"\b(?:cerc\w+|trov\w+|guard\w+|ved\w+|c'e'?|ci sono|esist\w+|mostra\w*|dammi)\b"#, options: .regularExpression) != nil else { return nil }
        var r = o
        for p in [#"\b(?:su|da|in|dentro)(?: |-)?(?:git ?hub)\b|\bgithub\b"#, #"^\s*(?:per favore |puoi |mi )*(?:cerca(?:mi|re)?|trova(?:mi|re)?|guarda(?:re)?|vedi|vedere|c'e'?|ci sono|esiste|esistono|mostra(?:mi)?|dammi)\b"#, #"^\s*(?:se (?:c'e'?|ci sono|esiste|esistono)\b)?\s*(?:un |uno |dei |degli |delle |qualche |altri |vari |il |i )*(?:progett[oi]|repository|repo|codice|programm[ai])?\s*(?:open source|pubblic[oi]|gratis)?\s*(?:che (?:parl\w+ di|serv\w+ (?:per|a)|fa(?:nno)?|mostr\w+|spieg\w+)|per|su|sul|sulla|sui|sugli|sulle|di|del|dei|delle)?\s+"#] {
            r = r.replacingOccurrences(of: p, with: " ", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: CharacterSet(charactersIn: " .,:;"))
            if !r.hasPrefix(" ") { r = " " + r }
        }
        r = r.trimmingCharacters(in: .whitespaces)
        guard !ScriptParser.content(r).isEmpty else { return nil }
        // "delle icone di un razzo": si cercano file, non progetti
        if let m = r.range(of: #"^(?:icon[ae]|dat[io]|statistiche|modell[oi](?: 3d)?)\b(?: (?:liber[aeio]|gratis))?(?: (?:di|del|dello|della|dei|degli|delle|su|sul|sulla|sui|sugli|sulle|per)(?![a-z]))*(?: (?:i|gli|le|la|il|lo|un|uno|una)(?= ))?"#, options: [.regularExpression, .caseInsensitive]), let u = StrumentoWeb.Uso.leggi(String(r[m]) + " 3d".prefix(r[m].lowercased().hasPrefix("modell") ? 3 : 0)), [.icone, .dati, .modelli].contains(u) {
            let x = r[m.upperBound...].trimmingCharacters(in: .whitespaces)
            if !ScriptParser.content(x).isEmpty { return .trova(u, x) }
        }
        return .cerca(r)
    }
}
