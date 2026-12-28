import Foundation
import Metal
import MLX
// uso: scultura sonda | scultura ritaglia | scultura scolpisci <idolTurbo|tripoSplat> <MB liberi finti, 0 = tanti> [figure, separate da virgola] [--cpu]
setvbuf(stdout, nil, _IOLBF, 0)
var a = Array(CommandLine.arguments.dropFirst())
let cpu = a.contains("--cpu"); a.removeAll { $0 == "--cpu" }
if cpu { Device.setDefault(device: .cpu) }
func u(_ s: String) -> URL { URL(fileURLWithPath: s) }
let tutte = ["motore", "cuore", "ape", "frigo", "piramide", "pane", "occhio", "sottomarino"]
switch a.first {
case "sonda":
    guard let d = MTLCreateSystemDefaultDevice() else { print("SONDA niente Metal"); exit(3) }
    print("SONDA", d.name, "consigliata MB", d.recommendedMaxWorkingSetSize >> 20, "blocco massimo MB", d.maxBufferLength >> 20)
    // stessi conti a 16 bit su scheda grafica e processore: i pezzi che il motore usa davvero
    func conti(_ s: StreamOrDevice) -> [MLXArray] {
        let k = MLXRandom.split(key: MLXRandom.key(3), stream: .cpu)
        let w = MLXRandom.normal([1024, 1024], key: k.0, stream: .cpu), x = MLXRandom.normal([1, 64, 1024], key: k.1, stream: .cpu), y = x.reshaped([1, 8, 64, 128], stream: .cpu)
        return [matmul(x.asType(.float16, stream: .cpu), w.asType(.float16, stream: .cpu), stream: s).asType(.float32, stream: s), MLXFast.scaledDotProductAttention(queries: y, keys: y, values: y, scale: 0.088, mask: .none, stream: s)]
    }
    let (g, c) = (conti(.gpu), conti(.cpu)); eval(g + c)
    for (n, (x, y)) in zip(["prodotto", "attenzione"], zip(g, c)) { print("  ", n, "scarto massimo relativo", (abs(x - y).max() / abs(y).max()).item(Float.self)) }
case "ritaglia":   // Vision vero e la pulizia dell'app: e' la parte che su Linux non si e' mai vista
    try FileManager.default.createDirectory(at: u("ritagli"), withIntermediateDirectories: true)
    for n in tutte.flatMap({ ["\($0)-bianco", "\($0)-grigio"] }) {
        let d = try Data(contentsOf: u("figure/\(n).jpg")), t0 = Date()
        for (come, pulito) in [("vision", false), ("pulito", true)] {
            guard let s = OcchioVision.scontorna(d, disegno: pulito) else { print("RITAGLIO", n, come, "niente"); continue }
            print("RITAGLIO", n, come, String(format: "area %.3f, bordi %d, unico %.3f, lato %d, guasto %@, %.2f s", s.area, s.bordi, s.unico, s.lato, s.guasto?.rawValue ?? "-", Date().timeIntervalSince(t0)))
            try s.immagine.write(to: u("ritagli/\(n)-\(come).foto.jpg")); try s.maschera.write(to: u("ritagli/\(n)-\(come).maschera.jpg")); try s.daGuardare.write(to: u("ritagli/\(n)-\(come).jpg"))
        }
    }
case "scolpisci":
    let rete = a[1], quali = a.count > 3 ? a[3].split(separator: ",").map(String.init) : tutte
    UserDefaults.standard.set(rete, forKey: ScultoreModello.chiaveScelta); UserDefaults.standard.removeObject(forKey: "sculturaAperta")
    Livelli.liberiOra = Int64(a[2])! * MiB
    guard ScultoreModello.scelta.rawValue == rete, Scultore3D.pronto else { print("ERRORE mancano i pesi di", rete); exit(2) }
    let dove = rete + (a[2] == "0" ? "" : "-poca"); try FileManager.default.createDirectory(at: u(dove), withIntermediateDirectories: true)
    // come nell'app: si parte dal disegno sul bianco, e dal grigio se il bianco non si ritaglia bene
    let figure = try quali.map { n -> (nome: String, immagine: Data, maschera: Data) in
        for f in ["bianco", "grigio"] {
            guard let s = OcchioVision.scontorna(try Data(contentsOf: u("figure/\(n)-\(f).jpg")), disegno: true), s.guasto == nil || f == "grigio" else { continue }
            print("FIGURA", n, f, s.guasto?.rawValue ?? "buona"); return (n, s.immagine, s.maschera)
        }
        print("ERRORE", n, "non si ritaglia"); exit(1)
    }
    Misura.avvia()
    print("INIZIO", dove, cpu ? "processore" : "scheda grafica")
    let t0 = Date()
    do {
        let s = try await Scultore3D.shared.scolpisci(figure.map { ($0.immagine, $0.maschera) }, seme: 7) { f, n in print(String(format: "  passo %d di %d, %.1f s", f, n, Date().timeIntervalSince(t0))) }
        Misura.fase(nil)
        print(String(format: "TOTALE %@ %.1f s per %d", dove, Date().timeIntervalSince(t0), s.count))
        for (f, x) in zip(figure, s) {
            guard let x else { print("STATUA", f.nome, "niente"); continue }
            print("STATUA", f.nome, x.macchie, "macchie, misure", x.misure, "giro", x.giro, "altezza", x.altezza); try x.splat.write(to: u("\(dove)/\(f.nome).splat"))
        }
    } catch { print("ERRORE", error, error.localizedDescription); exit(1) }
default: print("uso: scultura sonda | ritaglia | scolpisci"); exit(64)
}
