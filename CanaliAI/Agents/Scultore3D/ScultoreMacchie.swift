/*
 Derivato da TripoSplat (https://github.com/VAST-AI-Research/TripoSplat), riscritto in Swift per MLX. Vale anche per Idol di Speri Labs, che ne usa la stessa rete.

 MIT License - Copyright (c) 2026 VAST
 Il testo intero, con le licenze dei modelli, e' in Resources/Licenze-disegno/Licenza-TripoSplat-MIT.txt.
 */

import Foundation
#if canImport(MLX)
import MLX
#endif

/// L'oggetto finito: una nuvola di macchie colorate e morbide, che da ogni lato si vede come una cosa piena.
/// `splat`: il formato .splat che leggono tutti, 32 byte a macchia, dalla piu' importante alla meno (chi ha poco spazio puo' prendere solo l'inizio):
/// posizione x y z e ampiezza x y z (6 Float32), colore e opacita' (4 byte), giro w x y z (4 byte, valore * 128 + 128). Little endian.
/// Gli assi del file sono quelli di save_splat, il programma di chi ha fatto la rete: y va in giu', il davanti sta verso +x, attorno all'origine, dentro un cubo di lato 1.
/// Nella scena (y in su, davanti verso z) si passa con (x, y, z) -> (z, -y, x): lo fa cs-macchie.js. Tutto il resto qui sotto e' gia' negli assi della scena.
struct Statua: Sendable {
    var splat: Data
    var macchie: Int
    /// Gli angoli della parte che si vede (senza gli aloni): i piedi sono a minimo[1].
    var minimo, massimo: [Float]
    /// Da dove la rete crede che sia presa l'immagine, in radianti: `giro` attorno a Y partendo dal davanti, `altezza` sopra l'orizzonte.
    var giro: Float = 0, altezza: Float = 0
    static let alto = "y", davanti = "z", altoNelFile = "-y", davantiNelFile = "x", byte = 32

    var misure: [Float] { zip(massimo, minimo).map(-) }
}

/// Il caso, uguale a parita' di seme anche sul processore (SplitMix64).
struct ScultoreSorte {
    var stato: UInt64
    mutating func prossimo() -> Float {
        stato &+= 0x9E37_79B9_7F4A_7C15
        var z = stato
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Float((z ^ (z >> 31)) >> 40) / 16_777_216
    }
}

/// Le macchie, da quello che dicono le reti. Solo conti, senza MLX: si prova da solo.
enum ScultoreMacchie {
    static let perPunto = 32, livelli = 8

    /// Quante copie di `n` vanno a ognuno degli otto figli, a passo regolare partendo da un punto a caso.
    static func dividi(_ p: [Float], _ n: Int, _ caso: Float) -> [Int] {
        var su = [Float](repeating: 0, count: p.count), s: Float = 0
        let tot = p.reduce(0) { $0 + max(0, $1) }
        for i in p.indices { s += tot > 0 ? max(0, p[i]) / tot : 1 / Float(p.count); su[i] = min(1, s) }
        var out = [Int](repeating: 0, count: p.count), j = 0
        for i in 0..<n {
            let u = min(1, caso / Float(n) + Float(i) / Float(n))
            while j < p.count - 1, su[j] < u { j += 1 }
            out[j] += 1
        }
        return out
    }

    /// Dove mettere i punti: si parte da un cubo solo, e otto volte si chiede alla rete quanta parte dell'oggetto sta in ognuno degli otto cubetti.
    /// `chiedi` (centri in fila x y z, cubetti per lato del livello sotto) -> otto probabilita' per centro.
    static func punti(_ quanti: Int, _ caso: inout ScultoreSorte, chiedi: ([Float], Int) throws -> [Float]) rethrows -> [Float] {
        var celle: [(x: Int, y: Int, z: Int, n: Int)] = [(0, 0, 0, quanti)]
        for l in 1...livelli {
            let meta = Float(1 << (l - 1))
            func centro(_ k: Int) -> Float { (Float(k) + 0.5) / meta }
            let p = try chiedi(celle.flatMap { [centro($0.x), centro($0.y), centro($0.z)] }, 1 << l)
            var sotto: [(x: Int, y: Int, z: Int, n: Int)] = []
            for (i, c) in celle.enumerated() {
                let figli = dividi(Array(p[(i * 8)..<(i * 8 + 8)]), c.n, caso.prossimo())
                for (f, n) in figli.enumerated() where n > 0 { sotto.append((x: c.x * 2 + (f & 1), y: c.y * 2 + (f >> 1 & 1), z: c.z * 2 + (f >> 2 & 1), n: n)) }
            }
            celle = sotto
        }
        let lato = Float(1 << livelli)
        var out: [Float] = []
        out.reserveCapacity(quanti * 3)
        for c in celle { for _ in 0..<c.n { for k in [c.x, c.y, c.z] { out.append((Float(k) + caso.prossimo()) / lato) } } }
        return out
    }

