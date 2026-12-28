#if canImport(MLX)
import Foundation
import MLX

/// Il turno dell'AI finche' e' nostro. Lo stesso per Pittore e Scultore3D. Nelle attese lunghe si lascia: quel tempo non conta come fatica del chip, e chi lavora intanto ritrova la sua memoria da parte.
struct PresaAI {
    private(set) var mia = true
    private var inizio = Date(), limite = Memory.cacheLimit
    init() { Memory.cacheLimit = 64 << 20 }
    mutating func lascia() async {
        guard mia else { return }
        mia = false
        Memory.clearCache()
        Memory.cacheLimit = limite
        RitmoVivo.lavorato(da: inizio)
        await MLXEngine.shared.fine3D()
    }
    mutating func riprendi() async throws {
        try await MLXEngine.shared.cediSeNonFermato()
        self = PresaAI()
    }
}
#endif
