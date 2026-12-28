/*
 Derivato da TripoSplat (https://github.com/VAST-AI-Research/TripoSplat), riscritto in Swift per MLX. Vale anche per Idol di Speri Labs, che ne usa la stessa rete.

 MIT License - Copyright (c) 2026 VAST
 Il testo intero, con le licenze dei modelli, e' in Resources/Licenze-disegno/Licenza-TripoSplat-MIT.txt.
 */

#if canImport(MLX)
import Foundation
import MLX

/// I pezzi in comune fra le quattro reti dello Scultore: pesi, prodotti, attenzione. Come nel Pittore niente MLXNN: ogni peso si prende per nome
/// e con la sua forma; se manca o e' diverso ci si ferma con un errore, non con un oggetto sbagliato.
enum ScultoreErrore: LocalizedError, Equatable {
    case manca(String), forma(String)
    var errorDescription: String? {
        switch self {
        case .manca(let n): "Nel modello che scolpisce manca un pezzo (\(n)): cancellalo e riscaricalo."
        case .forma(let n): "Un pezzo del modello che scolpisce non e' quello previsto (\(n)): cancellalo e riscaricalo."
        }
    }
}

/// Un file di pesi aperto. MLX legge solo l'intestazione: ogni peso si legge dal disco quando serve, e chi lo prende ne e' l'unico padrone.
final class ScultorePesi {
    private var resto: [String: MLXArray]
    init(_ file: URL) throws {
        guard FileManager.default.fileExists(atPath: file.path) else { throw ScultoreErrore.manca(file.lastPathComponent) }
        resto = try withError { try loadArrays(url: file) }
    }
    /// I nomi che nessuno ha ancora preso.
    var avanzi: [String] { resto.keys.sorted() }

    func prendi(_ nome: String, _ forma: [Int]) throws -> MLXArray {
        guard let a = resto.removeValue(forKey: nome) else { throw ScultoreErrore.manca(nome) }
        guard a.shape == forma else { throw ScultoreErrore.forma("\(nome) \(a.shape), atteso \(forma)") }
        return a
    }
}

/// Le correzioni di Idol Turbo (LoRA): una coppia di matrici strette per ogni prodotto dei blocchi. Ci sono due serie: `lenta` per i primi passi, dove
/// c'e' quasi solo rumore, e `svelta` per gli ultimi. Si sommano ai pesi mentre si leggono, cosi' poi non costano niente.
final class ScultoreRitocco {
    enum Serie: String { case lenta = "slow", svelta = "fast" }
    private static let rango = 32, forza: Float = 4      // 128 / 32, come nel programma di chi lo ha fatto
    let pesi: ScultorePesi, serie: Serie
    init(_ file: URL, _ serie: Serie) throws { (pesi, self.serie) = (try ScultorePesi(file), serie) }

    func applica(_ peso: MLXArray, _ nome: String, _ entra: Int, _ esce: Int) throws -> MLXArray {
        let a = try pesi.prendi("\(nome).\(serie.rawValue)_A", [Self.rango, entra]), b = try pesi.prendi("\(nome).\(serie.rawValue)_B", [esce, Self.rango])
        return (peso.asType(.float32) + matmul(b.asType(.float32), a.asType(.float32)) * Self.forza).asType(peso.dtype)
    }
    /// Quelli dell'altra serie restano nel file: e' giusto cosi'.
    var avanzi: [String] { pesi.avanzi.filter { $0.contains(".\(serie.rawValue)_") } }
}

/// Un prodotto con una matrice.
struct ScultoreLineare {
    private let peso: MLXArray, bias: MLXArray?
    init(_ p: ScultorePesi, _ nome: String, _ entra: Int, _ esce: Int, bias: Bool = true, _ ritocco: ScultoreRitocco? = nil) throws {
        let w = try p.prendi(nome + ".weight", [esce, entra])
        peso = try ritocco?.applica(w, nome, entra, esce) ?? w
        self.bias = bias ? try p.prendi(nome + ".bias", [esce]) : nil
    }
    func callAsFunction(_ x: MLXArray) -> MLXArray { let y = matmul(x, peso.T); return bias.map { y + $0 } ?? y }
}

