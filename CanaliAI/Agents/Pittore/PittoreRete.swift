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

/// La rete che disegna (FLUX.2 klein 4B, pesi Bonsai ternari impacchettati a 2 bit) e quella che legge il testo (Qwen3 4B a 4 bit).
/// Niente MLXNN: i pesi si prendono per nome dal file, uno per uno, con la forma che devono avere. Se un nome manca o la forma e' un'altra
/// ci si ferma con un errore, non con un disegno sbagliato. Qui c'e' solo il calcolo: turno, memoria e telefono stanno in Pittore.swift.
enum PittoreErrore: LocalizedError, Equatable {
    case manca(String), forma(String), testo, foto
    var errorDescription: String? {
        switch self {
        case .manca(let n): "Nel modello di disegno manca un pezzo (\(n)): cancellalo e riscaricalo."
        case .forma(let n): "Un pezzo del modello di disegno non e' quello previsto (\(n)): cancellalo e riscaricalo."
        case .testo: "La descrizione da disegnare e' vuota."
        case .foto: "La foto da guardare non si legge."
        }
    }
}

/// Un file di pesi aperto. MLX legge solo l'intestazione: ogni peso si legge dal disco quando serve, e chi lo prende ne diventa l'unico
/// padrone (si toglie da qui), cosi' quando lo lascia la memoria torna libera.
final class PittorePesi {
    private var resto: [String: MLXArray]
    init(_ file: URL) throws {
        guard FileManager.default.fileExists(atPath: file.path) else { throw PittoreErrore.manca(file.lastPathComponent) }
        resto = try withError { try loadArrays(url: file) }
    }
    /// I nomi che nessuno ha ancora preso.
    var avanzi: [String] { resto.keys.sorted() }

    func prendi(_ nome: String, _ forma: [Int]) throws -> MLXArray {
        guard let a = resto.removeValue(forKey: nome) else { throw PittoreErrore.manca(nome) }
        guard a.shape == forma else { throw PittoreErrore.forma("\(nome) \(a.shape), atteso \(forma)") }
        return a
    }
}

/// Un prodotto con una matrice, intera o impacchettata.
struct PittoreLineare {
    private let peso: MLXArray, scale: MLXArray?, zeri: MLXArray?, bias: MLXArray?, gruppo: Int, bit: Int

    init(_ p: PittorePesi, _ nome: String, _ entra: Int, _ esce: Int, bias: Bool = false) throws {
        peso = try p.prendi(nome + ".weight", [esce, entra])
        self.bias = bias ? try p.prendi(nome + ".bias", [esce]) : nil
        (scale, zeri, gruppo, bit) = (nil, nil, 0, 0)
    }
    init(_ p: PittorePesi, _ nome: String, _ entra: Int, _ esce: Int, gruppo: Int, bit: Int) throws {
        peso = try p.prendi(nome + ".weight", [esce, entra * bit / 32])
        scale = try p.prendi(nome + ".scales", [esce, entra / gruppo])
        zeri = try p.prendi(nome + ".biases", [esce, entra / gruppo])
        (bias, self.gruppo, self.bit) = (nil, gruppo, bit)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        guard let scale else { let y = matmul(x, peso.T); return bias.map { y + $0 } ?? y }
        return quantizedMM(x, peso, scales: scale, biases: zeri, groupSize: gruppo, bits: bit)
    }
    /// Le righe chieste, come vocabolario.
    func righe(_ i: MLXArray) -> MLXArray {
        guard let scale, let zeri else { return peso.take(i, axis: 0) }
        return dequantized(peso.take(i, axis: 0), scales: scale.take(i, axis: 0), biases: zeri.take(i, axis: 0), groupSize: gruppo, bits: bit)
    }
}

func pittoreSilu(_ x: MLXArray) -> MLXArray { x * sigmoid(x) }

/// [1, S, teste * 128] -> [1, teste, S, 128]
private func inTeste(_ x: MLXArray, _ teste: Int) -> MLXArray { x.reshaped([1, x.dim(1), teste, 128]).transposed(0, 2, 1, 3) }
private func daTeste(_ x: MLXArray) -> MLXArray { x.transposed(0, 2, 1, 3).reshaped([1, x.dim(2), x.dim(1) * 128]) }
private let scalaAttenzione = Float(1 / 128.0.squareRoot())

