import Foundation

// Prova intera: la stessa strada di AppStore.scriviGiro, dalla sola domanda alla scena. Fonti scelte dal modello (Wikipedia, poi gli altri siti), soggetto creato da foto libera o scolpito se il catalogo non ce l'ha, frasi, controllo, immagini.
// uso: HOME=cartella-vuota intera catalogo.json domande.txt cartella porta numero [scontorna.py modello-sagoma]      AVANTI=1 = come "Vai avanti lo stesso"
// Al posto dell'iPhone: la sagoma la fa un programma esterno (qui non c'e' Vision), le parole inesistenti non si controllano, il motore di ricerca non si chiama.
// Scrive in cartella/numero: lavoro.json, scena.json, tempi.json, diario.txt, esito.json (che cosa e' successo, chiamate, token, secondi del solo modello).
setvbuf(stdout, nil, _IONBF, 0)
let A = CommandLine.arguments, fisso = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: A[1])))
let numero = Int(A[5])!, q = try String(contentsOf: URL(fileURLWithPath: A[2]), encoding: .utf8).split(separator: "\n").map(String.init)[numero - 1], porta = A[4]
let dir = try CartellaGiro(URL(fileURLWithPath: A[3]).appendingPathComponent("\(numero)")), inizioProva = Date()

func corri(_ p: String, _ a: [String]) throws -> Data { let c = Process(), t = Pipe(); c.executableURL = URL(fileURLWithPath: p); c.arguments = a; c.standardOutput = t; try c.run(); let d = t.fileHandleForReading.readDataToEndOfFile(); c.waitUntilExit(); return d }
struct Esito: Codable { var domanda: String, esito = "", messaggio = "", chiamate: [String: Int] = [:], letti = 0, scritti = 0, contestoMassimo = 0, secondiModello = 0.0, secondiTotali = 0.0, durata = 0.0, creati: [String] = [] }
final class DiarioIntera: @unchecked Sendable {
    let l = NSLock(); var e: Esito
    init(_ d: String) { e = Esito(domanda: d) }
    func scrivi(_ t: String) {
        l.lock(); defer { l.unlock() }
        let f = dir.file("diario.txt")
        if let h = try? FileHandle(forWritingTo: f) { h.seekToEndOfFile(); h.write(Data((t + "\n").utf8)); try? h.close() } else { try? Data((t + "\n").utf8).write(to: f) }
    }
    func conta(_ a: String, _ n: Int, _ m: Int, _ s: Double) { l.lock(); e.chiamate[a, default: 0] += 1; e.letti += n; e.scritti += m; e.contestoMassimo = max(e.contestoMassimo, n + m); e.secondiModello += s; l.unlock() }
}
let Q = DiarioIntera(q)

