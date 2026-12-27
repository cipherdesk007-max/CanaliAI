import Foundation

// Parole senza oggetto -> oggetto, con le stesse righe dell'app (Attrezzista), il modello vero e le figure della pagina vera.
// uso: oggetti catalogo.json esempi uscita.json                                 le ricette d'esempio come oggetti, da disegnare con ../../scena-nuova/oggetti-creati.js
//      oggetti catalogo.json parole.json cartella porta radiceDelRepo [testi]    parole.json = [{"campo","domanda","parola"}]; testi/parola.txt = quello che dice l'enciclopedia, se c'e'
struct Q: Codable { var campo: String, domanda: String, parola: String }
let A = CommandLine.arguments, cat = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: A[1])))
if A[2] == "esempi" {
    let O = Ricetta.esempi.map { e in var n: [String] = []; let r = Ricetta.leggi(e.righe, note: &n); if !n.isEmpty || !Ricetta.guasti(r).isEmpty { print(e.nome, n, Ricetta.guasti(r)) }; return OggettoCreato(nome: String(e.nome.prefix(24)), pezzi: r) }
    try Scena.scrittore.encode(O).write(to: URL(fileURLWithPath: A[3])); exit(0)
}
// prompt parola come domanda | leggi grezze.json uscita.json: per provare le domande da fuori
if A[2] == "prompt" { print(Attrezzista.ricettaPrompt(A[3], come: "@COME@", esempi: A[4].split(separator: ",").compactMap { Int($0) })); exit(0) }
if A[2] == "leggi" {
    struct G: Codable { var nome: String, testo: String }
    let O = try JSONDecoder().decode([G].self, from: Data(contentsOf: URL(fileURLWithPath: A[3]))).compactMap { g -> OggettoCreato? in var n: [String] = []; let r = Ricetta.ripara(Ricetta.leggi(g.testo, note: &n), note: &n); if let b = Ricetta.boccia(r) { print(g.nome, b); return nil }; return OggettoCreato(nome: g.nome, pezzi: r) }
    try Scena.scrittore.encode(O).write(to: URL(fileURLWithPath: A[4])); exit(0)
}
let cart = A[3], porta = A[4], radice = A[5], testi = A.count > 6 ? A[6] : ""
final class Conti: @unchecked Sendable { var chiamate = 0, dentro = 0, fuori = 0, occhio = 0, secondi = 0.0; func zero() { chiamate = 0; dentro = 0; fuori = 0; occhio = 0; secondi = 0 } }
let conti = Conti()
@Sendable func posta(_ corpo: [String: Any]) throws -> String {
    let f = URL(fileURLWithPath: "\(cart)/domanda-\(UUID().uuidString).json"); try JSONSerialization.data(withJSONObject: corpo).write(to: f); defer { try? FileManager.default.removeItem(at: f) }
    let r = Process(), t = Pipe(); r.executableURL = URL(fileURLWithPath: "/usr/bin/curl"); r.arguments = ["-s", "--noproxy", "*", "-H", "Content-Type: application/json", "--data-binary", "@" + f.path, "http://127.0.0.1:\(porta)/v1/chat/completions"]; r.standardOutput = t
    let t0 = Date(); try r.run(); let o = t.fileHandleForReading.readDataToEndOfFile(); r.waitUntilExit()
    guard let j = try JSONSerialization.jsonObject(with: o) as? [String: Any], let m = ((j["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String else { throw ErroreGiro.nonRiuscito("risposta strana: " + String(decoding: o.prefix(300), as: UTF8.self)) }
    let u = j["usage"] as? [String: Any]; conti.dentro += u?["prompt_tokens"] as? Int ?? 0; conti.fuori += u?["completion_tokens"] as? Int ?? 0; conti.secondi += Date().timeIntervalSince(t0)
    return m
}
var righe = ""
@Sendable func scrivi(_ s: String) { print(s); fflush(stdout) }
var tutti: [OggettoCreato] = [], esiti: [[String: Any]] = []
for (n, q) in try JSONDecoder().decode([Q].self, from: Data(contentsOf: URL(fileURLWithPath: A[2]))).enumerated() {
    conti.zero(); scrivi("\n## \(n) \(q.parola) (\(q.domanda))")
    let giro = Conti()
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
    }, guarda: { J, p, t in
        conti.chiamate += 1; conti.occhio += 1
        return try posta(["messages": [["role": "user", "content": J.map { ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + $0.base64EncodedString()]] as [String: Any] } + [["type": "text", "text": p]]]], "temperature": 0, "seed": 7, "max_tokens": t, "chat_template_kwargs": ["enable_thinking": false]])
    }, cerca: { c in (try? String(contentsOfFile: "\(testi)/\(Scultura.id(c)).txt", encoding: .utf8)).map { [$0] } ?? [] }, log: { scrivi("   · " + $0) })
    do {
        let e = try await a.trova([q.parola], domanda: q.domanda)
        tutti += e.oggetti
        esiti.append(["n": n, "campo": q.campo, "parola": q.parola, "via": e.vie[q.parola] ?? "?", "chiamate": conti.chiamate, "occhio": conti.occhio, "dentro": conti.dentro, "fuori": conti.fuori, "secondi": Int(conti.secondi), "giri3d": giro.chiamate])
        scrivi("   = \(e.vie[q.parola] ?? "?"); chiamate \(conti.chiamate) (occhio \(conti.occhio)), token \(conti.dentro)+\(conti.fuori), \(Int(conti.secondi)) s")
    } catch { scrivi("   ERRORE \(error.localizedDescription)"); esiti.append(["n": n, "parola": q.parola, "via": "errore"]) }
    try JSONSerialization.data(withJSONObject: esiti, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: cart + "/esiti.json"))
    try Scena.scrittore.encode(tutti).write(to: URL(fileURLWithPath: cart + "/oggetti.json"))
}
