import Foundation

/// Quando nelle fonti non si trova conferma di quello che la domanda da' per vero, decide la persona: qui si ricorda che cosa ha letto e se ha scelto "Vai avanti lo stesso".
/// Resta in memoria apposta: vale per il video che si sta facendo adesso, non per sempre.
@MainActor final class PortaUtente {
    static let shared = PortaUtente()
    struct Attesa: Hashable { var canale: UUID, domanda: String, testo: String }
    /// L'ultima domanda fermata, finche' la persona non decide.
    var attesa: Attesa?
    /// La stessa, quando il video e' stato chiesto in chat: li' la domanda e' un messaggio coi suoi tasti, senza avviso.
    var inChat: Attesa?
    /// `pilota`: il pilota automatico e' acceso. Quello che fa lui non chiede niente; un video chiesto in chat mentre lui riposa si'.
    func ferma(_ a: Attesa, pilota: Bool) { if Task.isCancelled || pilota && ContestoChat.conversazione == nil { return }; if ContestoChat.conversazione == nil { attesa = a } else { inChat = a } }
    private var forzate: Set<String> = []

    /// Senza le istruzioni che un messaggio vecchio poteva avere attaccate: `createProject` le toglie, e il "vai avanti" deve valere per la stessa domanda.
    nonisolated static func chiave(_ d: String) -> String { ScriptParser.words(Indicazioni.senzaOrdini(d)).joined(separator: " ") }
    /// L'ha scelto la persona, con un tocco o un "si'": mai il modello, mai il pilota automatico.
    func vaiAvanti(_ domanda: String) { forzate.insert(Self.chiave(domanda)); if attesa?.domanda == domanda { attesa = nil } }
    /// Vale una volta sola.
    func consuma(_ domanda: String) -> Bool { forzate.remove(Self.chiave(domanda)) != nil }
    /// Quella in attesa per questo canale (si legge e si toglie).
    func prendi(_ canale: UUID) -> Attesa? { guard let a = inChat, a.canale == canale else { return nil }; inChat = nil; return a }
    static let valore = "avanti lo stesso"
}
