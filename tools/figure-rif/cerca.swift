import Foundation
// La ricerca con gli archivi e le regole dell'app. Scrive cand/<id>-<n>.jpg e cand/elenco.json
struct Voce: Codable { var id: String, titoli: [String], nome: String, dentro: Bool, pezzi: [String] }
struct Foto: Codable { var id: String, n: Int, file: String, titolo: String, autore: String, licenza: String, pagina: String }
@main struct C { static func main() async throws {
    setvbuf(stdout, nil, _IOLBF, 0)
    let voci = try JSONDecoder().decode([Voce].self, from: Data(contentsOf: URL(fileURLWithPath: "soggetti.json"))), rete = ReteImmagini(pausa: 1)
    try FileManager.default.createDirectory(atPath: "cand", withIntermediateDirectories: true)
    guard let d = await rete.prendi(Archivi.soggetti(voci.flatMap(\.titoli))) else { print("ERRORE Wikipedia non risponde"); exit(1) }
    let per = Archivi.leggiSoggetti(d); var tutte: [Foto] = []
    for v in voci {
        guard let s = v.titoli.lazy.compactMap({ per[$0] }).first else { print("SENZA VOCE", v.id); continue }
        print("VOCE", v.id, s.nome, "|", s.inglese, "|", s.elemento, "|", s.descrizione)
        var c: [Candidata] = []
        for q in FotoRiferimento.domande(s, nome: v.nome, dentro: v.dentro, pezzi: v.pezzi) {
            guard let r = await rete.prendi(q.url) else { print("  non risponde", q.url.absoluteString.prefix(300)); continue }
            let l = Archivi.leggiCommons(r, ritrae: q.ritrae); c += l
            print("  trovate", l.count, URLComponents(url: q.url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "gsrsearch" }!.value!.prefix(60))
        }
        let o = FotoRiferimento.ordina(c, s, nome: v.nome, dentro: v.dentro, pezzi: v.pezzi)
        for (n, x) in o.prefix(6).enumerated() {
            guard let j = await rete.prendi(x.file) else { print("  foto non presa", n); continue }
            let f = "cand/\(v.id)-\(n).jpg"; try j.write(to: URL(fileURLWithPath: f))
            tutte.append(.init(id: v.id, n: n, file: f, titolo: x.credito.titolo, autore: x.credito.autore, licenza: x.licenza.nome, pagina: x.credito.pagina))
            print("CAND", v.id, n, x.credito.titolo.prefix(90), "|", x.licenza.nome, "|", x.credito.pagina)
        }
    }
    try JSONEncoder().encode(tutte).write(to: URL(fileURLWithPath: "cand/elenco.json"))
} }