// MARK: chi legge il testo

/// Qwen3 4B, uno strato alla volta: si legge dal disco, si applica a tutte le descrizioni e si butta. Servono solo i primi 27 strati su 36
/// (le uscite del 9, del 18 e del 27, in fila, sono quello che la rete del disegno vuole), quindi gli altri non si leggono mai.
enum PittoreTesto {
    static let uscite = [9, 18, 27], larghezza = 2560
    static let vuoto = 151_643                       // <|endoftext|>
    static let misure = [32, 64, 128, 256, 512]      // lunghezze a scalini, come nel programma di chi ha fatto il modello
    /// Il modulo della chat, senza istruzioni e col ragionamento gia' chiuso.
    static func modulo(_ t: String) -> String { "<|im_start|>user\n\(t)<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n" }

    private struct Strato {
        let q, k, v, o, su, porta, giu: PittoreLineare
        let normaQ, normaK, prima, dopo: MLXArray
        init(_ p: PittorePesi, _ i: Int) throws {
            let n = "model.layers.\(i)."
            func l(_ x: String, _ e: Int, _ u: Int) throws -> PittoreLineare { try PittoreLineare(p, n + x, e, u, gruppo: 64, bit: 4) }
            (q, k, v, o) = (try l("self_attn.q_proj", 2560, 4096), try l("self_attn.k_proj", 2560, 1024), try l("self_attn.v_proj", 2560, 1024), try l("self_attn.o_proj", 4096, 2560))
            (su, porta, giu) = (try l("mlp.up_proj", 2560, 9728), try l("mlp.gate_proj", 2560, 9728), try l("mlp.down_proj", 9728, 2560))
            (normaQ, normaK) = (try p.prendi(n + "self_attn.q_norm.weight", [128]), try p.prendi(n + "self_attn.k_norm.weight", [128]))
            (prima, dopo) = (try p.prendi(n + "input_layernorm.weight", [2560]), try p.prendi(n + "post_attention_layernorm.weight", [2560]))
        }
        func callAsFunction(_ x: MLXArray, _ maschera: MLXArray) -> MLXArray {
            func gira(_ a: MLXArray) -> MLXArray { MLXFast.RoPE(a, dimensions: 128, traditional: false, base: 1_000_000, scale: 1, offset: 0) }
            let n = MLXFast.rmsNorm(x, weight: prima, eps: 1e-6)
            let a = MLXFast.scaledDotProductAttention(
                queries: gira(MLXFast.rmsNorm(inTeste(q(n), 32), weight: normaQ, eps: 1e-6)),
                keys: gira(MLXFast.rmsNorm(inTeste(k(n), 8), weight: normaK, eps: 1e-6)),
                values: inTeste(v(n), 8), scale: scalaAttenzione, mask: .array(maschera))
            let y = x + o(daTeste(a)), m = MLXFast.rmsNorm(y, weight: dopo, eps: 1e-6)
            return y + giu(pittoreSilu(porta(m)) * su(m))
        }
    }

    /// Quello che il file ha in piu' e qui non serve: gli strati dopo il 27.
    static func inutile(_ n: String) -> Bool {
        n == "model.norm.weight" || (uscite.last!..<36).contains { n.hasPrefix("model.layers.\($0).") }
    }
    /// Prende tutti i pesi senza leggerli e dice quali restano.
    static func verifica(_ p: PittorePesi) throws -> [String] {
        _ = try PittoreLineare(p, "model.embed_tokens", larghezza, 151_936, gruppo: 64, bit: 4)
        for i in 0..<uscite.last! { _ = try Strato(p, i) }
        return p.avanzi
    }

