import Foundation

/// Un lavoro pesante sulla scheda grafica (disegno, scultura 3D) lascia un segno mentre calcola: se iOS chiude l'app per la memoria, alla riapertura si sa.
/// Il segno c'e' solo durante il conto: se l'app viene chiusa mentre aspetta (di dietro, o al caldo) la memoria non c'entra. Lo stesso per Pittore e Scultore3D.
struct SegnoChiusura: Sendable {
    /// Le chiavi in UserDefaults. `cosa`: "disegnavo", "scolpivo in 3D".
    let aperto: String, chiusure: String, quando: String, cosa: String
    static let disegno = SegnoChiusura(aperto: "disegnoAperto", chiusure: "disegnoChiusure", quando: "disegnoChiusoIl", cosa: "disegnavo")
    static let scultura = SegnoChiusura(aperto: "sculturaAperta", chiusure: "sculturaChiusure", quando: "sculturaChiusaIl", cosa: "scolpivo in 3D")
    static let massimo = 2, riposo: TimeInterval = 86_400

    struct Basta: LocalizedError { let quante: Int, cosa: String
        var errorDescription: String? { "L'app si e' chiusa \(quante) volte di fila mentre \(cosa): per oggi lascio stare, domani ci riprovo." }
    }
    private var p: UserDefaults { .standard }

    func mentre<T>(_ lavoro: () throws -> T) rethrows -> T {
        p.set(true, forKey: aperto)
        defer { p.set(false, forKey: aperto) }
        return try lavoro()
    }
    /// Prima di cominciare. L'app si e' chiusa una volta: true, si va leggeri finche' non riesce. Due di fila: per un giorno niente, se no si chiuderebbe a ogni video.
    func controlla(ora: Date = Date()) throws -> Bool {
        let t = ora.timeIntervalSince1970
        if p.bool(forKey: aperto) { p.set(false, forKey: aperto); p.set(p.integer(forKey: chiusure) + 1, forKey: chiusure); p.set(t, forKey: quando) }
        let n = p.integer(forKey: chiusure)
        if n >= Self.massimo, abs(t - p.double(forKey: quando)) < Self.riposo { throw Basta(quante: n, cosa: cosa) }
        return n > 0
    }
    func riuscito() { p.removeObject(forKey: chiusure) }
}
