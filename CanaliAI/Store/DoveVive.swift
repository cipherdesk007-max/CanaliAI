import Foundation

/// Quello che l'AI sa di se' stessa: dove gira e con che cosa, misurato adesso. Poche righe, vanno nel contesto della chat.
@MainActor enum DoveVive {
    static func adesso() -> String {
        let c = PerformanceCenter.shared
        return testo(telefono: PerformanceCenter.telefono, chip: PerformanceCenter.chip, memoria: c.concessi > 0 ? PerformanceCenter.gb(c.concessi) : nil, calore: c.calore.nome,
                     modello: c.decisione.map { Livelli.nome($0.livello) })
    }
    nonisolated static func testo(telefono: String, chip: String, memoria: String?, calore: String, modello: String?) -> String {
        "Tu giri dentro l'app YT Manager AI, scritta in Swift, sul telefono dell'utente: \(telefono), chip \(chip)\(memoria.map { ", \($0) di memoria per l'app" } ?? ""), temperatura: \(calore)\(modello.map { ", modello \($0)" } ?? ""). "
        + "Hai internet, il browser dell'app, voce, scene 3D e montaggio. Non sei su un server: con l'app chiusa scrittura e 3D si fermano. Il codice dell'app non lo puoi cambiare da qui."
    }
}