    /// Per ogni descrizione (gia' in numeri) le tre uscite in fila: [1, S, 7680]. `fermo` lancia se bisogna smettere.
    static func leggi(_ frasi: [[Int]], _ file: URL, fermo: () throws -> Void) throws -> [MLXArray] {
        try withError { errore in
            let pesi = try PittorePesi(file)
            var x: [MLXArray] = [], maschere: [MLXArray] = [], prese = frasi.map { _ in [MLXArray]() }
            do {
                let vocabolario = try PittoreLineare(pesi, "model.embed_tokens", larghezza, 151_936, gruppo: 64, bit: 4)
                for f in frasi {
                    guard !f.isEmpty else { throw PittoreErrore.testo }
                    let veri = Array(f.prefix(misure.last!)), s = misure.first { $0 >= veri.count }!
                    let i = MLXArray(veri.map(Int32.init) + Array(repeating: Int32(vuoto), count: s - veri.count))
                    x.append(vocabolario.righe(i).reshaped([1, s, larghezza]))
                    // ognuno guarda solo indietro, e mai le caselle vuote in fondo
                    let c = MLXArray(Int32(0)..<Int32(s)), riga = c.reshaped([1, s])
                    maschere.append(((riga .<= c.reshaped([s, 1])) .&& (riga .< Int32(veri.count))).reshaped([1, 1, s, s]))
                }
                try checkedEval(x + maschere)
            }
            for i in 0..<uscite.last! {
                try fermo()
                let strato = try Strato(pesi, i)
                for f in x.indices { x[f] = strato(x[f], maschere[f]) }
                try checkedEval(x)
                try errore.check()
                if uscite.contains(i + 1) { for f in x.indices { prese[f].append(x[f]) } }
            }
            let fuori = prese.map { concatenated($0, axis: -1) }
            try checkedEval(fuori)
            return fuori
        }
    }
}

// MARK: chi disegna

/// Quanto spostare, scalare e lasciar passare: dipende solo dal passo, quindi si calcola una volta per tutte e le quattro matrici grandi
/// che servono a farlo (340 MB) non restano in memoria.
private struct Modula {
    let sposta, scala, passa: MLXArray
    /// `riga` [1, 1, 3072 * 3 * n], il gruppo `g`.
    init(_ riga: MLXArray, _ g: Int) {
        let d = PittoreRete.dim
        func t(_ k: Int) -> MLXArray { riga[0..., 0..., ((g * 3 + k) * d)..<((g * 3 + k + 1) * d)] }
        (sposta, scala, passa) = (t(0), t(1), t(2))
    }
    func callAsFunction(_ x: MLXArray) -> MLXArray { MLXFast.layerNorm(x, eps: 1e-6) * (1 + scala) + sposta }
}

/// La posizione di ogni casella (tempo, riga, colonna, parola), come rotazioni.
struct PittorePosti {
    let cos, sin: MLXArray      // [S, 64]
    /// `riferimenti`: alto e largo delle foto da guardare. Hanno un "tempo" loro (10, 20...): cosi' la rete sa che sono un'altra immagine.
    init(testo: Int, alto: Int, largo: Int, riferimenti: [(alto: Int, largo: Int)] = []) {
        var id: [Float] = []
        for i in 0..<testo { id += [0, 0, 0, Float(i)] }
        for (n, q) in ([(alto, largo)] + riferimenti).enumerated() { for r in 0..<q.0 { for c in 0..<q.1 { id += [Float(n * 10), Float(r), Float(c), 0] } } }
        let passi = MLXArray((0..<16).map { Float(pow(2000.0, -Double($0) / 16)) })
        let giri = (MLXArray(id, [id.count / 4, 4, 1]) * passi).reshaped([-1, 64])
        (cos, sin) = (MLX.cos(giri), MLX.sin(giri))
    }
    /// Le coppie vicine sono un numero complesso. In virgola mobile piena: a 16 bit le posizioni lontane si confondono.
    func gira(_ x: MLXArray) -> MLXArray {
        let y = x.asType(.float32).reshaped([1, x.dim(1), x.dim(2), 64, 2])
        let a = y[0..., 0..., 0..., 0..., 0], b = y[0..., 0..., 0..., 0..., 1]
        return stacked([a * cos - b * sin, a * sin + b * cos], axis: -1).reshaped(x.shape).asType(x.dtype)
    }
}

