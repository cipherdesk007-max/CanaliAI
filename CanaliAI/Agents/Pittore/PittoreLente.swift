/*
 Derivato da flux-2-swift-mlx (https://github.com/VincentGourbin/flux-2-swift-mlx), riscritto e ridotto a quello che serve qui.

 MIT License

 Copyright (c) 2025 Vincent Gourbin

 Permission is hereby granted, free of charge, to any person obtaining a copy
 of this software and associated documentation files (the "Software"), to deal
 in the Software without restriction, including without limitation the rights
 to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 copies of the Software, and to permit persons to whom the Software is
 furnished to do so, subject to the following conditions:

 The above copyright notice and this permission notice shall be included in all
 copies or substantial portions of the Software.

 THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 SOFTWARE.
 */

#if canImport(MLX)
import Foundation
import MLX

/// Dal disegno compresso ai colori (il decodificatore del VAE di FLUX.2). Un pezzo alla volta, in un colpo solo se la memoria basta,
/// se no a tasselli che si sfumano uno nell'altro.
final class PittoreLente {
    private struct Conv {
        let peso, bias: MLXArray
        init(_ p: PittorePesi, _ n: String, _ e: Int, _ u: Int, _ lato: Int = 3) throws {
            peso = try p.prendi(n + ".weight", [u, e, lato, lato]).transposed(0, 2, 3, 1)
            bias = try p.prendi(n + ".bias", [u])
        }
        func callAsFunction(_ x: MLXArray) -> MLXArray { conv2d(x, peso.asType(x.dtype), padding: IntOrPair(peso.dim(1) / 2)) + bias.asType(x.dtype) }
        /// Un punto ogni due. Il bordo di zeri sta solo a destra e in basso: e' cosi' che la rete ha imparato a rimpicciolire.
        func meta(_ x: MLXArray) -> MLXArray { conv2d(padded(x, widths: [0, [0, 1], [0, 1], 0]), peso.asType(x.dtype), stride: 2) + bias.asType(x.dtype) }
    }
    /// Normalizza a 32 gruppi. I conti si fanno in virgola mobile piena ma a strisce: tutta insieme l'immagine grande occuperebbe il quadruplo.
    private struct Gruppi {
        let peso, bias: MLXArray
        init(_ p: PittorePesi, _ n: String, _ c: Int) throws { (peso, bias) = (try p.prendi(n + ".weight", [c]), try p.prendi(n + ".bias", [c])) }
        func callAsFunction(_ x: MLXArray, attiva: Bool, tipo: DType? = nil) throws -> MLXArray {
            let (h, w, c) = (x.dim(1), x.dim(2), x.dim(3)), alta = max(8, min(h, 8_388_608 / (w * c)))
            let strisce = stride(from: 0, to: h, by: alta).map { $0..<min(h, $0 + alta) }
            var somma = MLXArray.zeros([32]), quadri = MLXArray.zeros([32])
            for r in strisce {
                let t = x[0, r].asType(.float32).reshaped([-1, 32, c / 32])
                (somma, quadri) = (somma + t.sum(axes: [0, 2]), quadri + t.square().sum(axes: [0, 2]))
                try checkedEval(somma, quadri)
            }
            let n = Float(h * w * c / 32), media = somma / n, scala = rsqrt(quadri / n - media * media + 1e-6)
            func ogni(_ g: MLXArray) -> MLXArray { broadcast(g.reshaped([32, 1]), to: [32, c / 32]).reshaped([c]) }
            let per = ogni(scala) * peso.asType(.float32), piu = bias.asType(.float32) - ogni(media) * per
            let fuori = try strisce.map { r -> MLXArray in
                let y = x[0..., r].asType(.float32) * per + piu, z = (attiva ? pittoreSilu(y) : y).asType(tipo ?? x.dtype)
                try checkedEval(z); return z
            }
            return fuori.count == 1 ? fuori[0] : concatenated(fuori, axis: 1)
        }
    }
    private struct Nodo {
        let n1, n2: Gruppi, c1, c2: Conv, scorcia: Conv?
        init(_ p: PittorePesi, _ n: String, _ e: Int, _ u: Int) throws {
            (n1, n2) = (try Gruppi(p, n + ".norm1", e), try Gruppi(p, n + ".norm2", u))
            (c1, c2) = (try Conv(p, n + ".conv1", e, u), try Conv(p, n + ".conv2", u, u))
            scorcia = e == u ? nil : try Conv(p, n + ".conv_shortcut", e, u, 1)
        }
        func callAsFunction(_ x: MLXArray) throws -> MLXArray {
            var y = c1(try n1(x, attiva: true))
            try checkedEval(y)
            y = c2(try n2(y, attiva: true)) + (scorcia?(x) ?? x)
            try checkedEval(y)
            Memory.clearCache()
            return y
        }
    }
    private struct Sguardo {
        let n: Gruppi, q, k, v, o: PittoreLineare
        init(_ p: PittorePesi, _ nome: String) throws {
            func l(_ x: String) throws -> PittoreLineare { try PittoreLineare(p, nome + x, 512, 512, bias: true) }
            n = try Gruppi(p, nome + ".group_norm", 512)
            (q, k, v, o) = (try l(".to_q"), try l(".to_k"), try l(".to_v"), try l(".to_out.0"))
        }
        func callAsFunction(_ x: MLXArray) throws -> MLXArray {
            let y = try n(x, attiva: false).reshaped([1, 1, -1, 512])
            let a = MLXFast.scaledDotProductAttention(queries: q(y), keys: k(y), values: v(y), scale: Float(1 / 512.0.squareRoot()), mask: .none)
            let z = x + o(a).reshaped(x.shape)
            try checkedEval(z); return z
        }
    }

