/*
 Derivato da TripoSplat (https://github.com/VAST-AI-Research/TripoSplat), riscritto in Swift per MLX. Vale anche per Idol di Speri Labs, che ne usa la stessa rete.

 MIT License - Copyright (c) 2026 VAST
 Il testo intero, con le licenze dei modelli, e' in Resources/Licenze-disegno/Licenza-TripoSplat-MIT.txt.
 */

#if canImport(MLX)
import Foundation
import MLX

/// La rete che immagina l'oggetto intero: parte dal rumore e in pochi passi arriva a 8192 punti compressi, guardando quello che hanno visto i due modelli
/// di ScultoreOcchi. TripoSplat e Idol hanno la stessa rete, con gli stessi nomi; Idol Turbo ci somma le sue correzioni (ScultoreRitocco).
final class ScultoreRete {
    struct Misure { var dim = 1024, teste = 16, blocchi = 24, rifiniture = 2, punti = 8192, latente = 16, camera = 5, vista = 1280, colori = 128 }

    /// La posizione nello spazio di ogni casella non e' data: la rete la immagina da quello che la casella contiene, testa per testa, e la usa per girare
    /// domande e chiavi. Tutte insieme sarebbero 150 MB a blocco: si calcolano a fette e si buttano.
    private struct Posto {
        let norma: ScultoreNorma, porta, dentro, fuori: ScultoreLineare, giri: [MLXArray], teste: Int
        init(_ p: ScultorePesi, _ n: String, _ m: Misure) throws {
            let l = m.dim / m.teste, k = l / 6, d = m.dim, s = m.dim / 8
            norma = try ScultoreNorma(p, n + ".norm", d, eps: 1e-5)
            (porta, dentro) = (try ScultoreLineare(p, n + ".gate_map", d, s, bias: false), try ScultoreLineare(p, n + ".content_map", d, s, bias: false))
            fuori = try ScultoreLineare(p, n + ".final_map", s, 3 * m.teste, bias: false)
            giri = try [k, k, l / 2 - 2 * k].enumerated().map { try p.prendi(n + ".freqs_\($0)", [$1]).asType(.float32) * Float.pi }
            teste = m.teste
        }
        func callAsFunction(_ x: MLXArray) -> (cos: MLXArray, sin: MLXArray) {
            let h = norma(x.asType(.float32)), p = fuori(ScultoreConti.silu(porta(h)) * dentro(h)).reshaped([x.dim(0), teste, 3])
            let a = concatenated(giri.enumerated().map { p[0..., 0..., $0..<($0 + 1)] * $1 }, axis: -1)
            return (MLX.cos(a), MLX.sin(a))
        }
        /// Le coppie vicine sono un numero complesso.
        static func gira(_ x: MLXArray, _ g: (cos: MLXArray, sin: MLXArray)) -> MLXArray {
            let y = x.asType(.float32).reshaped([x.dim(0), x.dim(1), -1, 2]), a = y[0..., 0..., 0..., 0], b = y[0..., 0..., 0..., 1]
            return stacked([a * g.cos - b * g.sin, a * g.sin + b * g.cos], axis: -1).reshaped(x.shape)
        }
    }

