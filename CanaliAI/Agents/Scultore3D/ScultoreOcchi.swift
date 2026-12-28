/*
 Derivato da TripoSplat (https://github.com/VAST-AI-Research/TripoSplat), riscritto in Swift per MLX. Vale anche per Idol di Speri Labs, che ne usa la stessa rete.

 MIT License - Copyright (c) 2026 VAST
 Il testo intero, con le licenze dei modelli, e' in Resources/Licenze-disegno/Licenza-TripoSplat-MIT.txt.
 */

#if canImport(MLX)
import Foundation
import MLX

/// I due modelli che guardano l'immagine. Primo: DINOv3 ViT-H/16+ di Meta, che capisce che cosa c'e' e come e' fatto dietro. Uno strato alla volta:
/// si legge dal disco, si applica a tutte le immagini e si butta, quindi dei suoi 1,7 GB in memoria ce ne sono sempre una cinquantina di MB.
enum ScultoreOcchi {
    struct Misure { var dim = 1280, teste = 20, strati = 32, dentro = 5120, passo = 16, registri = 4 }

    private struct Strato {
        let prima, dopo: ScultoreNorma, q, k, v, o, porta, su, giu: ScultoreLineare, uno, due: MLXArray, m: Misure
        init(_ p: ScultorePesi, _ i: Int, _ m: Misure) throws {
            let n = "layer.\(i).", d = m.dim
            self.m = m
            (prima, dopo) = (try ScultoreNorma(p, n + "norm1", d, eps: 1e-5), try ScultoreNorma(p, n + "norm2", d, eps: 1e-5))
            func l(_ x: String, _ e: Int = d, _ u: Int = d, bias: Bool = true) throws -> ScultoreLineare { try ScultoreLineare(p, n + x, e, u, bias: bias) }
            (q, k, v, o) = (try l("attention.q_proj"), try l("attention.k_proj", bias: false), try l("attention.v_proj"), try l("attention.o_proj"))
            (porta, su, giu) = (try l("mlp.gate_proj", d, m.dentro), try l("mlp.up_proj", d, m.dentro), try l("mlp.down_proj", m.dentro, d))
            (uno, due) = (try p.prendi(n + "layer_scale1.lambda1", [d]), try p.prendi(n + "layer_scale2.lambda1", [d]))
        }
        func callAsFunction(_ x: MLXArray, _ c: MLXArray, _ s: MLXArray) -> MLXArray {
            let h = prima(x), n = x.dim(0), l = m.dim / m.teste
            func teste(_ y: MLXArray) -> MLXArray { y.reshaped([n, m.teste, l]) }
            /// Le posizioni girano solo le caselle dell'immagine, non i cinque segni in testa.
            func gira(_ y: MLXArray) -> MLXArray {
                let k = 1 + m.registri, z = y[k...].asType(.float32), a = z[0..., 0..., 0..<(l / 2)], b = z[0..., 0..., (l / 2)...]
                return concatenated([y[..<k], (z * c + concatenated([-b, a], axis: -1) * s).asType(y.dtype)], axis: 0)
            }
            let y = x + uno * o(ScultoreConti.attenzione(gira(teste(q(h))), gira(teste(k(h))), teste(v(h)), 0..<n)), g = dopo(y)
            return y + due * giu(ScultoreConti.silu(porta(g)) * su(g))
        }
    }

    /// Quello che il file ha in piu' e qui non serve.
    static func inutile(_ n: String) -> Bool { n == "embeddings.mask_token" }
    /// Prende tutti i pesi senza leggerli e dice quali restano.
    static func verifica(_ p: ScultorePesi, _ m: Misure = Misure()) throws -> [String] {
        _ = try entrata(p, m)
        for i in 0..<m.strati { _ = try Strato(p, i, m) }
        _ = try ScultoreNorma(p, "norm", m.dim, eps: 1e-5)
        return p.avanzi.filter { !inutile($0) }
    }
    private static func entrata(_ p: ScultorePesi, _ m: Misure) throws -> (segni: MLXArray, peso: MLXArray, bias: MLXArray) {
        (concatenated([try p.prendi("embeddings.cls_token", [1, 1, m.dim])[0], try p.prendi("embeddings.register_tokens", [1, m.registri, m.dim])[0]], axis: 0),
         try p.prendi("embeddings.patch_embeddings.weight", [m.dim, 3, m.passo, m.passo]).reshaped([m.dim, -1]), try p.prendi("embeddings.patch_embeddings.bias", [m.dim]))
    }

