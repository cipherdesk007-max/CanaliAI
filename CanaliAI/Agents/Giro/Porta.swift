import Foundation

/// La domanda da' per vera una cosa vera? Tutto quello che riguarda questa porta sta qui, dietro `controlla`: quando ce ne sara' una migliore si cambia questo file.
/// Non e' definitiva (blocca anche domande buone): per questo non dice mai "no" da sola, chiede alla persona, che puo' andare avanti lo stesso.
enum Porta {
    enum Esito: Hashable, Sendable {
        case passa
        /// Nelle fonti non c'e' una conferma. `frase`: quella che ci va piu' vicino, da far leggere.
        case nonConferma(affermazione: String, frase: String?, sito: String?)
    }

    static func controlla(_ domanda: String, _ fonti: [Grounding.Fact], chiedi: Giro.Chiedi) async throws -> Esito {
        guard let p = premessa(domanda), !fonti.isEmpty else { return .passa }
        if esiste(p, fonti) { return .passa }
        let testi = fonti.map(\.text), raw = try await chiedi("Porta", MetodoFrasi.portaSystem, MetodoFrasi.portaCerca(p, testi), MetodoFrasi.porta)
        let k = raw.range(of: #"\d+"#, options: .regularExpression).flatMap { Int(raw[$0]) } ?? 0
        guard fonti.indices.contains(k - 1) else {
            // nessuna frase scelta: si fa leggere quella che somiglia di piu', se ce n'e' una
            let f = fonti.max { Grounding.support(p, $0.text) < Grounding.support(p, $1.text) }.flatMap { Grounding.support(p, $0.text) > 0 ? $0 : nil }
            return .nonConferma(affermazione: p, frase: f?.text, sito: f?.url)
        }
        let r = try await chiedi("Porta", MetodoFrasi.portaSystem, MetodoFrasi.portaConferma(p, testi[k - 1]), MetodoFrasi.porta)
        return r.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().hasPrefix("S") ? .passa : .nonConferma(affermazione: p, frase: testi[k - 1], sito: fonti[k - 1].url)
    }

    /// "Perche' sudiamo?", "Perche' si formano le maree?" danno per vera una cosa sola, che esiste: basta che ci sia la sua voce. "Sudiamo" e "Sudorazione" sono la stessa cosa.
    static func esiste(_ premessa: String, _ fonti: [Grounding.Fact]) -> Bool {
        let w = ScriptParser.content(premessa).filter { $0.range(of: #"^(?:form(?:a|ano)|esist(?:e|ono)|nasc(?:e|ono)|succed(?:e|ono)|avvien(?:e|gono)|abbiamo)$"#, options: .regularExpression) == nil }
        // "il sangue riesce a coagulare": c'e' la voce "Coagulazione del sangue", che nomina tutto. Non vale se il titolo dice che e' una leggenda
        let v = w.filter { !["riesce", "riescono", "riusci", "riuscirono", "davvero"].contains($0) }
        guard v.count == 1 || v.count == 2 && v.count < w.count, premessa.range(of: #"\b(?:non|mai|senza|solo|tutt[ie])\b"#, options: .regularExpression) == nil else { return false }
        return fonti.contains { f in
            let t = ScriptParser.content(f.title)
            return !t.contains { $0.hasPrefix("mit") || $0.hasPrefix("leggend") || $0.hasPrefix("bufal") || $0.hasPrefix("falso") } && v.allSatisfy { x in t.contains { ScriptParser.sameWord($0, x) } }
        }
    }

    /// Quello che la domanda da' per vero, in forma affermativa. nil = niente oltre al soggetto ("Come funziona...").
    static func premessa(_ domanda: String) -> String? {
        let q = domanda.trimmingCharacters(in: CharacterSet(charactersIn: " ?")).replacingOccurrences(of: "Perche' ", with: "Perché ")
        func gruppi(_ p: String) -> [String]? {
            guard let r = try? NSRegularExpression(pattern: "^(?:" + p + ")"), let m = r.firstMatch(in: q, range: NSRange(q.startIndex..., in: q)) else { return nil }
            return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: q).map { String(q[$0]) } ?? "" }
        }
        if let m = gruppi(#"Perché\s+(.+)"#) { return m[0] }
        if gruppi(#"Come (?:funziona|funzionano|è fatt|sono fatt)"#) != nil { return nil }
        if let m = gruppi(#"Come (fa|fanno|fece|fecero|faceva|facevano)\s+(.+?)\s+(?:a|ad)\s+(.+)"#) {
            let v = ["fece": "riuscì", "fecero": "riuscirono", "fanno": "riescono", "facevano": "riescono"][m[0]] ?? "riesce"
            return "\(m[1]) \(v) davvero a \(m[2])"
        }
        return q.replacingOccurrences(of: #"^Come\s+(?:mai\s+)?"#, with: "", options: .regularExpression)
    }
}
