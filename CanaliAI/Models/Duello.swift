import Foundation

/// Una scena d'azione: chi c'e', dove, e i colpi in ordine. La disegna Resources/Scene/lib/duel.js (stessi nomi).
/// Gli istanti dei colpi non si scrivono: li calcola `tempi` dalla durata vera della frase, uguale in Swift, nella scena e sul Mac.
struct DuelScene: Codable, Hashable {
    enum Modo: String, Codable, CaseIterable { case vs, azione, vittoria, dialogo, solo, corsa, volo }
    enum Arena: String, Codable, CaseIterable { case tempio, canyon, tetto, foresta }
    enum Mossa: String, Codable, CaseIterable { case pugno, montante, calcio, giravolta, picchiata, energia }
    enum Esito: String, Codable, CaseIterable { case colpo, parata, schiva, ko }
    struct Colpo: Codable, Hashable {
        /// "a" o "b": chi attacca.
        var chi: String
        var mossa: Mossa
        var esito: Esito
        /// Energia tolta a chi subisce, 0...1.
        var danno: Double
        /// Rallentatore e camera ravvicinata.
        var forte: Bool
    }
    var mode: Modo
    var a: String
    var b: String
    /// Nomi sulle barre: solo per personaggi inventati dall'utente; nil = il nome del campione.
    var na: String? = nil
    var nb: String? = nil
    var arena: Arena
    var hpA: Double = 1
    var hpB: Double = 1
    /// "a", "b" o "pari" (solo per `vittoria`).
    var vince: String? = nil
    var beats: [Colpo] = []

    /// Secondi dall'inizio della scena in cui arriva ogni colpo. Stessa formula di `times` in duel.js e `tempiColpi` in audio.js.
    static func tempi(_ colpi: [Colpo], durata: Double) -> [Double] {
        guard !colpi.isEmpty else { return [] }
        let prima = colpi.map { $0.mossa == .energia || $0.mossa == .picchiata ? 0.95 : 0.6 }
        let dopo = colpi.map { $0.forte || $0.esito == .ko ? 1.35 : 0.5 }
        let serve = zip(prima, dopo).reduce(0) { $0 + $1.0 + $1.1 }
        let stretto = min(1, durata / serve), aria = max(0, durata - serve) / Double(colpi.count + 1)
        var t = 0.0, out: [Double] = []
        for i in colpi.indices {
            t += aria + prima[i] * stretto
            out.append(t)
            t += dopo[i] * stretto
        }
        return out
    }
}
