import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Modello e rete registrati. La chiave e' agente + istruzioni + testo (senza date e codici variabili). Se una registrazione manca il programma si ferma e dice quale: mai una risposta inventata.
// Il file del modello si legge e si corregge a mano:
//   === agente | chiave | prime parole della domanda
//   risposta, anche su piu' righe
// La stessa domanda piu' volte: le risposte si usano in ordine, e finite quelle vale l'ultima solo se comincia con "(sempre) ".

let AMB = ProcessInfo.processInfo.environment
func muori(_ t: String) -> Never { print("ERRORE: " + t); fflush(nil); exit(3) }
func corri(_ p: String, _ a: [String]) throws -> Data { let c = Process(), t = Pipe(); c.executableURL = URL(fileURLWithPath: p); c.arguments = a; c.standardOutput = t; try c.run(); let d = t.fileHandleForReading.readDataToEndOfFile(); c.waitUntilExit(); return d }

final class Registrato: @unchecked Sendable {
    struct Voce { var chi: String, chiave: String, capo: String, risposta: String }
    private let l = NSLock(), file: URL, reteFile: URL
    private var voci: [Voce] = [], usate: Set<Int> = [], rete: [String: [String: String]] = [:]
    private(set) var chiamate: [String: Int] = [:], pagine = 0
    /// RIALLINEA=1: le istruzioni sono cambiate apposta. Si prende la prossima risposta dello stesso agente e si riscrive la chiave: poi le risposte vanno rilette.
    let riallinea = AMB["RIALLINEA"] == "1"
    let diario: FileHandle

