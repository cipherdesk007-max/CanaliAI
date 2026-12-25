import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// iOS vieta di usare la GPU quando l'app non e' davanti (schermo bloccato, altra app): il comando fallisce con
/// "Insufficient Permission (to submit GPU work from background)". Qui si sa se l'app e' davanti e si puo' aspettare che torni.
enum PrimoPiano {
    /// La risposta si e' fermata perche' l'app non e' piu' davanti: si rifa' quando torna.
    struct AppDietro: LocalizedError {
        var errorDescription: String? { "l'app non era in primo piano: tienila aperta e con lo schermo acceso" }
    }

    private static let lucchetto = NSLock()
    nonisolated(unsafe) private static var _davanti = true
    nonisolated(unsafe) private static var _uscite = 0

    static var davanti: Bool { lucchetto.withLock { _davanti } }
    /// Quante volte l'app e' uscita dal primo piano: se cambia durante un lavoro, un errore e' colpa di quello.
    static var uscite: Int { lucchetto.withLock { _uscite } }

    static func segna(davanti si: Bool) {
        lucchetto.withLock {
            if _davanti && !si { _uscite += 1 }
            _davanti = si
        }
    }

    static func controlla() throws { if !davanti { throw AppDietro() } }

    /// Aspetta che l'app torni davanti. Se il lavoro viene fermato lancia CancellationError.
    static func aspetta() async throws {
        while !davanti { try await Task.sleep(nanoseconds: 300_000_000) }
        try Task.checkCancellation()
    }

    /// L'errore e' quello di iOS per la GPU usata in secondo piano?
    static func colpa(_ e: Error) -> Bool {
        if e is AppDietro { return true }
        let t = "\(e) \(e.localizedDescription)".lowercased()
        return t.contains("insufficient permission") || t.contains("work from background") || t.contains("callbackerrorbackground")
    }

    #if canImport(UIKit)
    /// Una volta, all'avvio.
    @MainActor static func avvia() {
        let n = NotificationCenter.default
        // nil = subito, sul thread di chi avvisa: il segno serve prima del prossimo comando alla GPU
        n.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { _ in segna(davanti: false) }
        n.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { _ in segna(davanti: true) }
        n.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { _ in segna(davanti: true) }
    }
    #endif
}

/// Tiene acceso lo schermo finche' qualcuno lavora. Se si spegne da solo, iOS ferma l'app e il video non si finisce.
/// Un conto unico: chi finisce prima non lo lascia spegnere agli altri.
@MainActor
enum SchermoAcceso {
    private static var conti: [String: Int] = [:]
    static var acceso: Bool { !conti.isEmpty }

    static func tieni(_ chi: String) { conti[chi, default: 0] += 1; applica() }
    static func lascia(_ chi: String) {
        guard let n = conti[chi] else { return }
        conti[chi] = n > 1 ? n - 1 : nil
        applica()
    }
    /// Per chi ha solo acceso/spento.
    static func imposta(_ chi: String, _ si: Bool) {
        guard (conti[chi] != nil) != si else { return }
        conti[chi] = si ? 1 : nil
        applica()
    }
    private static func applica() {
        #if canImport(UIKit)
        UIApplication.shared.isIdleTimerDisabled = acceso
        #endif
    }
}