/// curl e non URLSession: su Linux questa non conosce il certificato del proxy. Se il sito dice di aspettare si aspetta quanto dice (fino a due minuti), poche volte; altrimenti e' un no.
@Sendable func scarica(_ r: URLRequest) async throws -> (Int, [String: String], Data) {
    guard var u = r.url, var h = u.host else { throw URLError(.cannotFindHost) }
    // la rete delle prove apre upload.wikimedia.org, che da' le stesse immagini
    if h == "thumb.wikimedia.org", var c = URLComponents(url: u, resolvingAgainstBaseURL: false) { h = "upload.wikimedia.org"; c.host = h; u = c.url ?? u }
    if h == "html.duckduckgo.com" { return u.path == "/robots.txt" ? (200, ["content-type": "text/plain"], Data("User-agent: *\nAllow: /".utf8)) : (202, ["content-type": "text/html"], Data()) }
    let f = FileManager.default.temporaryDirectory.appendingPathComponent("in-" + UUID().uuidString); defer { try? FileManager.default.removeItem(at: f) }
    for giro in 0..<(h.hasSuffix("wikipedia.org") ? 8 : 4) {
        try await Task.sleep(nanoseconds: giro == 0 ? 1_500_000_000 : 3_000_000_000)
        let s = String(decoding: try corri("/usr/bin/curl", ["-sSL", "--max-time", "40", "-A", "prova-fonti/1.0", "-o", f.path, "-w", "%{http_code}\n%header{retry-after}\n%{content_type}", u.absoluteString]), as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let k = Int(s[0]) ?? 0, attesa = Int(s.count > 1 ? s[1] : "") ?? 60
        if k == 429 || k == 503 { Q.scrivi("[rete] \(h) dice \(k), aspetta \(attesa) s"); guard attesa <= 120 else { return (k, ["retry-after": "\(attesa)"], Data()) }; try await Task.sleep(nanoseconds: UInt64(attesa + 1) * 1_000_000_000); continue }
        if h.hasSuffix("wikimedia.org") || k != 200 { Q.scrivi("[rete] \(h) \(k)") }
        guard k > 0 else { throw URLError(.badServerResponse) }
        return (k, ["content-type": s.count > 2 ? s[2] : ""], (try? Data(contentsOf: f)) ?? Data())
    }
    return (429, ["retry-after": "600"], Data())
}
@Sendable func modello(_ chi: String, _ messaggi: [[String: Any]], _ come: ParametriAI, _ detto: String) async throws -> String {
    let b = try JSONSerialization.data(withJSONObject: ["messages": messaggi, "temperature": Double(come.temperatura), "top_p": Double(come.topP), "top_k": come.topK, "min_p": 0, "seed": 7, "max_tokens": come.tetto, "chat_template_kwargs": ["enable_thinking": false]] as [String: Any])
    let f = FileManager.default.temporaryDirectory.appendingPathComponent("m-\(UUID().uuidString).json"); try b.write(to: f); defer { try? FileManager.default.removeItem(at: f) }
    let t0 = Date(), d = try corri("/usr/bin/curl", ["-s", "--noproxy", "*", "-H", "Content-Type: application/json", "--data-binary", "@" + f.path, "http://127.0.0.1:\(porta)/v1/chat/completions"])
    guard let j = try JSONSerialization.jsonObject(with: d) as? [String: Any], let t = ((j["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String else { throw ErroreGiro.nonRiuscito("risposta strana: " + String(decoding: d.prefix(300), as: UTF8.self)) }
    let u = j["usage"] as? [String: Any], n = u?["prompt_tokens"] as? Int ?? 0, m = u?["completion_tokens"] as? Int ?? 0, s = Date().timeIntervalSince(t0)
    Q.conta(chi, n, m, s); Q.scrivi("\n######## \(chi): \(n)+\(m) token, \(Int(s)) s\n--- chiesto\n\(detto)\n--- risposto\n\(t)")
    return t
}
let chiedi: Giro.Chiedi = { a, s, p, c in try await modello(a, [["role": "system", "content": s], ["role": "user", "content": p]], c, p) }
let dillo: @Sendable (String, String) async -> Void = { a, t in Q.scrivi("[\(a)] \(t)") }
let rete = ReteFonti(scarica: scarica), archivi = ReteImmagini(scarica: scarica)

struct Misure: Decodable { var area: Double, bordi: Int, unico: Double, lato: Int, griglia: [Double] }
/// AppStore.fotoCreata, con la sagoma fatta da fuori.
func fotoCreata() -> FotoCreata {
    FotoCreata(cerca: { cosa in
        let intero = cosa.prefix(1).uppercased() + cosa.dropFirst()
        var titoli = [intero]
        for t in Soggetti.titoli(cosa) where !titoli.contains(t) { titoli.append(t) }
        guard let d = await archivi.prendi(Archivi.soggetti(Array(titoli.prefix(6)))) else { return nil }
        let voci = Archivi.leggiSoggetti(d)
        guard let s = titoli.lazy.compactMap({ voci[$0] }).first, FotoCreata.fotografabile(s) else { return nil }
        var c: [Candidata] = []
        func buone() -> [Candidata] { Archivi.ordina(c, s, verticale: true).filter { !$0.filmato } }
        if let x = await archivi.prendi(Archivi.commons(s, .ritrae)) { c += Archivi.leggiCommons(x, ritrae: true) }
        if buone().count < FotoCreata.provate, let x = await archivi.prendi(Archivi.commons(s, .testo)) { c += Archivi.leggiCommons(x, ritrae: false) }
        if buone().count < 2, let x = await archivi.prendi(Archivi.openverse(s)) { c += Archivi.leggiOpenverse(x) }
        Q.scrivi("[foto] \(cosa): \(buone().count) foto adatte")
        return (s, buone())
    }, scarica: { c in await archivi.prendi(c.file) }, scontorna: { x in
        guard A.count > 7 else { return nil }
        let o = dir.file("sagoma-" + CartellaGiro.impronta(x)).path
        do { try x.write(to: URL(fileURLWithPath: o + ".in")) } catch { return nil }
        defer { for e in [".in", ".json", ".jpg", "-m.jpg", "-r.jpg"] { try? FileManager.default.removeItem(atPath: o + e) } }
        _ = try? corri("/usr/bin/env", ["-u", "LD_LIBRARY_PATH", "python3", "-I", A[6], A[7], o + ".in", o])
        guard let j = try? Data(contentsOf: URL(fileURLWithPath: o + ".json")), let m = try? JSONDecoder().decode(Misure.self, from: j), let a = try? Data(contentsOf: URL(fileURLWithPath: o + ".jpg")), let b = try? Data(contentsOf: URL(fileURLWithPath: o + "-m.jpg")) else { return nil }
        return Scontorno(immagine: a, maschera: b, area: m.area, bordi: m.bordi, unico: m.unico, lato: m.lato, griglia: m.griglia, ritaglio: try? Data(contentsOf: URL(fileURLWithPath: o + "-r.jpg")))
    }, guarda: { imgs, domanda, tetto in
        let t = FileManager.default.temporaryDirectory.appendingPathComponent("fg-\(UUID().uuidString)").path
        defer { for e in [".jpg", "-p.jpg"] { try? FileManager.default.removeItem(atPath: t + e) } }
        var parti: [[String: Any]] = []
        for i in imgs {
            try i.write(to: URL(fileURLWithPath: t + ".jpg"))
            _ = try corri("/usr/bin/env", ["-u", "LD_LIBRARY_PATH", "python3", "-I", "-c", "import sys;from PIL import Image;i=Image.open(sys.argv[1]);i.thumbnail((448,448));i.save(sys.argv[2],quality=90)", t + ".jpg", t + "-p.jpg"])
            parti.append(["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + (try Data(contentsOf: URL(fileURLWithPath: t + "-p.jpg"))).base64EncodedString()]])
        }
        parti.append(["type": "text", "text": domanda])
        return try await modello("Occhio", [["role": "user", "content": parti]], .init(tetto: tetto, temperatura: 0.1), "(\(imgs.count) immagini) " + domanda)
    }, ritaglia: { d, b in
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("rt-\(UUID().uuidString)").path
        defer { for x in [f, f + ".jpg"] { try? FileManager.default.removeItem(atPath: x) } }
        guard (try? d.write(to: URL(fileURLWithPath: f))) != nil else { return nil }
        _ = try? corri("/usr/bin/env", ["-u", "LD_LIBRARY_PATH", "python3", "-I", "-c", "import sys;from PIL import Image;i=Image.open(sys.argv[1]);w,h=i.size;b=[float(x) for x in sys.argv[3:]];i=i.crop((int(max(0,b[0]-.03)*w),int(max(0,b[1]-.03)*h),int(min(1,b[2]+.03)*w),int(min(1,b[3]+.03)*h)));i.thumbnail((320,320));i.save(sys.argv[2],quality=85)", f, f + ".jpg"] + b.map { String($0) })
        return try? Data(contentsOf: URL(fileURLWithPath: f + ".jpg"))
    }, log: { Q.scrivi("[foto] \($0)") })
}
@Sendable func creaSoggetti(_ creati: [String: SoggettoCreato], fonti: [String], esclusi: [String]) async throws -> [String: SoggettoCreato] {
    let F = fotoCreata(), C = Creatore(catalogo: fisso.senza(esclusi).con(creati), chiedi: chiedi, foto: { await F.crea($0, parti: $1) }, log: { Q.scrivi("[Scultore] \($0)") })
    let e = try await C.crea(q, fonti: fonti)
    for n in e.note { Q.scrivi("[Scultore] \(n)") }
    return creati.merging(e.creati) { a, _ in a }
}
func fine(_ esito: String, _ m: String) throws -> Never {
    Q.e.esito = esito; Q.e.messaggio = m; Q.e.secondiTotali = Date().timeIntervalSince(inizioProva)
    try dir.scrivi(Q.e, "esito.json"); print("== \(numero). \(q)\n\(esito): \(m)"); exit(0)
}

// 1. le fonti
var scelti: [Giro.Fonte] = dir.lavoro?.fonti ?? []
if scelti.isEmpty {
    switch try await FontiScelte.cerca(q, rete: rete, web: CandidatiWeb(rete: rete, secondi: 1200), dillo: { Q.scrivi("[Fonti] " + $0) }, chiedi: chiedi) {
    case .trovate(let f): scelti = f.map { .init(titolo: $0.title, testo: $0.text, url: $0.url, lingua: $0.da?.lingua == "en" ? "en" : nil) }
    case .nessuna(let v): try fine("senza fonti", FontiScelte.avviso(q, lette: v))
    case .nonRiuscita(let m):
        Q.scrivi("[Fonti] \(m): cerco nel modo di prima")
        let L = await Fonti.cerca(tema: q, lingua: "it", rete: rete, secondi: 1200).fatti
        let (_, s) = await SceltaFatti.raccogli(L, domanda: q, catalogo: fisso, limite: MetodoFrasi.fonti, rete: rete, dillo: { Q.scrivi("[Fonti] " + $0) }, altre: { await Fonti.cerca(tema: $0, lingua: "it", rete: rete, secondi: 1200).fatti })
        if SceltaFatti.chiedeIlMotivo(q), !SceltaFatti.haIlMotivo(s, domanda: q) { try fine("senza fonti", "nel modo di prima il motivo non c'e'") }
        scelti = s.map { .init(titolo: $0.title, testo: $0.text, url: $0.url) }
    }
}
var inizio = dir.lavoro ?? Giro.Lavoro(id: "intera-\(numero)", seme: 7 + numero, domanda: q, fonti: scelti)
try dir.salva(inizio)
if ProcessInfo.processInfo.environment["AVANTI"] == "1" { inizio.forzata = true }
// 2. il soggetto, 3. testo e immagini: come scriviGiro
do {
    var creati = inizio.creati ?? [:]
    func giro(_ c: Catalogo) -> Giro { Giro(catalogo: c, controllo: ControlloScena(catalogo: c), chiedi: chiedi, log: dillo) }
    var via = Giro.Avvio(esclusi: inizio.esclusi ?? [], schema: inizio.schema == true), provato = false
    if inizio.schede == nil { via = try await giro(fisso.con(creati)).avvio(q, titoli: scelti.map(\.titolo)) }
    if creati.isEmpty, via.manca || !via.schema && Creatore.piuCose(q) {
        creati = try await creaSoggetti(creati, fonti: scelti.map(\.testo), esclusi: via.esclusi); provato = true
        if via.manca, creati.isEmpty { Q.scrivi("[Scultore] niente figura: schema") }
    }
    if !creati.isEmpty, !via.schema { inizio.creati = creati }
    if inizio.scena == nil { inizio.schema = via.schema || via.manca && creati.isEmpty ? true : nil; inizio.esclusi = via.esclusi.isEmpty ? nil : via.esclusi }
    try dir.salva(inizio)
    let esclusi = via.esclusi
    let l = try await giro(fisso.senza(esclusi).con(creati)).scriviComunque(inizio, crea: provato ? nil : { try await creaSoggetti($0, fonti: scelti.map(\.testo), esclusi: esclusi) }, salvato: { dir.lavoro }) { try dir.salva($0) }
    let t = TempiScena.stima(l.scena!)
    try dir.salva(l); try dir.scrivi(t, "tempi.json")
    Q.e.durata = t.durata; Q.e.creati = l.creatiUsati.map { "\($0.nome) (\($0.via.rawValue))" }
    for f in l.scena!.frasi { print("\(f.id) \(f.testo)" + (l.dubbi?[f.id].map { "  DUBBIO: \($0)" } ?? "") + "\n     " + f.immagini.map { "\($0.parola): \($0.parte), \($0.evento)" }.joined(separator: " | ") + (l.immaginiSemplici?[f.id].map { "  SEMPLICE: \($0)" } ?? "") + (l.senzaImmagine?.contains(f.id) == true ? "  SENZA IMMAGINE" : "")) }
    try fine("scena", "\(l.scena!.frasi.count) frasi, dubbi \(l.dubbi?.count ?? 0)")
} catch ErroreGiro.nonConferma(let n) { try fine("fermata dalla porta", n.testo) } catch let e as ErroreGiro { if case .nonSo(let s) = e { try fine("senza soggetto", s) }; try fine("fermata", e.localizedDescription) }
