import Foundation
@testable import Pezzi
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// percorso CASO DOVE: dalla richiesta uscita dalla chat (DOVE/detta.json) alla scena, alle figure, alla voce e agli atti pronti da disegnare. La strada e' quella di AppStore.scriviGiro, preparaScheda e daDisegnare,
// coi pezzi veri; AppStore non si compila su Linux, quindi l'ordine dei passi e' ricopiato qui. Poi: percorso --mac DOVE DOCUMENTI CASA SCENA = la coda col programma del Mac; percorso --limiti DOVE = limiti.swift.
setvbuf(stdout, nil, _IONBF, 0)
let A = CommandLine.arguments, inizioProva = Date(), strumenti = URL(fileURLWithPath: AMB["INTERO"]!)
func dico(_ s: String) { print(String(format: "  %5.1f s  ", Date().timeIntervalSince(inizioProva)) + s) }
func sha(_ u: URL) -> String? { (try? corri("/usr/bin/sha256sum", [u.path])).flatMap { String(decoding: $0, as: UTF8.self).split(separator: " ").first.map(String.init) } }
struct Caso: Decodable { var frase: String, argomento: String, durata: [Double], figure: [String], passo: Int, seme: Int? }
struct Detta: Decodable { var argomento: String, indicazioni: String, figure: [String], testo: String? }
struct DaFare: Codable { var titolo: String, quadri: Int, passo: Int, atti: [LavoroAtti.Atto], prove: [Int] }

if A[1] == "--mac" { try mac(); exit(0) }
if A[1] == "--limiti" { try await limiti() }

let qui = URL(fileURLWithPath: A[1]), dove = URL(fileURLWithPath: A[2])
let caso = try JSONDecoder().decode(Caso.self, from: Data(contentsOf: qui.appendingPathComponent("caso.json"))), detta = try JSONDecoder().decode(Detta.self, from: Data(contentsOf: dove.appendingPathComponent("detta.json")))
let R = Registrato(qui, diario: dove.appendingPathComponent("diario.txt")), q = detta.argomento
let fisso = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: AMB["SCENA_APP"]!).appendingPathComponent("catalogo.json")))
let cartella = try CartellaGiro(dove.appendingPathComponent("giro", isDirectory: true))
let dillo: @Sendable (String, String) async -> Void = { a, t in R.scrivi("[\(a)] \(t)") }
let chiedi: Giro.Chiedi = { a, s, p, _ in R.modello(a, s, p) }
let rete = ReteFonti(cassetto: Cassetto(dove.appendingPathComponent("cassetto", isDirectory: true)), scarica: R.scarica), archivi = ReteImmagini(scarica: R.scarica)

// MARK: figure: disegnatore, sagoma e occhio