    private let primo, entra, esce: Conv
    private let nodi: [Nodo], sguardo: Sguardo
    private let piani: [(nodi: [Nodo], ingrandisci: Conv?)]
    private let fine: Gruppi
    private let media, ampiezza: MLXArray

    /// Come sono distribuiti i 128 numeri di una casella: la rete li vuole tutti attorno a zero.
    private static func misure(_ p: PittorePesi) throws -> (MLXArray, MLXArray) {
        (try p.prendi("bn.running_mean", [128]).asType(.float32), sqrt(try p.prendi("bn.running_var", [128]).asType(.float32) + 1e-4))
    }
    /// Quello che il file ha in piu' e qui non serve: la meta' che comprime le foto.
    static func inutile(_ n: String) -> Bool { n.hasPrefix("encoder.") || n.hasPrefix("quant_conv.") || n == "bn.num_batches_tracked" }

    static func verifica(_ p: PittorePesi) throws -> [String] { _ = try PittoreLente(p); return p.avanzi }

    convenience init(_ file: URL) throws {
        let p = try PittorePesi(file)
        try self.init(p)
        if let n = p.avanzi.first(where: { !Self.inutile($0) }) { throw PittoreErrore.forma(n) }
    }
    private init(_ p: PittorePesi) throws {
        (primo, entra) = (try Conv(p, "post_quant_conv", 32, 32, 1), try Conv(p, "decoder.conv_in", 32, 512))
        nodi = try (0..<2).map { try Nodo(p, "decoder.mid_block.resnets.\($0)", 512, 512) }
        sguardo = try Sguardo(p, "decoder.mid_block.attentions.0")
        let canali = [512, 512, 512, 256, 128]
        piani = try (0..<4).map { i in
            let n = "decoder.up_blocks.\(i)."
            return (try (0..<3).map { try Nodo(p, n + "resnets.\($0)", $0 == 0 ? canali[i] : canali[i + 1], canali[i + 1]) },
                    i < 3 ? try Conv(p, n + "upsamplers.0.conv", canali[i + 1], canali[i + 1]) : nil)
        }
        (fine, esce) = (try Gruppi(p, "decoder.conv_norm_out", 128), try Conv(p, "decoder.conv_out", 128, 3))
        (media, ampiezza) = try Self.misure(p)
    }