    /// Per ogni immagine ([lato, lato, 3] fra 0 e 1) quello che ha visto: [5 + caselle, 1280], gia' normalizzato.
    static func guarda(_ immagini: [MLXArray], _ file: URL, _ m: Misure = Misure(), fermo: () throws -> Void) throws -> [MLXArray] {
        try withError { errore in
            let p = try ScultorePesi(file), lato = immagini[0].dim(0), n = lato / m.passo
            var x: [MLXArray] = []
            do {
                let e = try entrata(p, m), media = MLXArray([0.485, 0.456, 0.406] as [Float]), ampiezza = MLXArray([0.229, 0.224, 0.225] as [Float])
                for i in immagini {
                    let q = ((i.asType(.float32) - media) / ampiezza).reshaped([n, m.passo, n, m.passo, 3]).transposed(0, 2, 4, 1, 3).reshaped([n * n, -1]).asType(e.peso.dtype)
                    x.append(concatenated([e.segni, matmul(q, e.peso.T) + e.bias], axis: 0))
                }
                try checkedEval(x)
            }
            let giri = (0..<(m.dim / m.teste / 4)).map { 2 * Float.pi * powf(100, -4 * Float($0) / Float(m.dim / m.teste)) }, c = (0..<n).map { 2 * (Float($0) + 0.5) / Float(n) - 1 }
            let angoli = (0..<(n * n)).flatMap { i -> [Float] in let a = giri.map { c[i / n] * $0 } + giri.map { c[i % n] * $0 }; return a + a }
            let a = MLXArray(angoli, [n * n, 1, m.dim / m.teste]), (co, si) = (MLX.cos(a), MLX.sin(a))
            for i in 0..<m.strati {
                try fermo()
                let strato = try Strato(p, i, m)
                for j in x.indices { x[j] = strato(x[j], co, si); try checkedEval(x[j]) }
                try errore.check()
            }
            let fine = try ScultoreNorma(p, "norm", m.dim, eps: 1e-5)
            let fuori = x.map { MLXFast.layerNorm(fine($0).asType(.float32), eps: 1e-5).asType(.float16) }
            try checkedEval(fuori)
            return fuori
        }
    }
}