/// Di ogni immagine si sa che cosa c'e' disegnato: serve a dare all'occhio la risposta registrata di quella figura, non di un'altra.
final class Etichette: @unchecked Sendable { private let l = NSLock(); private var n: [String: String] = [:]; subscript(_ d: Data) -> String? { get { l.lock(); defer { l.unlock() }; return n[CartellaGiro.impronta(d)] } set { l.lock(); n[CartellaGiro.impronta(d)] = newValue; l.unlock() } } }
let E = Etichette()
@Sendable func py(_ a: [String]) throws { _ = try corri("/usr/bin/env", ["-u", "LD_LIBRARY_PATH", "python3", strumenti.appendingPathComponent("figure.py").path] + a) }
@Sendable func appoggio() -> String { dove.appendingPathComponent("t-" + UUID().uuidString).path }
@Sendable func legge(_ p: String) -> Data? { try? Data(contentsOf: URL(fileURLWithPath: p)) }
@Sendable func butta(_ p: String) { for e in ["", ".png", ".rgb", ".m", ".json", ".jpg", "-m.jpg", "-r.jpg", "-g.json", ".nome"] { try? FileManager.default.removeItem(atPath: p + e) } }
@Sendable func scontorna(_ x: Data) -> Scontorno? {
    let t = appoggio(); defer { butta(t) }
    struct Misura: Decodable { var w: Int, h: Int, grande: [Int] }
    guard (try? x.write(to: URL(fileURLWithPath: t))) != nil, (try? py(["sagoma", t, t])) != nil, let m = legge(t + ".json").flatMap({ try? JSONDecoder().decode(Misura.self, from: $0) }), let rgb = legge(t + ".rgb"), let s = legge(t + ".m") else { return nil }
    // da qui come OcchioVision.scontorna(disegno: true): pulizia, misure e cornice sono dell'app
    let e = RitaglioPulito.pulisci([UInt8](rgb), [UInt8](s), m.w, m.h), v = Scontorno.misura(e.maschera.map { $0 > 127 }, m.w, m.h)
    guard v.area > 0 else { return nil }
    let k = 0.03 * max(v.box[2] - v.box[0], v.box[3] - v.box[1]), b = [max(0, v.box[0] - k), max(0, v.box[1] - k), min(1, v.box[2] + k), min(1, v.box[3] + k)]
    guard (try? Data(e.maschera).write(to: URL(fileURLWithPath: t + ".m"))) != nil, (try? py(["taglia", t, t + ".m", "\(m.w)x\(m.h)"] + b.map { "\($0)" } + [t])) != nil,
          let i = legge(t + ".jpg"), let mj = legge(t + "-m.jpg"), let g = legge(t + "-g.json").flatMap({ try? JSONDecoder().decode([Double].self, from: $0) }), let r = legge(t + "-r.jpg") else { return nil }
    E[i] = E[x]; E[r] = E[x]
    return Scontorno(immagine: i, maschera: mj, area: v.area, bordi: v.bordi, unico: v.unico, lato: Int(max((v.box[2] - v.box[0]) * Double(m.grande[0]), (v.box[3] - v.box[1]) * Double(m.grande[1]))), griglia: g, ritaglio: r, guasto: e.guasto)
}
let foto = FotoCreata(cerca: { _ in nil }, scarica: { _ in nil }, scontorna: { scontorna($0) },
    guarda: { imgs, domanda, _ in R.modello("Occhio", "(vede: " + imgs.map { E[$0] ?? "un'immagine sconosciuta" }.joined(separator: " + ") + ")", domanda) },
    ritaglia: { d, b in
        let t = appoggio(); defer { butta(t) }
        guard (try? d.write(to: URL(fileURLWithPath: t))) != nil, (try? py(["pezzo", t] + b.map { "\($0)" } + [t + ".jpg"])) != nil, let r = legge(t + ".jpg") else { return nil }
        E[r] = "un pezzo di " + (E[d] ?? "?"); return r
    }, log: { R.scrivi("[Scultore] \($0)") })
