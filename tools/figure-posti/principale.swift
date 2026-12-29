import Foundation
// uso: posti <stile> [<stile>...]   Stesse cose e stessi semi per ogni stile: 8 figure con due semi, 3 posti con uno. Nessuna si rifa'.
setvbuf(stdout, nil, _IOLBF, 0)
struct Voce: Codable { var id: String, testo: String }
struct Stile: Codable { var stile: String, figure: [Voce], posti: [Voce] }
let fm = FileManager.default
func u(_ s: String) -> URL { URL(fileURLWithPath: s) }
UserDefaults.standard.removeObject(forKey: "disegnoAperto"); Misura.avvia()
func disegna(_ nome: String, _ t: [String], _ l: Int, _ h: Int, _ seme: UInt64) async throws -> [Data] {
    let t0 = Date()
    let p = try await Pittore.shared.disegna(t, lato: l, alto: h, seme: seme) { f, n in print("  disegno \(f) di \(n)") }
    Misura.fase(nil); print(String(format: "TOTALE %@ seme %d, %d x %d: %.1f s per %d", nome, Int(seme), l, h, Date().timeIntervalSince(t0), p.count)); return p
}
func dice(_ s: Scontorno) -> String { String(format: "area %.2f bordi %d unico %.2f lato %d testo %.3f", s.area, s.bordi, s.unico, s.lato, s.testo) + " volti \(s.volti) persone \(s.persone) guasto \(s.guasto?.rawValue ?? "no")" }
do {
    let S = try JSONDecoder().decode([String: Stile].self, from: Data(contentsOf: u("stili.json")))
    for k in CommandLine.arguments.dropFirst() {
        guard let s = S[k] else { fatalError("stile \(k)") }
        let dove = "cartone-\(k)"; try fm.createDirectory(atPath: dove, withIntermediateDirectories: true)
        for seme in [UInt64(7), 7926] {
            for (f, d) in zip(s.figure, try await disegna(dove, s.figure.map(\.testo), FiguraGenerata.lato, FiguraGenerata.lato, seme)) {
                let nome = "\(dove)/\(f.id)-s\(seme)"; try d.write(to: u(nome + ".png"))
                guard let r = OcchioVision.scontorna(d, disegno: true) else { print("SAGOMA", nome, "nessuna"); continue }
                try r.immagine.write(to: u(nome + "-ritaglio.jpg")); try r.maschera.write(to: u(nome + "-sagoma.jpg"))
                print("SAGOMA", nome, dice(r), "|", FiguraGenerata.difetto(r)?.dice ?? "BUONA")
            }
        }
        for (f, d) in zip(s.posti, try await disegna(dove, s.posti.map(\.testo), 448, 672, 7)) {
            try d.write(to: u("\(dove)/\(f.id).png")); print("VISTO", dove, f.id, OcchioVision.scontorna(d).map(dice) ?? "nessun soggetto davanti")
        }
    }
} catch { print("ERRORE", error, error.localizedDescription); exit(1) }
