import Foundation

/// Le domande aperte in chat. Un "si'" risponde SOLO alla domanda che e' l'ultima cosa detta dall'app in quella conversazione:
/// se nel frattempo e' cambiata, si rifa' vedere e si richiede. Gli ok per pubblicare non si perdono: aspettano in fila, uno alla volta.
struct Domande: Codable, Equatable {
    struct Aperta: Codable, Equatable {
        enum Cosa: Codable, Equatable {
            case proposte(UUID), modifica(UUID), pubblica(UUID), tuttoLui(UUID), qualeCanale(String)
            case idea(canale: UUID, idea: UUID)                              // una sola, scelta dal modello: "la faccio?"
            case dettato(canale: UUID, [ComandoPiano.Dettato])               // "vuoi un video su…?"
            case crea(ChatBrain.Action, detto: String)                       // video chiesto adesso, con una richiesta non capita
            case pulisciTutto                                               // "tieni solo Google e canali"
            case componente(UUID, frase: String), serve(UUID, frase: String)  // un disegno fatto dal laboratorio; "Mi serve ..." (ComponentiStore.swift)
        }
        var cosa: Cosa
        var messaggio: UUID
        /// La conversazione della chat in cui e' stata fatta.
        var conversazione: UUID
    }
    private(set) var aperte: [Aperta] = []           // una per conversazione
    private(set) var fila: [UUID] = []               // video pronti di cui chiedere ancora l'ok, dal piu' vecchio

    func aperta(in conv: UUID, ultimo: UUID?) -> Aperta? { aperte.first { $0.conversazione == conv && $0.messaggio == ultimo } }
    func ultima(in conv: UUID) -> Aperta? { aperte.first { $0.conversazione == conv } }

    mutating func apri(_ cosa: Aperta.Cosa, messaggio: UUID, in conv: UUID) {
        // un ok lasciato a meta' torna in fila; uno mostrato ne esce
        if case .pubblica(let v)? = ultima(in: conv)?.cosa, cosa != .pubblica(v), !fila.contains(v) { fila.insert(v, at: 0) }
        if case .pubblica(let v) = cosa { fila.removeAll { $0 == v } }
        aperte.removeAll { $0.conversazione == conv }
        aperte.append(Aperta(cosa: cosa, messaggio: messaggio, conversazione: conv))
    }
    /// Le domande il cui messaggio non c'e' piu' si chiudono; un video che aspetta il tuo ok torna in fila, cosi' si richiede.
    mutating func solo(_ messaggi: Set<UUID>) {
        let via = aperte.filter { !messaggi.contains($0.messaggio) }
        guard !via.isEmpty else { return }
        aperte.removeAll { !messaggi.contains($0.messaggio) }
        for a in via { if case .pubblica(let v) = a.cosa, !fila.contains(v) { fila.append(v) } }
    }
    mutating func chiudi(in conv: UUID) { aperte.removeAll { $0.conversazione == conv } }
    mutating func inFila(_ video: UUID) { if !fila.contains(video), !aperte.contains(where: { $0.cosa == .pubblica(video) }) { fila.append(video) } }
    mutating func togli(video: UUID) { fila.removeAll { $0 == video }; aperte.removeAll { $0.cosa == .pubblica(video) } }
    /// I video di cui si aspetta l'ok, mostrati o in fila.
    var video: [UUID] { aperte.compactMap { if case .pubblica(let v) = $0.cosa { v } else { nil } } + fila }
    /// Queste non si coprono con un'altra domanda arrivata da sola: un "si'" deve restare chiaro.
    static func delicata(_ c: Aperta.Cosa) -> Bool { switch c { case .proposte, .qualeCanale: false; default: true } }
}
