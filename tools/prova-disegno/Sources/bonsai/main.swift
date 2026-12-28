import Foundation
import Metal
import MLX
// uso: bonsai sonda | bonsai disegna <cartella> <seme> <MB liberi finti, 0 = tanti> <lato> [indici] [--cpu]
setvbuf(stdout, nil, _IOLBF, 0)
var a = Array(CommandLine.arguments.dropFirst())
let cpu = a.contains("--cpu"); a.removeAll { $0 == "--cpu" }
if cpu { Device.setDefault(device: .cpu) }
if a.first == "sonda" {
    guard let d = MTLCreateSystemDefaultDevice() else { print("SONDA niente Metal"); exit(3) }
    print("SONDA", d.name, "unificata", d.hasUnifiedMemory, "consigliata MB", d.recommendedMaxWorkingSetSize >> 20, "blocco massimo MB", d.maxBufferLength >> 20)
    for (n, f) in [("apple5", MTLGPUFamily.apple5), ("apple6", .apple6), ("apple7", .apple7), ("apple8", .apple8), ("apple9", .apple9), ("metal3", .metal3)] { print("  famiglia", n, d.supportsFamily(f)) }
    // stessi conti su scheda grafica e processore: i pezzi che il motore usa davvero
    func conti(_ s: StreamOrDevice) -> [MLXArray] {
        let k = MLXRandom.split(key: MLXRandom.key(3), stream: .cpu)
        let w = MLXRandom.normal([512, 1024], key: k.0, stream: .cpu), x = MLXRandom.normal([1, 64, 1024], key: k.1, stream: .cpu)
        var r: [MLXArray] = []
        for (g, b) in [(128, 2), (64, 4)] {
            let q = quantized(w, groupSize: g, bits: b, stream: .cpu)
            r.append(quantizedMM(x.asType(.bfloat16, stream: .cpu), q.wq, scales: q.scales.asType(.bfloat16, stream: .cpu), biases: q.biases?.asType(.bfloat16, stream: .cpu), groupSize: g, bits: b, stream: s).asType(.float32, stream: s))
        }
        let y = x.reshaped([1, 8, 64, 128], stream: .cpu)
        r.append(MLXFast.scaledDotProductAttention(queries: y, keys: y, values: y, scale: 0.088, mask: .none, stream: s))
        let f = x.reshaped([1, 32, 32, 64], stream: .cpu), c = w[0..<64, 0..<576].reshaped([64, 3, 3, 64], stream: .cpu)
        r.append(conv2d(f, c, padding: 1, stream: s))
        return r
    }
    let (g, c) = (conti(.gpu), conti(.cpu)); eval(g + c)
    for (n, (x, y)) in zip(["2 bit", "4 bit", "attenzione", "conv"], zip(g, c)) { print("  ", n, "scarto massimo relativo", (abs(x - y).max() / abs(y).max()).item(Float.self)) }
    exit(0)
}
if a.first == "lente" {   // gli stessi disegni compressi del programma ufficiale, aperti dalla lente dell'app
    let lente = try PittoreLente(PittoreModello.cartella.appendingPathComponent("vae/diffusion_pytorch_model.safetensors"))
    for (n, z) in try loadArrays(url: URL(fileURLWithPath: a[1])) {
        for (c, t) in [("lente", nil), ("lentetasselli", 32)] as [(String, Int?)] {
            try FileManager.default.createDirectory(atPath: c, withIntermediateDirectories: true)
            try Data(try lente.colori(z.transposed(0, 2, 3, 1), tassello: t, fermo: {})).write(to: URL(fileURLWithPath: "\(c)/\(n).rgb"))
        }
    }
    exit(0)
}
struct Voce: Codable { var id: String, testo: String }
let voci = try JSONDecoder().decode([Voce].self, from: Data(contentsOf: URL(fileURLWithPath: "descrizioni.json")))
func riga(_ t: String, _ n: String) -> String { t.split(separator: "\n").first { $0.hasPrefix(n + ":") }.map { $0.dropFirst(n.count + 1).trimmingCharacters(in: .whitespaces) } ?? "" }
let frasi = voci.map { v in FiguraGenerata.testo(.init(cosa: v.id, inglese: riga(v.testo, "NOME").trimmingCharacters(in: CharacterSet(charactersIn: ".")), dentro: riga(v.testo, "VISTA") == "DENTRO", aspetto: riga(v.testo, "ASPETTO"))) }
if a.first == "frasi" { try JSONEncoder().encode(frasi).write(to: URL(fileURLWithPath: "frasi.json")); frasi.forEach { print("FRASE", $0) }; exit(0) }
let cartella = URL(fileURLWithPath: a[1]), seme = UInt64(a[2])!, lato = Int(a[4])!
let quali = a.count > 5 ? a[5].split(separator: ",").map { Int($0)! } : Array(voci.indices)
Livelli.liberiOra = Int64(a[3])! * MiB
UserDefaults.standard.removeObject(forKey: "disegnoAperto")
try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
Misura.avvia()
print("INIZIO", cartella.lastPathComponent, cpu ? "processore" : "scheda grafica", "lato", lato, "liberi", a[3])
let t0 = Date(); nonisolated(unsafe) var prima = t0
do {
    let png = try await Pittore.shared.disegna(quali.map { frasi[$0] }, lato: lato, seme: seme) { f, n in print(String(format: "  figura %d di %d, +%.2f s", f, n, Date().timeIntervalSince(prima))); prima = Date() }
    Misura.fase(nil)
    print(String(format: "TOTALE %.1f s per %d", Date().timeIntervalSince(t0), png.count))
    for (i, d) in zip(quali, png) { try d.write(to: cartella.appendingPathComponent(voci[i].id + ".png")) }
} catch { print("ERRORE", error, error.localizedDescription); exit(1) }
