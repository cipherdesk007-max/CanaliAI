import Foundation

/// I modelli 3D liberi: un elenco dentro l'app (archivio3d.txt, fatto da tools/archivio3d/indice.py) dice quali ci sono per ogni nome inglese, il file si scarica quando serve.
/// Archivio: Objaverse 1.0 su Hugging Face. Niente chiavi, niente registrazione. Licenza e autore si rileggono dalla scheda del modello: se non e' piu' CC0 o CC BY non si usa.
struct Archivio3D: Sendable {
    struct Voce: Hashable, Sendable {
        var cartella: Int, codice: String
        var pagina: String { "https://sketchfab.com/3d-models/\(codice)" }
        private var base: String { "https://huggingface.co/datasets/allenai/objaverse/resolve/main/" }
        private var c: String { "000-" + String(repeating: "0", count: 3 - String(cartella).count) + String(cartella) }
        var file: URL { URL(string: "\(base)glbs/\(c)/\(codice).glb")! }
        var scheda: URL { URL(string: "\(base)metadata/\(c).json.gz")! }
    }
    static let nomeArchivio = "Objaverse"
    let nomi: [String: [Voce]]

    init(_ testo: String) {
        var n: [String: [Voce]] = [:]
        for r in testo.split(separator: "\n") {
            let k = r.split(separator: "\t"); guard k.count == 2 else { continue }
            n[String(k[0])] = k[1].split(separator: " ").compactMap { v in
                let p = v.split(separator: "/"); guard p.count == 2, let c = Int(p[0]), (0..<160).contains(c), p[1].count == 32, p[1].allSatisfy({ $0.isHexDigit }) else { return nil }
                return Voce(cartella: c, codice: String(p[1]))
            }
        }
        nomi = n
    }

    private static func piano(_ s: String) -> String { Scultura.piatto(s).split(separator: " ").filter { !["the", "a", "an", "of"].contains($0) }.joined(separator: " ") }
    /// Il nome dell'elenco per un nome inglese: uguale, al singolare, o la cosa in fondo ("steam locomotive" e' una locomotive). nil = non c'e'.
    func nome(_ inglese: String) -> String? {
        let s = Self.piano(inglese), w = s.split(separator: " ").map(String.init)
        guard let u = w.last else { return nil }
        var prove = [s]
        func singolare(_ x: String) -> [String] {
            guard x.count > 3, x.hasSuffix("s"), !x.hasSuffix("ss") else { return [] }
            return x.hasSuffix("es") ? [String(x.dropLast()), String(x.dropLast(2))] : [String(x.dropLast())]
        }
        let testa = w.dropLast().joined(separator: " ")
        for x in singolare(u) { prove.append(testa.isEmpty ? x : testa + " " + x) }
        if w.count > 2 { prove.append(w.suffix(2).joined(separator: " ")) }
        if w.count > 1 { prove.append(w.joined()); prove.append(u); prove += singolare(u) }
        return prove.first { !(nomi[$0] ?? []).isEmpty }
    }
    func cerca(_ inglese: String) -> [Voce] { nome(inglese).flatMap { nomi[$0] } ?? [] }
    /// Gli altri nomi della stessa cosa: portano agli stessi modelli (fridge, refrigerator).
    func altri(_ inglese: String) -> [String] { guard let n = nome(inglese), let v = nomi[n] else { return [] }; return nomi.filter { $0.key != n && $0.value == v }.map(\.key).sorted() }

    /// La scheda di un modello dentro la cartella gia' aperta (circa 20 MB di JSON): si cerca solo la sua, senza leggere le altre cinquemila.
    static func credito(_ v: Voce, in d: Data) -> SoggettoCreato.Credito? {
        guard let q = d.range(of: Data("\"\(v.codice)\": {".utf8)) ?? d.range(of: Data("\"\(v.codice)\":{".utf8)) else { return nil }
        var fondo = 0, dentro = false, salta = false, i = q.upperBound - 1
        let da = i
        while i < d.endIndex, i - da < 400_000 {
            let b = d[i]
            if salta { salta = false } else if dentro { if b == 0x5C { salta = true } else if b == 0x22 { dentro = false } }
            else if b == 0x22 { dentro = true } else if b == 0x7B { fondo += 1 } else if b == 0x7D { fondo -= 1; if fondo == 0 { break } }
            i += 1
        }
        guard fondo == 0, i < d.endIndex, let j = try? JSONSerialization.jsonObject(with: d[da...i]) as? [String: Any], j["uid"] as? String == v.codice, j["isAgeRestricted"] as? Bool != true, let l = j["license"] as? String else { return nil }
        let u = j["user"] as? [String: Any], autore = pulito((u?["displayName"] as? String).flatMap { pulito($0).isEmpty ? nil : $0 } ?? u?["username"] as? String ?? "")
        guard ["by", "cc0"].contains(l), !autore.isEmpty else { return nil }
        let titolo = pulito(j["name"] as? String ?? "")
        return .init(id: "objaverse_" + v.codice, titolo: (titolo.isEmpty ? "modello 3D" : titolo) + " (semplificato)", autore: autore, licenza: l == "cc0" ? "CC0" : "CC BY 4.0", archivio: nomeArchivio, pagina: v.pagina)
    }
    /// Titolo e autore finiscono nella descrizione del video: una riga sola, senza indirizzi ne' segni di codice.
    static func pulito(_ s: String) -> String {
        String(s.replacingOccurrences(of: #"https?://\S+|www\.\S+|[<>{}\p{C}]"#, with: " ", options: .regularExpression).split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(120))
    }
    /// Una licenza provvisoria per il provino: prima di entrare nel video si legge quella vera.
    static func daLeggere(_ v: Voce) -> SoggettoCreato.Credito { .init(id: "objaverse_" + v.codice, titolo: "da leggere", autore: "da leggere", licenza: "CC BY 4.0", archivio: nomeArchivio, pagina: v.pagina) }

    #if canImport(Darwin)
    /// Apre un .gz (una sola parte, come quelli dell'archivio).
    static func apri(_ d: Data) -> Data? {
        let b = [UInt8](d.prefix(4096)); guard d.count > 20, b[0] == 0x1F, b[1] == 0x8B, b[2] == 8 else { return nil }
        var i = 10; let f = b[3]
        if f & 4 != 0 { guard b.count > 12 else { return nil }; i += 2 + Int(b[10]) + Int(b[11]) << 8 }
        for k: UInt8 in [8, 16] where f & k != 0 { while i < b.count, b[i] != 0 { i += 1 }; i += 1 }
        if f & 2 != 0 { i += 2 }
        guard i < d.count - 8 else { return nil }
        return try? NSData(data: d.subdata(in: d.startIndex + i..<d.endIndex - 8)).decompressed(using: .zlib) as Data
    }
    #endif
}
