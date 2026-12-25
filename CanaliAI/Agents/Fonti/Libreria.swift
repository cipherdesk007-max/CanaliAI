import Foundation

/// Quanto possono occupare in tutto le fonti sul telefono: un solo tetto, diviso tra i fatti ricordati e le copie delle pagine.
enum SpazioFonti {
    static let tetto = 20_000_000
    static let fatti = 2_000_000
    static let pagine = tetto - fatti
}

/// Fatti gia' controllati, tenuti sul telefono: servono quando non c'e' internet. Un file solo, piccolo, che si pulisce da solo.
final class Libreria: @unchecked Sendable {
    struct Voce: Codable, Hashable {
        var tema: String
        var titolo: String
        var testo: String
        var url: String
        var da: Provenienza
        var salvato: Date
        var scade: Date
    }
    static let shared = Libreria(FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("fatti.json"),
                                 iniziale: Bundle.main.url(forResource: "fatti-iniziali", withExtension: "json") ?? Bundle.main.url(forResource: "fatti-iniziali", withExtension: "json", subdirectory: "Rules"))
    static let massimo = 1500, tettoByte = SpazioFonti.fatti

    private let file: URL
    private var voci: [Voce] = []
    private let serratura = NSLock()

    /// `iniziale`: pochi fatti gia' dentro l'app, per il primo giorno senza rete.
    init(_ file: URL, iniziale: URL? = nil) {
        self.file = file
        if let v = Self.leggi(file) { voci = v } else if let i = iniziale, let v = Self.leggi(i) { voci = v }
    }
    static let lettore: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()
    static let scrittore: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; return e }()
    private static func leggi(_ u: URL) -> [Voce]? { (try? Data(contentsOf: u)).flatMap { try? lettore.decode([Voce].self, from: $0) } }

    /// Si ricordano solo i fatti confermati o di un'enciclopedia, mai le voci. Le notizie scadono presto.
    func ricorda(_ fatti: [Grounding.Fact], tema: String, adesso: Date = Date()) {
        let notizie = Fiducia.eAttuale(tema, adesso: adesso)
        let nuove = fatti.compactMap { f -> Voce? in
            guard let p = f.da, p.stato != .voce, p.stato == .confermato || p.tipo == .enciclopedia || p.tipo == .ufficiale else { return nil }
            let giorni = notizie || p.tipo == .notizie ? 45.0 : 730
            return Voce(tema: tema, titolo: f.title, testo: f.text, url: f.url, da: p, salvato: adesso, scade: adesso.addingTimeInterval(giorni * 86_400))
        }.prefix(24)
        guard !nuove.isEmpty else { return }
        serratura.lock(); defer { serratura.unlock() }
        let gia = Set(nuove.map(\.testo))
        voci.removeAll { gia.contains($0.testo) || $0.scade < adesso }
        voci += nuove
        if voci.count > Self.massimo { voci.removeFirst(voci.count - Self.massimo) }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard var d = try? Self.scrittore.encode(voci) else { return }
        while d.count > Self.tettoByte, voci.count > 1 {   // via i fatti piu' vecchi
            voci.removeFirst(max(1, voci.count / 10))
            guard let e = try? Self.scrittore.encode(voci) else { return }
            d = e
        }
        try? d.write(to: file, options: .atomic)
    }

    func cerca(_ tema: String, adesso: Date = Date()) -> [Grounding.Fact] {
        serratura.lock(); defer { serratura.unlock() }
        let chiavi = Grounding.keywords(tema)
        var articoli: [String: Int] = [:], conta: [Int: Int] = [:]
        // parole di tutti i fatti di un tema: "il polpo ha tre cuori" ritrova il tema "Il polpo"
        var perTema: [String: Set<String>] = [:]
        for v in voci where v.scade > adesso { perTema[v.tema, default: []].formUnion(ScriptParser.content(v.testo + " " + v.tema + " " + v.titolo)) }
        func quante(_ w: some Collection<String>) -> Int { chiavi.filter { k in w.contains { ScriptParser.sameWord(k, $0) } }.count }
        let buoni = Set(perTema.filter { quante($0.value) * 3 >= chiavi.count * 2 }.keys)
        return voci.filter { v in
            guard v.scade > adesso, Pertinenza.numeroGiusto(v.titolo + " " + v.tema + " " + v.testo, tema: tema) else { return false }
            return buoni.contains(v.tema) && quante(ScriptParser.content(v.tema + " " + v.titolo)) > 0
        }.map { v in
            let a = articoli[v.url] ?? articoli.count
            articoli[v.url] = a; conta[a, default: -1] += 1
            return Grounding.Fact(title: v.titolo, text: v.testo, article: a, index: conta[a]!, url: v.url, da: v.da, pertinente: true)
        }
    }

    /// Argomenti con abbastanza fatti per un video, dal piu' nuovo: si propongono quando manca la rete.
    func argomenti(escludi: [String] = [], adesso: Date = Date()) -> [String] {
        serratura.lock(); defer { serratura.unlock() }
        var n: [String: Int] = [:], ordine: [String] = []
        for v in voci.reversed() where v.scade > adesso { if n[v.tema] == nil { ordine.append(v.tema) }; n[v.tema, default: 0] += 1 }
        return ordine.filter { t in n[t]! >= Grounding.minFacts && !escludi.contains { ScriptParser.similar($0, t) } }
    }
    func svuota() {
        serratura.lock(); defer { serratura.unlock() }
        voci = []; try? FileManager.default.removeItem(at: file)
    }
}

