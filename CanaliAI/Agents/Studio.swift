import Foundation

// La stanza di lavoro dell'AI: Documents/Studio. Solo logica e file (prove in tools/prove/consegna).
//   Studio/Video/<titolo> <8 lettere>/     testo.txt, fatti.txt, scene.json, dove.txt, fotogrammi/   una cartella per video
//   Studio/Libreria/<tipo>/ + libreria.json   roba comune: ogni file ha origine e licenza, se no non entra
// Il video finito, la copertina e la voce restano dove sono sempre stati (una copia sola): dove.txt dice dove.
// AGGANCI: abilita' (v3-impara) e programmini (v3-laboratorio) si registrano con `registra`; chi cerca un'immagine o un modello chiama `trova` PRIMA della rete.

struct Studio {
    enum Tipo: String, Codable, CaseIterable, Identifiable {
        case modello3D, suono, foto, abilita, programmino
        var id: String { rawValue }
        var nome: String { switch self { case .modello3D: "Modelli 3D"; case .suono: "Suoni"; case .foto: "Foto libere"; case .abilita: "Abilita'"; case .programmino: "Programmini" } }
        var estensioni: Set<String> { switch self { case .modello3D: ["glb"]; case .suono: ["wav", "m4a", "mp3", "caf"]; case .foto: ["jpg", "jpeg", "png", "webp", "heic"]; case .abilita: ["json", "txt", "md"]; case .programmino: ["js"] } }
    }

    struct Voce: Codable, Hashable, Identifiable {
        var id = UUID()
        var tipo: Tipo
        var nome: String
        /// Dentro Libreria ("foto/luna.jpg"); nil = sta altrove (un'abilita' nel suo archivio).
        var file: String? = nil
        /// Percorso da Documents, se il file sta gia' in un altro posto dell'app (le tue foto in Esempi).
        var altrove: String? = nil
        /// Indirizzo della pagina, "app" (fatto da noi) o "utente" (dato da te).
        var origine: String
        var licenza: String
        var autore: String? = nil
        var parole: [String] = []
        var data = Date()
        var byte: Int64 = 0
        var usi = 0

        var credito: String { (origine.hasPrefix("http") ? URL(string: origine)?.host ?? origine : origine == "utente" ? "file tuo" : "fatto dall'app") + (autore.map { ", \($0)" } ?? "") + " · " + licenza }
    }

    /// Una voce scritta da una versione che non conosciamo non fa perdere le altre.
    private struct Forse: Decodable { let valore: Voce?; init(from d: Decoder) throws { valore = try? Voce(from: d) } }
    /// Quanti oggetti 3D ha gia' l'app (li dice AppStore all'avvio).
    nonisolated(unsafe) static var modelliDiSerie = 0
    static let tettoLibreria: Int64 = 400_000_000
    let radice: URL
    private(set) var voci: [Voce] = []
    /// L'elenco c'era ma non si leggeva: non si riscrive sopra.
    private(set) var rotto = false
    private var fm: FileManager { .default }

