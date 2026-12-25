import Foundation

/// La logica della Modalita' notte: luce, posizione della scritta, pause per il calore. Solo Foundation (prove in tools/prove/sottofondo).
enum Notte {
    /// La luce dello schermo e' del telefono, non nostra: si rimette SEMPRE com'era. Ogni funzione dice che luce mettere (nil = lasciare).
    struct Luce: Equatable {
        static let minima = 0.0
        private(set) var attiva = false
        private(set) var originale: Double?

        mutating func entra(_ adesso: Double) -> Double? {
            guard !attiva else { return nil }
            attiva = true; originale = adesso
            return Self.minima
        }
        mutating func esci() -> Double? { defer { attiva = false; originale = nil }; return originale }
        /// L'app sta per andare dietro (o si apre il Centro di Controllo): la luce torna subito quella dell'utente.
        mutating func dietro() -> Double? { guard attiva else { return nil }; defer { originale = nil }; return originale }
        /// L'app torna davanti: quella di adesso e' la luce scelta dall'utente.
        mutating func davanti(_ adesso: Double) -> Double? {
            guard attiva, originale == nil else { return nil }
            originale = adesso
            return Self.minima
        }
    }

    /// Angolo in alto a sinistra della scritta, diverso ogni minuto e sparso su tutto lo schermo: nessun punto resta acceso a lungo.
    /// (rapporto aureo in due dimensioni: i punti non si ammucchiano mai)
    static func posto(minuto: Int, schermo: (Double, Double), scritta: (Double, Double), margine: Double = 24) -> (x: Double, y: Double) {
        func f(_ a: Double) -> Double { let v = 0.5 + a * Double(minuto); return v - v.rounded(.down) }
        let l = max(0, schermo.0 - scritta.0 - margine * 2), h = max(0, schermo.1 - scritta.1 - margine * 4)
        return (margine + l * f(0.754_877_666_246_693), margine * 2 + h * f(0.569_840_290_998_053))
    }

    /// Pausa dopo ogni fotogramma quando il telefono e' caldo: di notte non c'e' fretta, meglio lento che spento.
    static func respiro(_ c: Calore, notte: Bool) -> Double {
        switch c {
        case .normale, .tiepido: return 0
        case .caldo: return notte ? 0.08 : 0
        case .critico: return notte ? 1.0 : 0.25
        }
    }

    /// La scritta: poche parole, quello che serve.
    static func scritta(lavoro: String?, frazione: Double, mac: (quanti: Int, fine: Double?)?, inCarica: Bool, batteria: Int?, calore: Calore) -> [String] {
        var r: [String] = []
        if let lavoro { r.append(frazione > 0.001 ? "\(Int(min(1, frazione) * 100))%  \(lavoro)" : lavoro) }
        if let mac, mac.quanti > 0 { r.append("Mac: \(mac.quanti) video" + (mac.fine.map { ", \(CodaMac.tempo($0))" } ?? "")) }
        if r.isEmpty { r.append("Finito") }
        if !inCarica { r.append("Collega il caricatore" + (batteria.map { " (\($0)%)" } ?? "")) }
        if calore >= .caldo { r.append("Telefono caldo: vado piano") }
        r.append("Tocca per uscire")
        return r
    }
}
