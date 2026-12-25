import Foundation
#if os(iOS)
import os
#endif

/// Modello grande (Qwen3.5 4B) solo se il telefono lo regge davvero, altrimenti 2B. Spento finche' l'utente non lo accende.
/// Con LiveContainer il limite di memoria non si conosce: si misura prima di caricare, e se iOS ha chiuso l'app
/// durante una prova (il segno "in prova" e' rimasto) si torna al 2B e non si riprova da soli.
enum ModelChoice {
    static let small = "mlx-community/Qwen3.5-2B-4bit"
    static let large = "mlx-community/Qwen3.5-4B-4bit"
    /// GB liberi richiesti prima di caricare il 4B: 2,2 di pesi (senza visione) + ~0,2 di contesto + calcoli e app.
    static let largeNeedsGB = 3.6

    private static let store = UserDefaults.standard
    static var wantsLarge: Bool {
        get { store.bool(forKey: "largeModel") }
        set { store.set(newValue, forKey: "largeModel"); if newValue { failed = false; trying = false } }
    }
    /// true = l'ultima prova del 4B e' finita male.
    static var failed: Bool {
        get { store.bool(forKey: "largeModelFailed") }
        set { store.set(newValue, forKey: "largeModelFailed") }
    }
    private static var trying: Bool {
        get { store.bool(forKey: "largeModelTrying") }
        set { store.set(newValue, forKey: "largeModelTrying") }
    }

    /// Memoria che iOS concede ancora all'app, in GB; 0 = non si sa.
    static var freeGB: Double {
        #if os(iOS)
        return Double(os_proc_available_memory()) / 1_073_741_824
        #else
        return 0
        #endif
    }

    /// Da chiamare una volta all'avvio dell'app: se la prova era rimasta aperta, iOS ci ha chiusi.
    static func checkLastRun() {
        if trying { trying = false; failed = true }
    }

    static func pick(freeGB: Double) -> String {
        wantsLarge && !failed && freeGB >= largeNeedsGB ? large : small
    }

    /// Prima di caricare `id` e dopo la prima risposta riuscita (`ok`) o l'errore.
    static func willLoad(_ id: String) { if id == large { trying = true } }
    static func didFinish(_ id: String, ok: Bool) {
        guard id == large else { return }
        trying = false
        if !ok { failed = true }
    }
}