    init(_ dir: URL, diario u: URL) {
        file = dir.appendingPathComponent("modello.txt"); reteFile = dir.appendingPathComponent("rete.json")
        FileManager.default.createFile(atPath: u.path, contents: nil); diario = try! FileHandle(forWritingTo: u)
        for p in (try? String(contentsOf: file, encoding: .utf8))?.components(separatedBy: "\n=== ").map({ $0.hasPrefix("=== ") ? String($0.dropFirst(4)) : $0 }) ?? [] {
            let r = p.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false), t = r[0].split(separator: "|", maxSplits: 2).map { $0.trimmingCharacters(in: .whitespaces) }
            guard t.count >= 2 else { continue }
            voci.append(.init(chi: t[0], chiave: t[1], capo: t.count > 2 ? t[2] : "", risposta: r.count > 1 ? String(r[1]).trimmingCharacters(in: .newlines) : ""))
        }
        if let d = try? Data(contentsOf: reteFile) { rete = (try? JSONDecoder().decode([String: [String: String]].self, from: d)) ?? { muori("\(reteFile.path) non si legge") }() }
    }
    func scrivi(_ t: String) { l.lock(); diario.write(Data((t + "\n").utf8)); l.unlock() }

    /// Date, codici e spazi non contano.
    static func normale(_ s: String) -> String {
        var t = s
        for (re, con) in [(#"[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}"#, "CODICE"), (#"\b[0-9a-f]{16,}\b"#, "CODICE"), (#"\b\d{4}-\d{2}-\d{2}(?:T[\d:.]+Z?)?\b"#, "DATA"), (#"\b\d{1,2}/\d{1,2}/\d{2,4}\b"#, "DATA"),
                          (#"\b\d{1,2} (?:gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre)(?: \d{4})?\b"#, "DATA"), (#"\s+"#, " ")] { t = t.replacingOccurrences(of: re, with: con, options: .regularExpression) }
        return t.trimmingCharacters(in: .whitespaces)
    }
    static func chiave(_ chi: String, _ s: String, _ p: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in (chi + "\u{1}" + normale(s) + "\u{1}" + normale(p)).utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return String(format: "%016llx", h)
    }

    func modello(_ chi: String, _ s: String, _ p: String) -> String {
        let k = Self.chiave(chi, s, p), capo = String(Self.normale(p).prefix(90)).replacingOccurrences(of: "|", with: "/").trimmingCharacters(in: .whitespaces)
        l.lock(); defer { l.unlock() }
        chiamate[chi, default: 0] += 1
        var i = voci.indices.first { voci[$0].chiave == k && !usate.contains($0) }
        if i == nil { i = voci.indices.last { voci[$0].chiave == k && voci[$0].risposta.hasPrefix("(sempre) ") } }
        if i == nil, riallinea, let x = voci.indices.first(where: { voci[$0].chi == chi && !usate.contains($0) }) { voci[x].chiave = k; voci[x].capo = capo; i = x; print("riallineata: \(chi) \(capo)") }
        if i == nil {
            diario.write(Data("\n######## MANCA \(chi) \(k)\n--- istruzioni\n\(s)\n--- chiesto\n\(p)\n".utf8))
            guard let b = AMB["BOZZA"] else { muori("manca la risposta registrata di \(chi), chiave \(k)\n--- istruzioni (l'inizio)\n\(s.prefix(400))\n--- chiesto\n\(p)\n--- Le istruzioni sono cambiate apposta? RIALLINEA=1 bash tools/prove/intero/prova.sh, poi si rileggono le risposte in \(file.path)") }
            guard let d = bozza(b, ["chi": chi, "s": s, "p": p]) else { muori("bozza: non so rispondere a \(chi)\n--- istruzioni\n\(s)\n--- chiesto\n\(p)") }
            voci.append(.init(chi: chi, chiave: k, capo: capo, risposta: String(decoding: d, as: UTF8.self).trimmingCharacters(in: .newlines))); i = voci.count - 1
        }
        usate.insert(i!)
        var r = voci[i!].risposta; if r.hasPrefix("(sempre) ") { r = String(r.dropFirst(9)) }
        diario.write(Data("\n######## \(chi) \(k)\n--- istruzioni\n\(s)\n--- chiesto\n\(p)\n--- risposto\n\(r)\n".utf8))
        return r
    }
    /// BOZZA=programma: solo mentre si scrive un caso nuovo. Riceve la domanda (o l'indirizzo), da' la risposta da registrare; esce con errore se non la sa.
    private func bozza(_ b: String, _ x: [String: String]) -> Data? {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("bozza-\(UUID().uuidString).json"); try! JSONEncoder().encode(x).write(to: f); defer { try? FileManager.default.removeItem(at: f) }
        let c = Process(), t = Pipe(); c.executableURL = URL(fileURLWithPath: b); c.arguments = [f.path]; c.standardOutput = t; try! c.run()
        let d = t.fileHandleForReading.readDataToEndOfFile(); c.waitUntilExit(); return c.terminationStatus == 0 ? d : nil
    }
    /// Alla fine: quelle mai chieste sono vecchie. Con RIALLINEA o BOZZA il file si riscrive, solo con quelle usate.
    func chiudi() {
        let mai = voci.indices.filter { !usate.contains($0) }
        if riallinea || AMB["BOZZA"] != nil, !voci.isEmpty {
            try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try! voci.indices.filter(usate.contains).map { "=== \(voci[$0].chi) | \(voci[$0].chiave) | \(voci[$0].capo)\n\(voci[$0].risposta)\n" }.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
            if AMB["BOZZA"] != nil, !rete.isEmpty { let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]; try! e.encode(rete).write(to: reteFile) }
        } else if !mai.isEmpty { print("  nota: \(mai.count) risposte registrate non servono piu': \(mai.prefix(4).map { voci[$0].chi + " " + voci[$0].chiave }.joined(separator: ", "))") }
    }

    /// Una pagina registrata: indirizzo intero -> stato, tipo, corpo. "nota" dice da dove viene il testo.
    @Sendable func scarica(_ r: URLRequest) async throws -> (Int, [String: String], Data) {
        let u = r.url!.absoluteString.removingPercentEncoding ?? r.url!.absoluteString
        guard let v = pagina(u) ?? AMB["BOZZA"].flatMap({ b in bozza(b, ["chi": "rete", "s": "", "p": u]).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } }).map({ v in l.lock(); rete[u] = v; l.unlock(); return v }) else { scrivi("[rete] MANCA \(u)"); muori("manca la pagina registrata:\n\(r.url!.absoluteString)\n(\(u))") }
        scrivi("[rete] \(v["stato"] ?? "200") \(u)")
        return (Int(v["stato"] ?? "200")!, ["content-type": v["tipo"] ?? "application/json"], v["corpo64"].flatMap { Data(base64Encoded: $0) } ?? Data((v["corpo"] ?? "").utf8))
    }
    private func pagina(_ u: String) -> [String: String]? { l.lock(); defer { l.unlock() }; pagine += 1; return rete[u] ?? rete.filter { $0.key.hasSuffix("*") && u.hasPrefix($0.key.dropLast()) }.max { $0.key.count < $1.key.count }?.value }
}