/// Media zero e ampiezza uno su ogni riga; col suo peso, se ce l'ha.
struct ScultoreNorma {
    private let peso, bias: MLXArray?, eps: Float
    init(eps: Float) { (peso, bias, self.eps) = (nil, nil, eps) }
    init(_ p: ScultorePesi, _ nome: String, _ d: Int, eps: Float) throws { (peso, bias, self.eps) = (try p.prendi(nome + ".weight", [d]), try p.prendi(nome + ".bias", [d]), eps) }
    func callAsFunction(_ x: MLXArray) -> MLXArray { MLXFast.layerNorm(x, weight: peso?.asType(x.dtype), bias: bias?.asType(x.dtype), eps: eps) }
}

enum ScultoreConti {
    /// Quante caselle per volta: comandi corti per la scheda grafica (lo schermo resta fluido) e risultati a meta' strada piccoli. Il risultato non cambia.
    nonisolated(unsafe) static var fetta = 4096

    /// Pezzi quasi uguali: mai una coda di poche righe.
    static func fette(_ n: Int, _ quanto: Int = fetta) -> [Range<Int>] {
        let k = max(1, (n + quanto - 1) / quanto)
        return (0..<k).map { ($0 * n / k)..<(($0 + 1) * n / k) }
    }

    // a 16 bit vicino a zero si perderebbero le cifre che contano: le curve si calcolano in virgola mobile piena
    static func silu(_ x: MLXArray) -> MLXArray { let y = x.asType(.float32); return (y * sigmoid(y)).asType(x.dtype) }
    static func gelu(_ x: MLXArray) -> MLXArray {
        let y = x.asType(.float32)
        let g = (y + y * y * y * Float(0.044715)) * Float(0.7978845608028654)
        return (y * (MLX.tanh(g) + 1) * Float(0.5)).asType(x.dtype)
    }
    /// Ogni testa ha lunghezza 1, per la sua ampiezza. x [S, teste, L], g [teste, L]
    static func unita(_ x: MLXArray, _ g: MLXArray, tipo: DType) -> MLXArray {
        let y = x.asType(.float32), scala = Float(x.dim(-1)).squareRoot()
        return (y * rsqrt(y.square().sum(axis: -1, keepDims: true) + Float(1e-24)) * g.asType(.float32) * scala).asType(tipo)
    }

    /// Attenzione piena, `r` = le caselle che guardano. q, k, v: [S, teste, L]. Torna [r, teste * L]. Le teste da 64 su iPhone hanno il loro calcolo gia' fuso
    /// (la tabella S x S, 4,8 GB, non esiste mai).
    static func attenzione(_ q: MLXArray, _ k: MLXArray, _ v: MLXArray, _ r: Range<Int>) -> MLXArray {
        func t(_ x: MLXArray) -> MLXArray { x.transposed(1, 0, 2).expandedDimensions(axis: 0) }
        let a = MLXFast.scaledDotProductAttention(queries: t(q[r]), keys: t(k), values: t(v), scale: 1 / Float(q.dim(-1)).squareRoot(), mask: .none)
        return a[0].transposed(1, 0, 2).reshaped([r.count, -1])
    }
    static func insieme(_ x: [MLXArray]) -> MLXArray { x.count == 1 ? x[0] : concatenated(x, axis: 0) }

    /// Le onde di un numero solo (il passo, o il livello): coseni e poi seni.
    static func onde(_ t: Double, base: Double, giri: Double = 1) -> MLXArray {
        let a = (0..<128).map { t * giri * exp(-log(base) * Double($0) / 128) }
        return MLXArray(a.map { Float(cos($0)) } + a.map { Float(sin($0)) })
    }
    /// Le onde di una posizione in 3D: per ogni asse 170 seni e 170 coseni, e quattro zeri in fondo (con 1024 canali). Angoli fino a 400.000: si fanno sul processore,
    /// che li fa giusti, con gli stessi arrotondamenti della rete originale.
    static func ondePosti(_ p: [Float], _ frequenze: [Float], _ d: Int) -> MLXArray {
        let n = p.count / 3, f = frequenze.count
        var o = [Float](repeating: 0, count: n * d)
        o.withUnsafeMutableBufferPointer { o in
            for i in 0..<n { for a in 0..<3 { for j in 0..<f {
                let g = Double(p[i * 3 + a] * frequenze[j] * Float.pi)
                o[i * d + a * 2 * f + j] = Float(sin(g)); o[i * d + (a * 2 + 1) * f + j] = Float(cos(g))
            } } }
        }
        return MLXArray(o, [n, d])
    }
}
#endif
