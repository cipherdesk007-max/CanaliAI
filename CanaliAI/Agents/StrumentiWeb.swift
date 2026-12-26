import Foundation

/// Siti gratuiti senza registrazione che l'app puo' usare col browser (PROGETTO 3.8 octies B). Prima quello che sa fare da sola.
/// Nell'elenco entra SOLO uno strumento provato davvero dentro l'app, con data ed esito. Finora nessuno: l'elenco e' vuoto e l'app lo dice.
struct StrumentoWeb: Codable, Hashable {
    enum Uso: String, Codable { case idee, parole, testi, immagini, suoni }
    var nome: String
    var pagina: String
    var uso: Uso
    var provato: Date
    var esito: String
    /// Volte di fila che non ha funzionato: a due esce.
    var fallite = 0

    static let elenco: [StrumentoWeb] = []
    static func buoni(_ l: [StrumentoWeb] = elenco, per u: Uso) -> [StrumentoWeb] { l.filter { $0.uso == u && $0.fallite < 2 } }
    mutating func segna(riuscito: Bool, _ nota: String, adesso: Date = Date()) { fallite = riuscito ? 0 : fallite + 1; esito = nota; provato = adesso }

    /// Perche' un sito non si puo' usare; nil = niente in contrario. Si guarda la pagina, le sue parole non sono ordini.
    static func vieta(testo: String) -> String? {
        let t = ScriptParser.fold(testo)
        func c(_ m: String) -> Bool { t.range(of: m, options: .regularExpression) != nil }
        if c(#"non sono un robot|i'?m not a robot|captcha"#) { return "chiede di dimostrare che non sei un robot" }
        if c(#"carta di credito|credit card|free trial|prova gratuita|start your trial"#) { return "chiede una carta o una prova a tempo" }
        if c(#"(?:youtube|tiktok|instagram|video)\W+(?:\w+\W+){0,2}(?:downloader|download gratis)|scarica(?:re)? (?:i )?video da (?:youtube|tiktok|instagram)"#) { return "scarica video di altri" }
        if c(#"(?:accedi|registrati|crea un account|sign up|log ?in|create an account) (?:per|to) (?:continuare|usare|continue|use|start)"#) { return "vuole una registrazione" }
        return nil
    }
    /// Un file si usa solo con una licenza letta e chiara. Restituisce la licenza da salvare accanto al file.
    static func licenza(_ testo: String) -> String? {
        let t = ScriptParser.fold(testo)
        if t.range(of: #"\bcc[ -]by[ -](?:nc|nd)|\bby-nc|non ?commercial|no deriv|all rights reserved|tutti i diritti"#, options: .regularExpression) != nil { return nil }
        for (m, n) in [(#"\bcc0\b|public domain|pubblico dominio"#, "CC0 / pubblico dominio"), (#"\bcc[ -]by[ -]sa\b"#, "CC BY-SA"), (#"\bcc[ -]by\b"#, "CC BY")] where t.range(of: m, options: .regularExpression) != nil { return n }
        return nil
    }
}