    private struct Blocco {
        let posto: Posto, prima, dopo: ScultoreNorma, qkv, o, su, giu: ScultoreLineare, nq, nk: MLXArray, tabella: MLXArray?, m: Misure
        /// `modula`: i blocchi che sanno a che passo siamo. Gli altri (quelli che leggono solo l'immagine) hanno la norma coi pesi.
        init(_ p: ScultorePesi, _ n: String, _ np: String, _ m: Misure, modula: Bool, _ r: ScultoreRitocco?) throws {
            let d = m.dim, forma = [m.teste, d / m.teste]
            self.m = m
            posto = try Posto(p, np, m)
            (prima, dopo) = modula ? (ScultoreNorma(eps: 1e-6), ScultoreNorma(eps: 1e-6)) : (try ScultoreNorma(p, n + ".norm1", d, eps: 1e-6), try ScultoreNorma(p, n + ".norm2", d, eps: 1e-6))
            (qkv, o) = (try ScultoreLineare(p, n + ".attn.qkv", d, d * 3, r), try ScultoreLineare(p, n + ".attn.out", d, d, r))
            (su, giu) = (try ScultoreLineare(p, n + ".mlp.mlp.0", d, d * 4, r), try ScultoreLineare(p, n + ".mlp.mlp.2", d * 4, d, r))
            (nq, nk) = (try p.prendi(n + ".attn.q_norm.gamma", forma), try p.prendi(n + ".attn.k_norm.gamma", forma))
            tabella = modula ? try p.prendi(n + ".shift_table", [1, d * 6]).asType(.float32) : nil
        }
        /// x [S, dim]; `passo` [6 * dim]
        func callAsFunction(_ x: MLXArray, _ passo: MLXArray?) throws -> MLXArray {
            let d = m.dim, fette = ScultoreConti.fette(x.dim(0)), t = tabella.map { (passo! + $0[0]).asType(x.dtype) }
            func pezzo(_ i: Int) -> MLXArray { t![(i * d)..<((i + 1) * d)] }
            func norma(_ n: ScultoreNorma, _ y: MLXArray, _ i: Int) -> MLXArray { let h = n(y); return t == nil ? h : h + h * pezzo(i + 1) + pezzo(i) }
            func passa(_ y: MLXArray, _ i: Int) -> MLXArray { t == nil ? y : y * pezzo(i) }
            var (q, k, v) = ([MLXArray](), [MLXArray](), [MLXArray]())
            for r in fette {
                let a = x[r], y = qkv(norma(prima, a, 0)).reshaped([r.count, 3, m.teste, -1]), g = posto(a)
                q.append(ScultoreConti.unita(Posto.gira(y[0..., 0], g), nq, tipo: x.dtype)); k.append(ScultoreConti.unita(Posto.gira(y[0..., 1], g), nk, tipo: x.dtype)); v.append(y[0..., 2])
                try checkedEval(q.last!, k.last!, v.last!)
            }
            let (qq, kk, vv) = (ScultoreConti.insieme(q), ScultoreConti.insieme(k), ScultoreConti.insieme(v))
            try checkedEval(qq, kk, vv)
            (q, k, v) = ([], [], [])
            return ScultoreConti.insieme(try fette.map { r in
                let y = x[r] + passa(o(ScultoreConti.attenzione(qq, kk, vv, r)), 2)
                let z = y + passa(giu(ScultoreConti.gelu(su(norma(dopo, y, 3)))), 5)
                try checkedEval(z); return z
            })
        }
    }

    /// I pezzi fuori dai blocchi, piccoli: sempre in memoria e in virgola mobile piena.
    private struct Bordo {
        let tempo1, tempo2, modula, entra, vista, colori, cam1, cam2, esce, camEsce: ScultoreLineare, tabella: MLXArray
        init(_ p: ScultorePesi, _ m: Misure) throws {
            let d = m.dim
            func l(_ n: String, _ e: Int, _ u: Int) throws -> ScultoreLineare { try ScultoreLineare(p, n, e, u) }
            (tempo1, tempo2, modula) = (try l("t_embedder.mlp.0", 256, d), try l("t_embedder.mlp.2", d, d), try l("adaLN_modulation.1", d, d * 6))
            (entra, vista, colori) = (try l("input_layer", m.latente, d), try l("cond_embedder", m.vista, d), try l("cond_embedder2", m.colori, d))
            (cam1, cam2) = (try l("cam_refiner.mlp.0", m.camera, d), try l("cam_refiner.mlp.2", d, d))
            (esce, camEsce) = (try l("out_layer", d, m.latente), try l("cam_out_layer", d, m.camera))
            tabella = try p.prendi("shift_table", [1, 2, d]).asType(.float32)
        }
    }
    private static func nome(_ i: Int, _ m: Misure) -> (String, String) { i < m.rifiniture ? ("noise_refiner.\(i)", "noise_repo_layers.\(i)") : ("blocks.\(i - m.rifiniture)", "repo_layers.\(i - m.rifiniture)") }

