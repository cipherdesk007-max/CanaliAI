import Foundation
// uso: posti <lavoro>   Un lavoro di lavori.json: gruppi di descrizioni con misura e seme. Il primo disegno e' quello che vale: nessuno si rifa'.
setvbuf(stdout, nil, _IOLBF, 0)
struct Voce: Codable { var id: String, testo: String }
struct Gruppo: Codable { var nome: String, largo: Int, alto: Int, seme: Int, sagoma: Bool, voci: [Voce] }
func u(_ s: String) -> URL { URL(fileURLWithPath: s) }
UserDefaults.standard.removeObject(forKey: "disegnoAperto"); Misura.avvia()
do {
    let S = try JSONDecoder().decode([String: [Gruppo]].self, from: Data(contentsOf: u("lavori.json")))
    for g in S[CommandLine.arguments[1]]! {
        let dove = "scena-\(g.nome)"; try FileManager.default.createDirectory(atPath: dove, withIntermediateDirectories: true)
        let t0 = Date()
        let P = try await Pittore.shared.disegna(g.voci.map(\.testo), lato: g.largo, alto: g.alto, seme: UInt64(g.seme)) { f, n in print("  disegno \(f) di \(n)") }
        Misura.fase(nil); let s = Date().timeIntervalSince(t0)
        print(String(format: "TOTALE %@ seme %d, %d x %d: %.1f s per %d = %.1f l'uno", g.nome, g.seme, g.largo, g.alto, s, P.count, s / Double(P.count)))
        for (v, d) in zip(g.voci, P) {
            let nome = "\(dove)/\(v.id)-s\(g.seme)"; try d.write(to: u(nome + ".png"))
            guard g.sagoma else { continue }
            guard let r = OcchioVision.scontorna(d, disegno: true) else { print("SAGOMA", nome, "nessuna"); continue }
            try r.maschera.write(to: u(nome + "-sagoma.jpg")); print("SAGOMA", nome, FiguraGenerata.difetto(r)?.dice ?? "BUONA")
        }
    }
} catch { print("ERRORE", error, error.localizedDescription); exit(1) }
