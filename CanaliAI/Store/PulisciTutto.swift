import Foundation

/// "Pulisci tutto, tieni solo Google e canali", scritto in chat.
enum PulisciTutto {
    private static let verbi: Set<String> = ["pulisci", "pulire", "pulisce", "ripulisci", "svuota", "togli", "togliere", "leva", "levare", "cancella", "elimina"]
    static func leggi(_ testo: String) -> Bool {
        let p = testo.lowercased().split { !$0.isLetter }.map(String.init)
        guard p.count <= 40, !testo.contains("?"), !p.contains("non") || p.contains("usa") || p.contains("usi"), p.contains(where: verbi.contains) else { return false }
        if ["pulisci tutto", "ripulisci tutto"].contains(p.joined(separator: " ")) { return true }
        // cosa resta va detto: "togli tutto" da solo puo' voler dire altro
        let resta = ["solo", "soltanto", "tranne"].contains(where: p.contains)
        return resta && p.contains("google") && p.contains { $0.hasPrefix("canal") }
    }
}