    /// Da `punti` (x y z fra 0 e 1) e dalle 480 uscite di ognuno (32 macchie per 15 numeri) alla statua. `sparsi`: i 32 scostamenti fissi, `ampio`: quanto si allontanano.
    static func statua(_ punti: [Float], _ h: [Float], sparsi: [Float], ampio: Float) -> Statua {
        func morbido(_ x: Float) -> Float { x > 30 ? x : log1p(exp(x)) }
        func opaco(_ x: Float) -> Float { 1 / (1 + exp(-x)) }
        func ottavo(_ x: Float) -> UInt8 { x.isFinite ? UInt8(max(0, min(255, x))) : 0 }
        let g = perPunto, base = log(expm1(Float(0.004))), velo = log(Float(0.1) / 0.9), n = punti.count / 3
        var righe: [(peso: Float, dati: [Float], byte: [UInt8])] = []
        righe.reserveCapacity(n * g)
        var (lo, hi) = ([Float](repeating: .infinity, count: 3), [Float](repeating: -.infinity, count: 3))
        for i in 0..<n {
            let b = i * g * 15
            for j in 0..<g {
                let o = opaco(h[b + g * 13 + j] + velo)
                guard o.isFinite, o * 255 >= 1 else { continue }     // invisibile
                let largo = 0.75 * morbido(h[b + g * 14 + j] + ampio)
                let p = (0..<3).map { (a: Int) -> Float in punti[i * 3 + a] - 0.5 + tanhf(h[b + j * 3 + a] + sparsi[j * 3 + a]) * largo }
                let s = (0..<3).map { (k: Int) -> Float in let a = morbido(h[b + g * 6 + j * 3 + k] + base); return (a * a + 0.0009 * 0.0009).squareRoot() }
                let c = (0..<3).map { (k: Int) -> UInt8 in ottavo((h[b + g * 3 + j * 3 + k] * Float(0.28209479177387814) + 0.5) * 255) }
                let r = b + g * 9 + j * 4, w = h[r] * 0.1 + 1, x = h[r + 1] * 0.1, y = h[r + 2] * 0.1, z = h[r + 3] * 0.1
                // la rete ha l'alto su z e il davanti su x: nel file (x, y, z) -> (x, -z, y), un quarto di giro attorno a x
                let q: [Float] = [w - x, x + w, y - z, z + y], l = max(1e-12, q.reduce(Float(0)) { $0 + $1 * $1 }.squareRoot())
                let dove = [p[0], -p[2], p[1]], scena = [p[1], p[2], p[0]]
                guard (dove + s).allSatisfy(\.isFinite) else { continue }
                if o > 0.3 { for a in 0..<3 { lo[a] = min(lo[a], scena[a]); hi[a] = max(hi[a], scena[a]) } }
                righe.append((o * s[0] * s[1] * s[2], dove + s, c + [UInt8(o * 255)] + q.map { ottavo($0 / l * 128 + 128) }))
            }
        }
        var d = Data(capacity: righe.count * Statua.byte)
        for r in righe.sorted(by: { $0.peso > $1.peso }) { r.dati.withUnsafeBytes { d.append(contentsOf: $0) }; d.append(contentsOf: r.byte) }
        return lo[0].isFinite ? Statua(splat: d, macchie: righe.count, minimo: lo, massimo: hi) : Statua(splat: d, macchie: righe.count, minimo: [0, 0, 0], massimo: [0, 0, 0])
    }

    /// I cinque numeri della camera: la direzione da cui si guarda, negli assi della rete (alto z, davanti x).
    static func vista(_ c: [Float]) -> (giro: Float, altezza: Float) {
        let l = (c[0] * c[0] + c[1] * c[1] + c[2] * c[2]).squareRoot()
        return l > 1e-6 ? (atan2(c[1], c[0]), asin(max(-1, min(1, c[2] / l)))) : (0, 0)
    }
}

#if canImport(MLX)
/// Il decodificatore: prima l'albero che trova dove sta l'oggetto, poi la rete che da ogni punto fa 32 macchie. Il secondo si legge uno strato alla volta.
enum ScultoreForma {
    struct Misure { var dim = 1024, teste = 16, albero = 4, macchie = 16, latente = 16 }