/// FLUX.2 klein 4B: 5 blocchi doppi (testo e immagine separati, attenzione insieme) e 20 singoli (tutto in fila).
final class PittoreRete {
    static let dim = 3072, teste = 24, doppi = 5, singoli = 20
    private static let mlp = dim * 3

    /// Quattro passi, col rumore scelto secondo la grandezza dell'immagine (la formula di FLUX.2; `shift` del file di configurazione non si usa,
    /// perche' lo spostamento e' dinamico: lo stesso fa il programma di chi ha fatto Bonsai).
    static func rumori(caselle: Int, passi: Int = 4) -> [Float] {
        let n = Double(caselle), lungo = 0.00016927 * n + 0.45666666, corto = 8.73809524e-05 * n + 1.89833333
        let k = (lungo - corto) / 190, mu = caselle > 4300 ? lungo : k * Double(passi) + lungo - 200 * k
        return (0..<passi).map { i in let t = 1 - Double(i) / Double(passi); return Float(exp(mu) / (exp(mu) + 1 / t - 1)) } + [0]
    }

    private struct Doppio {
        let q, k, v, o, tq, tk, tv, to, entra, esce, tEntra, tEsce: PittoreLineare
        let nq, nk, ntq, ntk: MLXArray
        init(_ p: PittorePesi, _ i: Int) throws {
            let n = "transformer_blocks.\(i).", d = dim
            func l(_ x: String, _ e: Int = d, _ u: Int = d) throws -> PittoreLineare { try PittoreLineare(p, n + x, e, u, gruppo: 128, bit: 2) }
            func r(_ x: String) throws -> MLXArray { try p.prendi(n + "attn." + x + ".weight", [128]) }
            (q, k, v, o) = (try l("attn.to_q"), try l("attn.to_k"), try l("attn.to_v"), try l("attn.to_out.0"))
            (tq, tk, tv, to) = (try l("attn.add_q_proj"), try l("attn.add_k_proj"), try l("attn.add_v_proj"), try l("attn.to_add_out"))
            (entra, esce) = (try l("ff.linear_in", d, mlp * 2), try l("ff.linear_out", mlp, d))
            (tEntra, tEsce) = (try l("ff_context.linear_in", d, mlp * 2), try l("ff_context.linear_out", mlp, d))
            (nq, nk, ntq, ntk) = (try r("norm_q"), try r("norm_k"), try r("norm_added_q"), try r("norm_added_k"))
        }
        func callAsFunction(_ testo: MLXArray, _ img: MLXArray, _ mt: [Modula], _ mi: [Modula], _ posti: PittorePosti) -> (MLXArray, MLXArray) {
            func norma(_ x: MLXArray, _ w: MLXArray) -> MLXArray { MLXFast.rmsNorm(x, weight: w, eps: 1e-6) }
            let t = mt[0](testo), m = mi[0](img), s = testo.dim(1)
            let a = daTeste(MLXFast.scaledDotProductAttention(
                queries: posti.gira(concatenated([norma(inTeste(tq(t), teste), ntq), norma(inTeste(q(m), teste), nq)], axis: 2)),
                keys: posti.gira(concatenated([norma(inTeste(tk(t), teste), ntk), norma(inTeste(k(m), teste), nk)], axis: 2)),
                values: concatenated([inTeste(tv(t), teste), inTeste(v(m), teste)], axis: 2), scale: scalaAttenzione, mask: .none))
            let t1 = testo + mt[0].passa * to(a[0..., 0..<s, 0...]), m1 = img + mi[0].passa * o(a[0..., s..., 0...])
            return (t1 + mt[1].passa * tEsce(PittoreRete.porta(tEntra(mt[1](t1)))), m1 + mi[1].passa * esce(PittoreRete.porta(entra(mi[1](m1)))))
        }
    }
    private struct Singolo {
        let entra, esce: PittoreLineare, nq, nk: MLXArray
        init(_ p: PittorePesi, _ i: Int) throws {
            let n = "single_transformer_blocks.\(i).attn."
            entra = try PittoreLineare(p, n + "to_qkv_mlp_proj", dim, dim * 3 + mlp * 2, gruppo: 128, bit: 2)
            esce = try PittoreLineare(p, n + "to_out", dim + mlp, dim, gruppo: 128, bit: 2)
            (nq, nk) = (try p.prendi(n + "norm_q.weight", [128]), try p.prendi(n + "norm_k.weight", [128]))
        }
        func callAsFunction(_ x: MLXArray, _ m: Modula, _ posti: PittorePosti) -> MLXArray {
            let y = entra(m(x)), d = dim
            func t(_ i: Int) -> MLXArray { inTeste(y[0..., 0..., (i * d)..<((i + 1) * d)], teste) }
            let a = daTeste(MLXFast.scaledDotProductAttention(
                queries: posti.gira(MLXFast.rmsNorm(t(0), weight: nq, eps: 1e-6)), keys: posti.gira(MLXFast.rmsNorm(t(1), weight: nk, eps: 1e-6)),
                values: t(2), scale: scalaAttenzione, mask: .none))
            return x + m.passa * esce(concatenated([a, PittoreRete.porta(y[0..., 0..., (d * 3)...])], axis: -1))
        }
    }
    /// Meta' decide quanto passa dell'altra meta'.
    private static func porta(_ x: MLXArray) -> MLXArray {
        let h = x.dim(-1) / 2
        return pittoreSilu(x[0..., 0..., 0..<h]) * x[0..., 0..., h...]
    }

