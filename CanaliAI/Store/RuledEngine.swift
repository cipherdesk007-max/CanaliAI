import Foundation

/// Qualsiasi motore + le regole dell'utente nelle istruzioni (e senza quelle di serie che ha spento).
struct RuledEngine: LLMEngine {
    let base: any LLMEngine
    var name: String { base.name }
    func complete(system: String, prompt: String) async throws -> String {
        // la risposta e' arrivata, o c'e' stato un errore, o e' stata annullata: l'app e' viva, l'adattatore non l'ha fatta chiudere
        defer { AdapterStore.fineProva() }
        let (s, d) = RulesStore.vive.dette(system, prompt)
        return try await base.complete(system: s, prompt: d)
    }
}
