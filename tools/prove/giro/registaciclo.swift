import Foundation

// Il ciclo del regista (Store/AppStore+Regista.swift) con pagina e occhio finti: che cosa resta nel video, quante volte si apre il modello.

@MainActor final class AppStore {
    let team = 0; var diario: [String] = []
    func log(_ a: String, _ t: String) { diario.append(a + ": " + t) }
    func giro(_ team: Int, creati: [String: SoggettoCreato]? = nil) -> Giro? { let c = vero.con(creati); return Giro(catalogo: c, controllo: ControlloScena(catalogo: c), chiedi: { _, _, _, _ in "1" }) }
}
@MainActor final class SchedeGiro { static let shared = SchedeGiro(); var lavoro: [UUID: String] = [:] }
enum Livelli { enum Calore: Int, Comparable { case fresco, caldo; static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue } }; nonisolated(unsafe) static var calore = Calore.fresco }
enum RitmoVivo { static var soloIlMeglio: Bool { Livelli.calore >= .caldo } }
enum OcchioVision { static func ritaglia(_ d: Data, _ b: [Double]) -> Data? { d } }
enum LavoroGPU { enum Uso { case pagina }; static func rifai<T>(_ u: Uso, aspettaPrima: Bool = true, isolation: isolated (any Actor)? = #isolation, _ f: () async throws -> T) async throws -> T { try await f() } }
/// L'occhio finto: `vede` riceve il file (il suo nome e' quello della figura) e la domanda.
@MainActor final class MLXEngine {
    static let shared = MLXEngine(), mancaOcchio = "manca"
    static var occhi: (grande: Int?, piccolo: Int?) = (1, nil)
    var aperto = 0, domande = 0, vede: (String, String) -> String = { _, _ in "" }
    func unload() {}
    func guardaInsieme(_ L: [Sguardo], ogni: @escaping @MainActor @Sendable (Int, Bool, String) throws -> Sguardo?) async throws -> String? {
        aperto += 1
        func r(_ s: Sguardo) -> String { domande += 1; return vede(s.immagini[0].deletingPathExtension().lastPathComponent, s.domanda) }
        for (n, l) in L.enumerated() { if let q = try ogni(n, false, r(l)) { _ = try ogni(n, true, r(q)) } }
        return nil
    }
}
/// `rotta`: la parte che questa pagina non sa disegnare bene; `rifiuta`: quella che non carica proprio.
private actor PaginaRegista: PaginaScena {
    let rotta: String, rifiuta: String; var scena: Scena!, tempi: TempiScena!, figure: [String] = []
    init(rotta: String = "-", rifiuta: String = "-") { self.rotta = rotta; self.rifiuta = rifiuta }
    func esito() -> EsitoPagina { .init(ok: true, versione: 1, impronta: nil, errori: []) }
    func carica(_ s: Data, _ t: Data) -> EsitoPagina {
        scena = try? JSONDecoder().decode(Scena.self, from: s); tempi = try? JSONDecoder().decode(TempiScena.self, from: t)
        return .init(ok: scena != nil && !scena.immagini.contains { $0.parte.contains(rifiuta) }, versione: 1, impronta: nil, errori: [])
    }
    func linea() -> LineaScena {
        let tot = Int(tempi.durata * 30); var i = 0, u = 0
        return .init(ok: true, durata: tempi.durata, fotogrammi: tot, atti: scena.atti.map { a in let da = u; i += a.frasi.count; u = i < scena.frasi.count ? Int(tempi.frasi[i].inizio * 30) : tot; return .init(id: a.id, da: da, a: u) }, immagini: [])
    }
    func conti(_ ids: [String]?) -> ContiScena { .init(ok: true, immagini: scena.immagini.map { m in let male = m.parte.contains(rotta); return .init(id: m.id, copertura: 0.5, minimo: 0.2, coperturaOk: true, eventoOk: !male, nera: false, righello: nil, ok: !male) }, testi: []) }
    func ferma(_ id: String, lato: Int) -> FermaScena { figure.append(id); return .init(ok: true, id: id, jpeg: Data([0xff, 0xd8]).base64EncodedString()) }
    func libera() {}
}

@MainActor func provaCiclo() async {
    let volo = ["Come fa un'ape a volare così bene?|ape.insieme avvicina medio ape", "Le ali dell'ape battono molto in fretta, più di duecento volte ogni secondo.|aereo.insieme avvicina medio ali", "A ogni colpo l'aria viene spinta verso il basso con tanta forza.|ape.insieme sorvola macro aria", "Così il piccolo insetto sale nel cielo anche se pesa più dell'aria.|ape.insieme avvicina intero sale", "Un aereo invece ha bisogno di una pista lunga e di tanta velocità.|aereo.insieme avvicina intero aereo", "Per questo l'ape resta ferma davanti al fiore senza cadere mai.|ape.insieme sorvola medio ape"]
    guard let (_, l0) = scenaRegista("ciclo", [("ape", ["ali"]), ("aereo", ["ali", "motore"])], volo) else { return }
    let store = AppStore(), M = MLXEngine.shared
    /// Un video nuovo con le sue figure gia' disegnate, poi il regista.
    func corri(_ p: PaginaRegista, vede: @escaping (Scena, String, String) -> String, _ caso: String, poi: ((CartellaGiro) async -> Void)? = nil) async -> (s: Scena, c: CartellaGiro) {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("regista-prova-" + UUID().uuidString), id = UUID()
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        let c = try! CartellaGiro(u)
        try? c.salva(l0)
        let o = Officina(cartella: c, giro: store.giro(0, creati: l0.creati)!), prima = PaginaRegista()
        do { _ = try await o.scheda({ prima }, ridisegna: false) } catch { ok("ciclo: \(caso), le prime figure", false, "\(error)") }
        M.aperto = 0; M.domande = 0; store.diario = []
        M.vede = { n, q in vede(c.lavoro!.scena!, n, q) }
        await store.rivedi(id, c, { p })
        if let poi { await poi(c); await store.rivedi(id, c, { p }) }
        let s = c.lavoro!.scena!
        ok("ciclo: \(caso), mai una scena vuota e tutte le figure sul disco", s.frasi.count == l0.scena!.frasi.count && s.frasi.allSatisfy { !$0.immagini.isEmpty } && s.immagini.allSatisfy { c.c_e($0.id + ".jpg") } && c.figure.scena == CartellaGiro.impronta(try! s.json()), "\(store.diario)")
        return (s, c)
    }
    func cosa(_ s: Scena, _ n: String) -> String { let p = s.immagini.first { $0.id == n }!.parte; return p.contains("aereo") ? "aereo" : "ape" }
    /// Uno che ci vede bene.
    func buono(_ s: Scena, _ n: String, _ q: String) -> String { q.contains("nessuna di queste") ? (cosa(s, n) == "aereo" ? "1" : "2") : "VEDO: \(cosa(s, n))\nQUANTI: 1" }
    func parte(_ s: Scena, _ i: Int) -> String { s.frasi[i].immagini[0].parte }

    var p = PaginaRegista(), r = await corri(p, vede: buono, "tutto bene")
    let rifatte = await p.figure
    ok("ciclo: l'aereo diventa l'ape, si ridisegna solo il suo atto e il modello si apre una volta", parte(r.s, 1).contains("ape") && rifatte.contains("I2") && rifatte.count <= 3 && M.aperto == 1 && M.domande == 6, "\(parte(r.s, 1)) \(rifatte) \(M.aperto) \(M.domande) \(store.diario)")
    p = PaginaRegista()
    r = await corri(p, vede: { s, n, q in n == "I2" ? (q.contains("nessuna di queste") ? "3" : "VEDO: un sasso\nQUANTI: 1") : buono(s, n, q) }, "la nuova non si riconosce")
    ok("ciclo: una figura nuova che non si riconosce non resta", r.s == l0.scena && M.aperto == 1, "\(parte(r.s, 1)) \(M.aperto) \(store.diario)")
    r = await corri(PaginaRegista(rotta: "-", rifiuta: "-"), vede: { s, n, q in n == "I4" ? (q.contains("nessuna di queste") ? "3" : "VEDO: una nave\nQUANTI: 1") : buono(s, n, q) }, "una non si riconosce mai")
    ok("ciclo: se non migliora resta quella di prima, al massimo tre aperture", r.s.frasi[3].immagini == l0.scena!.frasi[3].immagini && parte(r.s, 1).contains("ape") && M.aperto <= 3, "\(M.aperto) \(store.diario)")
    r = await corri(PaginaRegista(), vede: { s, n, q in n == "I4" && s.immagini[3].vista.piano == "intero" ? (q.contains("nessuna di queste") ? "3" : "VEDO: una nave\nQUANTI: 1") : buono(s, n, q) }, "da vicino si riconosce")
    ok("ciclo: resta la nuova che riguardata va bene", r.s.frasi[3].immagini[0].vista.piano != "intero" && M.aperto == 2, "\(M.aperto) \(store.diario)")
    r = await corri(PaginaRegista(), vede: { _, _, _ in "non saprei" }, "l'AI non sa rispondere")
    ok("ciclo: risposte che non si capiscono non cambiano niente", M.aperto == 1 && zip(r.s.immagini, l0.scena!.immagini).filter { $0 != $1 }.count == 1)
    Livelli.calore = .caldo
    r = await corri(PaginaRegista(), vede: buono, "telefono ancora caldo dopo una lunga attesa")
    ok("ciclo: a telefono caldo i controlli senza AI si fanno, il modello non si apre", parte(r.s, 1).contains("ape") && M.aperto == 0)
    Livelli.calore = .fresco
    r = await corri(PaginaRegista(rifiuta: "nessuna"), vede: buono, "scelta a mano") { c in var l = c.lavoro!; l.scena = l0.scena; try? c.salva(l); _ = try? await Officina(cartella: c, giro: store.giro(0, creati: l0.creati)!).scheda({ PaginaRegista() }, ridisegna: false) }
    ok("ciclo: la figura rimessa a mano dalla persona resta", parte(r.s, 1).contains("aereo"), "\(store.diario)")
    // la pagina non sa disegnare la figura nuova
    if let (_, k0) = scenaRegista("ciclo2", [("ape", ["ali"]), ("aereo", ["motore"]), ("fiore", [])], volo.map { $0.replacingOccurrences(of: "davanti al fiore", with: "davanti a noi") } + ["Un fiore colorato aspetta l'insetto nel prato.|aereo.insieme sorvola macro prato"]) {
        for (che, q) in [("con un difetto", PaginaRegista(rotta: "fiore")), ("rifiutata", PaginaRegista(rifiuta: "fiore"))] {
            let u = FileManager.default.temporaryDirectory.appendingPathComponent("regista-prova-" + UUID().uuidString); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
            let c = try! CartellaGiro(u); try? c.salva(k0); let prima = PaginaRegista()
            _ = try? await Officina(cartella: c, giro: store.giro(0, creati: k0.creati)!).scheda({ prima }, ridisegna: false)
            M.vede = { n, d in buono(c.lavoro!.scena!, n, d) }
            await store.rivedi(UUID(), c, { q })
            let s = c.lavoro!.scena!
            ok("ciclo: una figura nuova \(che) dalla pagina non resta, e il video va avanti", s.frasi.last!.immagini == k0.scena!.frasi.last!.immagini && s.immagini.allSatisfy { c.c_e($0.id + ".jpg") }, "\(s.frasi.last!.immagini.map(\.parte)) \(store.diario.suffix(3))")
        }
    }
}
