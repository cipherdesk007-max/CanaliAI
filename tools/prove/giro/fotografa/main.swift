import Foundation

// Prova vera della strada B: le foto trovate dall'app (cartella/<cosa>/N.jpg con N.json accanto, scritte da `cerca`), sagoma da un programma esterno al posto di Vision, modello vero che guarda dietro llama-server.
// uso: fotografa cose.txt cartella-foto uscita porta scontorna.py modello-sagoma      cose.txt: chiave=cosa=Voce inglese
setvbuf(stdout, nil, _IONBF, 0)
let A = CommandLine.arguments, base = URL(fileURLWithPath: A[2]), dir = URL(fileURLWithPath: A[3]), porta = A[4]
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
func corri(_ p: String, _ a: [String]) throws -> Data { let c = Process(), t = Pipe(); c.executableURL = URL(fileURLWithPath: p); c.arguments = a; c.standardOutput = t; try c.run(); let d = t.fileHandleForReading.readDataToEndOfFile(); c.waitUntilExit(); return d }
struct Misure: Decodable { var area: Double, bordi: Int, unico: Double, lato: Int, griglia: [Double] }
final class Conti: @unchecked Sendable { var v: [[Double]] = [], testi: [String] = [] }
for r in try String(contentsOf: URL(fileURLWithPath: A[1]), encoding: .utf8).split(separator: "\n") {
    let p = r.split(separator: "=").map(String.init), k = p[0], cosa = p.count > 1 ? p[1] : k, inglese = p.count > 2 ? p[2] : k, d = base.appendingPathComponent(k)
    guard !FileManager.default.fileExists(atPath: dir.appendingPathComponent(k + ".json").path), FileManager.default.fileExists(atPath: d.appendingPathComponent("0.json").path) else { continue }
    let K = Conti()
    let F = FotoCreata(cerca: { _ in
        let c = (0..<FotoCreata.provate).compactMap { i -> Candidata? in guard FileManager.default.fileExists(atPath: d.appendingPathComponent("\(i).jpg").path), var x = (try? Data(contentsOf: d.appendingPathComponent("\(i).json"))).flatMap({ try? JSONDecoder().decode(Candidata.self, from: $0) }) else { return nil }; x.file = d.appendingPathComponent("\(i).jpg"); return x }
        return (Soggetto(nome: cosa, inglese: inglese, elemento: "", descrizione: ""), c)
    }, scarica: { c in Data(c.file.path.utf8) }, scontorna: { x in      // qui passa il percorso: il file lo apre il programma della sagoma
        let f = String(decoding: x, as: UTF8.self), o = dir.appendingPathComponent(k + "-" + URL(fileURLWithPath: f).deletingPathExtension().lastPathComponent).path, t0 = Date()
        if !FileManager.default.fileExists(atPath: o + ".json") { _ = try? corri("/usr/bin/env", ["python3", "-I", A[5], A[6], f, o]); print("   sagoma", o.split(separator: "/").last!, Int(Date().timeIntervalSince(t0)), "s") }
        guard let j = try? Data(contentsOf: URL(fileURLWithPath: o + ".json")), let m = try? JSONDecoder().decode(Misure.self, from: j), let a = try? Data(contentsOf: URL(fileURLWithPath: o + ".jpg")), let b = try? Data(contentsOf: URL(fileURLWithPath: o + "-m.jpg")) else { return nil }
        return Scontorno(immagine: a, maschera: b, area: m.area, bordi: m.bordi, unico: m.unico, lato: m.lato, griglia: m.griglia)
    }, guarda: { img, dom, tetto in
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("fg-\(UUID().uuidString)"), foto = tmp.path + ".jpg", piccola = tmp.path + "-p.jpg"
        try img.write(to: URL(fileURLWithPath: foto)); defer { for x in [foto, piccola, tmp.path + ".json"] { try? FileManager.default.removeItem(atPath: x) } }
        // sul telefono le immagini per il modello si riducono a circa 450 punti (MediaFiles)
        _ = try corri("/usr/bin/env", ["python3", "-I", "-c", "import sys;from PIL import Image;i=Image.open(sys.argv[1]);i.thumbnail((448,448));i.save(sys.argv[2],quality=90)", foto, piccola])
        let b = try JSONSerialization.data(withJSONObject: ["messages": [["role": "user", "content": [["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + (try Data(contentsOf: URL(fileURLWithPath: piccola))).base64EncodedString()]], ["type": "text", "text": dom]] as [[String: Any]]]] as [[String: Any]], "temperature": 0.1, "max_tokens": tetto, "chat_template_kwargs": ["enable_thinking": false]] as [String: Any])
        try b.write(to: URL(fileURLWithPath: tmp.path + ".json"))
        let t0 = Date(), d = try corri("/usr/bin/curl", ["-s", "--noproxy", "*", "-H", "Content-Type: application/json", "--data-binary", "@" + tmp.path + ".json", "http://127.0.0.1:\(porta)/v1/chat/completions"])
        guard let j = try JSONSerialization.jsonObject(with: d) as? [String: Any], let t = ((j["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String else { throw ErroreGiro.nonRiuscito(String(decoding: d.prefix(200), as: UTF8.self)) }
        let u = j["usage"] as? [String: Any]; K.v.append([Double(u?["prompt_tokens"] as? Int ?? 0), Double(u?["completion_tokens"] as? Int ?? 0), Date().timeIntervalSince(t0)]); K.testi.append("### richiesta\n\(dom)\n### risposta\n\(t)")
        return t
    }, log: { print("  ", $0) })
    // come nella catena: prima la famiglia (testo), che da' i nomi delle parti da cercare
    let bf = try JSONSerialization.data(withJSONObject: ["messages": [["role": "system", "content": Scultura.famigliaSystem], ["role": "user", "content": Scultura.famigliaPrompt(cosa)]], "temperature": 0.1, "max_tokens": 8, "chat_template_kwargs": ["enable_thinking": false]] as [String: Any]), ff = FileManager.default.temporaryDirectory.appendingPathComponent("fm-\(k).json")
    try bf.write(to: ff)
    let rf = (try JSONSerialization.jsonObject(with: corri("/usr/bin/curl", ["-s", "--noproxy", "*", "-H", "Content-Type: application/json", "--data-binary", "@" + ff.path, "http://127.0.0.1:\(porta)/v1/chat/completions"])) as? [String: Any]).flatMap { (($0["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String } ?? ""
    let fam = Scultura.leggiFamiglia(rf)
    let s = await F.crea(cosa, parti: fam.map { Creatore.nomiParti($0) } ?? [])
    try K.testi.joined(separator: "\n\n").write(to: dir.appendingPathComponent(k + ".txt"), atomically: true, encoding: .utf8)
    try JSONSerialization.data(withJSONObject: ["chiamate": K.v]).write(to: dir.appendingPathComponent(k + ".uso.json"))
    print("==", k, "[\(fam?.nome ?? "nessuna famiglia")]", K.v.map { "\(Int($0[0]))+\(Int($0[1])) token \(Int($0[2])) s" }.joined(separator: ", "), s.map { "parti: " + $0.parti.map(\.dice).joined(separator: ", ") + " | " + ($0.foto?.credito.map { "\($0.titolo), \($0.autore), \($0.licenza)" } ?? "") } ?? "NIENTE")
    if let s { try Scena.scrittore.encode(s).write(to: dir.appendingPathComponent(k + ".json")) }
}