    /// Le caselle guardano altre caselle (`contesto`), o se stesse.
    private struct Sguardo {
        let q: ScultoreLineare?, kv, o: ScultoreLineare, nq, nk: MLXArray, teste: Int
        init(_ p: ScultorePesi, _ n: String, _ m: Misure, contesto: Bool) throws {
            let d = m.dim, forma = [m.teste, d / m.teste]
            q = contesto ? try ScultoreLineare(p, n + ".to_q", d, d) : nil
            kv = contesto ? try ScultoreLineare(p, n + ".to_kv", m.latente, d * 2) : try ScultoreLineare(p, n + ".to_qkv", d, d * 3)
            o = try ScultoreLineare(p, n + ".to_out", d, d)
            (nq, nk, teste) = (try p.prendi(n + ".q_rms_norm.gamma", forma), try p.prendi(n + ".k_rms_norm.gamma", forma), m.teste)
        }
        func callAsFunction(_ x: MLXArray, _ contesto: MLXArray?) -> MLXArray {
            let s = x.dim(0), y = kv(contesto ?? x).reshaped([(contesto ?? x).dim(0), q == nil ? 3 : 2, teste, -1]), i = q == nil ? 1 : 0
            let a = q.map { $0(x).reshaped([s, teste, -1]) } ?? y[0..., 0]
            return o(ScultoreConti.attenzione(ScultoreConti.unita(a, nq, tipo: x.dtype), ScultoreConti.unita(y[0..., i], nk, tipo: x.dtype), y[0..., i + 1], 0..<s))
        }
    }
    private struct Strato {
        let se: Sguardo?, norma: ScultoreNorma?, altri: Sguardo, su, giu: ScultoreLineare
        init(_ p: ScultorePesi, _ n: String, _ m: Misure, intero: Bool) throws {
            se = intero ? try Sguardo(p, n + ".self_attn", m, contesto: false) : nil
            norma = intero ? try ScultoreNorma(p, n + ".norm2", m.dim, eps: 1e-6) : nil
            altri = try Sguardo(p, n + ".cross_attn", m, contesto: true)
            (su, giu) = (try ScultoreLineare(p, n + ".mlp.mlp.0", m.dim, m.dim * 4), try ScultoreLineare(p, n + ".mlp.mlp.2", m.dim * 4, m.dim))
        }
        private func mlp(_ x: MLXArray) -> MLXArray { giu(ScultoreConti.gelu(su(x))) }
        private func n(_ x: MLXArray) -> MLXArray { MLXFast.layerNorm(x, eps: 1e-6) }
        /// Per le macchie: guarda se stesso, poi l'oggetto.
        func macchie(_ x: MLXArray, _ c: MLXArray) -> MLXArray {
            let a = x + se!(n(x), nil), b = a + altri(norma!(a), c)
            return b + mlp(n(b))
        }
        /// Per l'albero: solo l'oggetto, sapendo a che livello siamo.
        func albero(_ x: MLXArray, _ c: MLXArray, _ t: [MLXArray]) -> MLXArray {
            let h = n(x), a = x + altri(h + h * t[1] + t[0], c) * t[2], k = n(a)
            return a + mlp(k + k * t[4] + t[3]) * t[5]
        }
    }
    /// Un punto nello spazio, in numeri per la rete.
    private struct Entrata {
        let dentro, strato: ScultoreLineare, d: Int
        init(_ p: ScultorePesi, _ n: String, _ m: Misure) throws { (dentro, strato, d) = (try ScultoreLineare(p, n + ".in_proj", 3, m.dim), try ScultoreLineare(p, n + ".input_layer", m.dim, m.dim), m.dim) }
        func callAsFunction(_ p: [Float]) -> MLXArray {
            let k = d / 6
            return strato(dentro(MLXArray(p, [p.count / 3, 3])) + ScultoreConti.ondePosti(p, (0..<k).map { powf(2, 10 * Float($0) / Float(k - 1)) }, d))
        }
    }

