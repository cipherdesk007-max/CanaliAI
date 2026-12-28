import Foundation
import CoreGraphics
import ImageIO
import MLX
import UniformTypeIdentifiers
// uso: rif scegli | rif eco <lato> | rif disegna <cartella> <nuda|uguale|adatta> <lato foto> <MB liberi finti, 0 = tanti> [id,id]
setvbuf(stdout, nil, _IOLBF, 0)
let a = Array(CommandLine.arguments.dropFirst()), fm = FileManager.default
func u(_ s: String) -> URL { URL(fileURLWithPath: s) }
struct Voce: Codable { var id: String, titoli: [String], nome: String, dentro: Bool, pezzi: [String], colore: String? }
struct Foto: Codable { var id: String, n: Int, file: String, titolo: String, autore: String, licenza: String, pagina: String, cieca: String, vista: Bool, ok: Bool }
let voci = try JSONDecoder().decode([Voce].self, from: Data(contentsOf: u("soggetti.json")))
func scrivi(_ rgb: [UInt8], _ lato: Int, _ f: String) {
    let i = CGImage(width: lato, height: lato, bitsPerComponent: 8, bitsPerPixel: 24, bytesPerRow: lato * 3, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                    provider: CGDataProvider(data: Data(rgb) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    let d = CGImageDestinationCreateWithURL(u(f) as CFURL, UTType.png.identifier as CFString, 1, nil)!; CGImageDestinationAddImage(d, i, nil); CGImageDestinationFinalize(d)
}
func descritta(_ v: Voce) -> FiguraGenerata.Descrizione {
    var d = FiguraGenerata.Descrizione(cosa: v.id, inglese: v.nome, dentro: v.dentro, aspetto: (v.dentro ? "Inside: " : "Clearly visible: ") + v.pezzi.joined(separator: ", "), parti: [])
    d.colore = v.colore ?? ""; return d
}
func foto(_ v: Voce) -> PittoreFoto? {
    guard let i = try? Data(contentsOf: u("rif/\(v.id).jpg")), let m = try? Data(contentsOf: u("rif/\(v.id)-m.jpg")) else { return nil }
    return PittoreFoto(immagine: i, maschera: m, fondo: descritta(v).chiara ? 128 : 255)
}
switch a[0] {
case "scegli":
    try fm.createDirectory(atPath: "rif", withIntermediateDirectories: true)
    let scelte = try JSONDecoder().decode([String: [Foto]].self, from: Data(contentsOf: u("cand/scelte.json")))
    for v in voci {
        var presa = false
        for f in scelte[v.id] ?? [] where !presa {
            guard let s = OcchioVision.scontorna(try Data(contentsOf: u(f.file))) else { print("RITAGLIO", v.id, f.n, "nessuna sagoma"); continue }
            let no = FotoRiferimento.difetto(s)
            print("RITAGLIO", v.id, f.n, String(format: "area %.2f bordi %d unico %.2f lato %d testo %.3f", s.area, s.bordi, s.unico, s.lato, s.testo), "volti", s.volti, "persone", s.persone, no ?? "BUONA", "|", f.titolo.prefix(70), "|", f.licenza, "|", f.pagina)
            if no != nil { continue }
            try s.immagine.write(to: u("rif/\(v.id).jpg")); try s.maschera.write(to: u("rif/\(v.id)-m.jpg")); presa = true
            if let q = Pittore.riquadro(foto(v)!, 384) { scrivi(q, 384, "rif/\(v.id)-vista.png") }
        }
        if !presa { print("RITAGLIO", v.id, "NIENTE FOTO") }
    }
case "eco":
    let lato = Int(a[1])!, vae = PittoreModello.cartella.appendingPathComponent("vae/diffusion_pytorch_model.safetensors"); try fm.createDirectory(atPath: "eco", withIntermediateDirectories: true); Misura.avvia()
    var punti: [(String, [UInt8])] = voci.compactMap { v in foto(v).flatMap { Pittore.riquadro($0, lato) }.map { (v.id, $0) } }
    if punti.isEmpty { punti = [("sfumata", (0..<(lato * lato * 3)).map { UInt8(($0 / 3 % lato * 255 / lato + $0 % 3 * 60) % 256) })] }
    Misura.fase("impronta"); var z: [MLXArray] = []
    try autoreleasepool { let i = try PittoreLente.Impronta(vae); for p in punti { z.append(try i.comprimi(p.1, lato: lato, fermo: {})) } }
    Memory.clearCache(); Misura.fase("lente"); let l = try PittoreLente(vae)
    for (p, x) in zip(punti, z) {
        let r = try l.colori(x, fermo: {}), e = zip(r, p.1).reduce(0.0) { $0 + pow(Double($1.0) - Double($1.1), 2) } / Double(r.count)
        print("ECO", p.0, lato, String(format: "PSNR %.1f dB", 10 * log10(65025 / max(e, 1e-9))), "media", x.mean().item(Float.self), "varianza", x.variance().item(Float.self)); scrivi(r, lato, "eco/\(p.0)-\(lato).png")
    }
    Misura.fase(nil)
default:
    let dove = a[1], come = a[2], lf = Int(a[3])!, liberi = Int64(a[4])!, solo = a.count > 5 ? Set(a[5].split(separator: ",").map(String.init)) : nil
    let mie = voci.filter { solo?.contains($0.id) ?? true }.filter { foto($0) != nil }.map { v in (v, come == "nuda" ? nil : foto(v)) }
    let testi = mie.map { v, _ in come == "adatta" ? FotoRiferimento.testo(descritta(v)) : FiguraGenerata.testo(descritta(v)) }
    Livelli.liberiOra = liberi * MiB; Misura.conFoto = come != "nuda"; UserDefaults.standard.removeObject(forKey: "disegnoAperto")
    try fm.createDirectory(atPath: dove, withIntermediateDirectories: true); Misura.avvia(); print("INIZIO", dove, come, "foto", lf, "liberi", liberi, "figure", mie.count); if come != "uguale" { testi.forEach { print("FRASE", $0) } }
    let t0 = Date(); nonisolated(unsafe) var prima = t0
    do {
        // il motore aggiunge uno al seme a ogni figura: elenco uguale nelle prove da confrontare
        let png = try await Pittore.shared.disegna(testi, foto: mie.map(\.1), latoFoto: lf, lato: 512, seme: 7) { f, n in print(String(format: "  figura %d di %d, +%.1f s", f, n, Date().timeIntervalSince(prima))); prima = Date() }
        Misura.fase(nil); print(String(format: "TOTALE %@ %.1f s per %d", dove, Date().timeIntervalSince(t0), png.count))
        for (v, d) in zip(mie, png) { try d.write(to: u("\(dove)/\(v.0.id).png")) }
    } catch { print("ERRORE", error, error.localizedDescription); exit(1) }
}
