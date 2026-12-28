import Foundation
// La ricerca con gli archivi e le regole dell'app. Scrive cand/<id>-<n>.jpg e cand/elenco.json
struct Voce: Codable { var id: String, titoli: [String], nome: String, dentro: Bool, pezzi: [String] }
struct Foto: Codable { var id: String, n: Int, file: String, titolo: String, autore: String, licenza: String, pagina: String }
@main struct C { static func main() async throws {
    setvbuf(stdout, nil, _IOLBF, 0)
    let voci = try JSONDecoder().decode([Voce].self, from: Data(contentsOf: URL(fileURLWithPath: "soggetti.json"))), file = ReteImmagini(pausa: 1.5)
    // Commons da' poche ricerche al minuto a chi non si presenta: una alla volta, piano, e quando dice "aspetta" si aspetta quanto chiede
    let rete = ReteImmagini(pausa: 5) { q in
        for g in 0..<2 {
            let r: (Int, [String: String], Data)
            do { r = try await ReteImmagini.vera(q) } catch { print("  guasto", error); throw error }
            let pieno = Archivi.occupato(r.2)
            if r.0 != 200 || pieno { print("  stato", r.0, String(decoding: r.2.prefix(300), as: UTF8.self).replacingOccurrences(of: "\n", with: " ")) }
            guard r.0 == 429 || pieno, g < 1 else { return r }
            let s = min(180, (r.1["retry-after"].flatMap(Double.init) ?? 30) + 5); print("  aspetto", s, "s"); try await Task.sleep(nanoseconds: UInt64(s * 1e9))
        }
        throw URLError(.badServerResponse)
    }
    try FileManager.default.createDirectory(atPath: "cand", withIntermediateDirectories: true)
    guard let d = await rete.prendi(Archivi.soggetti(voci.flatMap(\.titoli))) else { print("ERRORE Wikipedia non risponde"); exit(1) }
    let per = Archivi.leggiSoggetti(d); var tutte: [Foto] = []
    for v in voci {
        guard let s = v.titoli.lazy.compactMap({ per[$0] }).first else { print("SENZA VOCE", v.id); continue }
        print("VOCE", v.id, s.nome, "|", s.inglese, "|", s.elemento, "|", s.descrizione)
        var c: [Candidata] = []
        func fila() -> Int { FotoRiferimento.ordina(c, s, nome: v.nome, dentro: v.dentro, pezzi: v.pezzi).count }
        guard let k = await rete.prendi(FotoRiferimento.categoria(s)).flatMap(FotoRiferimento.leggiCategoria) else { print("  senza categoria"); continue }
        let sotto = await rete.prendi(FotoRiferimento.sotto(k)).map { FotoRiferimento.leggiSotto($0, dentro: v.dentro, pezzi: v.pezzi) } ?? []
        let capo = k.split(separator: " ").last.map(String.init) ?? k
        print("  categoria", k, "| sotto", sotto)
        for n in Array(sotto.prefix(3)) + (v.dentro ? ["Cutaway \(capo.lowercased())"] : []) + [k] where fila() < 6 {
            var da: String?
            for g in 0..<(n == k ? 4 : 2) where g == 0 || da != nil {
                guard let r = await rete.prendi(FotoRiferimento.foto(di: n, da: da)) else { print("  non risponde", n); break }
                da = FotoRiferimento.seguito(r)
                // una foto di "motori spaccati" e' gia' uno spaccato: lo dice la categoria
                var l = Archivi.leggiCommons(r, ritrae: true); for i in l.indices { l[i].ordine = c.count + i; if n != k { l[i].parole += " | " + n.lowercased() } }
                c += l; print("  \(n): usabili", l.count, "libere", l.filter { !$0.licenza.obbligo }.count, "in fila", fila())
                for x in l where !x.licenza.obbligo { print("     ", x.credito.titolo.prefix(70), FotoRiferimento.voto(x, s, nome: v.nome, dentro: v.dentro, pezzi: v.pezzi) ?? -9) }
            }
        }
        let o = FotoRiferimento.ordina(c, s, nome: v.nome, dentro: v.dentro, pezzi: v.pezzi)
        for (n, x) in o.prefix(6).enumerated() {
            guard let j = await file.prendi(x.file) else { print("  foto non presa", n); continue }
            let f = "cand/\(v.id)-\(n).jpg"; try j.write(to: URL(fileURLWithPath: f))
            tutte.append(.init(id: v.id, n: n, file: f, titolo: x.credito.titolo, autore: x.credito.autore, licenza: x.licenza.nome, pagina: x.credito.pagina))
            print("CAND", v.id, n, x.credito.titolo.prefix(90), "|", x.licenza.nome, "|", x.credito.pagina)
        }
    }
    try JSONEncoder().encode(tutte).write(to: URL(fileURLWithPath: "cand/elenco.json"))
} }
