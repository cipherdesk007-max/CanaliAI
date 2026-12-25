import Foundation

/// TEMPORANEO: quello che il ramo v3-browser aggiunge ad AgentBrowser. All'unione questo file si toglie.
extension AgentBrowser {
    private static var collegata: UUID?
    /// La conversazione collegata alla pagina.
    var conversazione: UUID? {
        get { Self.collegata }
        set { Self.collegata = newValue }
    }
    /// Un'istruzione in piu' per il compito in corso: true se l'ha presa.
    func istruzione(_ testo: String) -> Bool { false }
}