    private struct Passo { let testo, img: [Modula], singolo: Modula, scala, sposta: MLXArray }

    private let file: URL
    private let entra, esce: PittoreLineare
    private let passi: [Passo], sigma: [Float]
    private let testi: [MLXArray]
    /// nil = la memoria e' poca: i blocchi si rileggono dal disco a ogni passo (circa 1 GB in meno, un po' piu' lento).
    private let blocchi: (doppi: [Doppio], singoli: [Singolo])?

    /// `testi`: le uscite di PittoreTesto, tutte insieme (la matrice che le adatta si usa una volta e si butta).
    init(_ file: URL, testi: [MLXArray], caselle: Int, interi: Bool, fermo: () throws -> Void) throws {
        self.file = file
        let d = Self.dim, sigma = Self.rumori(caselle: caselle)
        self.sigma = sigma
        (entra, esce, passi, self.testi, blocchi) = try withError { errore in
            let p = try PittorePesi(file)
            let testi = try { () -> [MLXArray] in
                let c = try PittoreLineare(p, "context_embedder", 7680, d), t = testi.map { c($0.asType(.bfloat16)) }
                try checkedEval(t); return t
            }()
            try fermo()
            let tempo = try { () -> MLXArray in
                let onde = MLXArray((0..<128).map { Float(exp(-log(10000.0) * Double($0) / 128)) })
                let a = MLXArray(sigma.dropLast().map { $0 * 1000 }, [sigma.count - 1, 1]) * onde
                let uno = try PittoreLineare(p, "time_guidance_embed.timestep_embedder.linear_1", 256, d)
                let due = try PittoreLineare(p, "time_guidance_embed.timestep_embedder.linear_2", d, d)
                let t = pittoreSilu(due(pittoreSilu(uno(concatenated([MLX.cos(a), MLX.sin(a)], axis: -1))))).asType(.bfloat16)
                try checkedEval(t); return t
            }()
            func righe(_ nome: String, _ n: Int) throws -> [MLXArray] {
                try fermo()
                let m = try PittoreLineare(p, nome + ".linear", d, d * n)(tempo)
                let r = (0..<m.dim(0)).map { m[$0].reshaped([1, 1, d * n]) }
                try checkedEval(r); return r
            }
            let mi = try righe("double_stream_modulation_img", 6), mt = try righe("double_stream_modulation_txt", 6)
            let ms = try righe("single_stream_modulation", 3), fine = try righe("norm_out", 2)
            let passi = mi.indices.map { i in
                Passo(testo: [Modula(mt[i], 0), Modula(mt[i], 1)], img: [Modula(mi[i], 0), Modula(mi[i], 1)], singolo: Modula(ms[i], 0),
                      scala: fine[i][0..., 0..., 0..<d], sposta: fine[i][0..., 0..., d...])
            }
            let entra = try PittoreLineare(p, "x_embedder", 128, d), esce = try PittoreLineare(p, "proj_out", d, 128)
            // anche quando poi non si tengono: cosi' un file sbagliato si scopre subito
            let b = (doppi: try (0..<Self.doppi).map { try Doppio(p, $0) }, singoli: try (0..<Self.singoli).map { try Singolo(p, $0) })
            if let n = p.avanzi.first { throw PittoreErrore.forma(n) }
            try errore.check()
            return (entra, esce, passi, testi, interi ? b : nil)
        }
        Memory.clearCache()
    }