let disegnate = Conta()
final class Conta: @unchecked Sendable { private let l = NSLock(); private(set) var n: [String] = []; func piu(_ s: String) { l.lock(); n.append(s); l.unlock() } }
var F = FiguraGenerata(chiedi: chiedi, disegna: { testi, _ in try testi.map { d in
    let t = appoggio(); defer { butta(t) }
    try py(["disegna", t + ".png", d]); guard let i = legge(t + ".png") else { throw CocoaError(.fileReadNoSuchFile) }
    let nome = d.range(of: #"(?<=single )[^,]+?(?= seen from|,)|(?<=^A )[^,]+?(?= sliced)"#, options: .regularExpression).map { String(d[$0]) } ?? "?"
    E[i] = (d.contains("cutaway") || d.contains(" sliced ") ? "spaccato di " : "") + nome; disegnate.piu(nome); R.scrivi("[Pittore] \(d)"); return i
} }, foto: foto, log: { R.scrivi("[Scultore] \($0)") })
F.inglese = { cosa in let nome = cosa.prefix(1).uppercased() + cosa.dropFirst(); return await archivi.prendi(Archivi.soggetti([nome])).flatMap { Archivi.leggiSoggetti($0)[nome]?.inglese } }
F.tenute = CreatiInProva(cartella: dove.appendingPathComponent("creati", isDirectory: true), rete: "prova")
// le immagini libere guardate prima di disegnare: la pagina di Commons e le foto sono registrate, l'occhio risponde per titolo
F.riferimenti = { nomi in
    await Riferimenti.guarda(nomi, prendi: { u in
        guard let d = await archivi.prendi(u) else { return nil }
        if d.starts(with: [0xFF, 0xD8]) || d.starts(with: [0x89, 0x50]) { E[d] = "foto libera " + u.lastPathComponent }
        return d
    }, caldo: { false }, occhio: { foto in foto.map { R.modello("Occhio", "(vede: \(E[$0] ?? "un'immagine sconosciuta"))", Riferimenti.domandaCieca) } })
}
let figura = F
@Sendable func creaSoggetti(_ creati: [String: SoggettoCreato], fonti: [String], esclusi: [String]) async throws -> [String: SoggettoCreato] {
    var C = Creatore(catalogo: fisso.senza(esclusi).con(creati), chiedi: chiedi, foto: { await foto.crea($0, parti: $1) }, log: { R.scrivi("[Scultore] \($0)") })
    var F = figura; F.coppie = true; F.vedere = detta.figure; let D = F
    C.disegna = { cose in try await D.crea(cose.map { .init(cosa: $0, materia: Materie.trova($0, frasi: [], fonti: fonti)) }, domanda: q, seme: 7) }
    let e = try await C.crea(q, fonti: fonti)
    for n in e.note { R.scrivi("[Scultore] \(n)") }
    return creati.merging(e.creati) { a, _ in a }
}

final class Mappe: @unchecked Sendable { private let l = NSLock(); private var n: [Data: Data] = [:]; subscript(_ d: Data) -> Data? { get { l.lock(); defer { l.unlock() }; return n[d] } set { l.lock(); n[d] = newValue; l.unlock() } } }
let mappeFinte = Mappe()
let grigiFinti: [UInt8] = (0..<336).flatMap { (y: Int) -> [UInt8] in
    let v = 4 + 251 * (Double(y) / 336 - 0.45) / 0.55
    return [UInt8](repeating: UInt8(max(4, v)), count: 224)
}
@Sendable func guardaFondale(_ d: Data) async -> Fondali.Visto? {
    let t = String(decoding: d, as: UTF8.self); defer { butta(t) }
    guard let j = legge(t + ".jpg"), let rgb = legge(t + ".rgb") else { return nil }
    mappeFinte[j] = legge(t + ".png")
    return .init(jpeg: j, rgb: [UInt8](rgb))
}
@Sendable func distanzeFinte(_ x: [Data]) async -> [Fondali.Distanza?] { x.map { j in mappeFinte[j].map { Fondali.Distanza(png: $0, grigi: grigiFinti, w: 224, h: 336) } } }
@Sendable func disegnaFondali(_ testi: [String], _ seme: UInt64) async throws -> [Data] {
    try testi.map { d in let t = appoggio(); try py(["fondale", d, t]); let v = legge(t + ".nome").map { String(decoding: $0, as: UTF8.self) }; if let v { postiVeri.piu(v) }; R.scrivi("[Pittore] fondale \(AMB["FONDALI"] == "veri" ? v.map { "VERO, fatto prima da Bonsai (\($0))" } ?? "che non ho: lo fa il motore" : "FINTO"): \(d)"); return Data(t.utf8) }
}
let postiVeri = Conta()
var fondali = Fondali(disegna: nil, guarda: guardaFondale, distanze: distanzeFinte, log: { R.scrivi("[Scenografo] \($0)") })
if AMB["FONDALI"] != nil { fondali.disegna = disegnaFondali }

// MARK: la pagina vera

final class Ponte: @unchecked Sendable {
    private let p = Process(), da = Pipe(), a = Pipe(), l = NSLock()
    private var resto = Data()
    init() throws {
        p.executableURL = URL(fileURLWithPath: AMB["NODO"]!); p.arguments = [strumenti.appendingPathComponent("ponte.js").path]; p.standardInput = da; p.standardOutput = a; try p.run()
    }
    private func riga() throws -> [String: Any] {
        while true {
            if let i = resto.firstIndex(of: 10) { let r = resto[resto.startIndex..<i]; resto = Data(resto[(i + 1)...]); return try JSONSerialization.jsonObject(with: r) as? [String: Any] ?? [:] }
            let d = a.fileHandleForReading.availableData
            guard !d.isEmpty else { muori("il browser della pagina 3D si e' chiuso da solo") }
            resto += d
        }
    }
    func fai(_ f: String, _ x: [Any] = []) throws -> Data {
        l.lock(); defer { l.unlock() }
        da.fileHandleForWriting.write(try JSONSerialization.data(withJSONObject: ["fai": f, "a": x]) + Data("\n".utf8))
        let r = try riga()
        if let e = r["rotta"] { throw ErroreGiro.nonRiuscito("la pagina 3D si e' rotta in \(f): \(e) \(r["log"] ?? "")") }
        return try JSONSerialization.data(withJSONObject: r)
    }
}
struct PaginaNodo: PaginaScena {
    let p: Ponte, scrivi: @Sendable (String) -> Void
    private func chiama<T: Decodable>(_ f: String, _ x: [Any] = []) throws -> T { let t0 = Date(), d = try p.fai(f, x); scrivi(String(format: "[Pagina] %@ %.1f s", f, Date().timeIntervalSince(t0))); return try JSONDecoder().decode(T.self, from: d) }
    func esito() async throws -> EsitoPagina { try chiama("esito") }
    func carica(_ s: Data, _ t: Data) async throws -> EsitoPagina { try chiama("carica", [JSONSerialization.jsonObject(with: s), JSONSerialization.jsonObject(with: t)]) }
    func linea() async throws -> LineaScena { try chiama("linea") }
    func conti(_ ids: [String]?) async throws -> ContiScena { try chiama("conti", [ids as Any? ?? NSNull()]) }
    func ferma(_ id: String, lato: Int) async throws -> FermaScena { try chiama("ferma", [id, ["lato": lato, "campioni": 16]]) }
    func libera() async { _ = try? p.fai("libera") }
}

// MARK: il percorso

func rotto(_ t: String) -> Never { dico("diario: \(dove.path)/diario.txt"); muori(t) }
do {
    func giro(_ c: Catalogo) -> Giro { var g = Giro(catalogo: c, controllo: ControlloScena(catalogo: c), chiedi: chiedi, log: dillo); g.regole = detta.indicazioni; g.vedere = detta.figure; return g }
    var l: Giro.Lavoro, cat = fisso, g = giro(fisso)
    if let c = detta.testo.flatMap(CopioneScene.leggi) {
    // il prompt con le scene (AppStore.creaDalTesto): niente fonti e niente scelta delle immagini, comandano le scene scritte
    l = try await giro(fisso).daScene(c, id: "intero-" + qui.lastPathComponent, seme: caso.seme ?? 7, figura: figura) { try cartella.salva($0) }; try cartella.salva(l)
    cat = fisso.con(l.creati); g = giro(cat)
    l = try await g.conPosti(l, fondali) { try cartella.salva($0) }
    dico("scene scritte: \(c.frasi.count). Diverso da come e' scritto: " + ((l.regia?.note ?? []).isEmpty ? "niente" : l.regia!.note.joined(separator: "; ")))
    dico("posti: " + (l.scena?.posti ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.dice)\($0.value.immagine == nil ? "" : AMB["FONDALI"] == "veri" ? " (disegno vero)" : " (immagine FINTA)")" }.joined(separator: "; "))
    } else {
    // 1. le fonti
    let scelti: [Giro.Fonte]
    switch try await FontiScelte.cerca(q, rete: rete, web: CandidatiWeb(rete: rete, secondi: 60), dillo: { R.scrivi("[Fonti] " + $0) }, chiedi: chiedi) {
    case .trovate(let f): scelti = f.map { .init(titolo: $0.title, testo: $0.text, url: $0.url, lingua: $0.da?.lingua == "en" ? "en" : nil) }
    case .nessuna(let v): rotto("nessuna fonte risponde. Lette: \(v)")
    case .nonRiuscita(let m): rotto("la scelta delle fonti non e' riuscita: \(m)")
    }
    dico("fonti: \(scelti.count) paragrafi (\(Set(scelti.map(\.titolo)).sorted().joined(separator: ", ")))")
    guard FontiScelte.adatta(q) else { rotto("l'app manderebbe \"\(q)\" alla strada vecchia") }
    // 2. il soggetto; 3. testo, controlli e immagini: scriviGiro
    l = Giro.Lavoro(id: "intero-" + qui.lastPathComponent, seme: caso.seme ?? 7, domanda: q, fonti: scelti); var creati: [String: SoggettoCreato] = [:], provato = false
    let via = try await giro(fisso).avvio(q, titoli: scelti.map(\.titolo)), esclusi = via.esclusi
    if via.manca || !via.schema && Creatore.piuCose(q) { creati = try await creaSoggetti([:], fonti: scelti.map(\.testo), esclusi: esclusi); provato = true }
    l.accettati = Set(scelti.map(\.titolo)).sorted()
    if !creati.isEmpty, !via.schema { l.creati = creati }
    l.schema = via.schema || via.manca && creati.isEmpty ? true : nil; l.esclusi = esclusi.isEmpty ? nil : esclusi
    dico("soggetto: " + (l.schema == true ? "nessuno, si fa lo schema" : creati.isEmpty ? "dal catalogo" : "creato (\(creati.keys.sorted().joined(separator: ", ")))"))
    l = try await giro(fisso.senza(esclusi).con(creati)).scriviComunque(l, crea: provato ? nil : { try await creaSoggetti($0, fonti: scelti.map(\.testo), esclusi: esclusi) }, salvato: { cartella.lavoro }) { try cartella.salva($0) }
    cat = fisso.senza(l.esclusi).con(l.creati); g = giro(cat)
    if let s = l.scena { l.scena = Compilatore(cat, controllo: g.controllo).diversa(s, da: []).scena; try cartella.salva(l) }
    if !g.frasiDaDisegnare(l).isEmpty { l = try await g.conFigure(l, figura, libreria: nil, riservati: 0); try cartella.salva(l); cat = fisso.senza(l.esclusi).con(l.creati); g = giro(cat) }
    if !(l.senzaImmagine ?? []).isEmpty { l = try await g.conFoto(l) { await foto.crea($0, parti: []) }; try cartella.salva(l); cat = fisso.senza(l.esclusi).con(l.creati); g = giro(cat) }
    // dove succede ogni atto (AppStore.mettiPosti). FONDALI=finti: mette dietro dei disegni di prova con scritto FINTO, per provare la strada; di solito nessuna immagine, e il posto lo fa la pagina
    l = try await g.conPosti(l, fondali) { try cartella.salva($0) }; g = giro(cat)
    dico("posti: " + (l.scena?.posti ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.dice)\($0.value.immagine == nil ? "" : AMB["FONDALI"] == "veri" ? " (disegno vero)" : " (immagine FINTA)")" }.joined(separator: "; "))
    guard l.scena?.atti.allSatisfy({ $0.posto != nil }) == true, l.scena?.guastiPosti.isEmpty == true else { rotto("un atto e' rimasto senza posto") }
    if let s = l.scena { await g.ultimaMano(&l); if l.scena != s { try cartella.salva(l) } }
    }
    guard let s0 = l.scena else { rotto("il giro non ha scritto nessuna scena") }
    dico("scritte \(s0.frasi.count) frasi, \(s0.immagini.count) immagini in \(s0.atti.count) atti; figure disegnate: \(disegnate.n.joined(separator: ", ")); dubbi: \(l.dubbi?.count ?? 0)")
    for f in s0.frasi { R.scrivi("[frase] \(f.id) \(f.testo)" + (l.dubbi?[f.id].map { "  DUBBIO: \($0)" } ?? "")) }
    // 4. la scheda: figure ferme e conti, dalla pagina vera
    let ponte = try Ponte(), apri: @Sendable () async throws -> any PaginaScena = { PaginaNodo(p: ponte, scrivi: R.scrivi) }
    let O = Officina(cartella: cartella, giro: g, log: dillo), scheda = try await O.scheda(apri, ridisegna: !l.scritta)
    let s = scheda.scena
    for m in s.immagini where (legge(cartella.file(m.id + ".jpg").path)?.count ?? 0) < 1500 { rotto("la figura \(m.id) manca o e' vuota") }
    dico("scheda: \(s.immagini.count) figure ferme, difetti: \(scheda.difetti.isEmpty ? "nessuno" : scheda.difetti.map { "\($0.dove) \($0.codice)" }.joined(separator: ", "))")
    // una scena scritta non si cambia: se una figura resta piccola l'app lo dice e va avanti (AppStore.preparaScheda, "Da guardare")
    guard scheda.difetti.isEmpty || AMB["FOGLIO"] == "1" || l.scritta && scheda.difetti.allSatisfy({ $0.codice == "copertura_bassa" }) else { rotto("nella scheda restano difetti dopo la riparazione") }
    // 5. la voce finta: ogni frase dura quanto ci vuole a dirla, con le parole a tempo. Conti come voceGiro. L'audio vero lo suona prova.py su questi istanti
    func voce(_ svelta: Double) -> CartellaGiro.Voce {
        var t = 0.0, F: [CartellaGiro.Voce.Frase] = []
        for (i, f) in s.frasi.enumerated() {
            let parole = f.detto.split(whereSeparator: \.isWhitespace).map(String.init), detta = Compilatore_durata(f.detto) * (1.02 + 0.02 * Double(i % 5)) / svelta, a = t + RuleBook.speechLead, tot = parole.reduce(0.0) { $0 + Double($1.count + 2) }
            var x = a; let quando = parole.map { p in defer { x += detta * Double(p.count + 2) / tot }; return x }
            F.append(.init(inizio: a, fine: a + detta, parole: i == 2 ? nil : quando))      // una frase senza tempi: capita davvero, e deve reggere
            t += RuleBook.speechLead + detta + 0.28
        }
        return .init(impronta: "prova", durata: t + 0.4, frasi: F, firma: nil)
    }
    func Compilatore_durata(_ t: String) -> Double { TempiScena.stima([t]) - 1.1 }
    var v = voce(1); if let x = TempiScena.svelta(v.durata) { dico(String(format: "voce rifatta: durava %.1f s", v.durata)); v = voce(x) }
    var senza = 0
    let tempi = TempiScena.daVoce(s, frasi: v.frasi.map { ($0.inizio, $0.fine, $0.parole) }, durata: v.durata) { e in senza += 1; R.scrivi("[Voce] \(e.dove): \(e.messaggio)") }
    try cartella.scrivi(v, "voce.json")
    // 6. scena e tempi veri nella pagina, linea del tempo, atti
    let D = try await O.prepara(tempi, apri)
    guard (caso.durata[0]...caso.durata[1]).contains(D.linea.durata) else { rotto(String(format: "il video dura %.1f secondi, il caso ne vuole fra %.0f e %.0f", D.linea.durata, caso.durata[0], caso.durata[1])) }
    let mancanti = caso.figure.filter { f in !disegnate.n.contains { $0.contains(f) } }
    guard mancanti.isEmpty else { rotto("figure attese e mai disegnate: \(mancanti.joined(separator: ", "))") }
    guard caso.figure.isEmpty || s.immagini.contains(where: { i in i.parte.hasPrefix("creato_") || s.soggetti[String(i.parte.prefix { $0 != "." })].map { (l.creati ?? [:])[$0.costruttore] != nil } == true }) else { rotto("le figure disegnate non sono entrate nella scena") }
    dico(String(format: "voce e tempi: %.1f s, %d fotogrammi, %d atti", D.linea.durata, D.linea.fotogrammi, D.linea.atti.count))
    let passo = AMB["LUNGA"] == "1" ? 1 : caso.passo, atti = D.linea.atti.enumerated().map { LavoroAtti.Atto(n: $0, da: $1.da, a: $1.a, passo: passo, id: $1.id) }
    // il telefono: un fotogramma per atto, quello che l'app ridisegna per il confronto
    let vetrina = PaginaNodo(p: ponte, scrivi: R.scrivi); guard try await vetrina.carica(D.scena, D.tempi).ok else { rotto("la pagina non ricarica la scena") }
    var prove: [Int] = []
    for x in atti { let f = x.da + Atti.diProva(AttoVideo(n: x.n, da: x.da, a: x.a, passo: passo)) * passo; prove.append(f); _ = try ponte.fai("foto", [Double(f) / 30, dove.appendingPathComponent("telefono-\(x.n).png").path]); _ = try ponte.fai("foto", [Double(f) / 30, dove.appendingPathComponent("telefono-\(x.n)-senza.png").path, false]) }
    // per il foglio: un fotogramma a meta' di ogni frase, che cosa c'e' in quel momento, quanto e' grande, e quali scritte stanno su un blocco senza una forma loro (foglio.py)
    let conti = try JSONSerialization.jsonObject(with: ponte.fai("conti", [NSNull()])) as? [String: Any], mie = Dictionary((conti?["immagini"] as? [[String: Any]] ?? []).map { ($0["id"] as? String ?? "", $0) }) { a, _ in a }
    var foglio: [[String: Any]] = []
    for f in tempi.frasi {
        let meta = (f.inizio + f.fine) / 2
        // un'immagine col taglio a inizio frase si vede da li' (0.12 prima, come in scena.js), anche se il suo evento parte dopo
        func visibile(_ i: LineaScena.Immagine) -> Double { s.immagini.first(where: { $0.id == i.id })?.taglio == "frase" ? min(i.da ?? 0, (tempi.frasi.first(where: { $0.id == i.frase })?.inizio ?? 0) - 0.12) : i.da ?? 0 }
        guard let i = D.linea.immagini.last(where: { visibile($0) <= meta + 0.001 }) ?? D.linea.immagini.first, let m = s.immagini.first(where: { $0.id == i.id }) else { rotto("a meta' della frase \(f.id) non c'e' nessuna immagine") }
        _ = try ponte.fai("foto", [meta, dove.appendingPathComponent("frase-\(f.id).png").path])
        _ = try ponte.fai("foto", [meta, dove.appendingPathComponent("frase-\(f.id)-senza.png").path, false])
        let passo = m.parte.hasPrefix(SchemaVideo.nome + ".") ? s.creati?[SoggettoCreato.chiaveSchema]?.schema?.passi.first { SchemaVideo.nome + "." + $0.id == m.parte } : nil
        let parole = (passo?.nomi ?? []).filter { n in !n.contains(where: \.isNumber) && cat.oggetti?.quale(n, fra: passo!.nomi) == nil && !l.oggettiFatti.contains { $0.nome == n } }
        foglio.append(["id": f.id, "testo": s.frasi.first { $0.id == f.id }?.testo ?? "", "meta": meta, "immagine": i.id, "parte": m.parte, "evento": m.evento, "copertura": mie[i.id]?["copertura"] ?? 0.0, "grande": mie[i.id]?["copertura_ok"] ?? false, "parole": parole, "difetti": scheda.difetti.filter { d in D.linea.immagini.contains { $0.id == d.dove && $0.frase == f.id } }.map(\.messaggio)])
    }
    try JSONSerialization.data(withJSONObject: foglio, options: [.prettyPrinted, .sortedKeys]).write(to: dove.appendingPathComponent("foglio.json"))
    let fine = try JSONSerialization.jsonObject(with: ponte.fai("fine")) as? [String: Any] ?? [:], errori = (fine["log"] as? [String] ?? []) + (fine["log404"] as? [String] ?? [])
    guard errori.isEmpty else { rotto("la pagina 3D ha scritto errori: \(errori.prefix(3).joined(separator: " | "))") }
    try D.scena.write(to: dove.appendingPathComponent("scena.json")); try D.tempi.write(to: dove.appendingPathComponent("tempi.json"))
    try JSONEncoder().encode(DaFare(titolo: s.domanda, quadri: D.linea.fotogrammi, passo: passo, atti: atti, prove: prove)).write(to: dove.appendingPathComponent("dafare.json"))
    R.chiudi()
    dico("modello: \(R.chiamate.values.reduce(0, +)) risposte registrate (\(R.chiamate.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))); rete: \(R.pagine) pagine registrate")
} catch ErroreGiro.nonConferma(let n) { rotto("fermata dalla porta: \(n.testo)") } catch let e as ErroreGiro { rotto(e.localizedDescription) }

// MARK: la coda col Mac

/// Decisioni, file e confronto sono dell'app (LavoriInsieme, Direttore, ProvaUguali). Il telefono qui non disegna atti: li fa tutti il Mac, e ne ridisegna un fotogramma per uno.
func mac() throws {
    let dove = URL(fileURLWithPath: A[2]), lav = try JSONDecoder().decode(DaFare.self, from: Data(contentsOf: dove.appendingPathComponent("dafare.json")))
    let l = LavoriInsieme(casa: URL(fileURLWithPath: A[4]), documenti: URL(fileURLWithPath: A[3]), impronta: sha), scena = try l.pubblicaScena(URL(fileURLWithPath: A[5]))
    var rovinati = 0
    l.diario = { dico($0); if $0.contains("rovinato") { rovinati += 1 } }
    var v = VideoInCoda(id: "short", impronta: "1", titolo: lav.titolo, atti: lav.atti.map { AttoVideo(n: $0.n, da: $0.da, a: $0.a, passo: $0.passo) }); v.giro = true
    let file = Dictionary(uniqueKeysWithValues: try ["scena.json", "tempi.json"].map { ($0, try Data(contentsOf: dove.appendingPathComponent($0))) })
    try l.aggiungi(v, file: file) { x in
        LavoroAtti(id: x.lavoro, titolo: x.titolo, formato: "vertical", scena: scena, campioni: 8, quadri: lav.quadri, spec: nil, giro: .init(scena: sha(dove.appendingPathComponent("scena.json"))!, tempi: sha(dove.appendingPathComponent("tempi.json"))!), rms: [], basso: [], atti: lav.atti)
    }
    l.corretto("short", Data("{}".utf8))
    func bgra(_ u: URL, _ f: String) -> [UInt8] { [UInt8]((try? corri("/usr/bin/env", ["-u", "LD_LIBRARY_PATH", AMB["CANALIAI_FFMPEG"] ?? "ffmpeg", "-v", "error", "-i", u.path, "-vf", f, "-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "bgra", "-"])) ?? Data()) }
    let w = 360, h = 640, tetto = Date().addingTimeInterval(Double(AMB["ATTESA_MAC"] ?? "600")!)
    while let v = l.d.video("short"), !v.finito || !v.daProvare.isEmpty {
        if Date() > tetto { muori("il Mac non finisce gli atti: \(v.atti.map { "\($0.n + 1) \($0.stato.rawValue)" }.joined(separator: ", "))") }
        var m = l.momento(macPuo: true, uguali: true); m.telefonoLibero = false
        if let g = m.guasti.first { muori("il Mac non riesce a disegnare l'atto \(g.atto.n + 1): \(g.perche)") }
        if let x = v.daProvare.first {
            let k = Atti.diProva(x), mio = bgra(dove.appendingPathComponent("telefono-\(x.n).png"), "null"), suo = bgra(l.file(v, x.n), "select=eq(n\\,\(k)),scale=in_color_matrix=bt709:in_range=tv:flags=bicubic+accurate_rnd+full_chroma_int")
            guard mio.count == w * h * 4, suo.count == mio.count else { muori("atto \(x.n + 1): il fotogramma di prova non si legge (\(mio.count) e \(suo.count) byte)") }
            // il video e' tutto del Mac (solo). A un terzo della misura la compressione pesa di piu': la media sale (vista fino a 5 sulle molecole, tutte bordi), i riquadri diversi no
            let d = ProvaUguali.differenza(mio, suo, larga: w, alta: h, rigaA: w * 4, rigaB: w * 4); var e = ProvaUguali.giudicaAtto(d, solo: true)
            if d.riquadri > ProvaUguali.riquadriDiversi { e.ok = false; e.perche = String(format: "%.2f su 255, %.1f%% dei riquadri", d.media, d.riquadri * 100) }
            l.confrontato(SceltaAtto(id: v.id, n: x.n), e)
            if !e.ok { muori("l'atto \(x.n + 1) del Mac non e' uguale a quello del telefono: \(e.perche ?? "")") }
            continue
        }
        l.giro(m); usleep(200_000)
    }
    guard rovinati == 0 else { muori("\(rovinati) atti arrivati rovinati") }
    for x in l.d.video("short")!.atti { print("ATTO \(x.n) \(x.di!.rawValue) \(l.file(l.d.video("short")!, x.n).path)") }
}