    final class Albero {
        private let entra: Entrata, livello1, livello2, modula, esce: ScultoreLineare, strati: [Strato], m: Misure, tipo: DType
        init(_ p: ScultorePesi, _ m: Misure = Misure(), tipo: DType = .float16) throws {
            let d = m.dim
            (self.m, self.tipo, entra) = (m, tipo, try Entrata(p, "octree", m))
            (livello1, livello2) = (try ScultoreLineare(p, "octree.l_embedder.mlp.0", 256, d), try ScultoreLineare(p, "octree.l_embedder.mlp.2", d, d))
            (modula, esce) = (try ScultoreLineare(p, "octree.adaLN_modulation.1", d, d * 6), try ScultoreLineare(p, "octree.out_proj", d, 8))
            strati = try (0..<m.albero).map { try Strato(p, "octree.blocks.\($0)", m, intero: false) }
        }
        /// Otto numeri per centro, non ancora probabilita'.
        func chiedi(_ centri: [Float], _ lato: Int, _ latente: MLXArray) throws -> MLXArray {
            let t = modula(ScultoreConti.silu(livello2(ScultoreConti.silu(livello1(ScultoreConti.onde(Double(lato), base: 1024, giri: 2 * Double.pi)))))).asType(tipo), d = m.dim
            var x = entra(centri).asType(tipo)
            for s in strati { x = s.albero(x, latente, (0..<6).map { t[($0 * d)..<(($0 + 1) * d)] }); try checkedEval(x) }
            return esce(MLXFast.layerNorm(x.asType(.float32), eps: 1e-5))
        }
    }

    static func verifica(_ p: ScultorePesi, _ m: Misure = Misure()) throws -> [String] {
        _ = try Albero(p, m); _ = try coda(p, m)
        for i in 0..<m.macchie { _ = try Strato(p, "gs.blocks.\(i)", m, intero: true) }
        return p.avanzi
    }
    private static func coda(_ p: ScultorePesi, _ m: Misure) throws -> (entra: Entrata, esce: ScultoreLineare, sparsi: MLXArray, ampio: MLXArray) {
        let g = ScultoreMacchie.perPunto
        return (try Entrata(p, "gs", m), try ScultoreLineare(p, "gs.out_proj", m.dim, g * 15), try p.prendi("gs.points_offset_perturbation", [g, 3]).asType(.float32), try p.prendi("gs.base_offset_scale", []).asType(.float32))
    }

    /// Dove sta ogni oggetto: `quanti` punti (x y z fra 0 e 1) per ognuno.
    static func trova(_ latenti: [MLXArray], _ p: ScultorePesi, quanti: Int, seme: UInt64, _ m: Misure = Misure(), tipo: DType = .float16, fermo: () throws -> Void) throws -> [[Float]] {
        let a = try Albero(p, m, tipo: tipo)
        return try latenti.enumerated().map { i, z in
            var caso = ScultoreSorte(stato: seme &+ UInt64(i))
            return try ScultoreMacchie.punti(max(1, quanti), &caso) { centri, lato in
                try fermo()
                let q = softmax(try a.chiedi(centri, lato, z.asType(tipo)), axis: -1)
                try checkedEval(q)
                return q.asArray(Float.self)
            }
        }
    }
    /// Che aspetto ha ognuno di quei punti: 32 macchie.
    static func vesti(_ punti: [[Float]], _ latenti: [MLXArray], _ p: ScultorePesi, _ m: Misure = Misure(), tipo: DType = .float16, fermo: () throws -> Void) throws -> [Statua] {
        let c = try coda(p, m)
        var x = punti.map { c.entra($0).asType(tipo) }
        try checkedEval(x)
        for i in 0..<m.macchie {
            try fermo()
            let s = try Strato(p, "gs.blocks.\(i)", m, intero: true)
            for j in x.indices { x[j] = s.macchie(x[j], latenti[j].asType(tipo)); try checkedEval(x[j]) }
        }
        return try x.indices.map { j in
            let h = c.esce(MLXFast.layerNorm(x[j].asType(.float32), eps: 1e-5))
            try checkedEval(h, c.sparsi, c.ampio)
            return ScultoreMacchie.statua(punti[j], h.asArray(Float.self), sparsi: c.sparsi.asArray(Float.self), ampio: c.ampio.item(Float.self))
        }
    }
    /// I punti compressi di ogni oggetto diventano statue, tutte in fila. `quante` macchie, multiplo di 32.
    static func apri(_ oggetti: [MLXArray], _ file: URL, quante: Int, seme: UInt64, _ m: Misure = Misure(), fermo: () throws -> Void) throws -> [Statua] {
        try withError { errore in
            let p = try ScultorePesi(file), dove = try trova(oggetti, p, quanti: quante / ScultoreMacchie.perPunto, seme: seme, m, fermo: fermo)
            Memory.clearCache()
            let s = try vesti(dove, oggetti, p, m, fermo: fermo)
            try errore.check()
            return s
        }
    }
}
#endif