    var quanti: Int { testi.count }

    /// Prende tutti i pesi senza leggerli e dice quali restano.
    static func verifica(_ p: PittorePesi) throws -> [String] {
        for (n, e, u) in [("context_embedder", 7680, dim), ("time_guidance_embed.timestep_embedder.linear_1", 256, dim), ("time_guidance_embed.timestep_embedder.linear_2", dim, dim),
                          ("double_stream_modulation_img.linear", dim, dim * 6), ("double_stream_modulation_txt.linear", dim, dim * 6),
                          ("single_stream_modulation.linear", dim, dim * 3), ("norm_out.linear", dim, dim * 2), ("x_embedder", 128, dim), ("proj_out", dim, 128)] {
            _ = try PittoreLineare(p, n, e, u)
        }
        for i in 0..<doppi { _ = try Doppio(p, i) }
        for i in 0..<singoli { _ = try Singolo(p, i) }
        return p.avanzi
    }

    /// Disegna la figura `i`: restituisce il disegno compresso [1, alto, largo, 128], da dare a PittoreLente.
    /// `riferimenti`: foto gia' compresse (PittoreLente.Impronta). Stanno in fila dopo il disegno, pulite e sempre uguali: la rete le guarda, e di quello che ne dice non si tiene niente.
    func disegna(_ i: Int, alto: Int, largo: Int, seme: UInt64, riferimenti: [MLXArray] = [], fermo: () throws -> Void) throws -> MLXArray {
        try withError { errore in
            let testo = testi[i], s = testo.dim(1), mie = alto * largo, posti = PittorePosti(testo: s, alto: alto, largo: largo, riferimenti: riferimenti.map { ($0.dim(1), $0.dim(2)) })
            let guardate = riferimenti.map { $0.reshaped([1, -1, 128]).asType(.float32) }
            var x = MLXRandom.normal([1, 128, alto, largo], key: MLXRandom.key(seme)).transposed(0, 2, 3, 1).reshaped([1, alto * largo, 128])
            try checkedEval(x, posti.cos, posti.sin)
            for (n, passo) in passi.enumerated() {
                let pesi = blocchi == nil ? try PittorePesi(file) : nil
                var t = testo, m = entra(concatenated([x] + guardate, axis: 1).asType(.bfloat16))
                for b in 0..<Self.doppi {
                    try fermo()
                    let blocco = try blocchi?.doppi[b] ?? Doppio(pesi!, b)
                    (t, m) = blocco(t, m, passo.testo, passo.img, posti)
                    try checkedEval(t, m)
                    try errore.check()
                }
                var y = concatenated([t, m], axis: 1)
                for b in 0..<Self.singoli {
                    try fermo()
                    let blocco = try blocchi?.singoli[b] ?? Singolo(pesi!, b)
                    y = blocco(y, passo.singolo, posti)
                    try checkedEval(y)
                    try errore.check()
                }
                let v = esce(MLXFast.layerNorm(y[0..., s..<(s + mie), 0...], eps: 1e-6) * (1 + passo.scala) + passo.sposta)
                x = x + (sigma[n + 1] - sigma[n]) * v.asType(.float32)
                try checkedEval(x)
            }
            return x.reshaped([1, alto, largo, 128])
        }
    }
}
#endif