    /// Un oggetto a meta' strada: i punti compressi e da dove si guarda.
    struct Stato { var punti, camera: MLXArray }

    private let file: URL, correzioni: (URL, ScultoreRitocco.Serie)?, m: Misure, bordo: Bordo, tipo: DType
    /// Dove stanno i punti di partenza (cambia solo nelle prove).
    var posti: MLXArray
    private let legge: [Blocco]
    /// nil = la memoria e' poca: i blocchi si rileggono dal disco a ogni passo (circa 700 MB in meno, un po' piu' lento).
    private let blocchi: [Blocco]?

    init(_ file: URL, correzioni: (URL, ScultoreRitocco.Serie)? = nil, _ m: Misure = Misure(), tipo: DType = .float16, interi: Bool) throws {
        (self.file, self.correzioni, self.m, self.tipo) = (file, correzioni, m, tipo)
        (bordo, legge, blocchi) = try withError { errore in
            let p = try ScultorePesi(file), r = try correzioni.map { try ScultoreRitocco($0.0, $0.1) }, bordo = try Bordo(p, m)
            let legge = try Self.lettori(p, m, r)
            // anche quando poi non si tengono: cosi' un file sbagliato si scopre subito
            let b = try (0..<(m.rifiniture + m.blocchi)).map { i in try Blocco(p, Self.nome(i, m).0, Self.nome(i, m).1, m, modula: true, r) }
            if let n = p.avanzi.first ?? r?.avanzi.first { throw ScultoreErrore.forma(n) }
            try errore.check()
            return (bordo, legge, interi ? b : nil)
        }
        posti = Self.posti(m.punti, m.dim).asType(tipo)
        try checkedEval(posti)
    }
    private static func lettori(_ p: ScultorePesi, _ m: Misure, _ r: ScultoreRitocco?) throws -> [Blocco] {
        try (0..<m.rifiniture).map { try Blocco(p, "context_refiner.\($0)", "context_repo_layers.\($0)", m, modula: false, r) }
    }
    /// Prende tutti i pesi senza leggerli e dice quali restano.
    static func verifica(_ p: ScultorePesi, _ r: ScultoreRitocco? = nil, _ m: Misure = Misure()) throws -> [String] {
        _ = try Bordo(p, m); _ = try lettori(p, m, r)
        for i in 0..<(m.rifiniture + m.blocchi) { _ = try Blocco(p, nome(i, m).0, nome(i, m).1, m, modula: true, r) }
        return p.avanzi + (r?.avanzi ?? [])
    }

    /// Gli 8192 punti di partenza, sparsi in modo regolare (sequenza di Sobol mescolata: la rete e' stata allenata con questi e solo questi).
    static func semina(_ n: Int) -> [Float] {
        let sposta: [Int32] = [96906626, 623962702, 437811466]
        let direzioni: [[Int32]] = [
            [881784071, 432322164, 158602359, 132908316, 46523641, 19268227, 13621687, 5109695, 3566457, 1153818, 662889, 305300, 221947],
            [720611329, 1052949533, 556160749, 827032918, 672277382, 1036040556, 595239289, 848616780, 718482005, 1056198859, 554696051, 829614104, 674287209],
            [853573731, 711412213, 293788962, 880084048, 540041995, 477776231, 810737800, 722525734, 318405134, 909074104, 566718585, 525026526, 854880649]]
        return (0..<n).flatMap { i -> [Float] in
            let g = i ^ (i >> 1)
            return (0..<3).map { a in Float((0..<13).reduce(sposta[a]) { g >> $1 & 1 == 1 ? $0 ^ direzioni[a][$1] : $0 }) / 1_073_741_824 }
        }
    }
    static func posti(_ n: Int, _ d: Int) -> MLXArray {
        let k = d / 6, resto = max(0, k - 16), f = (0..<16).map(Float.init) + (0..<resto).map { Float($0) / Float(max(resto, 1)) * 16 }
        return ScultoreConti.ondePosti(semina(n), f.prefix(k).map { 2 * powf(2, $0) }, d)
    }