    private func apri(_ z: MLXArray, fermo: () throws -> Void) throws -> MLXArray {
        var x = entra(primo(z.asType(.bfloat16)))
        x = try nodi[1](try sguardo(try nodi[0](x)))
        for p in piani {
            for n in p.nodi { try fermo(); x = try n(x) }
            guard let c = p.ingrandisci else { continue }
            let (h, w, k) = (x.dim(1), x.dim(2), x.dim(3))
            x = c(broadcast(x.reshaped([1, h, 1, w, 1, k]), to: [1, h, 2, w, 2, k]).reshaped([1, h * 2, w * 2, k]))
            try checkedEval(x)
            Memory.clearCache()
        }
        // l'ultimo pezzo in virgola mobile piena: a 16 bit nelle sfumature si vedrebbero le righe
        let y = esce(try fine(x, attiva: true, tipo: .float32))
        try checkedEval(y)
        Memory.clearCache()
        return y
    }

    /// I colori RGB, una riga dopo l'altra. `z`: [1, alto, largo, 128] da PittoreRete. `tassello`: lato in caselle da 8 punti; nil = tutto insieme.
    func colori(_ z: MLXArray, tassello: Int? = nil, fermo: () throws -> Void) throws -> [UInt8] {
        try withError { errore in
            let (h, w) = (z.dim(1), z.dim(2))
            // ogni casella ne contiene 2x2
            let x = (z * ampiezza + media).reshaped([1, h, w, 32, 2, 2]).transposed(0, 1, 4, 2, 5, 3).reshaped([1, h * 2, w * 2, 32])
            try checkedEval(x)
            let punti: MLXArray
            if let t = tassello, t < max(h, w) * 2 { punti = try aTasselli(x, t, fermo: fermo) } else { punti = try apri(x, fermo: fermo) }
            let fuori = clip(round((punti + 1) * 127.5), min: 0, max: 255).asType(.uint8)
            try checkedEval(fuori)
            try errore.check()
            return fuori.asArray(UInt8.self)
        }
    }

    /// Dove comincia ogni tassello, coprendo tutto e lasciandone in comune almeno `comune`.
    static func inizi(_ lungo: Int, _ t: Int, comune: Int) -> [Int] {
        guard lungo > t else { return [0] }
        let n = Int((Double(lungo - comune) / Double(t - comune)).rounded(.up))
        return (0..<n).map { Int((Double($0 * (lungo - t)) / Double(n - 1)).rounded()) }
    }

    private func aTasselli(_ x: MLXArray, _ t: Int, fermo: () throws -> Void) throws -> MLXArray {
        let (h, w) = (x.dim(1), x.dim(2)), comune = t / 4
        /// Quanto conta ogni punto del tassello: 1 in mezzo, sfuma verso i lati in comune.
        func pesi(_ inizio: Int, _ lato: Int, _ lungo: Int) -> MLXArray {
            let n = lato * 8, r = Float(comune * 8)
            let v = (0..<n).map { i -> Float in
                let da: Float = inizio > 0 ? (Float(i) + 0.5) / r : 1, a: Float = inizio + lato < lungo ? (Float(n - i) - 0.5) / r : 1
                return min(1, da, a)
            }
            return MLXArray(v)
        }
        let somma = MLXArray.zeros([1, h * 8, w * 8, 3]), quanto = MLXArray.zeros([1, h * 8, w * 8, 1])
        for a in Self.inizi(h, t, comune: comune) {
            for b in Self.inizi(w, t, comune: comune) {
                let (lh, lw) = (min(t, h), min(t, w))
                let y = try apri(x[0..., a..<(a + lh), b..<(b + lw), 0...], fermo: fermo)
                let p = pesi(a, lh, h).reshaped([1, lh * 8, 1, 1]) * pesi(b, lw, w).reshaped([1, 1, lw * 8, 1])
                let (r, c) = ((a * 8)..<((a + lh) * 8), (b * 8)..<((b + lw) * 8))
                somma[0..., r, c, 0...] = somma[0..., r, c, 0...] + y * p
                quanto[0..., r, c, 0...] = quanto[0..., r, c, 0...] + p
                try checkedEval(somma, quanto)
            }
        }
        return somma / quanto
    }

