import Foundation

// Parole senza oggetto -> oggetto, con le stesse righe dell'app (Attrezzista), il modello vero e le figure della pagina vera.
// uso: oggetti catalogo.json parole.json cartella porta radiceDelRepo [cartella-foto scontorna.py modello-sagoma]
//   parole.json = [{"campo","domanda","parola","foto"?}]; "foto" = "gufo=owl": niente modelli, solo le foto gia' scaricate in cartella-foto/gufo (quando gli archivi di foto non rispondono)
struct Q: Codable { var campo: String, domanda: String, parola: String, foto: String? }
let A = CommandLine.arguments, cat = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: A[1])))
final class Conti: @unchecked Sendable { var chiamate = 0, dentro = 0, fuori = 0, occhio = 0, secondi = 0.0; func zero() { chiamate = 0; dentro = 0; fuori = 0; occhio = 0; secondi = 0 } }
let conti = Conti()
let cart = A[3], porta = A[4], radice = A[5]
try FileManager.default.createDirectory(atPath: cart, withIntermediateDirectories: true)
let archivio = Archivio3D(try String(contentsOfFile: radice + "/CanaliAI/Resources/Scene/archivio3d.txt", encoding: .utf8))
@Sendable func corri(_ p: String, _ a: [String]) -> Data? { let c = Process(), t = Pipe(); c.executableURL = URL(fileURLWithPath: p); c.arguments = a; c.standardOutput = t; guard (try? c.run()) != nil else { return nil }; let d = t.fileHandleForReading.readDataToEndOfFile(); c.waitUntilExit(); return c.terminationStatus == 0 ? d : nil }
let scaricati = Conti()
/// Il programma di rete di qui (proxy) al posto di URLSession; stesso indirizzo, stesso tetto.
@Sendable func scarica(_ u: URL) async -> Data? {
    let t0 = Date(), f = "\(cart)/rete-\(UUID().uuidString)"; defer { try? FileManager.default.removeItem(atPath: f) }
    guard corri("/usr/bin/curl", ["-sSfL", "--max-time", "60", "--max-filesize", "14000000", "-A", ReteImmagini.nome, "-o", f, u.absoluteString]) != nil else { return nil }
    let d = try? Data(contentsOf: URL(fileURLWithPath: f)); scaricati.chiamate += 1; scaricati.dentro += d?.count ?? 0; scaricati.secondi += Date().timeIntervalSince(t0); return d
}

