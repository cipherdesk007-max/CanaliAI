import Foundation

/// La cartella di uno Short: un file per passo, scritto prima da parte e poi messo al suo posto. Se l'app si chiude si riparte dal primo che manca.
/// lavoro.json (fonti, schede, spiegazione, copione, scena) / scena.json / conti.json / I*.jpg / voce.caf e voce.json / tempi.json / linea.json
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

    /// Un oggetto 3D pesa tre megabyte e sta sia fra i creati del lavoro sia nella sua scena (lo stesso i fondali dei posti): nel file del lavoro si scrive una volta sola, e qui torna al suo posto. scena.json resta intera: e' quella che si disegna.
    var lavoro: Giro.Lavoro? {
        guard var l = leggi(Giro.Lavoro.self, "lavoro.json") else { return nil }
        if let s = l.scena, s.creati == nil, let C = l.creati {
            let u = Set(s.soggetti.values.map(\.costruttore)), c = C.filter { u.contains($0.key) }
            if !c.isEmpty { l.scena?.creati = c }
        }
        if l.posti != nil { l.scena = l.scena?.con(l.posti) }
        return l
    }
    func salva(_ l: Giro.Lavoro) throws {
        // chi ha riscritto la scena puo' aver perso i posti: si rimettono qui, per tutti
        var x = l
        let intera = l.scena?.con(l.posti)
        if let s = l.scena, let c = s.creati, let C = l.creati, case let u = Set(s.soggetti.values.map(\.costruttore)), c == C.filter({ u.contains($0.key) }) { x.scena?.creati = nil }
        if l.posti != nil { x.scena = x.scena?.senzaPosti }
        try scrivi(x, "lavoro.json"); if let s = intera { try scrivi(s, "scena.json") }
    }

    /// Impronta di un contenuto (FNV-1a a 64 bit): dice se un pezzo gia' fatto vale ancora. Non serve alla sicurezza.
    static func impronta(_ d: Data...) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for x in d { for b in x { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }; h = (h ^ 0xff) &* 0x100_0000_01b3 }
        return String(h, radix: 16)
    }

    // MARK: figure

    struct Figure: Codable, Sendable { var impronte: [String: String] = [:], difetti: [ErroreScena] = [], visto: [String: [String]] = [:], scena = "", giudizi: [String: String]? = nil }      // giudizi: che cosa ha detto il regista di ogni figura, "" = va bene
    var figure: Figure { leggi(Figure.self, "conti.json") ?? Figure() }

    // MARK: voce

    /// La voce gia' fatta: si riusa se testo, voce e volume sono gli stessi. `parole`: istante di ogni parola detta, dall'inizio del file.
    struct Voce: Codable, Sendable { var impronta: String, durata: Double, frasi: [Frase], firma: String?, effetti: [SFXCue]? = nil, riserva: String? = nil; struct Frase: Codable, Sendable { var inizio: Double, fine: Double, parole: [Double]? } }
    func voce(_ impronta: String) -> Voce? { c_e("voce.caf") ? leggi(Voce.self, "voce.json").flatMap { $0.impronta == impronta ? $0 : nil } : nil }

    // MARK: linea del tempo

    /// La linea del tempo vale solo con la sua impronta (scena + tempi): gli atti disegnati stanno nella coda comune, vedi LavoriInsieme.swift.
    func linea(_ impronta: String) -> LineaScena? { (try? String(contentsOf: file("linea.di"), encoding: .utf8)) == impronta ? leggi(LineaScena.self, "linea.json") : nil }
    func segna(_ l: LineaScena, _ impronta: String) throws { togli("linea.di"); try scrivi(l, "linea.json"); try scrivi(Data(impronta.utf8), "linea.di") }
    /// Pezzi lasciati dalle versioni che disegnavano gli atti qui.
    func pulisci() {
        for f in (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? [] where f.lastPathComponent.hasPrefix("atto-") || f.lastPathComponent.hasPrefix("parziale") { try? FileManager.default.removeItem(at: f) }
    }
}
