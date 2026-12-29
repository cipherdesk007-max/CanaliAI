#if canImport(MLX)
import Foundation
import MLX

/// Il turno dell'AI finche' e' nostro. Lo stesso per Pittore e Scultore3D. Nelle attese lunghe si lascia: quel tempo non conta come fatica del chip, e chi lavora intanto ritrova la sua memoria da parte.
struct PresaAI {
    private(set) var mia = true
    private var inizio = Date(), limite = Memory.cacheLimit
    /// Secondi di pausa col turno in mano: non sono fatica.
    private var riposati = 0.0
    init() { Memory.cacheLimit = 64 << 20 }
    mutating func lascia() async {
        guard mia else { return }
        mia = false
        Memory.clearCache()
        Memory.cacheLimit = limite
        let da = inizio.addingTimeInterval(riposati)
        RitmoVivo.lavorato(da: da)
        RitmoVivo.disegno(secondi: Date().timeIntervalSince(da))
        await MLXEngine.shared.fine3D()
    }
    /// Prima di ogni pezzo pesante: un respiro in proporzione al pezzo appena fatto, gia' da tiepido; se e' caldo si lascia il posto agli altri e si riprende dopo, dal punto dove si era.
    mutating func respira(dopo secondi: Double, dove: String, _ svuota: () -> Void) async throws {
        riposati += try await RitmoVivo.fiato(dopo: secondi)
        guard RitmoVivo.daFermare else { return }
        svuota()
        await lascia()
        try await RitmoVivo.fresco(dove)
        try await riprendi()
    }
    mutating func riprendi() async throws {
        try await MLXEngine.shared.cediSeNonFermato()
        self = PresaAI()
    }
}
#endif