    /// L'altra meta' dello stesso file: da una foto al disegno compresso, per dare alla rete una figura da guardare (PittoreRete.disegna, `riferimento`).
    /// Le foto si comprimono tutte prima di aprire la rete, poi questa si butta.
    final class Impronta {
        private let entra, esce, stringe: Conv
        private let piani: [(nodi: [Nodo], meta: Conv?)], nodi: [Nodo], sguardo: Sguardo
        private let fine: Gruppi, media, ampiezza: MLXArray
        static func inutile(_ n: String) -> Bool { n.hasPrefix("decoder.") || n.hasPrefix("post_quant_conv.") || n == "bn.num_batches_tracked" }
        static func verifica(_ p: PittorePesi) throws -> [String] { _ = try Impronta(p); return p.avanzi }

        convenience init(_ file: URL) throws {
            let p = try PittorePesi(file)
            try self.init(p)
            if let n = p.avanzi.first(where: { !Self.inutile($0) }) { throw PittoreErrore.forma(n) }
        }
        private init(_ p: PittorePesi) throws {
            entra = try Conv(p, "encoder.conv_in", 3, 128)
            let canali = [128, 128, 256, 512, 512]
            piani = try (0..<4).map { i in
                let n = "encoder.down_blocks.\(i)."
                return (try (0..<2).map { try Nodo(p, n + "resnets.\($0)", $0 == 0 ? canali[i] : canali[i + 1], canali[i + 1]) },
                        i < 3 ? try Conv(p, n + "downsamplers.0.conv", canali[i + 1], canali[i + 1]) : nil)
            }
            nodi = try (0..<2).map { try Nodo(p, "encoder.mid_block.resnets.\($0)", 512, 512) }
            sguardo = try Sguardo(p, "encoder.mid_block.attentions.0")
            (fine, esce, stringe) = (try Gruppi(p, "encoder.conv_norm_out", 512), try Conv(p, "encoder.conv_out", 512, 64), try Conv(p, "quant_conv", 64, 64, 1))
            (media, ampiezza) = try PittoreLente.misure(p)
        }

        /// `rgb`: `lato` x `lato`, una riga dopo l'altra; `lato` multiplo di 16. Torna [1, lato/16, lato/16, 128], quello che `colori` sa riaprire.
        func comprimi(_ rgb: [UInt8], lato: Int, fermo: () throws -> Void) throws -> MLXArray {
            guard lato >= 64, lato % 16 == 0, rgb.count == lato * lato * 3 else { throw PittoreErrore.foto }
            return try withError { errore in
                var x = entra((MLXArray(rgb, [1, lato, lato, 3]).asType(.float32) / 127.5 - 1).asType(.bfloat16))
                for p in piani {
                    for n in p.nodi { try fermo(); x = try n(x) }
                    if let m = p.meta { x = m.meta(x); try checkedEval(x); Memory.clearCache() }
                }
                x = try nodi[1](try sguardo(try nodi[0](x)))
                // dei 64 numeri i primi 32 sono la media, gli altri quanto e' incerta: qui serve solo la media
                let c = lato / 16, z = stringe(esce(try fine(x, attiva: true, tipo: .float32)))[0..., 0..., 0..., 0..<32]
                let y = (z.reshaped([1, c, 2, c, 2, 32]).transposed(0, 1, 3, 5, 2, 4).reshaped([1, c, c, 128]) - media) / ampiezza
                try checkedEval(y)
                try errore.check()
                return y
            }
        }
    }
}
#endif
