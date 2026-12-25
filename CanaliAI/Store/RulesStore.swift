import Foundation

/// Le regole scritte dall'utente nella finestra del Mac ("Niente luci al neon", "Frasi piu' corte"…).
/// Il Mac le copia col cavo in Documents/canaliai-regole.json: {"v": 1, "testo": "...", "regole": ["...", ...]}.
/// "testo" e' il blocco gia' pronto da mettere in fondo alle istruzioni, identico a quello usato nell'addestramento.
///
/// Per chi scrive le istruzioni degli agenti:
///   RulesStore.testo            il blocco pronto, "" se non ci sono regole
///   RulesStore.regole           le regole una per una (per i controlli in codice, es. RuleBook)
///   RulesStore.aggiungi(a:)     istruzioni + blocco; se il blocco c'e' gia' non lo ripete
/// `RuledEngine` lo fa gia' per ogni domanda al modello: gli agenti non devono fare niente.
enum RulesStore {
    /// Il blocco del Mac inizia sempre cosi': serve a non aggiungerlo due volte (stesso controllo di dati.py).
    static let segno = "REGOLE DELL'UTENTE"

    private struct File: Decodable { var testo: String?; var regole: [String]? }

    static var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("canaliai-regole.json")
    }

    private static func leggi() -> File? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(File.self, from: $0) }
    }

    static var regole: [String] { leggi()?.regole ?? [] }

    static var testo: String {
        let t = (leggi()?.testo ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return String(t.prefix(4000))   // il contesto del telefono e' piccolo: il Mac mette gia' un limite, questo e' di riserva
    }

    static func aggiungi(a istruzioni: String) -> String {
        let t = testo
        guard !t.isEmpty, !istruzioni.contains(segno) else { return istruzioni }
        var s = istruzioni
        while let c = s.last, c.isWhitespace { s.removeLast() }
        return s + "\n" + t
    }
}

/// Qualsiasi motore + le regole dell'utente in fondo alle istruzioni.
struct RuledEngine: LLMEngine {
    let base: any LLMEngine
    var name: String { base.name }
    func complete(system: String, prompt: String) async throws -> String {
        // la risposta e' arrivata, o c'e' stato un errore, o e' stata annullata: l'app e' viva, l'adattatore non l'ha fatta chiudere
        defer { AdapterStore.fineProva() }
        return try await base.complete(system: RulesStore.aggiungi(a: system), prompt: prompt)
    }
}
