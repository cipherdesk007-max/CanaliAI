import Foundation
import WebKit

/// Gli accessi ai siti fatti dalla persona nel browser dell'app: restano sul telefono, nella memoria di WebKit di quest'app, come in un browser normale.
/// La password la scrive sempre la persona e l'app non la vede; anche con l'accesso fatto, inviare, pubblicare, pagare e cancellare chiedono conferma (BrowserPilot).
@MainActor enum AccessiSiti {
    static let chiave = "browserRicordaAccessi"
    /// Acceso di partenza. Il cambio vale dalla prossima apertura dell'app.
    static var ricorda: Bool { UserDefaults.standard.object(forKey: chiave) as? Bool ?? true }

    /// Esce da tutti i siti: cookie, memoria delle pagine e dati salvati. Non tocca gli accessi YouTube dei canali, che stanno nel portachiavi.
    static func esciDaTutti() async {
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
    }
}