/// Una pagina parla davvero dell'argomento, e del capitolo giusto della serie ("GTA 6" non e' "GTA V")?
enum Pertinenza {
    private static let romani = ["i", "ii", "iii", "iv", "v", "vi", "vii", "viii", "ix", "x", "xi", "xii", "xiii", "xiv", "xv", "xvi", "xvii", "xviii", "xix", "xx"]
    private static func numero(_ w: String) -> Int? {
        if let n = Int(w), (1...20).contains(n) { return n }
        return w == "i" || w == "x" ? nil : romani.firstIndex(of: w).map { $0 + 1 }
    }
    /// ("gta", 6) da "Uscita di GTA 6".
    static func serie(_ tema: String) -> (nome: String, n: Int)? {
        let w = ScriptParser.words(tema)
        for i in w.indices.dropFirst() where w[i - 1].count >= 2 && w[i - 1].first!.isLetter && !ScriptParser.stopWords.contains(w[i - 1]) {
            if let n = numero(w[i]), i + 1 == w.count || !["anni", "cose", "modi", "motivi", "cuori", "volte", "giorni", "milioni", "euro", "metri", "km"].contains(w[i + 1]) { return (w[i - 1], n) }
        }
        return nil
    }
    private static func compare(_ n: Int, _ w: [String]) -> Bool { w.contains { numero($0) == n } }

    static func numeroGiusto(_ testo: String, tema: String) -> Bool {
        guard let s = serie(tema) else { return true }
        return compare(s.n, ScriptParser.words(testo))
    }
    /// La frase parla solo di un altro capitolo della serie ("GTA V ha venduto...").
    static func altroCapitolo(_ frase: String, tema: String) -> Bool {
        guard let s = serie(tema) else { return false }
        let w = ScriptParser.words(frase)
        var altro = false
        for i in w.indices.dropFirst() where w[i - 1] == s.nome || w[i - 1] == "auto" || w[i - 1] == "capitolo" {
            if let n = numero(w[i]) { if n == s.n { return false }; altro = true }
        }
        return altro
    }
    /// "gta" e' la sigla di "Grand Theft Auto VI".
    private static func sigla(_ k: String, _ titolo: String) -> Bool {
        let p = ScriptParser.words(titolo)
        guard k.count >= 2, k.count <= p.count else { return false }
        return (0...(p.count - k.count)).contains { i in String(p[i..<(i + k.count)].compactMap(\.first)) == k }
    }
    /// Quante parole dell'argomento ci sono; `titolo`: la pagina e' proprio su quello.
    static func pagina(_ a: Articolo, tema: String) -> (si: Bool, titolo: Bool) {
        let chiavi = Grounding.keywords(tema).filter { !$0.allSatisfy(\.isNumber) }
        guard !chiavi.isEmpty else { return (true, false) }
        let testa = a.titolo + " " + a.testo.prefix(3000)
        guard numeroGiusto(testa, tema: tema) else { return (false, false) }
        let t = ScriptParser.content(a.titolo), c = ScriptParser.content(String(testa))
        func n(_ w: [String]) -> Int { chiavi.filter { k in w.contains { ScriptParser.sameWord(k, $0) } || sigla(k, a.titolo) }.count }
        return (n(c) * 2 >= chiavi.count, n(t) * 2 >= chiavi.count)
    }
}
