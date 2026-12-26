import Foundation

// Prova vera sui testi: domande con pagine salvate, modello vero dietro llama-server. Scrive ogni passo in una cartella e riparte da li'.
// uso: vera catalogo.json domande.json cartella porta [numero]
setvbuf(stdout, nil, _IONBF, 0)
let A = CommandLine.arguments, catalogo = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: A[1])))
struct Q: Codable { var domanda: String, pagine: [P]; struct P: Codable { var titolo: String, url: String, testo: String } }
let domande = try JSONDecoder().decode([Q].self, from: Data(contentsOf: URL(fileURLWithPath: A[2])))
let porta = A[4]

@Sendable func modello(_ s: String, _ p: String, _ tetto: Int) async throws -> (String, Int, Int) {
    if A[4] == "1" { return ("", 0, 0) }      // riprende un lavoro salvato senza modello: si vede che cosa fa il codice da solo
    let body = try JSONSerialization.data(withJSONObject: ["messages": [["role": "system", "content": s], ["role": "user", "content": p]], "temperature": 0.3, "top_p": 0.9, "seed": 7, "max_tokens": tetto,
                                                           "chat_template_kwargs": ["enable_thinking": false]] as [String: Any])
    // curl e non URLSession: su Linux questa tiene occupato un processore mentre aspetta
    let f = FileManager.default.temporaryDirectory.appendingPathComponent("vera-\(UUID().uuidString).json"); try body.write(to: f); defer { try? FileManager.default.removeItem(at: f) }
    let c = Process(), tubo = Pipe(); c.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
    c.arguments = ["-s", "--noproxy", "*", "-H", "Content-Type: application/json", "--data-binary", "@" + f.path, "http://127.0.0.1:\(porta)/v1/chat/completions"]; c.standardOutput = tubo
    try c.run(); let d = tubo.fileHandleForReading.readDataToEndOfFile(); c.waitUntilExit()
    guard let j = try JSONSerialization.jsonObject(with: d) as? [String: Any], let c = (j["choices"] as? [[String: Any]])?.first, let m = c["message"] as? [String: Any], let t = m["content"] as? String else { throw ErroreGiro.nonRiuscito("risposta strana: " + String(decoding: d.prefix(300), as: UTF8.self)) }
    let u = j["usage"] as? [String: Any]
    return (t, u?["prompt_tokens"] as? Int ?? 0, u?["completion_tokens"] as? Int ?? 0)
}
for (i, q) in domande.enumerated() where A.count < 6 || Int(A[5]) == i + 1 {
    let dir = try CartellaGiro(URL(fileURLWithPath: A[3]).appendingPathComponent("\(i + 1)"))
    let diario = dir.file("diario.txt")
    @Sendable func scrivi(_ t: String) { if let h = try? FileHandle(forWritingTo: diario) { h.seekToEndOfFile(); h.write(Data((t + "\n").utf8)); try? h.close() } else { try? Data((t + "\n").utf8).write(to: diario) } }
    var libreria: [Grounding.Fact] = []
    for (a, p) in q.pagine.enumerated() { for (k, f) in Grounding.sentences(p.testo).enumerated() { libreria.append(.init(title: p.titolo, text: f, article: a, index: k, url: p.url)) } }
    let scelti = SceltaFatti.scegli(libreria, domanda: q.domanda)
    if A[4] == "0" { print("== \(i + 1). \(q.domanda)"); for (k, f) in scelti.enumerated() { print("[\(k + 1)] \(f.text)") }; continue }      // solo la scelta dei fatti
    let inizio = dir.lavoro ?? Giro.Lavoro(id: "vera-\(i + 1)", seme: 7 + i, domanda: q.domanda, fonti: scelti.map { .init(titolo: $0.title, testo: $0.text, url: $0.url) })
    let g = Giro(catalogo: catalogo, controllo: ControlloScena(catalogo: catalogo), chiedi: { a, s, p, t in
        let t0 = Date(), (r, n, m) = try await modello(s, p, t)
        scrivi("\n######## \(a): \(n)+\(m) token, \(Int(Date().timeIntervalSince(t0))) s\n--- chiesto\n\(p.suffix(1500))\n--- risposto\n\(r)")
        return r
    }, log: { a, t in scrivi("[\(a)] \(t)") })
    let t0 = Date()
    do {
        let l = try await g.scrivi(inizio) { try dir.salva($0) }
        print("== \(i + 1). \(q.domanda)  (\(Int(Date().timeIntervalSince(t0))) s, durata \(Int(TempiScena.stima(l.scena!).durata)) s, tutte provate: \(l.tutteProvate))")
        for f in l.scena!.frasi { print("\(f.id) \(f.testo)  [\((l.citate?[f.id] ?? []).joined(separator: " "))]" + (l.dubbi?[f.id].map { "  DUBBIO: \($0)" } ?? "")) }
        try? dir.scrivi(TempiScena.stima(l.scena!), "tempi.json")      // con scena.json si apre nella pagina vera
        for n in l.note { print("  nota: \(n)") }
    } catch { print("== \(i + 1). \(q.domanda)  (\(Int(Date().timeIntervalSince(t0))) s)\nFERMATO: \(error.localizedDescription)") }
}