@Sendable func posta(_ corpo: [String: Any]) throws -> String {
    let f = URL(fileURLWithPath: "\(cart)/domanda-\(UUID().uuidString).json"); try JSONSerialization.data(withJSONObject: corpo).write(to: f); defer { try? FileManager.default.removeItem(at: f) }
    let r = Process(), t = Pipe(); r.executableURL = URL(fileURLWithPath: "/usr/bin/curl"); r.arguments = ["-s", "--noproxy", "*", "-H", "Content-Type: application/json", "--data-binary", "@" + f.path, "http://127.0.0.1:\(porta)/v1/chat/completions"]; r.standardOutput = t
    let t0 = Date(); try r.run(); let o = t.fileHandleForReading.readDataToEndOfFile(); r.waitUntilExit()
    guard let j = try JSONSerialization.jsonObject(with: o) as? [String: Any], let m = ((j["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String else { throw ErroreGiro.nonRiuscito("risposta strana: " + String(decoding: o.prefix(300), as: UTF8.self)) }
    let u = j["usage"] as? [String: Any]; conti.dentro += u?["prompt_tokens"] as? Int ?? 0; conti.fuori += u?["completion_tokens"] as? Int ?? 0; conti.secondi += Date().timeIntervalSince(t0)
    return m
}
@Sendable func occhio(_ J: [Data], _ p: String, _ t: Int) throws -> String {
    conti.chiamate += 1; conti.occhio += 1
    // sul telefono le immagini per il modello si riducono a circa 450 punti
    let P = J.map { d -> Data in let f = "\(cart)/o.jpg"; guard (try? d.write(to: URL(fileURLWithPath: f))) != nil, corri("/usr/bin/env", ["python3", "-I", "-c", "import sys;from PIL import Image;i=Image.open(sys.argv[1]).convert('RGB');i.thumbnail((448,448));i.save(sys.argv[1],quality=90)", f]) != nil else { return d }; return (try? Data(contentsOf: URL(fileURLWithPath: f))) ?? d }
    return try posta(["messages": [["role": "user", "content": P.map { ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + $0.base64EncodedString()]] as [String: Any] } + [["type": "text", "text": p]]]], "temperature": 0, "seed": 7, "max_tokens": t, "chat_template_kwargs": ["enable_thinking": false]])
}
@Sendable func scrivi(_ s: String) { print(s); fflush(stdout) }
var tutti: [OggettoCreato] = [], esiti: [[String: Any]] = []
for (n, q) in try JSONDecoder().decode([Q].self, from: Data(contentsOf: URL(fileURLWithPath: A[2]))).enumerated() {
    conti.zero(); scaricati.zero(); scrivi("\n## \(n) \(q.parola) (\(q.domanda))")
    let giro = Conti(), t0 = Date()
    let a = Attrezzista(parole: cat.oggetti!, chiedi: { _, s, p, c in
        conti.chiamate += 1
        let r = try posta(["messages": (s.isEmpty ? [] : [["role": "system", "content": s]]) + [["role": "user", "content": p]], "temperature": Double(c.temperatura), "top_p": Double(c.topP), "top_k": c.topK, "seed": 7 + conti.chiamate, "max_tokens": c.tetto, "chat_template_kwargs": ["enable_thinking": false]])
        scrivi(c.tetto > 40 ? "[\(r)]" : "   -> \(r)"); return r
    }, disegna: { O in
        giro.chiamate += 1; let d = "\(cart)/\(n)-\(giro.chiamate)", f = d + ".json"
        // le stesse scene dell'app, disegnate dalla pagina vera
        struct S: Encodable { var scena: Scena, tempi: TempiScena, quanti: Int }
        let gruppi = stride(from: 0, to: O.count, by: Provino.perVolta).map { Array(O[$0..<min(O.count, $0 + Provino.perVolta)]) }
        try? Scena.scrittore.encode(gruppi.map { g in let s = Provino.scena(g, catalogo: cat); return S(scena: s, tempi: .stima(s), quanti: g.count) }).write(to: URL(fileURLWithPath: f))
        let r = Process(); r.executableURL = URL(fileURLWithPath: "/usr/bin/env"); r.arguments = ["node", radice + "/tools/prove/scena-nuova/oggetti-creati.js", f, d]; try? r.run(); r.waitUntilExit()
        return O.indices.map { try? Data(contentsOf: URL(fileURLWithPath: "\(d)/\($0).jpg")) }
    }, guarda: { try occhio($0, $1, $2) }, archivio: q.foto == nil ? archivio : nil, scarica: scarica, credito: { v in
        guard let z = await scarica(v.scheda) else { return nil }
        let f = "\(cart)/scheda.json.gz"; try? z.write(to: URL(fileURLWithPath: f)); defer { try? FileManager.default.removeItem(atPath: f) }
        return corri("/usr/bin/env", ["gzip", "-dc", f]).flatMap { Archivio3D.credito(v, in: $0) }
    }, foto: { cosa, _ in
        guard let k = q.foto?.split(separator: "=").map(String.init), A.count > 8 else { return nil }
        struct Misure: Decodable { var area: Double, bordi: Int, unico: Double, lato: Int, griglia: [Double] }
        let F = FotoCreata(cerca: { _ in
            let c = (0..<FotoCreata.provate).compactMap { i -> Candidata? in guard var x = (try? Data(contentsOf: URL(fileURLWithPath: "\(A[6])/\(k[0])/\(i).json"))).flatMap({ try? JSONDecoder().decode(Candidata.self, from: $0) }) else { return nil }; x.file = URL(fileURLWithPath: "\(A[6])/\(k[0])/\(i).jpg"); return x }
            return (Soggetto(nome: cosa, inglese: k[1], elemento: "", descrizione: ""), c)
        }, scarica: { Data($0.file.path.utf8) }, scontorna: { x in
            let f = String(decoding: x, as: UTF8.self), o = "\(cart)/\(k[0])-\(URL(fileURLWithPath: f).deletingPathExtension().lastPathComponent)"
            _ = corri("/usr/bin/env", ["python3", "-I", A[7], A[8], f, o])
            guard let m = (try? Data(contentsOf: URL(fileURLWithPath: o + ".json"))).flatMap({ try? JSONDecoder().decode(Misure.self, from: $0) }), let a = try? Data(contentsOf: URL(fileURLWithPath: o + ".jpg")), let b = try? Data(contentsOf: URL(fileURLWithPath: o + "-m.jpg")) else { return nil }
            return Scontorno(immagine: a, maschera: b, area: m.area, bordi: m.bordi, unico: m.unico, lato: m.lato, griglia: m.griglia, ritaglio: try? Data(contentsOf: URL(fileURLWithPath: o + "-r.jpg")))
        }, guarda: { try occhio($0, $1, $2) }, log: { scrivi("   · " + $0) })
        return await F.crea(cosa, parti: [])?.foto.flatMap { f in
            // come AppStore.piccola: 640 punti
            func r(_ u: String) -> String? { let p = "\(cart)/p.jpg"; guard let d = Data(base64Encoded: String(u.split(separator: ",")[1])), (try? d.write(to: URL(fileURLWithPath: p))) != nil else { return nil }; return corri("/usr/bin/env", ["python3", "-I", "-c", "import sys;from PIL import Image;i=Image.open(sys.argv[1]).convert('RGB');i.thumbnail((640,640));i.save(sys.argv[1],quality=85)", p]).flatMap { _ in try? Data(contentsOf: URL(fileURLWithPath: p)) }.map { "data:image/jpeg;base64," + $0.base64EncodedString() } }
            guard let a = r(f.immagine), let b = r(f.maschera) else { return nil }
            var x = f; x.immagine = a; x.maschera = b; x.zone = nil; return x
        }
    }, log: { scrivi("   · " + $0) }, adesso: { Date(timeIntervalSince1970: 0) }) // qui il computer e' condiviso: il tetto di tempo non vale, i secondi si scrivono e basta
    do {
        let e = try await a.trova([q.parola], domanda: q.domanda)
        tutti += e.oggetti
        esiti.append(["n": n, "campo": q.campo, "parola": q.parola, "via": e.vie[q.parola] ?? "?", "chiamate": conti.chiamate, "occhio": conti.occhio, "dentro": conti.dentro, "fuori": conti.fuori, "secondi": Int(conti.secondi), "scaricati": scaricati.dentro, "secondiRete": Int(scaricati.secondi), "tutto": Int(Date().timeIntervalSince(t0)), "giri3d": giro.chiamate])
        scrivi("   = \(e.vie[q.parola] ?? "?"); chiamate \(conti.chiamate) (occhio \(conti.occhio)), token \(conti.dentro)+\(conti.fuori), \(Int(conti.secondi)) s; scaricati \(scaricati.dentro / 1000) kB in \(Int(scaricati.secondi)) s; tutto \(Int(Date().timeIntervalSince(t0))) s")
    } catch { scrivi("   ERRORE \(error.localizedDescription)"); esiti.append(["n": n, "parola": q.parola, "via": "errore"]) }
    try JSONSerialization.data(withJSONObject: esiti, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: cart + "/esiti.json"))
    try Scena.scrittore.encode(tutti).write(to: URL(fileURLWithPath: cart + "/oggetti.json"))
}