/// Secondo: la meta' del VAE di FLUX.2 che comprime le foto, per i colori e i particolari. E' lo stesso file del Pittore (la' serve l'altra meta').
/// L'immagine e' grande (1024 x 1024 per 128 canali): i conti si fanno a strisce, col risultato identico.
final class ScultoreLente {
    /// Numeri per striscia (cambia solo nelle prove): 64 righe dove l'immagine e' piu' grande. Con 128 il picco a 16 bit era 1,8 GB invece di 1,3.
    nonisolated(unsafe) static var striscia = 8_388_608
    private struct Conv {
        let peso, bias: MLXArray
        init(_ p: ScultorePesi, _ n: String, _ e: Int, _ u: Int, _ lato: Int = 3) throws {
            (peso, bias) = (try p.prendi(n + ".weight", [u, e, lato, lato]).transposed(0, 2, 3, 1), try p.prendi(n + ".bias", [u]))
        }
        /// Un punto solo: e' un prodotto.
        func punto(_ x: MLXArray) -> MLXArray { matmul(x, peso.reshaped([peso.dim(0), -1]).T) + bias }
        /// 3x3 a strisce. `prima`: la norma e la curva che vengono prima. `meta`: dimezza i lati, con una riga e una colonna vuote in fondo.
        func callAsFunction(_ x: MLXArray, meta: Bool = false, _ prima: (MLXArray) -> MLXArray = { $0 }) throws -> MLXArray {
            let (h, w, c) = (x.dim(1), x.dim(2), x.dim(3)), alta = max(8, min(h, ScultoreLente.striscia / (w * c) / 2 * 2))
            let fuori = try stride(from: 0, to: h, by: alta).map { a -> MLXArray in
                let b = min(h, a + alta), su = meta || a == 0 ? 0 : 1, giu = b == h ? 0 : 1
                let y = padded(prima(x[0..., (a - su)..<(b + giu)]), widths: [0, .init((meta ? 0 : 1 - su, 1 - giu)), meta ? .init((0, 1)) : 1, 0])
                let z = conv2d(y, peso, stride: meta ? 2 : 1) + bias
                try checkedEval(z); return z
            }
            Memory.clearCache()
            return fuori.count == 1 ? fuori[0] : concatenated(fuori, axis: 1)
        }
    }
    /// Normalizza a 32 gruppi: la media e' di tutta l'immagine, sommata a strisce.
    private struct Gruppi {
        let peso, bias: MLXArray
        init(_ p: ScultorePesi, _ n: String, _ c: Int) throws { (peso, bias) = (try p.prendi(n + ".weight", [c]), try p.prendi(n + ".bias", [c])) }
        func callAsFunction(_ x: MLXArray) throws -> (MLXArray) -> MLXArray {
            let (h, w, c) = (x.dim(1), x.dim(2), x.dim(3)), alta = max(8, min(h, ScultoreLente.striscia / (w * c)))
            var somma = MLXArray.zeros([32]), quadri = MLXArray.zeros([32])
            for a in stride(from: 0, to: h, by: alta) {
                let t = x[0..., a..<min(h, a + alta)].asType(.float32).reshaped([-1, 32, c / 32]), n = Float(h * w * c / 32)
                (somma, quadri) = (somma + t.sum(axes: [0, 2]) / n, quadri + t.square().sum(axes: [0, 2]) / n)
                try checkedEval(somma, quadri)
            }
            func ogni(_ g: MLXArray) -> MLXArray { broadcast(g.reshaped([32, 1]), to: [32, c / 32]).reshaped([c]) }
            let per = ogni(rsqrt(quadri - somma * somma + 1e-6)) * peso.asType(.float32), piu = bias.asType(.float32) - ogni(somma) * per
            try checkedEval(per, piu)
            return { (($0.asType(.float32)) * per + piu).asType($0.dtype) }
        }
    }
    private struct Nodo {
        let n1, n2: Gruppi, c1, c2: Conv, scorcia: Conv?
        init(_ p: ScultorePesi, _ n: String, _ e: Int, _ u: Int) throws {
            (n1, n2) = (try Gruppi(p, n + ".norm1", e), try Gruppi(p, n + ".norm2", u))
            (c1, c2) = (try Conv(p, n + ".conv1", e, u), try Conv(p, n + ".conv2", u, u))
            scorcia = e == u ? nil : try Conv(p, n + ".conv_shortcut", e, u, 1)
        }
        func callAsFunction(_ x: MLXArray) throws -> MLXArray {
            let a = try n1(x), h = try c1(x) { ScultoreConti.silu(a($0)) }, b = try n2(h)
            let y = try c2(h) { ScultoreConti.silu(b($0)) } + (scorcia?.punto(x) ?? x)
            try checkedEval(y)
            return y
        }
    }
    private struct Sguardo {
        let n: Gruppi, q, k, v, o: ScultoreLineare
        init(_ p: ScultorePesi, _ nome: String) throws {
            func l(_ x: String) throws -> ScultoreLineare { try ScultoreLineare(p, nome + x, 512, 512) }
            (n, q, k, v, o) = (try Gruppi(p, nome + ".group_norm", 512), try l(".to_q"), try l(".to_k"), try l(".to_v"), try l(".to_out.0"))
        }
        /// Una testa sola da 512: qui la tabella esiste (16.384 caselle), quindi poche righe per volta.
        func callAsFunction(_ x: MLXArray) throws -> MLXArray {
            let y = try n(x)(x).reshaped([-1, 1, 512]), (a, b, c) = (q(y), k(y), v(y))
            try checkedEval(a, b, c)
            let z = try ScultoreConti.fette(y.dim(0), 1024).map { r -> MLXArray in let t = o(ScultoreConti.attenzione(a, b, c, r)); try checkedEval(t); return t }
            return x + ScultoreConti.insieme(z).reshaped(x.shape)
        }
    }

