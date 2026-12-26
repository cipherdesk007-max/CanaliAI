import Foundation

/// La cartella di uno Short: un file per passo, scritto prima da parte e poi messo al suo posto. Se l'app si chiude si riparte dal primo che manca.
/// lavoro.json (fonti, schede, spiegazione, copione, scena) / scena.json / conti.json / I*.jpg / voce.caf e voce.json / tempi.json / atto-N.mp4
struct CartellaGiro: Sendable {
    let url: URL
    init(_ url: URL) throws { self.url = url; try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    func file(_ n: String) -> URL { url.appendingPathComponent(n) }
    func c_e(_ n: String) -> Bool { FileManager.default.fileExists(atPath: file(n).path) }
    func scrivi(_ d: Data, _ n: String) throws { try d.write(to: file(n), options: .atomic) }
    func scrivi<T: Encodable>(_ v: T, _ n: String) throws { try scrivi(try Scena.scrittore.encode(v), n) }
    /// nil = non c'e' o e' rovinato: quel passo si rifa'.
    func leggi<T: Decodable>(_ t: T.Type, _ n: String) -> T? { (try? Data(contentsOf: file(n))).flatMap { try? JSONDecoder().decode(t, from: $0) } }
    func togli(_ n: String) { try? FileManager.default.removeItem(at: file(n)) }

    var lavoro: Giro.Lavoro? { leggi(Giro.Lavoro.self, "lavoro.json") }
    func salva(_ l: Giro.Lavoro) throws { try scrivi(l, "lavoro.json"); if let s = l.scena { try scrivi(s, "scena.json") } }

    /// Impronta di un contenuto (FNV-1a a 64 bit): dice se un pezzo gia' fatto vale ancora. Non serve alla sicurezza.
    static func impronta(_ d: Data...) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for x in d { for b in x { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }; h = (h ^ 0xff) &* 0x100_0000_01b3 }
        return String(h, radix: 16)
    }

    // MARK: figure

    struct Figure: Codable, Sendable { var impronte: [String: String] = [:], difetti: [ErroreScena] = [], visto: [String: [String]] = [:], scena = "" }
    var figure: Figure { leggi(Figure.self, "conti.json") ?? Figure() }

    // MARK: voce

    /// La voce gia' fatta: si riusa se testo, voce e volume sono gli stessi. `parole`: istante di ogni parola detta, dall'inizio del file.
    struct Voce: Codable, Sendable { var impronta: String, durata: Double, frasi: [Frase], firma: String?; struct Frase: Codable, Sendable { var inizio: Double, fine: Double, parole: [Double]? } }
    func voce(_ impronta: String) -> Voce? { c_e("voce.caf") ? leggi(Voce.self, "voce.json").flatMap { $0.impronta == impronta ? $0 : nil } : nil }

    // MARK: atti

    /// Un atto e' finito quando c'e' il video e accanto la sua impronta (scena + tempi + fotogrammi): il video si sposta al suo posto solo dopo essere stato chiuso bene.
    func atto(_ id: String) -> URL { file("atto-\(id.dropFirst()).mp4") }
    func finito(_ id: String, _ impronta: String) -> Bool { c_e(atto(id).lastPathComponent) && (try? String(contentsOf: file("atto-\(id.dropFirst()).fatto"), encoding: .utf8)) == impronta }
    func chiudi(_ id: String, da: URL, _ impronta: String) throws {
        let dove = atto(id), segno = file("atto-\(id.dropFirst()).fatto")
        try? FileManager.default.removeItem(at: segno); try? FileManager.default.removeItem(at: dove)
        try FileManager.default.moveItem(at: da, to: dove)
        try Data(impronta.utf8).write(to: segno, options: .atomic)
    }
    /// Dopo il video finito i pezzi non servono piu'; testi, figure e voce restano per rifarlo.
    func pulisci() {
        for f in (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? [] where f.lastPathComponent.hasPrefix("atto-") || f.lastPathComponent.hasPrefix("parziale") { try? FileManager.default.removeItem(at: f) }
    }
}
