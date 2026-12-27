import Foundation

// Lavori gia' scritti dal modello (lavoro.json) -> immagini rifatte col codice di adesso, frase per frase. Per contare e per guardare i fogli con ../../scena-nuova/schemi-scene.js.
// uso: misti catalogo.json contratto elenco.txt cartella [porta]     elenco.txt = un lavoro.json per riga; porta = llama-server col modello vero, senza porta vale sempre la prima possibilita'
let A = CommandLine.arguments, cat = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: A[1]))), porta = A.count > 5 ? A[5] : ""
func schema(_ n: String) -> SchemaJSON.J? { (try? Data(contentsOf: URL(fileURLWithPath: A[2] + "/" + n))).flatMap { try? SchemaJSON.leggi($0) } }
let k = ControlloScena(catalogo: cat, schemaScena: schema("scena.schema.json"), schemaTempi: schema("tempi.schema.json"))
@Sendable func modello(_ s: String, _ p: String, _ c: ParametriAI) throws -> String {
    let d = try JSONSerialization.data(withJSONObject: ["messages": [["role": "system", "content": s], ["role": "user", "content": p]], "temperature": Double(c.temperatura), "top_p": Double(c.topP), "top_k": c.topK, "seed": 7, "max_tokens": c.tetto, "chat_template_kwargs": ["enable_thinking": false]] as [String: Any])
    let f = FileManager.default.temporaryDirectory.appendingPathComponent("m-\(UUID().uuidString).json"); try d.write(to: f); defer { try? FileManager.default.removeItem(at: f) }
    let r = Process(), t = Pipe(); r.executableURL = URL(fileURLWithPath: "/usr/bin/curl"); r.arguments = ["-s", "--noproxy", "*", "-H", "Content-Type: application/json", "--data-binary", "@" + f.path, "http://127.0.0.1:\(porta)/v1/chat/completions"]; r.standardOutput = t
    try r.run(); let o = t.fileHandleForReading.readDataToEndOfFile(); r.waitUntilExit()
    guard let j = try JSONSerialization.jsonObject(with: o) as? [String: Any], let m = ((j["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String else { throw ErroreGiro.nonRiuscito("risposta strana") }
    return m
}
/// Senza modello: "F1 1" per ogni frase dubbia; alle domande a scelta secca si risponde 1.
@Sendable func finto(_ p: String) -> String { let f = p.split(separator: "\n").filter { $0.range(of: #"^F\d+\)"#, options: .regularExpression) != nil }.compactMap { $0.split(separator: ")").first }.map { "\($0) 1" }; return f.isEmpty ? "1" : f.joined(separator: "\n") }
var tot = [0, 0, 0, 0, 0], arrivano = 0, n = 0
for r in try String(contentsOf: URL(fileURLWithPath: A[3]), encoding: .utf8).split(separator: "\n").map(String.init) {
    n += 1
    var l = try JSONDecoder().decode(Giro.Lavoro.self, from: Data(contentsOf: URL(fileURLWithPath: r)))
    l.scena = nil; l.senzaImmagine = nil; l.immaginiSemplici = nil
    print("\n## \(n). \(l.domanda)   \(r.split(separator: "/").suffix(4).dropLast().joined(separator: "/"))   creati: \((l.creati ?? [:]).keys.sorted())")
    do {
        l = try await prepara(l)
        let g = Giro(catalogo: cat.con(l.creati), controllo: ControlloScena(catalogo: cat.con(l.creati), schemaScena: schema("scena.schema.json"), schemaTempi: schema("tempi.schema.json")), chiedi: { _, s, p, c in porta.isEmpty ? finto(p) : try modello(s, p, c) })
        try await g.immagini(&l)
        let s = l.scena!, C = cat.con(l.creati); arrivano += 1
        for f in s.frasi {
            let m = f.immagini, passi = m.map { x in l.creati?[SoggettoCreato.chiaveSchema]?.schema?.passi.first { "schema." + $0.id == x.parte && $0.azione.evento == x.evento } }
            let c = m.isEmpty ? 4 : zip(m, passi).contains { x, p in p == nil && C.spiega(evento: x.evento) } ? 0 : passi.contains { $0 != nil && $0!.azione != .mostra } ? 1 : m.contains { $0.evento == "accende" } ? 2 : 3
            tot[c] += 1
            print("  \(["EVENTO ", "SCHEMA ", "accende", "camera ", "niente "][c]) \(f.id) \(f.testo)\n             " + zip(m, passi).map { x, p in p.map { "[\($0.azione)] " + LettoreSchema.dice($0) } ?? "\(x.parte) \(x.evento)" }.joined(separator: " + "))
        }
        try s.json().write(to: URL(fileURLWithPath: "\(A[4])/\(n).scena.json")); try Scena.scrittore.encode(TempiScena.stima(s)).write(to: URL(fileURLWithPath: "\(A[4])/\(n).tempi.json"))
    } catch { print("  FERMO: \(error.localizedDescription)") }
}
print("\nFRASI \(tot.reduce(0, +)): evento del soggetto \(tot[0]), schema con un'azione \(tot[1]), solo accende \(tot[2]), solo camera \(tot[3]), niente \(tot[4]). VIDEO \(arrivano) su \(n)")