    /// I passi: quanto rumore c'e' prima e dopo ognuno, da 1 a 0. Il primo tratto, dove nasce la forma, va a passi piu' corti.
    static func rumori(_ passi: Int, spinta: Double = 3) -> [Double] { (0...passi).map { let t = 1 - Double($0) / Double(passi); return spinta * t / (1 + (spinta - 1) * t) } }

    /// Quello che gli occhi hanno visto, pronto per tutti i passi. nil = "nessuna immagine", per il confronto di TripoSplat.
    func leggi(_ vista: MLXArray?, _ colori: MLXArray?, caselle: Int, fermo: () throws -> Void) throws -> MLXArray {
        try withError { errore in
            let a = vista ?? MLXArray.zeros([caselle, m.vista]), b = colori ?? MLXArray.zeros([caselle, m.colori])
            var x = (bordo.vista(a.asType(.float32)) + bordo.colori(b.asType(.float32))).asType(tipo)
            for c in legge { try fermo(); x = try c(x, nil); try errore.check() }
            try checkedEval(x)
            return x
        }
    }

    /// Da che parte va tolto il rumore, al livello `t` (1 = solo rumore).
    func spinta(_ s: Stato, _ t: Double, _ letto: MLXArray, fermo: () throws -> Void) throws -> Stato {
        try withError { errore in
            let tempo = bordo.tempo2(ScultoreConti.silu(bordo.tempo1(ScultoreConti.onde(1000 * t, base: 10_000)))), passo = bordo.modula(ScultoreConti.silu(tempo)).asType(.float32)
            var x = bordo.entra(s.punti.asType(.float32)).asType(tipo) + posti
            let c = bordo.cam2(ScultoreConti.gelu(bordo.cam1(s.camera.asType(.float32)))).asType(tipo)
            try checkedEval(x, c, passo)
            let p = blocchi == nil ? try ScultorePesi(file) : nil, r = p == nil ? nil : try correzioni.map { try ScultoreRitocco($0.0, $0.1) }
            for i in 0..<(m.rifiniture + m.blocchi) {
                try fermo()
                if i == m.rifiniture { x = concatenated([x, letto, c], axis: 0) }
                x = try (try blocchi?[i] ?? Blocco(p!, Self.nome(i, m).0, Self.nome(i, m).1, m, modula: true, r))(x, passo)
                try checkedEval(x)
                try errore.check()
            }
            func fine(_ y: MLXArray) -> MLXArray { MLXFast.layerNorm(y.asType(.float32), eps: 1e-5) * (1 + bordo.tabella[0, 1] + tempo) + bordo.tabella[0, 0] + tempo }
            let f = Stato(punti: bordo.esce(fine(x[0..<m.punti])), camera: bordo.camEsce(fine(x[(x.dim(0) - s.camera.dim(0))...])))
            try checkedEval(f.punti, f.camera)
            return f
        }
    }

    /// Un passo intero. `guida` > 1: si calcola anche senza immagine e si esagera la differenza (costa il doppio; Idol Turbo ce l'ha gia' dentro).
    func passo(_ s: Stato, da t: Double, a u: Double, _ letto: MLXArray, vuoto: MLXArray?, guida: Float, fermo: () throws -> Void) throws -> Stato {
        var v = try spinta(s, t, letto, fermo: fermo)
        if let vuoto, guida > 1 {
            let n = try spinta(s, t, vuoto, fermo: fermo)
            v = Stato(punti: guida * v.punti - (guida - 1) * n.punti, camera: guida * v.camera - (guida - 1) * n.camera)
        }
        let k = Float(t - u), f = Stato(punti: s.punti - v.punti * k, camera: s.camera - v.camera * k)
        try checkedEval(f.punti, f.camera)
        return f
    }
    static func rumore(_ seme: UInt64, _ m: Misure = Misure()) -> Stato {
        let c = MLXRandom.split(key: MLXRandom.key(seme))
        return Stato(punti: MLXRandom.normal([m.punti, m.latente], key: c.0), camera: MLXRandom.normal([1, m.camera], key: c.1))
    }
}
#endif