    init(_ radice: URL) {
        self.radice = radice
        if let d = try? Data(contentsOf: elenco) {
            if let v = try? JSONDecoder().decode([Forse].self, from: d) { voci = v.compactMap(\.valore) } else { rotto = true }
        }
    }
    static var vivo: Studio { Studio(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Studio", isDirectory: true)) }

    var libreria: URL { radice.appendingPathComponent("Libreria", isDirectory: true) }
    var video: URL { radice.appendingPathComponent("Video", isDirectory: true) }
    private var elenco: URL { libreria.appendingPathComponent("libreria.json") }
    func file(_ v: Voce) -> URL? {
        if let a = v.altrove { return a.hasPrefix("/") || a.split(separator: "/").contains("..") ? nil : radice.deletingLastPathComponent().appendingPathComponent(a) }
        guard let f = v.file, !f.split(separator: "/").contains(".."), !f.hasPrefix("/") else { return nil }
        return libreria.appendingPathComponent(f)
    }

    // MARK: libreria

    /// Si puo' usare in un video pubblicato, anche a pagamento? Solo licenze note; "non commerciale", "niente modifiche" e quello che non si capisce restano fuori.
    @inline(never) static func libera(_ licenza: String) -> Bool {
        let l = " " + licenza.lowercased().folding(options: .diacriticInsensitive, locale: nil).split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") + " "
        if [" nc ", " nd ", "noncommercial", "non commercial", "noderiv", "no deriv", "tutti i diritti", "all rights", "editorial", " no ", " non "].contains(where: l.contains) { return false }
        return [" cc0 ", " cc by ", " cc by sa ", "pubblico dominio", "public domain", "dominio pubblico", " mit ", " bsd ", " apache ", " ofl ", " nostra ", " tua "].contains(where: l.contains)
    }

    @inline(never) private static func perche(_ v: Voce) -> String? {
        if v.nome.trimmingCharacters(in: .whitespaces).isEmpty { return "manca il nome" }
        let u = URL(string: v.origine)
        guard v.origine == "app" || v.origine == "utente" || (["http", "https"].contains(u?.scheme ?? "") && u?.host?.contains(".") == true) else { return "origine non scritta" }
        if !libera(v.licenza) { return "licenza non libera o non chiara (\(v.licenza.isEmpty ? "manca" : v.licenza))" }
        // chi lo chiede nella licenza va nominato
        if v.licenza.lowercased().contains("by"), v.origine.hasPrefix("http"), (v.autore ?? "").trimmingCharacters(in: .whitespaces).isEmpty { return "questa licenza chiede il nome dell'autore, e manca" }
        return nil
    }

    /// Mette un file nella libreria. nil = messo; altrimenti perche' no.
    // Senza ottimizzazione: Xcode 26 ci restava dentro all'infinito a copiare qui le funzioni chiamate. Si usa di rado, la velocita' non conta.
    @_optimize(none) mutating func aggiungi(_ d: Data, _ v: Voce) -> String? {
        if let p = Self.perche(v) { return p }
        let est = ((v.file ?? "") as NSString).pathExtension.lowercased()
        guard v.tipo.estensioni.contains(est) else { return "tipo di file non permesso" }
        if [.foto, .suono, .modello3D].contains(v.tipo), !Self.contenuto(d, est) { return "il contenuto non e' quello che dice il nome" }
        guard !d.isEmpty, Int64(d.count) + voci.reduce(0, { $0 + $1.byte }) <= Self.tettoLibreria else { return "la libreria e' piena: togli qualcosa in Studio" }
        var n = v
        n.file = "\(v.tipo.rawValue)/\(Self.corto(v.nome))-\(v.id.uuidString.prefix(6)).\(est)"
        n.byte = Int64(d.count)
        do {
            guard let u = file(n) else { return "nome non valido" }
            try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try d.write(to: u, options: .atomic)
        } catch { return "non c'e' spazio" }
        return registra(n)
    }
    /// Segna qualcosa che vive altrove (abilita', programmino) o il file appena scritto. Stesso tipo e nome = si aggiorna.
    @inline(never) @discardableResult mutating func registra(_ v: Voce) -> String? {
        if let p = Self.perche(v) { return p }
        guard !rotto else { return "l'elenco della libreria non si legge" }
        if let i = voci.firstIndex(where: { $0.tipo == v.tipo && $0.nome.lowercased() == v.nome.lowercased() }) {
            if voci[i].file != v.file, voci[i].altrove == nil, let u = file(voci[i]) { try? fm.removeItem(at: u) }
            var n = v; n.usi = voci[i].usi; voci[i] = n
        } else { voci.append(v) }
        return salva() ? nil : "non c'e' spazio"
    }
    mutating func togli(_ id: UUID) {
        guard let i = voci.firstIndex(where: { $0.id == id }) else { return }
        if voci[i].altrove == nil, let u = file(voci[i]) { try? fm.removeItem(at: u) }      // le tue foto in Esempi restano
        voci.remove(at: i)
        _ = salva()
    }
    mutating func usata(_ id: UUID) { if let i = voci.firstIndex(where: { $0.id == id }) { voci[i].usi += 1; _ = salva() } }
    private func salva() -> Bool {
        try? fm.createDirectory(at: libreria, withIntermediateDirectories: true)
        guard let d = try? JSONEncoder().encode(voci) else { return false }
        return (try? d.write(to: elenco, options: .atomic)) != nil
    }

    // MARK: cercare: prima qui, poi in rete, poi si crea

    enum Dove: Equatable { case qui(UUID), rete([String]), crea }
    /// Dove si cercano le cose che mancano, in ordine: solo raccolte con licenza scritta accanto a ogni file.
    static let fonti: [Tipo: [String]] = [
        .foto: ["commons.wikimedia.org", "images.nasa.gov", "www.metmuseum.org", "openverse.org"],
        .modello3D: ["polyhaven.com", "nasa3d.arc.nasa.gov", "3d.si.edu"],
        .suono: ["commons.wikimedia.org"],
    ]
    private static let vuote: Set<String> = ["della", "delle", "degli", "dello", "del", "con", "per", "una", "uno", "gli", "che", "dei", "nel"]
    static func radici(_ s: String) -> Set<String> {
        var r = Set<String>()
        for w in s.lowercased().folding(options: .diacriticInsensitive, locale: nil).split(whereSeparator: { !$0.isLetter && !$0.isNumber }) where w.count > 2 && !vuote.contains(String(w)) { r.insert(String(w.prefix(5))) }
        return r
    }
    func cerca(_ cosa: String, _ tipo: Tipo? = nil) -> [Voce] {
        let c = Self.radici(cosa)
        guard !c.isEmpty else { return [] }
        var trovate: [(voce: Voce, quanto: Double)] = []
        for v in voci where tipo == nil || v.tipo == tipo {
            let sue = Self.radici(v.nome + " " + v.parole.joined(separator: " "))
            let quanto = Double(c.intersection(sue).count) / Double(c.count)
            // tutte le parole che contano, o quasi: "gatto nero" non e' "cielo nero"
            if quanto >= 0.67 { trovate.append((v, quanto)) }
        }
        return trovate.sorted { $0.quanto != $1.quanto ? $0.quanto > $1.quanto : $0.voce.usi > $1.voce.usi }.map(\.voce)
    }
    private static let generiche = radici("foto immagine immagini file mia mie mio tua tue studio")
    /// Le cose dell'utente chiamate per nome in una frase ("usa la foto gatto nero"): tutte le parole del nome, e il file c'e'.
    func nominate(_ testo: String, _ tipo: Tipo) -> [Voce] {
        let t = Self.radici(testo)
        return voci.filter { v in
            let n = Self.radici(v.nome).subtracting(Self.generiche)
            return v.tipo == tipo && v.origine == "utente" && !n.isEmpty && n.isSubset(of: t) && file(v).map { fm.fileExists(atPath: $0.path) } == true
        }
    }
    func trova(_ cosa: String, _ tipo: Tipo, rete: Bool) -> Dove {
        if let v = cerca(cosa, tipo).first(where: { ($0.file == nil && $0.altrove == nil) || file($0).map { fm.fileExists(atPath: $0.path) } == true }) { return .qui(v.id) }
        if rete, let f = Self.fonti[tipo] { return .rete(f) }
        return .crea
    }

    // MARK: l'indice per l'AI

    /// Poche righe da mettere nel contesto: cosa c'e' e dove. Mai oltre `massimo` caratteri (circa 130 parole del modello).
    func indice(massimo: Int = 420) -> String {
        var r = "Nel tuo Studio: "
        let quanti = Tipo.allCases.compactMap { t -> String? in
            let n = voci.filter { $0.tipo == t }.count + (t == .modello3D ? Self.modelliDiSerie : 0)
            return n > 0 ? "\(t.nome.lowercased()) \(n)" : nil
        }
        let film = cartelleVideo.count
        r += (quanti + (film > 0 ? ["cartelle di video \(film)"] : [])).joined(separator: ", ")
        if quanti.isEmpty, film == 0 { r += "ancora vuoto" }
        r += ". Prima usa quello che c'e' qui, poi cerca nelle fonti libere, poi crealo tu."
        let nomi = voci.sorted { ($0.usi, $0.data) > ($1.usi, $1.data) }.map { "\($0.nome.replacingOccurrences(of: "\n", with: " ").prefix(40)) (\($0.tipo.rawValue))" }
        var detti: [String] = []
        for n in nomi { if (r + " Hai gia': " + (detti + [n]).joined(separator: "; ") + ".").count > massimo { break }; detti.append(n) }
        if !detti.isEmpty { r += " Hai gia': \(detti.joined(separator: "; "))." }
        return String(r.prefix(massimo))
    }

    // MARK: la cartella di un video

    struct Lavoro {
        var id: UUID
        var titolo: String
        var testo: [String]
        var fatti: [(titolo: String, sito: String, url: String, licenza: String?)] = []
        var scene: Data? = nil
        /// Dove sono le cose grandi (percorsi da Documents).
        var video: String? = nil, copertina: String? = nil
        var immagini: [String] = []
        var voce: String = ""
    }
    var cartelleVideo: [String] { ((try? fm.contentsOfDirectory(atPath: video.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted() }
    /// La cartella si riconosce dalle ultime 8 lettere: il titolo puo' cambiare.
    func cartella(_ id: UUID) -> URL? { cartelleVideo.first { $0.hasSuffix(Self.segno(id)) }.map { video.appendingPathComponent($0, isDirectory: true) } }
    private static func segno(_ id: UUID) -> String { " " + id.uuidString.prefix(8).lowercased() }
    @inline(never) static func corto(_ s: String) -> String {
        let t = s.folding(options: .diacriticInsensitive, locale: nil).map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : " " }
        let p = String(t).split(separator: " ").joined(separator: " ").prefix(40).trimmingCharacters(in: .whitespaces)
        return p.isEmpty ? "senza titolo" : p
    }
    @discardableResult func prepara(_ id: UUID, titolo: String) -> URL {
        let c = cartella(id) ?? video.appendingPathComponent(Self.corto(titolo) + Self.segno(id), isDirectory: true)
        try? fm.createDirectory(at: c.appendingPathComponent("fotogrammi", isDirectory: true), withIntermediateDirectories: true)
        return c
    }
    /// Percorso da Documents, come lo vogliono le schede della chat.
    func percorso(_ id: UUID, fotogramma: String) -> String? { cartella(id).map { "Studio/Video/\($0.lastPathComponent)/fotogrammi/\(fotogramma)" } }

    func scrivi(_ l: Lavoro) {
        let c = prepara(l.id, titolo: l.titolo)
        func metti(_ n: String, _ s: String) {
            let u = c.appendingPathComponent(n)
            if (try? String(contentsOf: u, encoding: .utf8)) != s { try? s.write(to: u, atomically: true, encoding: .utf8) }
        }
        metti("testo.txt", l.titolo + "\n\n" + l.testo.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n") + "\n")
        metti("fatti.txt", l.fatti.isEmpty ? "Nessuna fonte segnata per questo video.\n" : l.fatti.map { "- \($0.titolo) (\($0.sito)\($0.licenza.map { ", " + $0 } ?? ""))\n  \($0.url)" }.joined(separator: "\n") + "\n")
        if let s = l.scene { try? s.write(to: c.appendingPathComponent("scene.json"), options: .atomic) }
        let mancano = "non ancora fatto"
        metti("dove.txt", "Video finito: \(l.video ?? mancano)\nCopertina: \(l.copertina ?? mancano)\nVoce: \(l.voce.isEmpty ? mancano : l.voce)\nImmagini tue usate: \(l.immagini.isEmpty ? "nessuna" : l.immagini.joined(separator: ", "))\nFotogrammi guardati: fotogrammi/ (si tolgono quando il video e' su YouTube)\n")
    }
    /// Video finito: i fotogrammi hanno fatto il loro lavoro.
    @discardableResult func togliFotogrammi(_ id: UUID) -> Int {
        guard let c = cartella(id)?.appendingPathComponent("fotogrammi", isDirectory: true) else { return 0 }
        let n = ((try? fm.contentsOfDirectory(atPath: c.path)) ?? []).count
        try? fm.removeItem(at: c)
        return n
    }
    func togliVideo(_ id: UUID) { if let c = cartella(id) { try? fm.removeItem(at: c) } }
    /// Cartelle di video che non ci sono piu' nell'app.
    func orfane(_ vivi: Set<UUID>) -> [String] {
        let s = Set(vivi.map(Self.segno))
        return cartelleVideo.filter { n in !s.contains { n.hasSuffix($0) } }
    }

    /// Dai primi byte, non dal nome.
    @inline(never) static func contenuto(_ d: Data, _ est: String) -> Bool {
        let b = [UInt8](d.prefix(16))
        @inline(never) func c(_ s: String, _ da: Int = 0) -> Bool { b.dropFirst(da).starts(with: s.utf8) }
        switch est {
        case "glb": return c("glTF")
        case "jpg", "jpeg": return b.count > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF
        case "png": return b.count > 4 && b[0] == 0x89 && c("PNG", 1)
        case "webp": return c("RIFF") && c("WEBP", 8)
        case "wav": return c("RIFF") && c("WAVE", 8)
        case "caf": return c("caff")
        case "heic", "m4a": return c("ftyp", 4)
        case "mp3": return c("ID3") || (b.count > 2 && b[0] == 0xFF && b[1] & 0xE0 == 0xE0)
        default: return false
        }
    }
}
