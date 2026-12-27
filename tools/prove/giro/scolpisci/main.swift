import Foundation

// Prova vera dello Scultore: nomi di cose che nel catalogo non ci sono, fonti di it.wikipedia prese col codice dell'app, modello vero dietro llama-server.
// uso: HOME=cartella-vuota scolpisci catalogo.json cose.txt cartella porta      Ogni riga di cose.txt e' una cosa, oppure "chiave=cosa". Se chiave.txt c'e' gia' si rileggono quelle risposte senza richiamare il modello. Porta 0 = non chiamare mai il modello. Per ognuna: chiave.txt (risposta grezza), chiave.json (soggetto creato), uso.json (token).
setvbuf(stdout, nil, _IONBF, 0)
let A = CommandLine.arguments, catalogo = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: A[1]))), dir = URL(fileURLWithPath: A[3]), porta = A[4]
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
let cose = try String(contentsOf: URL(fileURLWithPath: A[2]), encoding: .utf8).split(separator: "\n").map { $0.split(separator: "=").map(String.init) }.map { ($0[0], $0.last!) }
func curl(_ a: [String]) throws -> Data { let c = Process(), t = Pipe(); c.executableURL = URL(fileURLWithPath: "/usr/bin/curl"); c.arguments = a; c.standardOutput = t; try c.run(); let d = t.fileHandleForReading.readDataToEndOfFile(); c.waitUntilExit(); return d }
/// Le prime righe della voce, dal sito ufficiale; restano su disco.
func fonte(_ chiave: String, _ cosa: String) throws -> [String] {
    let f = dir.appendingPathComponent("fonte-" + chiave + ".json")
    if porta != "0", !FileManager.default.fileExists(atPath: f.path) {
        var c = URLComponents(string: "https://it.wikipedia.org/w/api.php")!
        c.queryItems = [("action", "query"), ("format", "json"), ("formatversion", "2"), ("redirects", "1"), ("prop", "extracts"), ("explaintext", "1"), ("exchars", "6000"), ("titles", cosa.prefix(1).uppercased() + cosa.dropFirst())].map { URLQueryItem(name: $0.0, value: $0.1) }
        for _ in 0..<6 { let d = try curl(["-sS", "--max-time", "25", "-A", "prova-fonti/1.0", c.url!.absoluteString]); if (try? JSONSerialization.jsonObject(with: d)) != nil { try d.write(to: f); break }; Thread.sleep(forTimeInterval: 30) }
        Thread.sleep(forTimeInterval: 2)
    }
    guard let d = try? Data(contentsOf: f), let j = try JSONSerialization.jsonObject(with: d) as? [String: Any], let p = ((j["query"] as? [String: Any])?["pages"] as? [[String: Any]])?.first, let t = p["extract"] as? String else { return [] }
    return [t]
}
final class Conti: @unchecked Sendable { var v: [[Double]] = [], testi: [String] = [], pronte: [String] = [] }
for (chiave, cosa) in cose where !FileManager.default.fileExists(atPath: dir.appendingPathComponent(chiave + ".json").path) {
    let K = Conti(), vecchio = (try? String(contentsOf: dir.appendingPathComponent(chiave + ".txt"), encoding: .utf8)) ?? ""
    K.pronte = vecchio.components(separatedBy: "### richiesta\n").dropFirst().map { $0.components(separatedBy: "### risposta\n").last!.trimmingCharacters(in: .newlines) }
    let C = Creatore(catalogo: catalogo, chiedi: { _, s, p, come in
        if !K.pronte.isEmpty { let t = K.pronte.removeFirst(); K.testi.append("### richiesta\n\(p)\n### risposta\n\(t)"); return t }
        if porta == "0" { throw ErroreGiro.nonRiuscito("risposte finite") }
        let b = try JSONSerialization.data(withJSONObject: ["messages": [["role": "system", "content": s], ["role": "user", "content": p]], "temperature": Double(come.temperatura), "top_p": Double(come.topP), "top_k": come.topK, "min_p": 0, "seed": 7 + K.v.count, "max_tokens": come.tetto, "chat_template_kwargs": ["enable_thinking": false]] as [String: Any])
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("sc-\(UUID().uuidString).json"); try b.write(to: f); defer { try? FileManager.default.removeItem(at: f) }
        let t0 = Date(), d = try curl(["-s", "--noproxy", "*", "-H", "Content-Type: application/json", "--data-binary", "@" + f.path, "http://127.0.0.1:\(porta)/v1/chat/completions"])
        guard let j = try JSONSerialization.jsonObject(with: d) as? [String: Any], let t = ((j["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String else { throw ErroreGiro.nonRiuscito(String(decoding: d.prefix(200), as: UTF8.self)) }
        let u = j["usage"] as? [String: Any]; K.v.append([Double(u?["prompt_tokens"] as? Int ?? 0), Double(u?["completion_tokens"] as? Int ?? 0), Date().timeIntervalSince(t0)]); K.testi.append("### richiesta\n\(p)\n### risposta\n\(t)")
        return t
    })
    guard let e = try? await C.crea(cosa, cose: [cosa], fonti: try fonte(chiave, cosa), solo: .scultura) else { print("==", chiave, "NON RIUSCITO"); continue }
    try K.testi.joined(separator: "\n\n").write(to: dir.appendingPathComponent(chiave + ".txt"), atomically: true, encoding: .utf8)
    if !K.v.isEmpty { try JSONSerialization.data(withJSONObject: ["chiamate": K.v, "note": e.note]).write(to: dir.appendingPathComponent(chiave + ".uso.json")) }
    print("==", chiave, K.v.map { "\(Int($0[0]))+\(Int($0[1])) token \(Int($0[2])) s" }.joined(separator: ", "), e.creati.values.first?.famiglia ?? "BOCCIATO", "| note:", e.note.joined(separator: "; "))
    for t in K.testi.dropFirst() { print(t.components(separatedBy: "### risposta\n").last!) }
    if let s = e.creati.values.first { try Scena.scrittore.encode(s).write(to: dir.appendingPathComponent(chiave + ".json")) }
}
