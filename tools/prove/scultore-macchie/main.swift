// Prove dello Scultore senza AI: la foto preparata, i punti nello spazio, il file .splat e i suoi assi.
//   swiftc -swift-version 5 CanaliAI/Agents/Scultore3D/{ScultoreMacchie,ScultoreFoto}.swift tools/prove/scultore-macchie/main.swift -o /tmp/prova && /tmp/prova
import Foundation

var errori = 0, fatte = 0
func prova(_ ok: Bool, _ cosa: String) { fatte += 1; if !ok { errori += 1; print("NO  \(cosa)") } }
typealias M = ScultoreMacchie

// dividere: la somma torna sempre, e va dove deve
var caso = ScultoreSorte(stato: 1)
for n in [1, 7, 100, 2048] {
    let p = (0..<8).map { _ in caso.prossimo() }, s = p.reduce(0, +), d = M.dividi(p.map { $0 / s }, n, caso.prossimo())
    prova(d.reduce(0, +) == n && zip(d, p).allSatisfy { abs(Float($0) - $1 / s * Float(n)) <= 1.01 }, "divisi \(n): \(d)")
}
prova(M.dividi([0, 0, 1, 0, 0, 0, 0, 0], 50, 0.5) == [0, 0, 50, 0, 0, 0, 0, 0], "tutto in uno")
prova(M.dividi([.nan, 0, 0, 0, 0, 0, 0, 0], 8, 0.5).reduce(0, +) == 8, "un numero rotto non fa perdere punti")

// l'albero: una palla. I punti devono starci dentro
var chieste = 0
let punti = M.punti(2048, &caso) { centri, lato in
    chieste += 1
    return stride(from: 0, to: centri.count, by: 3).flatMap { i -> [Float] in
        let q = Float(1) / Float(lato)
        let p = (0..<8).map { f -> Float in
            let x = centri[i] + (Float(f & 1) - 0.5) * q - 0.5, y = centri[i + 1] + (Float(f >> 1 & 1) - 0.5) * q - 0.5, z = centri[i + 2] + (Float(f >> 2 & 1) - 0.5) * q - 0.6
            return (x * x + y * y + z * z).squareRoot() < 0.3 + q * 0.5 ? 1 : 0
        }
        let s = p.reduce(0, +); return p.map { s > 0 ? $0 / s : 0.125 }
    }
}
let raggi = stride(from: 0, to: punti.count, by: 3).map { i -> Float in let x = punti[i] - 0.5, y = punti[i + 1] - 0.5, z = punti[i + 2] - 0.6; return (x * x + y * y + z * z).squareRoot() }
prova(punti.count == 2048 * 3 && chieste == 8 && raggi.max()! < 0.33, "palla: \(raggi.max()!) in \(chieste) livelli")

// una macchia sola visibile, rossa, in alto davanti a destra: la rete ha l'alto su z e il davanti su x
var h = [Float](repeating: 0, count: 480)
for j in 0..<32 { h[416 + j] = j == 5 ? 20 : -40 }        // opacita'
for k in 0..<3 { h[96 + 15 + k] = k == 0 ? 5 : -5 }       // colore
let s = M.statua([0.9, 0.7, 0.8], h, sparsi: [Float](repeating: 0, count: 96), ampio: 0)
prova(s.macchie == 1 && s.splat.count == 32 && s.misure == [0, 0, 0], "solo quella che si vede: \(s.macchie)")
let b = [UInt8](s.splat), f = s.splat.withUnsafeBytes { p in (0..<6).map { p.loadUnaligned(fromByteOffset: $0 * 4, as: Float.self) } }
prova(abs(f[0] - 0.4) < 1e-5 && abs(f[1] + 0.3) < 1e-5 && abs(f[2] - 0.2) < 1e-5, "nel file: davanti +x, alto -y: \(f)")
prova(abs(s.minimo[0] - 0.2) < 1e-5 && abs(s.minimo[1] - 0.3) < 1e-5 && abs(s.minimo[2] - 0.4) < 1e-5, "nella scena: destra, alto, davanti: \(s.minimo)")
prova(f[3...].allSatisfy { abs($0 - 0.0041) < 1e-4 } && b[24] == 255 && b[25] == 0 && b[27] == 255, "ampiezza e colore: \(f[3]) \(b[24...27])")
prova(Array(b[28...]) == [218, 218, 128, 128], "giro di un quarto attorno a x: \(b[28...])")
prova(M.statua([0.5, 0.5, 0.5], [Float](repeating: .nan, count: 480), sparsi: [Float](repeating: 0, count: 96), ampio: 0).macchie == 0, "numeri rotti: niente macchie, niente crash")
let v = M.vista([0, 2, 0, 1, 1]); prova(abs(v.giro - .pi / 2) < 1e-6 && v.altezza == 0 && M.vista([0, 0, 0, 0, 0]).giro == 0, "da dove si guarda")

// la foto: un quadrato bianco piccolo e storto finisce al centro, con aria attorno, sul nero
let (w, a) = (200, 100)
var rgb = [Float](repeating: 200, count: w * a * 3), alfa = [Float](repeating: 3, count: w * a)   // 3 = polvere del JPEG
for y in 20..<60 { for x in 140..<180 { alfa[y * w + x] = 255; for k in 0..<3 { rgb[(y * w + x) * 3 + k] = 255 } } }
let q = try ScultoreFoto.prepara(.init(v: rgb, w: w, h: a, c: 3), .init(v: alfa, w: w, h: a, c: 1), lato: 128)
let pieni = (0..<(128 * 128)).filter { q[$0 * 3] > 0.5 }, xs = pieni.map { $0 % 128 }, ys = pieni.map { $0 / 128 }
prova(q.count == 128 * 128 * 3 && abs(xs.min()! + xs.max()! - 127) <= 6 && abs(ys.min()! + ys.max()! - 127) <= 6, "al centro: \(xs.min()!)...\(xs.max()!), \(ys.min()!)...\(ys.max()!)")
prova(abs(Double(xs.max()! - xs.min()!) / 128 - 1 / 1.2) < 0.04 && q[0] == 0, "col 20% di aria, sul nero")
prova((try? ScultoreFoto.prepara(.init(v: rgb, w: w, h: a, c: 3), .init(v: [Float](repeating: 3, count: w * a), w: w, h: a, c: 1), lato: 128)) == nil, "niente oggetto: lo dice")
print(errori == 0 ? "ok: \(fatte) prove" : "\(errori) errori su \(fatte)"); exit(errori == 0 ? 0 : 1)
