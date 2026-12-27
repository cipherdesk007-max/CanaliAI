import Foundation

// Domande astratte -> scena e righe, come nell'app dal testo della persona (creaDalTesto): forma, scelta dei passi, scena. Per guardare i fogli con ../../scena-nuova/schemi.js.
// uso: schemi catalogo.json contratto domande.json cartella [porta]     domande.json = [{"campo","domanda","frasi":[...]}]; porta = llama-server col modello vero, senza porta risposte finte (forma: 2; passi: il primo)
struct Q: Codable { var campo: String, domanda: String, frasi: [String] }
let A = CommandLine.arguments, cat = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: A[1]))), porta = A.count > 5 ? A[5] : ""
func schema(_ n: String) -> SchemaJSON.J? { (try? Data(contentsOf: URL(fileURLWithPath: A[2] + "/" + n))).flatMap { try? SchemaJSON.leggi($0) } }
let k = ControlloScena(catalogo: cat, schemaScena: schema("scena.schema.json"), schemaTempi: schema("tempi.schema.json"))
@Sendable func modello(_ s: String, _ p: String, _ c: ParametriAI) throws -> String {
    let d = try JSONSerialization.data(withJSONObject: ["messages": [["role": "system", "content": s], ["role": "user", "content": p]], "temperature": Double(c.temperatura), "top_p": Double(c.topP), "top_k": c.topK, "seed": 7, "max_tokens": c.tetto, "chat_template_kwargs": ["enable_thinking": false]] as [String: Any])
    let f = FileManager.default.temporaryDirectory.appendingPathComponent("s-\(UUID().uuidString).json"); try d.write(to: f); defer { try? FileManager.default.removeItem(at: f) }
    let r = Process(), t = Pipe(); r.executableURL = URL(fileURLWithPath: "/usr/bin/curl"); r.arguments = ["-s", "--noproxy", "*", "-H", "Content-Type: application/json", "--data-binary", "@" + f.path, "http://127.0.0.1:\(porta)/v1/chat/completions"]; r.standardOutput = t
    try r.run(); let o = t.fileHandleForReading.readDataToEndOfFile(); r.waitUntilExit()
    guard let j = try JSONSerialization.jsonObject(with: o) as? [String: Any], let m = ((j["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String else { throw ErroreGiro.nonRiuscito("risposta strana") }
    return m
}
var righe = ""
for (n, q) in try JSONDecoder().decode([Q].self, from: Data(contentsOf: URL(fileURLWithPath: A[3]))).enumerated() {
    let vero = !porta.isEmpty
    let g = Giro(catalogo: cat, controllo: k, chiedi: { a, s, p, c in
        if !vero { return s == Giro.formaSystem ? "2" : "" }
        let r = try modello(s, p, c); print("   [\(a)] \(r.replacingOccurrences(of: "\n", with: " / "))"); return r
    })
    print("\(n + 1). \(q.domanda)")
    var l = TestoTuo.lavoro(id: "schema-\(n + 1)", seme: 7 + n, domanda: q.domanda, frasi: q.frasi)
    righe += "\n### \(n + 1). \(q.domanda) (\(q.campo))\n\n"
    do {
        guard try await g.senzaForma(q.domanda, frasi: q.frasi) else { righe += "niente schema: soggetto \(cat.scelti(q.domanda))\n"; print("   NIENTE SCHEMA \(cat.scelti(q.domanda))"); continue }
        l.schema = true
        l = try await g.scrivi(l) { _ in }
        let s = l.scena!, P = l.creati!["creato_schema"]!.schema!.passi
        for f in s.frasi { righe += "- \(f.testo)  -> " + (f.immagini.isEmpty ? "resta l'immagine di prima" : f.immagini.map { m in let p = P.first { "schema." + $0.id == m.parte }!; return m.evento == p.azione.evento ? "**\(p.azione)** \(LettoreSchema.dice(p))" : "la camera: \(m.evento)" }.joined(separator: "; ")) + "\n" }
        if let x = l.immaginiSemplici, !x.isEmpty { righe += "\nImmagini semplici: \(x.count)\n" }
        try s.json().write(to: URL(fileURLWithPath: "\(A[4])/\(n + 1).scena.json")); try Scena.scrittore.encode(TempiScena.stima(s)).write(to: URL(fileURLWithPath: "\(A[4])/\(n + 1).tempi.json"))
    } catch { righe += "NON RIUSCITO: \(error.localizedDescription)\n"; print("   NON RIUSCITO \(error.localizedDescription)") }
}
try Data(righe.utf8).write(to: URL(fileURLWithPath: A[4] + "/righe.md"))
