import Foundation
// uso: posti fondali <a|b>  |  posti figure
setvbuf(stdout, nil, _IOLBF, 0)
struct Figura: Codable { var id: String, testo: String, corrette: [String: String] }
let A = CommandLine.arguments, fm = FileManager.default, dove = A[1] == "figure" ? "figure" : "fondali-\(A[2])"
func u(_ s: String) -> URL { URL(fileURLWithPath: s) }
try fm.createDirectory(atPath: dove, withIntermediateDirectories: true)
UserDefaults.standard.removeObject(forKey: "disegnoAperto"); Misura.avvia()
func disegna(_ t: [String], _ l: Int, _ h: Int, _ seme: UInt64) async throws -> [Data] {
    let t0 = Date(); nonisolated(unsafe) var prima = t0
    let p = try await Pittore.shared.disegna(t, lato: l, alto: h, seme: seme) { f, n in print(String(format: "  disegno %d di %d, +%.1f s", f, n, Date().timeIntervalSince(prima))); prima = Date() }
    Misura.fase(nil); print(String(format: "TOTALE %@ %d x %d: %.1f s per %d", dove, l, h, Date().timeIntervalSince(t0), p.count)); return p
}
func dice(_ s: Scontorno) -> String { String(format: "area %.2f bordi %d unico %.2f lato %d testo %.3f", s.area, s.bordi, s.unico, s.lato, s.testo) + " volti \(s.volti) persone \(s.persone) guasto \(s.guasto?.rawValue ?? "no")" }
func chiave(_ d: FiguraGenerata.Difetto) -> String { String(describing: d).components(separatedBy: "(")[0] }
do {
    if A[1] == "fondali" {
        let P = try JSONDecoder().decode([Posto].self, from: Data(contentsOf: u("posti.json"))), T = P.map { A[2] == "a" ? Fondale.a($0) : A[2] == "b" ? Fondale.b($0) : Fondale.c($0) }
        for (p, t) in zip(P, T) { print("FRASE", dove, p.id, "|", t) }
        for (p, d) in zip(P, try await disegna(T, Fondale.largo, Fondale.alto, 7)) {
            try d.write(to: u("\(dove)/\(p.id).png"))
            // chi c'e' dentro, con lo stesso Vision dell'app: persone, volti, scritte
            print("VISTO", dove, p.id, OcchioVision.scontorna(d).map(dice) ?? "nessun soggetto davanti")
        }
    } else {
        // come FiguraGenerata.crea: disegno, sagoma, difetto; chi non va si rifa' una volta con la frase corretta. Manca l'occhio (il modello che dice che cosa ci vede)
        var giro = try JSONDecoder().decode([Figura].self, from: Data(contentsOf: u("figure.json"))).map { ($0, $0.testo) }
        for prova in 0..<2 where !giro.isEmpty {
            for (f, t) in giro { print("FRASE", prova, f.id, "|", t) }
            var rifare: [(Figura, String)] = []
            for ((f, _), d) in zip(giro, try await disegna(giro.map(\.1), FiguraGenerata.lato, FiguraGenerata.lato, 7 &+ UInt64(prova) &* 7919)) {
                let nome = "\(dove)/\(f.id)" + (prova == 0 ? "" : "-rifatta"); try d.write(to: u(nome + ".png"))
                guard let s = OcchioVision.scontorna(d, disegno: true) else { print("SAGOMA", nome, "nessuna"); rifare.append((f, f.corrette["sagoma"]!)); continue }
                try s.immagine.write(to: u(nome + "-ritaglio.jpg")); try s.maschera.write(to: u(nome + "-sagoma.jpg"))
                let no = FiguraGenerata.difetto(s); print("SAGOMA", nome, dice(s), "|", no?.dice ?? "BUONA")
                if let no { rifare.append((f, f.corrette[chiave(no)]!)) }
            }
            giro = rifare
        }
    }
} catch { print("ERRORE", error, error.localizedDescription); exit(1) }