    private let entra, esce, ultimo: Conv, fine: Gruppi, piani: [(nodi: [Nodo], dimezza: Conv?)], mezzo: [Nodo], sguardo: Sguardo, media, ampiezza: MLXArray

    /// Quello che il file ha in piu' e qui non serve: la meta' che apre i disegni.
    static func inutile(_ n: String) -> Bool { n.hasPrefix("decoder.") || n.hasPrefix("post_quant_conv.") || n == "bn.num_batches_tracked" }
    static func verifica(_ p: ScultorePesi) throws -> [String] { _ = try ScultoreLente(p); return p.avanzi.filter { !inutile($0) } }

    convenience init(_ file: URL) throws {
        let p = try ScultorePesi(file)
        try self.init(p)
        if let n = p.avanzi.first(where: { !Self.inutile($0) }) { throw ScultoreErrore.forma(n) }
    }
    private init(_ p: ScultorePesi) throws {
        let canali = [128, 128, 256, 512, 512]
        (entra, esce, ultimo) = (try Conv(p, "encoder.conv_in", 3, 128), try Conv(p, "encoder.conv_out", 512, 64), try Conv(p, "quant_conv", 64, 64, 1))
        fine = try Gruppi(p, "encoder.conv_norm_out", 512)
        piani = try (0..<4).map { i in
            let n = "encoder.down_blocks.\(i)."
            return (try (0..<2).map { try Nodo(p, n + "resnets.\($0)", $0 == 0 ? canali[i] : canali[i + 1], canali[i + 1]) }, i < 3 ? try Conv(p, n + "downsamplers.0.conv", canali[i + 1], canali[i + 1]) : nil)
        }
        mezzo = try (0..<2).map { try Nodo(p, "encoder.mid_block.resnets.\($0)", 512, 512) }
        sguardo = try Sguardo(p, "encoder.mid_block.attentions.0")
        media = try p.prendi("bn.running_mean", [128]).asType(.float32)
        ampiezza = sqrt(try p.prendi("bn.running_var", [128]).asType(.float32) + 1e-5)
    }

    /// `immagine` [lato, lato, 3] fra 0 e 1 -> [5 + caselle, 128], in fila con quello che esce da ScultoreOcchi (i cinque segni in testa qui sono zero).
    /// `rumore` [lato / 8, lato / 8, 32]: il VAE da' una media e un'incertezza, e la rete e' abituata a un valore a caso li' dentro.
    func comprimi(_ immagine: MLXArray, rumore: MLXArray, tipo: DType = .bfloat16, fermo: () throws -> Void) throws -> MLXArray {
        try withError { errore in
            var x = try entra((immagine.expandedDimensions(axis: 0).asType(.float32) * 2 - 1).asType(tipo))
            for p in piani {
                for n in p.nodi { try fermo(); x = try n(x); try errore.check() }
                if let c = p.dimezza { x = try c(x, meta: true) }
            }
            x = try mezzo[1](try sguardo(try mezzo[0](x)))
            let n = try fine(x), y = ultimo.punto(try esce(x) { ScultoreConti.silu(n($0)) })[0].asType(.float32), h = y.dim(0) / 2, w = y.dim(1) / 2
            let z = y[0..., 0..., 0..<32] + exp(0.5 * y[0..., 0..., 32...]) * rumore
            // ogni casella ne contiene 2x2
            let c = (z.reshaped([h, 2, w, 2, 32]).transposed(0, 2, 4, 1, 3).reshaped([h * w, 128]) - media) / ampiezza
            let fuori = concatenated([MLXArray.zeros([5, 128]), c], axis: 0)
            try checkedEval(fuori)
            Memory.clearCache()
            return fuori
        }
    }
}
#endif
